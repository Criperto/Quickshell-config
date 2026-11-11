use serde::{Deserialize, Serialize};
use std::collections::{HashMap, HashSet};
use std::env;
use std::fs::{self, File};
use std::io::{BufRead, BufReader, Write};
use std::path::{Path, PathBuf};
use std::time::{SystemTime, UNIX_EPOCH};

const CACHE_TTL_SECS: u64 = 86400; // 24 hours
const RELEVANT_CATEGORIES: &[&str] = &[
    "apps",
    "categories",
    "preferences",
    "devices",
    "places",
    "status",
    "emblems",
];
const ICON_EXTS: &[&str] = &[".png", ".svg", ".xpm", ".svgz"];

#[derive(Serialize, Deserialize)]
struct CacheData {
    theme: String,
    timestamp: u64,
    urls: HashMap<String, bool>,
    names: HashMap<String, bool>,
}

#[derive(Serialize)]
struct IconOutput<'a> {
    urls: &'a HashMap<String, bool>,
    names: &'a HashMap<String, bool>,
}

fn get_bases() -> Vec<PathBuf> {
    let home = env::var("HOME").unwrap_or_default();
    let mut bases = Vec::new();
    if !home.is_empty() {
        bases.push(PathBuf::from(format!("{}/.local/share/icons", home)));
        bases.push(PathBuf::from(format!("{}/.icons", home)));
        bases.push(PathBuf::from(format!(
            "{}/.local/share/flatpak/exports/share/icons",
            home
        )));
    }
    bases.push(PathBuf::from("/var/lib/flatpak/exports/share/icons"));
    bases.push(PathBuf::from("/usr/local/share/icons"));
    bases.push(PathBuf::from("/usr/share/icons"));
    bases
}

fn get_theme_inherits(
    theme_name: &str,
    bases: &[PathBuf],
    visited: &mut HashSet<String>,
) -> Vec<String> {
    if theme_name.is_empty() || visited.contains(theme_name) {
        return Vec::new();
    }
    visited.insert(theme_name.to_string());

    let mut inherits = Vec::new();
    for base in bases {
        let index_path = base.join(theme_name).join("index.theme");
        if !index_path.is_file() {
            continue;
        }

        if let Ok(file) = File::open(&index_path) {
            let reader = BufReader::new(file);
            for line_res in reader.lines() {
                if let Ok(line) = line_res {
                    let s = line.trim();
                    if s.starts_with("Inherits=") {
                        if let Some((_, parents)) = s.split_once('=') {
                            for p in parents.split(',') {
                                let p_trim = p.trim();
                                if !p_trim.is_empty() {
                                    inherits.push(p_trim.to_string());
                                }
                            }
                        }
                        break;
                    }
                }
            }
        }
        break; // Use only the first index.theme found
    }

    let mut all_themes = vec![theme_name.to_string()];
    for p in inherits {
        all_themes.extend(get_theme_inherits(&p, bases, visited));
    }
    all_themes
}

fn parse_theme_directories(theme_dir: &Path) -> HashSet<String> {
    let mut declared = HashSet::new();
    let index_path = theme_dir.join("index.theme");
    if !index_path.is_file() {
        return declared;
    }

    if let Ok(file) = File::open(&index_path) {
        let reader = BufReader::new(file);
        let mut in_section = false;
        for line_res in reader.lines() {
            if let Ok(line) = line_res {
                let s = line.trim();
                if s.starts_with('[') {
                    in_section = s == "[Icon Theme]";
                    continue;
                }
                if !in_section {
                    continue;
                }
                if let Some((k, v)) = s.split_once('=') {
                    let k = k.trim();
                    if k == "Directories" || k == "ScaledDirectories" {
                        for d in v.split(',') {
                            let d_clean = d.trim().split('@').next().unwrap_or("");
                            if !d_clean.is_empty() {
                                declared.insert(d_clean.to_string());
                            }
                        }
                    }
                }
            }
        }
    }
    declared
}

fn scan_subdir(
    subdir_path: &Path,
    urls: &mut HashMap<String, bool>,
    names: &mut HashMap<String, bool>,
) {
    for entry in walkdir::WalkDir::new(subdir_path).follow_links(true).into_iter().flatten() {
        if !entry.file_type().is_file() {
            continue;
        }
        let p = entry.path();
        let fname_str = match p.file_name().and_then(|n| n.to_str()) {
            Some(s) => s,
            None => continue,
        };

        for &ext in ICON_EXTS {
            if fname_str.ends_with(ext) {
                let stem = fname_str[..fname_str.len() - ext.len()].to_lowercase();
                urls.insert(format!("file://{}", p.to_string_lossy()), true);

                if stem.ends_with("-symbolic") {
                    let stripped = stem[..stem.len() - "-symbolic".len()].to_string();
                    names.insert(stripped, true);
                }
                names.insert(stem, true);
                break;
            }
        }
    }
}

