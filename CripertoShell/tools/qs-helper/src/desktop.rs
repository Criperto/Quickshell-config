use serde::Serialize;
use std::collections::{HashMap, HashSet};
use std::env;
use std::fs::File;
use std::io::{BufRead, BufReader};
use std::path::{Path, PathBuf};

#[derive(Serialize)]
struct ActionData {
    id: String,
    name: String,
    #[serde(skip_serializing_if = "Option::is_none")]
    exec: Option<String>,
}

#[derive(Serialize)]
struct DesktopEntryOutput {
    id: String,
    hide: bool,
    actions: Vec<ActionData>,
    #[serde(skip_serializing_if = "Option::is_none")]
    icon: Option<String>,
    #[serde(skip_serializing_if = "Option::is_none")]
    startup_class: Option<String>,
    #[serde(skip_serializing_if = "Option::is_none")]
    name: Option<String>,
    #[serde(skip_serializing_if = "Option::is_none")]
    generic: Option<String>,
    #[serde(skip_serializing_if = "Option::is_none")]
    cats: Option<Vec<String>>,
    #[serde(skip_serializing_if = "Option::is_none")]
    kw: Option<Vec<String>>,
    #[serde(skip_serializing_if = "Option::is_none")]
    is_local: Option<bool>,
    path: String,
}

fn resolve_langs_from_env(
    lc_all: Option<&str>,
    lc_messages: Option<&str>,
    lang: Option<&str>,
) -> Vec<String> {
    let lang_env = lc_all
        .map(str::trim)
        .filter(|s| !s.is_empty())
        .or_else(|| lc_messages.map(str::trim).filter(|s| !s.is_empty()))
        .or_else(|| lang.map(str::trim).filter(|s| !s.is_empty()))
        .unwrap_or_default();
    let mut langs_to_check = Vec::new();
    if !lang_env.is_empty() {
        let lang_full = lang_env.split('.').next().unwrap_or("");
        let lang_base = lang_full.split('_').next().unwrap_or("");
        if !lang_full.is_empty() {
            langs_to_check.push(lang_full.to_string());
        }
        if !lang_base.is_empty() && lang_base != lang_full {
            langs_to_check.push(lang_base.to_string());
        }
    }
    langs_to_check
}

pub fn run(args: &[String]) {
    let desktop_arg = args.first().cloned().unwrap_or_default();
    let desktops: Vec<&str> = desktop_arg
        .split(':')
        .map(|s| s.trim())
        .filter(|s| !s.is_empty())
        .collect();

    if desktops.is_empty() {
        return;
    }

    let lc_all = env::var("LC_ALL").ok();
    let lc_messages = env::var("LC_MESSAGES").ok();
    let lang = env::var("LANG").ok();
    let langs_to_check = resolve_langs_from_env(
        lc_all.as_deref(),
        lc_messages.as_deref(),
        lang.as_deref(),
    );

    let home = crate::utils::home_dir();
    let home_str = home.as_ref().map(|p| p.to_string_lossy().into_owned()).unwrap_or_default();
    let xdg_data_home_str = crate::utils::xdg_data_home()
        .map(|p| p.to_string_lossy().into_owned())
        .unwrap_or_default();
    let xdg_data_dirs = env::var("XDG_DATA_DIRS").unwrap_or_else(|_| "/usr/local/share:/usr/share".to_string());
    let mut data_roots = Vec::new();
    if !xdg_data_home_str.is_empty() {
        data_roots.push(xdg_data_home_str.clone());
    }
    for d in xdg_data_dirs.split(':') {
        let trimmed = d.trim();
        if !trimmed.is_empty() && !data_roots.contains(&trimmed.to_string()) {
            data_roots.push(trimmed.to_string());
        }
    }

    let flatpak_system = "/var/lib/flatpak/exports/share".to_string();
    if !data_roots.contains(&flatpak_system) {
        data_roots.push(flatpak_system);
    }
    if let Some(ref h) = home {
        let flatpak_user = h.join(".local/share/flatpak/exports/share").to_string_lossy().into_owned();
        if !data_roots.contains(&flatpak_user) {
            data_roots.push(flatpak_user);
        }
    }

    let mut app_dirs = Vec::new();
    for root in &data_roots {
        let p = Path::new(root).join("applications");
        if !app_dirs.contains(&p) {
            app_dirs.push(p);
        }
    }

    let results = collect_desktop_entries(&app_dirs, &desktops, &langs_to_check, &xdg_data_home_str, &home_str);
    for out in results {
        if let Ok(json_line) = serde_json::to_string(&out) {
            println!("{}", json_line);
        }
    }
}

