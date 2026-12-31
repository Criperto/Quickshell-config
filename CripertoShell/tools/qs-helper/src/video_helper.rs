use std::collections::{HashMap, HashSet};
use std::fs;
use std::io::ErrorKind;
use std::path::{Path, PathBuf};
use std::time::{Duration, SystemTime, UNIX_EPOCH};

const DEFAULT_MAX_BYTES: u64 = 4_294_967_296; // 4 GiB
const TMP_GRACE_SECS: u64 = 600; // 10 min

pub fn run_conf_read(args: &[String]) {
    let mut file_path = PathBuf::new();
    let mut keys: Vec<String> = Vec::new();

    let mut i = 0;
    while i < args.len() {
        match args[i].as_str() {
            "--file" => {
                if i + 1 < args.len() {
                    file_path = PathBuf::from(&args[i + 1]);
                    i += 2;
                } else {
                    eprintln!("Error: --file requiere una ruta");
                    std::process::exit(1);
                }
            }
            "--keys" => {
                if i + 1 < args.len() {
                    for k in args[i + 1].split(',') {
                        let trimmed = k.trim();
                        if !trimmed.is_empty() && !keys.iter().any(|existing| existing == trimmed) {
                            keys.push(trimmed.to_string());
                        }
                    }
                    i += 2;
                } else {
                    eprintln!("Error: --keys requiere una lista separada por comas");
                    std::process::exit(1);
                }
            }
            other => {
                eprintln!("Error: argumento desconocido '{}'", other);
                std::process::exit(1);
            }
        }
    }

    if file_path.as_os_str().is_empty() {
        eprintln!("Uso: qs-helper conf-read --file <ruta> --keys k1,k2,...");
        std::process::exit(1);
    }
    if keys.is_empty() {
        return;
    }

    let raw = match fs::read(&file_path) {
        Ok(bytes) => String::from_utf8_lossy(&bytes).into_owned(),
        Err(e) if e.kind() == ErrorKind::NotFound => return,
        Err(e) => {
            eprintln!("Error leyendo {}: {}", file_path.display(), e);
            std::process::exit(1);
        }
    };

    let wanted: HashSet<&str> = keys.iter().map(|s| s.as_str()).collect();
    let mut found: HashMap<String, String> = HashMap::new();

    for line in raw.lines() {
        let trimmed = line.trim();
        if trimmed.is_empty() || trimmed.starts_with('#') {
            continue;
        }
        let Some((k, v)) = trimmed.split_once('=') else {
            continue;
        };
        let key = k.trim();
        if wanted.contains(key) {
            found.insert(key.to_string(), v.trim().to_string());
        }
    }

    for key in &keys {
        if let Some(val) = found.get(key) {
            println!("{}\t{}", key, val);
        }
    }
}

struct OptEntry {
    path: PathBuf,
    canon: PathBuf,
    size: u64,
    mtime: SystemTime,
}

#[derive(Default)]
struct PruneStats {
    pruned_files: u64,
    pruned_maps: u64,
    total_bytes: u64,
}

fn is_stale_tmp(path: &Path, now: SystemTime) -> bool {
    let Ok(meta) = fs::metadata(path) else {
        return false;
    };
    let Ok(mtime) = meta.modified() else {
        return false;
    };
    match now.duration_since(mtime) {
        Ok(age) => age > Duration::from_secs(TMP_GRACE_SECS),
        Err(_) => false,
    }
}

fn read_first_two_lines(path: &Path) -> (String, Option<String>) {
    let Ok(bytes) = fs::read(path) else {
        return (String::new(), None);
    };
    let text = String::from_utf8_lossy(&bytes);
    let mut lines = text.lines();
    let first = lines.next().map(|l| l.trim().to_string()).unwrap_or_default();
    let second = lines
        .next()
        .map(|l| l.trim().to_string())
        .filter(|s| !s.is_empty());
    (first, second)
}

fn is_inside_dir(candidate: &Path, dir_canon: &Path) -> bool {
    if let Ok(canon) = fs::canonicalize(candidate) {
        return canon.parent() == Some(dir_canon);
    }
    false
}

