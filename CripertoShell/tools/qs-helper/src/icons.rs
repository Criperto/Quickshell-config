use serde::{Deserialize, Serialize};
use std::collections::{HashMap, HashSet};
use std::fs::{self, File};
use std::io::{BufRead, BufReader};
use std::path::{Path, PathBuf};
use std::time::{SystemTime, UNIX_EPOCH};

const CACHE_TTL_SECS: u64 = 86400; // 24 hours
const CACHE_VERSION: u32 = 2;
const RELEVANT_CATEGORIES: &[&str] = &[
    "apps",
    "categories",
    "preferences",
    "devices",
    "places",
    "status",
    "emblems",
];
const ICON_EXTS: &[&str] = &[".svg", ".svgz", ".png", ".xpm"];

#[derive(Serialize, Deserialize)]
struct CacheData {
    version: u32,
    theme: String,
    timestamp: u64,
    urls: Vec<String>,
    names: Vec<String>,
}

#[derive(Serialize)]
struct IconOutput<'a> {
    urls: &'a [String],
    names: &'a [String],
}

#[derive(Clone, Copy, PartialEq, Eq, PartialOrd, Ord)]
struct UrlRank {
    theme_idx: usize,
    size_rank: u8,
    ext_rank: u8,
    base_idx: usize,
}

struct BestUrl {
    rank: UrlRank,
    url: String,
}

