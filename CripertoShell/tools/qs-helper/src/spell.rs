use serde::{Deserialize, Serialize};
use std::collections::HashMap;
use std::env;
use std::fs;
use std::path::PathBuf;
use std::time::{SystemTime, UNIX_EPOCH};

#[derive(Serialize, Deserialize, Clone)]
struct CatalogLang {
    code: String,
    name: String,
    #[serde(default)]
    native: String,
    #[serde(default)]
    url: String,
}

#[derive(Serialize, Deserialize)]
struct Catalog {
    #[serde(default)]
    languages: Vec<CatalogLang>,
}

#[derive(Serialize)]
struct DictInfo {
    code: String,
    name: String,
    native: String,
    installed: bool,
    system: bool,
    path: String,
}

fn get_shell_base() -> PathBuf {
    if let Ok(dir) = env::var("QUICKSHELL_DIR") {
        if !dir.trim().is_empty() {
            return PathBuf::from(dir);
        }
    }
    if let Ok(exe) = env::current_exe() {
        let resolved = fs::canonicalize(&exe).unwrap_or(exe);
        // Binary lives at <shell_base>/bin/qs-helper (or tools/qs-helper/target/... during dev)
        if let Some(base) = resolved.parent().and_then(|p| p.parent()) {
            if base.join("languages").join("spellcheck").is_dir() {
                return base.to_path_buf();
            }
        }
    }
    let xdg_conf = env::var("XDG_CONFIG_HOME")
        .ok()
        .filter(|s| !s.trim().is_empty())
        .unwrap_or_else(|| {
            let home = env::var("HOME").unwrap_or_default();
            format!("{}/.config", home)
        });
    PathBuf::from(xdg_conf).join("quickshell").join("CripertoShell")
}

fn get_dicts_dir() -> PathBuf {
    get_shell_base().join("languages").join("spellcheck").join("dicts")
}

fn get_catalog_path() -> PathBuf {
    get_shell_base().join("languages").join("spellcheck").join("catalog.json")
}

fn get_stamp_path() -> PathBuf {
    get_shell_base().join("languages").join("spellcheck").join(".dicts_stamp")
}

fn notify_change() {
    let stamp = get_stamp_path();
    if let Some(parent) = stamp.parent() {
        let _ = fs::create_dir_all(parent);
    }
    let now = SystemTime::now()
        .duration_since(UNIX_EPOCH)
        .map(|d| d.as_secs())
        .unwrap_or(1);
    let _ = fs::write(stamp, now.to_string());
}

fn get_system_dict_dirs() -> Vec<PathBuf> {
    let mut dirs = vec![
        PathBuf::from("/usr/share/hunspell"),
        PathBuf::from("/usr/share/myspell"),
        PathBuf::from("/usr/share/myspell/dicts"),
    ];
    let home = env::var("HOME").unwrap_or_default();
    if !home.is_empty() {
        dirs.push(PathBuf::from(format!("{}/.local/share/hunspell", home)));
    }
    dirs
}

fn load_catalog() -> Catalog {
    let cat_path = get_catalog_path();
    if let Ok(content) = fs::read_to_string(&cat_path) {
        if let Ok(cat) = serde_json::from_str::<Catalog>(&content) {
            return cat;
        }
    }
    Catalog { languages: Vec::new() }
}