fn prune_video_cache(cache_dir: &Path, max_bytes: u64) -> PruneStats {
    let mut stats = PruneStats::default();
    let opt_dir = cache_dir.join("video_optimized");
    let map_dir = cache_dir.join("video_optimized_map");
    if !opt_dir.is_dir() && !map_dir.is_dir() {
        return stats;
    }

    let now = SystemTime::now();
    let opt_dir_canon = fs::canonicalize(&opt_dir).unwrap_or_else(|_| opt_dir.clone());

    let mut referenced: HashSet<PathBuf> = HashSet::new();
    let mut target_to_maps: HashMap<PathBuf, Vec<(PathBuf, Option<PathBuf>)>> = HashMap::new();

    if map_dir.is_dir() {
        let mut primary_names: HashSet<String> = HashSet::new();
        let mut src_files: Vec<(String, PathBuf)> = Vec::new();
        let mut primary_files: Vec<(String, PathBuf)> = Vec::new();

        if let Ok(entries) = fs::read_dir(&map_dir) {
            for entry in entries.flatten() {
                let path = entry.path();
                if !path.is_file() {
                    continue;
                }
                let name = entry.file_name().to_string_lossy().into_owned();
                if name.contains(".tmp.") {
                    if is_stale_tmp(&path, now) && fs::remove_file(&path).is_ok() {
                        stats.pruned_maps += 1;
                    }
                    continue;
                }
                if let Some(base) = name.strip_suffix(".src") {
                    src_files.push((base.to_string(), path));
                } else {
                    primary_names.insert(name.clone());
                    primary_files.push((name, path));
                }
            }
        }

        let mut src_by_base: HashMap<String, PathBuf> = HashMap::new();
        for (base, src_path) in src_files {
            if !primary_names.contains(&base) {
                if fs::remove_file(&src_path).is_ok() {
                    stats.pruned_maps += 1;
                }
            } else {
                src_by_base.insert(base, src_path);
            }
        }

        for (name, map_path) in primary_files {
            let (target_str, src_line2) = read_first_two_lines(&map_path);
            let src_sidecar = src_by_base.remove(&name);

            let src_str = src_sidecar
                .as_ref()
                .and_then(|p| {
                    let (first, _) = read_first_two_lines(p);
                    if first.is_empty() {
                        None
                    } else {
                        Some(first)
                    }
                })
                .or(src_line2);

            let target_path = PathBuf::from(&target_str);
            let target_missing = target_str.is_empty() || !target_path.is_file();
            let src_missing = src_str
                .as_deref()
                .map(|s| !Path::new(s).exists())
                .unwrap_or(false);

            if target_missing || src_missing {
                if src_missing && !target_missing && is_inside_dir(&target_path, &opt_dir_canon) {
                    if fs::remove_file(&target_path).is_ok() {
                        stats.pruned_files += 1;
                    }
                }
                if fs::remove_file(&map_path).is_ok() {
                    stats.pruned_maps += 1;
                }
                if let Some(sp) = src_sidecar {
                    if fs::remove_file(&sp).is_ok() {
                        stats.pruned_maps += 1;
                    }
                }
                continue;
            }

            let canon = fs::canonicalize(&target_path).unwrap_or(target_path);
            referenced.insert(canon.clone());
            target_to_maps
                .entry(canon)
                .or_default()
                .push((map_path, src_sidecar));
        }
    }

    let mut live_files: Vec<OptEntry> = Vec::new();
    if opt_dir.is_dir() {
        if let Ok(entries) = fs::read_dir(&opt_dir) {
            for entry in entries.flatten() {
                let path = entry.path();
                if !path.is_file() {
                    continue;
                }
                let name = entry.file_name().to_string_lossy().into_owned();
                if name.contains(".tmp.") {
                    if is_stale_tmp(&path, now) && fs::remove_file(&path).is_ok() {
                        stats.pruned_files += 1;
                    }
                    continue;
                }
                let is_mp4 = path
                    .extension()
                    .and_then(|e| e.to_str())
                    .map(|e| e.eq_ignore_ascii_case("mp4"))
                    .unwrap_or(false);
                if !is_mp4 {
                    continue;
                }

                let canon = fs::canonicalize(&path).unwrap_or_else(|_| path.clone());
                if !referenced.contains(&canon) {
                    if fs::remove_file(&path).is_ok() {
                        stats.pruned_files += 1;
                    }
                    continue;
                }

                if let Ok(meta) = fs::metadata(&path) {
                    live_files.push(OptEntry {
                        path,
                        canon,
                        size: meta.len(),
                        mtime: meta.modified().unwrap_or(UNIX_EPOCH),
                    });
                }
            }
        }
    }

    let mut total_bytes: u64 = live_files.iter().map(|f| f.size).sum();
    if total_bytes > max_bytes {
        live_files.sort_by(|a, b| a.mtime.cmp(&b.mtime).then_with(|| a.path.cmp(&b.path)));
        for entry in live_files {
            if total_bytes <= max_bytes {
                break;
            }
            if fs::remove_file(&entry.path).is_ok() {
                total_bytes = total_bytes.saturating_sub(entry.size);
                stats.pruned_files += 1;
                if let Some(maps) = target_to_maps.remove(&entry.canon) {
                    for (map_path, src_sidecar) in maps {
                        if fs::remove_file(&map_path).is_ok() {
                            stats.pruned_maps += 1;
                        }
                        if let Some(sp) = src_sidecar {
                            if fs::remove_file(&sp).is_ok() {
                                stats.pruned_maps += 1;
                            }
                        }
                    }
                }
            }
        }
    }

    stats.total_bytes = total_bytes;
    stats
}