fn get_bases() -> Vec<PathBuf> {
    let mut bases = Vec::new();
    if let Some(data_home) = crate::utils::xdg_data_home() {
        bases.push(data_home.join("icons"));
        bases.push(data_home.join("flatpak/exports/share/icons"));
    }
    if let Some(home) = crate::utils::home_dir() {
        bases.push(home.join(".icons"));
    }
    bases.push(PathBuf::from("/var/lib/flatpak/exports/share/icons"));
    let xdg_data_dirs = std::env::var("XDG_DATA_DIRS")
        .unwrap_or_else(|_| "/usr/local/share:/usr/share".to_string());
    for d in xdg_data_dirs.split(':') {
        let trimmed = d.trim();
        if !trimmed.is_empty() {
            let p = Path::new(trimmed).join("icons");
            if !bases.contains(&p) {
                bases.push(p);
            }
        }
    }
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

fn size_rank_from_path(path: &Path) -> u8 {
    let mut best = 21u8;
    for comp in path.components() {
        let s = match comp.as_os_str().to_str() {
            Some(v) => v,
            None => continue,
        };
        let r = match s {
            "scalable" => 0,
            "512x512@2" => 1,
            "512x512" | "512" => 2,
            "256x256@2" => 3,
            "256x256" | "256" => 4,
            "128x128@2" => 5,
            "128x128" | "128" => 6,
            "96x96@2" => 7,
            "96x96" | "96" => 8,
            "64x64@2" => 9,
            "64x64" | "64" => 10,
            "48x48@2" => 11,
            "48x48" | "48" => 12,
            "32x32@2" => 13,
            "32x32" | "32" => 14,
            "24x24@2" => 15,
            "24x24" | "24" => 16,
            "22x22@2" => 17,
            "22x22" | "22" => 18,
            "16x16@2" => 19,
            "16x16" | "16" => 20,
            "symbolic" => 22,
            _ => 255,
        };
        if r != 255 && r < best {
            best = r;
        }
    }
    best
}

fn scan_subdir(
    subdir_path: &Path,
    theme_idx: usize,
    base_idx: usize,
    collect_urls: bool,
    best_urls: &mut HashMap<(usize, String), BestUrl>,
    names: &mut HashSet<String>,
) {
    for entry in walkdir::WalkDir::new(subdir_path)
        .follow_links(true)
        .max_depth(6)
        .into_iter()
        .flatten()
    {
        if !entry.file_type().is_file() {
            continue;
        }
        let p = entry.path();
        let fname_str = match p.file_name().and_then(|n| n.to_str()) {
            Some(s) => s,
            None => continue,
        };

        for (ext_idx, &ext) in ICON_EXTS.iter().enumerate() {
            if fname_str.ends_with(ext) {
                let exact_stem = &fname_str[..fname_str.len() - ext.len()];
                let stem = exact_stem.to_lowercase();

                if collect_urls {
                    let rank = UrlRank {
                        theme_idx,
                        size_rank: size_rank_from_path(p),
                        ext_rank: ext_idx as u8,
                        base_idx,
                    };
                    let key = (theme_idx, exact_stem.to_string());
                    let replace = match best_urls.get(&key) {
                        Some(existing) => rank < existing.rank,
                        None => true,
                    };
                    if replace {
                        best_urls.insert(
                            key,
                            BestUrl {
                                rank,
                                url: format!("file://{}", p.to_string_lossy()),
                            },
                        );
                    }
                }

                if stem.ends_with("-symbolic") {
                    let stripped = stem[..stem.len() - "-symbolic".len()].to_string();
                    names.insert(stripped);
                }
                names.insert(stem);
                break;
            }
        }
    }
}

fn scan_theme(
    theme_name: &str,
    theme_idx: usize,
    bases: &[PathBuf],
    best_urls: &mut HashMap<(usize, String), BestUrl>,
    names: &mut HashSet<String>,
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

    for (base_idx, base) in bases.iter().enumerate() {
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

        let mut scanned_dirs: HashSet<PathBuf> = HashSet::new();
        for sub in effective_declared {
            let parts: Vec<&str> = sub.split('/').collect();
            if parts.len() < 2 {
                continue;
            }
            let has_cat = parts.iter().any(|p| RELEVANT_CATEGORIES.contains(p));
            if !has_cat {
                continue;
            }
            let is_apps = parts.iter().any(|&p| p == "apps");

            if parts.len() == 2 {
                let a = parts[0];
                let b = parts[1];
                let path_ab = theme_dir.join(a).join(b);
                let path_ba = theme_dir.join(b).join(a);

                if path_ab.is_dir() && scanned_dirs.insert(path_ab.clone()) {
                    scan_subdir(&path_ab, theme_idx, base_idx, is_apps, best_urls, names);
                } else if path_ba.is_dir() && scanned_dirs.insert(path_ba.clone()) {
                    scan_subdir(&path_ba, theme_idx, base_idx, is_apps, best_urls, names);
                }
            } else {
                let deep_path = theme_dir.join(&sub);
                if deep_path.is_dir() && scanned_dirs.insert(deep_path.clone()) {
                    scan_subdir(&deep_path, theme_idx, base_idx, is_apps, best_urls, names);
                }
            }
        }
    }
}

pub fn run(args: &[String]) {
    let mut theme = "hicolor".to_string();
    let mut cache_path = crate::utils::xdg_cache_home()
        .map(|d| d.join("quickshell/icon-index.json").to_string_lossy().into_owned())
        .unwrap_or_default();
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
                if cache.version == CACHE_VERSION
                    && cache.theme == theme
                    && now_secs.saturating_sub(cache.timestamp) < CACHE_TTL_SECS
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

    let mut best_urls: HashMap<(usize, String), BestUrl> = HashMap::new();
    let mut existing_names: HashSet<String> = HashSet::new();

    for (theme_idx, t) in themes.iter().enumerate() {
        scan_theme(t, theme_idx, &bases, &mut best_urls, &mut existing_names);
    }

    let pixmaps_dir = Path::new("/usr/share/pixmaps");
    if pixmaps_dir.is_dir() {
        scan_subdir(pixmaps_dir, themes.len(), 0, true, &mut best_urls, &mut existing_names);
    }

    let mut ranked_urls: Vec<BestUrl> = best_urls.into_values().collect();
    ranked_urls.sort_by(|a, b| a.rank.cmp(&b.rank).then_with(|| a.url.cmp(&b.url)));
    let urls: Vec<String> = ranked_urls.into_iter().map(|b| b.url).collect();

    let mut names: Vec<String> = existing_names.into_iter().collect();
    names.sort_unstable();

    // ── Save Cache ────────────────────────────────────────────────────
    if !cache_path.is_empty() {
        let cache_dir = Path::new(&cache_path).parent();
        if let Some(cd) = cache_dir {
            let _ = fs::create_dir_all(cd);
        }

        let payload = CacheData {
            version: CACHE_VERSION,
            theme: theme.clone(),
            timestamp: now_secs,
            urls: urls.clone(),
            names: names.clone(),
        };

        if let Ok(cache_json) = serde_json::to_string(&payload) {
            let _ = crate::utils::atomic_write(Path::new(&cache_path), &cache_json);
        }
    }

    if let Ok(out_json) = serde_json::to_string(&IconOutput {
        urls: &urls,
        names: &names,
    }) {
        println!("{}", out_json);
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn test_get_theme_inherits_handles_cycles() {
        let base = std::env::temp_dir().join(format!("qs_helper_icons_cycle_{}", std::process::id()));
        let _ = fs::remove_dir_all(&base);
        fs::create_dir_all(base.join("ThemeA")).unwrap();
        fs::create_dir_all(base.join("ThemeB")).unwrap();

        fs::write(base.join("ThemeA/index.theme"), "[Icon Theme]\nInherits=ThemeB\n").unwrap();
        fs::write(base.join("ThemeB/index.theme"), "[Icon Theme]\nInherits=ThemeA\n").unwrap();

        let mut visited = HashSet::new();
        let chain = get_theme_inherits("ThemeA", &[base.clone()], &mut visited);
        assert_eq!(chain, vec!["ThemeA", "ThemeB"]);

        let _ = fs::remove_dir_all(&base);
    }

    #[test]
    fn test_scan_subdir_respects_max_depth_6() {
        let base = std::env::temp_dir().join(format!("qs_helper_icons_depth_{}", std::process::id()));
        let _ = fs::remove_dir_all(&base);
        // depth 1..6 vs depth 7
        let within = base.join("a/b/c/d/e"); // file at depth 6
        let too_deep = base.join("a/b/c/d/e/f"); // file at depth 7
        fs::create_dir_all(&too_deep).unwrap();
        fs::write(within.join("ok-icon.svg"), "<svg/>").unwrap();
        fs::write(too_deep.join("deep-icon.svg"), "<svg/>").unwrap();

        let mut best_urls = HashMap::new();
        let mut names = HashSet::new();
        scan_subdir(&base, 0, 0, true, &mut best_urls, &mut names);

        assert!(names.contains("ok-icon"));
        assert!(!names.contains("deep-icon"));

        let _ = fs::remove_dir_all(&base);
    }

    #[test]
    fn test_atomic_cache_write_and_roundtrip() {
        let base = std::env::temp_dir().join(format!("qs_helper_icons_cache_{}", std::process::id()));
        let _ = fs::remove_dir_all(&base);
        fs::create_dir_all(&base).unwrap();
        let cache_file = base.join("icon-index.json");

        let payload = CacheData {
            version: CACHE_VERSION,
            theme: "Papirus".to_string(),
            timestamp: 123456,
            urls: vec!["file:///usr/share/icons/test.svg".to_string()],
            names: vec!["test".to_string()],
        };
        let json = serde_json::to_string(&payload).unwrap();
        crate::utils::atomic_write(&cache_file, &json).unwrap();

        let loaded: CacheData = serde_json::from_str(&fs::read_to_string(&cache_file).unwrap()).unwrap();
        assert_eq!(loaded.version, CACHE_VERSION);
        assert_eq!(loaded.theme, "Papirus");
        assert_eq!(loaded.names, vec!["test"]);

        let _ = fs::remove_dir_all(&base);
    }
}