fn scan_theme(
    theme_name: &str,
    bases: &[PathBuf],
    urls: &mut HashMap<String, bool>,
    names: &mut HashMap<String, bool>,
) {
    let mut declared = HashSet::new();
    for base in bases {
        let theme_dir = base.join(theme_name);
        if theme_dir.is_dir() {
            declared.extend(parse_theme_directories(&theme_dir));
        }
    }

    if declared.is_empty() {
        let sizes = &[
            "scalable", "symbolic", "512x512", "256x256", "128x128", "64x64", "48x48", "32x32",
            "24x24", "22x22", "16x16", "512", "256", "128", "64", "48", "32", "24", "22", "16",
        ];
        for size in sizes {
            for cat in RELEVANT_CATEGORIES {
                declared.insert(format!("{}/{}", size, cat));
            }
        }
    }

    for base in bases {
        let theme_dir = base.join(theme_name);
        if !theme_dir.is_dir() {
            continue;
        }

        let mut effective_declared = declared.clone();

        // Auto-discover subdirectories if present
        if let Ok(rd) = fs::read_dir(&theme_dir) {
            for entry in rd.flatten() {
                let full = entry.path();
                if full.is_dir() {
                    if let Some(sub_name) = full.file_name().and_then(|n| n.to_str()) {
                        if let Ok(sub_rd) = fs::read_dir(&full) {
                            for sub_entry in sub_rd.flatten() {
                                if sub_entry.path().is_dir() {
                                    if let Some(leaf_name) = sub_entry.file_name().to_str() {
                                        effective_declared.insert(format!("{}/{}", sub_name, leaf_name));
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }

        for sub in effective_declared {
            let parts: Vec<&str> = sub.split('/').collect();
            if parts.len() < 2 {
                continue;
            }
            let a = parts[0];
            let b = parts[1];
            if !RELEVANT_CATEGORIES.contains(&a) && !RELEVANT_CATEGORIES.contains(&b) {
                continue;
            }

            let path_ab = theme_dir.join(a).join(b);
            let path_ba = theme_dir.join(b).join(a);

            if path_ab.is_dir() {
                scan_subdir(&path_ab, urls, names);
            } else if path_ba.is_dir() {
                scan_subdir(&path_ba, urls, names);
            }
        }
    }
}

pub fn run(args: &[String]) {
    let mut theme = "hicolor".to_string();
    let home = env::var("HOME").unwrap_or_default();
    let mut cache_path = format!("{}/.cache/quickshell/icon-index.json", home);
    let mut no_cache = false;

    let mut i = 0;
    while i < args.len() {
        let a = &args[i];
        if a == "--cache-path" && i + 1 < args.len() {
            cache_path = args[i + 1].clone();
            i += 2;
        } else if a == "--no-cache" {
            no_cache = true;
            i += 1;
        } else if a.starts_with("--") {
            i += 1;
        } else {
            theme = a.clone();
            i += 1;
        }
    }

    let now_secs = SystemTime::now()
        .duration_since(UNIX_EPOCH)
        .map(|d| d.as_secs())
        .unwrap_or(0);

    // ── Check Cache First ─────────────────────────────────────────────
    if !no_cache && !cache_path.is_empty() && Path::new(&cache_path).is_file() {
        if let Ok(data) = fs::read_to_string(&cache_path) {
            if let Ok(cache) = serde_json::from_str::<CacheData>(&data) {
                if cache.theme == theme && now_secs.saturating_sub(cache.timestamp) < CACHE_TTL_SECS
                {
                    if let Ok(out_json) = serde_json::to_string(&IconOutput {
                        urls: &cache.urls,
                        names: &cache.names,
                    }) {
                        println!("{}", out_json);
                        return;
                    }
                }
            }
        }
    }

    // ── Cache miss or --no-cache: Full scan ───────────────────────────
    let bases = get_bases();
    let mut visited = HashSet::new();
    let mut themes = get_theme_inherits(&theme, &bases, &mut visited);
    if !themes.contains(&"hicolor".to_string()) {
        themes.push("hicolor".to_string());
    }

    let mut existing_urls: HashMap<String, bool> = HashMap::new();
    let mut existing_names: HashMap<String, bool> = HashMap::new();

    for t in &themes {
        scan_theme(t, &bases, &mut existing_urls, &mut existing_names);
    }

    let pixmaps_dir = Path::new("/usr/share/pixmaps");
    if pixmaps_dir.is_dir() {
        scan_subdir(pixmaps_dir, &mut existing_urls, &mut existing_names);
    }

    // ── Save Cache ────────────────────────────────────────────────────
    if !no_cache && !cache_path.is_empty() {
        let cache_dir = Path::new(&cache_path).parent();
        if let Some(cd) = cache_dir {
            let _ = fs::create_dir_all(cd);
        }

        let payload = CacheData {
            theme: theme.clone(),
            timestamp: now_secs,
            urls: existing_urls.clone(),
            names: existing_names.clone(),
        };

        if let Ok(cache_json) = serde_json::to_string(&payload) {
            let tmp_path = format!("{}.tmp", cache_path);
            if let Ok(mut f) = File::create(&tmp_path) {
                if f.write_all(cache_json.as_bytes()).is_ok() {
                    let _ = fs::rename(&tmp_path, &cache_path);
                } else {
                    let _ = fs::remove_file(&tmp_path);
                }
            }
        }
    }

    if let Ok(out_json) = serde_json::to_string(&IconOutput {
        urls: &existing_urls,
        names: &existing_names,
    }) {
        println!("{}", out_json);
    }
}