pub fn run_video_prune(args: &[String]) {
    let mut cache_dir = PathBuf::new();
    let mut max_bytes = DEFAULT_MAX_BYTES;

    let mut i = 0;
    while i < args.len() {
        match args[i].as_str() {
            "--cache-dir" => {
                if i + 1 < args.len() {
                    cache_dir = PathBuf::from(&args[i + 1]);
                    i += 2;
                } else {
                    eprintln!("Error: --cache-dir requiere una ruta");
                    std::process::exit(1);
                }
            }
            "--max-bytes" => {
                if i + 1 < args.len() {
                    match args[i + 1].parse::<u64>() {
                        Ok(n) => max_bytes = n,
                        Err(_) => {
                            eprintln!("Error: --max-bytes inválido '{}'", args[i + 1]);
                            std::process::exit(1);
                        }
                    }
                    i += 2;
                } else {
                    eprintln!("Error: --max-bytes requiere un entero");
                    std::process::exit(1);
                }
            }
            other => {
                eprintln!("Error: argumento desconocido '{}'", other);
                std::process::exit(1);
            }
        }
    }

    if cache_dir.as_os_str().is_empty() {
        eprintln!("Uso: qs-helper video-prune --cache-dir <dir> [--max-bytes <N>]");
        std::process::exit(1);
    }

    let stats = prune_video_cache(&cache_dir, max_bytes);
    let out = serde_json::json!({
        "prunedFiles": stats.pruned_files,
        "prunedMaps": stats.pruned_maps,
        "totalBytes": stats.total_bytes,
    });
    println!("{}", out);
}

#[cfg(test)]
mod tests {
    use super::*;
    use std::env;

    fn temp_dir(name: &str) -> PathBuf {
        let dir = env::temp_dir().join(format!("qs_video_helper_{}_{}", name, std::process::id()));
        let _ = fs::remove_dir_all(&dir);
        fs::create_dir_all(&dir).unwrap();
        dir
    }