fn collect_desktop_entries(
    app_dirs: &[PathBuf],
    desktops: &[&str],
    langs_to_check: &[String],
    xdg_data_home_str: &str,
    home_str: &str,
) -> Vec<DesktopEntryOutput> {
    let mut results = Vec::new();
    let mut seen: HashSet<String> = HashSet::new();

    for base_dir in app_dirs {
        if !base_dir.is_dir() {
            continue;
        }

        let mut entries = match std::fs::read_dir(&base_dir) {
            Ok(rd) => rd
                .filter_map(|res| res.ok().map(|e| e.path()))
                .filter(|p| {
                    p.extension().map_or(false, |ext| ext == "desktop")
                })
                .collect::<Vec<PathBuf>>(),
            Err(_) => continue,
        };

        entries.sort();

        for fpath in entries {
            let fname = match fpath.file_name().and_then(|n| n.to_str()) {
                Some(n) => n.to_string(),
                None => continue,
            };

            if seen.contains(&fname) {
                continue;
            }

            let file = match File::open(&fpath) {
                Ok(f) => f,
                Err(_) => continue,
            };
            seen.insert(fname.clone());
            let reader = BufReader::new(file);

            let mut only_in: Option<Vec<String>> = None;
            let mut not_in: Option<Vec<String>> = None;
            let mut entry_extra: HashMap<String, String> = HashMap::new();
            let mut actions_list: Vec<(String, HashMap<String, String>)> = Vec::new();

            let mut in_entry = false;
            let mut in_action: Option<String> = None;
            let mut action_data: HashMap<String, String> = HashMap::new();

            for line_res in reader.lines() {
                let raw = match line_res {
                    Ok(l) => l,
                    Err(_) => continue,
                };
                let s = raw.trim();

                if s.starts_with("[Desktop Action ") && s.ends_with(']') {
                    if let Some(act_id) = in_action.take() {
                        if !action_data.is_empty() {
                            actions_list.push((act_id, action_data));
                        }
                    }
                    let act_id = s[16..s.len() - 1].trim().to_string();
                    action_data = HashMap::new();
                    action_data.insert("id".to_string(), act_id.clone());
                    in_action = Some(act_id);
                    in_entry = false;
                    continue;
                } else if s.starts_with('[') {
                    if let Some(act_id) = in_action.take() {
                        if !action_data.is_empty() {
                            actions_list.push((act_id, action_data));
                        }
                    }
                    action_data = HashMap::new();
                    in_entry = s == "[Desktop Entry]";
                    continue;
                }

                if in_entry {
                    if let Some(rest) = s.strip_prefix("OnlyShowIn=") {
                        only_in = Some(
                            rest.split(';')
                                .map(|x| x.trim().to_string())
                                .filter(|x| !x.is_empty())
                                .collect(),
                        );
                    } else if let Some(rest) = s.strip_prefix("NotShowIn=") {
                        not_in = Some(
                            rest.split(';')
                                .map(|x| x.trim().to_string())
                                .filter(|x| !x.is_empty())
                                .collect(),
                        );
                    } else if let Some((k, v)) = s.split_once('=') {
                        let k = k.trim();
                        let v = v.trim();
                        if k == "GenericName"
                            || k == "Categories"
                            || k == "Keywords"
                            || k == "Icon"
                            || k == "StartupWMClass"
                            || k == "Name"
                            || k == "Exec"
                            || k.starts_with("GenericName[")
                            || k.starts_with("Keywords[")
                            || k.starts_with("Name[")
                        {
                            entry_extra.insert(k.to_string(), v.to_string());
                        }
                    }
                } else if in_action.is_some() {
                    if let Some((k, v)) = s.split_once('=') {
                        let k = k.trim();
                        let v = v.trim();
                        if k.starts_with("Name") {
                            action_data.insert(k.to_string(), v.to_string());
                        } else if k == "Exec" {
                            action_data.insert("exec".to_string(), v.to_string());
                        }
                    }
                }
            }

            if let Some(act_id) = in_action.take() {
                if !action_data.is_empty() {
                    actions_list.push((act_id, action_data));
                }
            }

            let mut final_actions = Vec::new();
            for (act_id, act_map) in actions_list {
                let mut best_name = act_map.get("Name").cloned().unwrap_or_else(|| act_id.clone());
                for l in langs_to_check.iter().rev() {
                    let lk = format!("Name[{}]", l);
                    if let Some(val) = act_map.get(&lk) {
                        best_name = val.clone();
                    }
                }
                let exec = act_map.get("exec").cloned();
                final_actions.push(ActionData {
                    id: act_id,
                    name: best_name,
                    exec,
                });
            }

            let mut name = entry_extra.get("Name").cloned().unwrap_or_default();
            for l in langs_to_check.iter().rev() {
                let lk = format!("Name[{}]", l);
                if let Some(val) = entry_extra.get(&lk) {
                    name = val.clone();
                }
            }

            let mut generic = entry_extra.get("GenericName").cloned().unwrap_or_default();
            for l in langs_to_check.iter().rev() {
                let lk = format!("GenericName[{}]", l);
                if let Some(val) = entry_extra.get(&lk) {
                    generic = val.clone();
                }
            }

            let cats = entry_extra.get("Categories").map(|cats_raw| {
                cats_raw
                    .split(';')
                    .map(|x| x.trim().to_string())
                    .filter(|x| !x.is_empty())
                    .collect::<Vec<String>>()
            });

            let mut kw_raw = entry_extra.get("Keywords").cloned().unwrap_or_default();
            for l in langs_to_check.iter().rev() {
                let lk = format!("Keywords[{}]", l);
                if let Some(val) = entry_extra.get(&lk) {
                    kw_raw = val.clone();
                }
            }
            let kw = if !kw_raw.is_empty() {
                Some(
                    kw_raw
                        .split(';')
                        .map(|x| x.trim().to_string())
                        .filter(|x| !x.is_empty())
                        .collect::<Vec<String>>(),
                )
            } else {
                None
            };

            let app_id = fname.strip_suffix(".desktop").unwrap_or(&fname).to_string();

            let mut hide = false;
            if let Some(ref o) = only_in {
                if !desktops.iter().any(|d| o.iter().any(|x| x == d)) {
                    hide = true;
                }
            }
            if let Some(ref n) = not_in {
                if desktops.iter().any(|d| n.iter().any(|x| x == d)) {
                    hide = true;
                }
            }

            let path_str = fpath.to_string_lossy().to_string();
            let is_local = (!xdg_data_home_str.is_empty() && path_str.starts_with(&xdg_data_home_str))
                || (!home_str.is_empty() && path_str.starts_with(&home_str));
            let icon = entry_extra.get("Icon").filter(|s| !s.is_empty()).cloned();
            let startup_class = entry_extra.get("StartupWMClass").filter(|s| !s.is_empty()).cloned();

            results.push(DesktopEntryOutput {
                id: app_id,
                hide,
                actions: final_actions,
                icon,
                startup_class,
                name: if !name.is_empty() { Some(name) } else { None },
                generic: if !generic.is_empty() { Some(generic) } else { None },
                cats,
                kw,
                is_local: if is_local { Some(true) } else { None },
                path: path_str,
            });
        }
    }
    results
}