fn get_installed_dicts() -> HashMap<String, (bool, PathBuf)> {
    let mut map = HashMap::new();

    // 1. System dictionaries
    for dir in get_system_dict_dirs() {
        if !dir.is_dir() {
            continue;
        }
        if let Ok(rd) = fs::read_dir(&dir) {
            for entry in rd.flatten() {
                let p = entry.path();
                if p.extension().map_or(false, |ext| ext == "dic") {
                    let stem = p.file_stem().and_then(|s| s.to_str()).unwrap_or("");
                    let aff_path = dir.join(format!("{}.aff", stem));
                    if aff_path.exists() && !stem.is_empty() {
                        let base_path = dir.join(stem);
                        map.insert(stem.to_string(), (true, base_path));
                    }
                }
            }
        }
    }

    // 2. Local dictionaries (override system)
    let local_dir = get_dicts_dir();
    if local_dir.is_dir() {
        if let Ok(rd) = fs::read_dir(&local_dir) {
            for entry in rd.flatten() {
                let p = entry.path();
                if p.extension().map_or(false, |ext| ext == "dic") {
                    let stem = p.file_stem().and_then(|s| s.to_str()).unwrap_or("");
                    let aff_path = local_dir.join(format!("{}.aff", stem));
                    if aff_path.exists() && !stem.is_empty() {
                        let base_path = local_dir.join(stem);
                        map.insert(stem.to_string(), (false, base_path));
                    }
                }
            }
        }
    }

    map
}

pub fn run(args: &[String]) {
    let cmd = args.first().map(|s| s.as_str()).unwrap_or("list");

    match cmd {
        "list" => {
            let catalog = load_catalog();
            let installed = get_installed_dicts();

            let mut result = Vec::new();
            let mut seen = std::collections::HashSet::new();

            for lang in &catalog.languages {
                let is_inst = installed.contains_key(&lang.code);
                let (is_sys, p) = installed
                    .get(&lang.code)
                    .map(|(s, p)| (*s, p.to_string_lossy().to_string()))
                    .unwrap_or_else(|| (false, String::new()));

                seen.insert(lang.code.clone());
                result.push(DictInfo {
                    code: lang.code.clone(),
                    name: lang.name.clone(),
                    native: if !lang.native.is_empty() {
                        lang.native.clone()
                    } else {
                        lang.name.clone()
                    },
                    installed: is_inst,
                    system: is_sys,
                    path: p,
                });
            }

            for (code, (is_sys, p)) in installed {
                if !seen.contains(&code) {
                    result.push(DictInfo {
                        code: code.clone(),
                        name: code.clone(),
                        native: code.clone(),
                        installed: true,
                        system: is_sys,
                        path: p.to_string_lossy().to_string(),
                    });
                }
            }

            result.sort_by(|a, b| a.name.cmp(&b.name));
            if let Ok(json_str) = serde_json::to_string(&result) {
                println!("{}", json_str);
            }
        }
        "remove" => {
            if let Some(code) = args.get(1) {
                let dicts_dir = get_dicts_dir();
                let dic = dicts_dir.join(format!("{}.dic", code));
                let aff = dicts_dir.join(format!("{}.aff", code));
                let _ = fs::remove_file(dic);
                let _ = fs::remove_file(aff);
                notify_change();
                println!("{}", serde_json::json!({ "status": "removed", "code": code }));
            }
        }
        "resolve" => {
            if let Some(codes_str) = args.get(1) {
                let installed = get_installed_dicts();
                let local_dir = get_dicts_dir();
                let codes: Vec<&str> = codes_str.split(',').map(|s| s.trim()).filter(|s| !s.is_empty()).collect();
                let mut paths = Vec::new();

                for c in codes {
                    if let Some((_, p)) = installed.get(c) {
                        paths.push(p.to_string_lossy().to_string());
                    } else {
                        let loc = local_dir.join(c);
                        if loc.with_extension("dic").exists() {
                            paths.push(loc.to_string_lossy().to_string());
                        }
                    }
                }
                println!("{}", paths.join(","));
            }
        }
        _ => {
            eprintln!("Unknown spell command: {}", cmd);
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn get_shell_base_falls_back_to_cripertoshell() {
        let prev = env::var_os("QUICKSHELL_DIR");
        env::remove_var("QUICKSHELL_DIR");
        let base = get_shell_base();
        if let Some(val) = prev {
            env::set_var("QUICKSHELL_DIR", val);
        }
        assert!(
            base.ends_with("CripertoShell"),
            "Expected fallback path ending with CripertoShell, got {:?}",
            base
        );
    }
}