    #[test]
    fn test_prune_removes_dead_maps_missing_src_orphans_and_evicts_oldest() {
        let dir = temp_dir("prune");
        let opt = dir.join("video_optimized");
        let map = dir.join("video_optimized_map");
        let src_dir = dir.join("sources");
        fs::create_dir_all(&opt).unwrap();
        fs::create_dir_all(&map).unwrap();
        fs::create_dir_all(&src_dir).unwrap();

        let src_ok = src_dir.join("ok.mp4");
        let src_ok2 = src_dir.join("ok2.mp4");
        fs::write(&src_ok, b"s1").unwrap();
        fs::write(&src_ok2, b"s2").unwrap();

        // 1. Valid old entry (6 bytes)
        let opt_old = opt.join("old.mp4");
        fs::write(&opt_old, b"123456").unwrap();
        fs::write(map.join("h_old"), format!("{}\n", opt_old.display())).unwrap();
        fs::write(map.join("h_old.src"), format!("{}\n", src_ok.display())).unwrap();

        std::thread::sleep(Duration::from_millis(20));

        // 2. Valid newer entry (6 bytes)
        let opt_new = opt.join("new.mp4");
        fs::write(&opt_new, b"abcdef").unwrap();
        fs::write(map.join("h_new"), format!("{}\n", opt_new.display())).unwrap();
        fs::write(map.join("h_new.src"), format!("{}\n", src_ok2.display())).unwrap();

        // 3. Map pointing to missing mp4
        fs::write(map.join("h_missing_mp4"), format!("{}\n", opt.join("gone.mp4").display()))
            .unwrap();

        // 4. Map with missing source sidecar -> should remove both map, sidecar, and mp4
        let opt_dead_src = opt.join("dead_src.mp4");
        fs::write(&opt_dead_src, b"dead").unwrap();
        fs::write(map.join("h_dead_src"), format!("{}\n", opt_dead_src.display())).unwrap();
        fs::write(
            map.join("h_dead_src.src"),
            format!("{}\n", src_dir.join("deleted.mp4").display()),
        )
        .unwrap();

        // 5. Orphan .src without primary map
        fs::write(map.join("h_orphan.src"), format!("{}\n", src_ok.display())).unwrap();

        // 6. Orphan .mp4 without any map
        let opt_orphan = opt.join("orphan.mp4");
        fs::write(&opt_orphan, b"orphan").unwrap();

        // 7. Recent .tmp. encode file -> must NOT be removed
        let opt_tmp = opt.join("active.mp4.tmp.999.mp4");
        fs::write(&opt_tmp, b"working").unwrap();

        // Cap at 8 bytes -> evicts opt_old (6 bytes), leaves opt_new (6 bytes)
        let stats = prune_video_cache(&dir, 8);
        assert_eq!(stats.total_bytes, 6);
        assert!(!opt_old.exists());
        assert!(!map.join("h_old").exists());
        assert!(!map.join("h_old.src").exists());
        assert!(opt_new.exists());
        assert!(map.join("h_new").exists());
        assert!(map.join("h_new.src").exists());
        assert!(!map.join("h_missing_mp4").exists());
        assert!(!opt_dead_src.exists());
        assert!(!map.join("h_dead_src").exists());
        assert!(!map.join("h_dead_src.src").exists());
        assert!(!map.join("h_orphan.src").exists());
        assert!(!opt_orphan.exists());
        assert!(opt_tmp.exists());

        let _ = fs::remove_dir_all(&dir);
    }

    #[test]
    fn test_prune_missing_src_never_deletes_outside_opt_dir() {
        let dir = temp_dir("safety");
        let opt = dir.join("video_optimized");
        let map = dir.join("video_optimized_map");
        fs::create_dir_all(&opt).unwrap();
        fs::create_dir_all(&map).unwrap();

        let outside = dir.join("keep_me.mp4");
        fs::write(&outside, b"important").unwrap();
        fs::write(map.join("h_bad"), format!("{}\n", outside.display())).unwrap();
        fs::write(map.join("h_bad.src"), "/nonexistent/source.mp4\n").unwrap();

        let _stats = prune_video_cache(&dir, DEFAULT_MAX_BYTES);
        assert!(outside.exists());
        assert!(!map.join("h_bad").exists());
        assert!(!map.join("h_bad.src").exists());

        let _ = fs::remove_dir_all(&dir);
    }
}