#[cfg(test)]
mod tests {
    use super::*;
    use std::fs;
    use std::os::unix::fs::symlink;

    #[test]
    fn test_posix_locale_precedence() {
        assert_eq!(
            resolve_langs_from_env(Some("es_AR.UTF-8"), Some("fr_FR.UTF-8"), Some("en_US.UTF-8")),
            vec!["es_AR", "es"]
        );
        assert_eq!(
            resolve_langs_from_env(Some(""), Some("pt_BR.UTF-8"), Some("en_US.UTF-8")),
            vec!["pt_BR", "pt"]
        );
        assert_eq!(
            resolve_langs_from_env(None, None, Some("ja_JP.UTF-8")),
            vec!["ja_JP", "ja"]
        );
        assert!(resolve_langs_from_env(None, None, None).is_empty());
    }

    #[test]
    fn test_dangling_symlink_does_not_shadow_system_desktop() {
        let base = env::temp_dir().join(format!("qs_helper_desktop_{}", std::process::id()));
        let _ = fs::remove_dir_all(&base);
        let local_apps = base.join("local/applications");
        let sys_apps = base.join("system/applications");
        fs::create_dir_all(&local_apps).unwrap();
        fs::create_dir_all(&sys_apps).unwrap();

        // Create a dangling symlink in local_apps
        symlink(base.join("nonexistent_target.desktop"), local_apps.join("app.desktop")).unwrap();
        // Create valid system .desktop
        fs::write(
            sys_apps.join("app.desktop"),
            "[Desktop Entry]\nName=System App\nName[es_AR]=App Sistema\nExec=sysapp\n",
        )
        .unwrap();

        let entries = collect_desktop_entries(
            &[local_apps, sys_apps.clone()],
            &["Hyprland"],
            &["es_AR".to_string(), "es".to_string()],
            "",
            "",
        );
        assert_eq!(entries.len(), 1);
        assert_eq!(entries[0].id, "app");
        assert_eq!(entries[0].name.as_deref(), Some("App Sistema"));
        assert_eq!(entries[0].path, sys_apps.join("app.desktop").to_string_lossy());

        let _ = fs::remove_dir_all(&base);
    }
}
