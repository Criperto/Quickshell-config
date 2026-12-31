use std::collections::{HashMap, HashSet};
use std::fs;
use std::io::ErrorKind;
use std::path::{Path, PathBuf};
use std::process::Command;
use std::time::{Duration, SystemTime, UNIX_EPOCH};

const DEFAULT_MAX_BYTES: u64 = 4_294_967_296; // 4 GiB
const DEFAULT_VAULT_MAX_BYTES: u64 = 1_073_741_824; // 1 GiB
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

#[derive(serde::Serialize, serde::Deserialize, Clone, Debug)]
struct VaultMonitorEntry {
    original: String,
    backup: String,
    #[serde(rename = "isVideo")]
    is_video: bool,
    #[serde(rename = "updatedMs")]
    updated_ms: u64,
}

#[derive(serde::Serialize, serde::Deserialize, Default, Debug)]
struct VaultManifest {
    monitors: HashMap<String, VaultMonitorEntry>,
}

fn sha256_file(path: &Path) -> Option<String> {
    let out = Command::new("sha256sum").arg(path).output().ok()?;
    if !out.status.success() {
        return None;
    }
    let text = String::from_utf8_lossy(&out.stdout);
    let hex = text.split_whitespace().next()?;
    if hex.len() == 64 && hex.bytes().all(|b| b.is_ascii_hexdigit()) {
        Some(hex.to_ascii_lowercase())
    } else {
        None
    }
}

fn now_ms() -> u64 {
    SystemTime::now()
        .duration_since(UNIX_EPOCH)
        .map(|d| d.as_millis() as u64)
        .unwrap_or(0)
}

fn load_vault_manifest(path: &Path) -> VaultManifest {
    match fs::read_to_string(path) {
        Ok(raw) => serde_json::from_str(&raw).unwrap_or_default(),
        Err(_) => VaultManifest::default(),
    }
}

fn write_vault_fallback(vault_dir: &Path, mon: &str, backup: &str) {
    if mon.is_empty() || mon.contains('/') || mon.contains("..") {
        return;
    }
    let target = vault_dir.join(format!("fallback_{}", mon));
    let content = if backup.is_empty() {
        String::new()
    } else {
        format!("{}\n", backup)
    };
    let _ = crate::utils::atomic_write(&target, &content);
}

fn atomic_copy(src: &Path, dest: &Path) -> std::io::Result<()> {
    let tmp = dest.with_extension(format!(
        "{}.tmp.{}",
        dest.extension().and_then(|e| e.to_str()).unwrap_or("bin"),
        std::process::id()
    ));
    let res = fs::copy(src, &tmp).and_then(|_| fs::rename(&tmp, dest));
    if res.is_err() {
        let _ = fs::remove_file(&tmp);
    }
    res
}

fn save_to_vault(
    vault_dir: &Path,
    src_file: &Path,
    original: &str,
    is_video: bool,
    monitors: &[String],
    set_global: bool,
    max_bytes: u64,
) -> serde_json::Value {
    let objects_dir = vault_dir.join("objects");
    if let Err(e) = fs::create_dir_all(&objects_dir) {
        eprintln!("[wallpaper-vault] No se pudo crear {}: {}", objects_dir.display(), e);
        return serde_json::json!({ "saved": false, "reason": "mkdir_failed" });
    }

    let manifest_path = vault_dir.join("manifest.json");
    let mut manifest = load_vault_manifest(&manifest_path);

    let mut saved = false;
    let mut deduped = false;
    let mut backup_path_str = String::new();
    let mut reason = String::new();

    let src_size = fs::metadata(src_file).map(|m| m.len()).unwrap_or(0);
    if !src_file.is_file() || src_size == 0 {
        reason = "missing_source".to_string();
    } else if src_size > max_bytes {
        eprintln!(
            "[wallpaper-vault] Omitido: el respaldo supera el límite de {} bytes ({} bytes)",
            max_bytes, src_size
        );
        reason = "exceeds_max_bytes".to_string();
    } else if let Some(hash) = sha256_file(src_file) {
        let ext = if is_video {
            "png".to_string()
        } else {
            src_file
                .extension()
                .and_then(|e| e.to_str())
                .map(|s| s.to_ascii_lowercase())
                .filter(|s| !s.is_empty() && s.len() <= 8 && s.bytes().all(|b| b.is_ascii_alphanumeric()))
                .unwrap_or_else(|| "img".to_string())
        };
        let dest = objects_dir.join(format!("{}.{}", hash, ext));
        if dest.is_file() && fs::metadata(&dest).map(|m| m.len()).unwrap_or(0) > 0 {
            deduped = true;
            saved = true;
            backup_path_str = dest.to_string_lossy().into_owned();
        } else {
            let link_ok = !is_video && fs::hard_link(src_file, &dest).is_ok();
            let store_res = if link_ok {
                Ok(())
            } else {
                atomic_copy(src_file, &dest)
            };
            match store_res {
                Ok(()) => {
                    saved = true;
                    backup_path_str = dest.to_string_lossy().into_owned();
                }
                Err(e) => {
                    eprintln!("[wallpaper-vault] Error guardando {}: {}", dest.display(), e);
                    reason = "copy_failed".to_string();
                }
            }
        }
    } else {
        reason = "hash_failed".to_string();
    }

    let ts = now_ms();
    if saved {
        let entry = VaultMonitorEntry {
            original: original.to_string(),
            backup: backup_path_str.clone(),
            is_video,
            updated_ms: ts,
        };
        for mon in monitors {
            let m = mon.trim();
            if !m.is_empty() {
                manifest.monitors.insert(m.to_string(), entry.clone());
                write_vault_fallback(vault_dir, m, &backup_path_str);
            }
        }
        if set_global || monitors.is_empty() {
            manifest.monitors.insert("_global".to_string(), entry);
            write_vault_fallback(vault_dir, "global", &backup_path_str);
        }
    } else if reason == "exceeds_max_bytes" {
        for mon in monitors {
            let m = mon.trim();
            if !m.is_empty() {
                manifest.monitors.remove(m);
                write_vault_fallback(vault_dir, m, "");
            }
        }
        if set_global || monitors.is_empty() {
            manifest.monitors.remove("_global");
            write_vault_fallback(vault_dir, "global", "");
        }
    }

    // Prune unreferenced objects and enforce global max_bytes across unique files.
    let now = SystemTime::now();
    let mut pruned: u64 = 0;

    // Collect referenced backups -> latest updated_ms and monitors list.
    let mut ref_map: HashMap<PathBuf, (u64, Vec<String>)> = HashMap::new();
    for (mon, entry) in &manifest.monitors {
        let p = PathBuf::from(&entry.backup);
        if p.is_file() {
            let e = ref_map.entry(p).or_insert((0, Vec::new()));
            if entry.updated_ms > e.0 {
                e.0 = entry.updated_ms;
            }
            e.1.push(mon.clone());
        }
    }

    let mut live_objs: Vec<(PathBuf, u64, u64)> = Vec::new();
    if let Ok(entries) = fs::read_dir(&objects_dir) {
        for entry in entries.flatten() {
            let path = entry.path();
            if !path.is_file() {
                continue;
            }
            let name = entry.file_name().to_string_lossy().into_owned();
            if name.contains(".tmp.") {
                if is_stale_tmp(&path, now) && fs::remove_file(&path).is_ok() {
                    pruned += 1;
                }
                continue;
            }
            match ref_map.get(&path) {
                Some((latest_ms, _)) => {
                    let size = fs::metadata(&path).map(|m| m.len()).unwrap_or(0);
                    live_objs.push((path, size, *latest_ms));
                }
                None => {
                    if fs::remove_file(&path).is_ok() {
                        pruned += 1;
                    }
                }
            }
        }
    }

    let mut total_bytes: u64 = live_objs.iter().map(|(_, s, _)| *s).sum();
    if total_bytes > max_bytes {
        live_objs.sort_by(|a, b| a.2.cmp(&b.2).then_with(|| a.0.cmp(&b.0)));
        for (path, size, _) in live_objs {
            if total_bytes <= max_bytes {
                break;
            }
            if fs::remove_file(&path).is_ok() {
                total_bytes = total_bytes.saturating_sub(size);
                pruned += 1;
                if let Some((_, mons)) = ref_map.remove(&path) {
                    for mon in mons {
                        manifest.monitors.remove(&mon);
                        let fb_key = if mon == "_global" { "global" } else { &mon };
                        write_vault_fallback(vault_dir, fb_key, "");
                    }
                }
            }
        }
    }

    if let Ok(json_str) = serde_json::to_string_pretty(&manifest) {
        let _ = crate::utils::atomic_write(&manifest_path, &format!("{}\n", json_str));
    }

    serde_json::json!({
        "saved": saved,
        "backup": backup_path_str,
        "deduped": deduped,
        "reason": reason,
        "totalBytes": total_bytes,
        "pruned": pruned,
    })
}

pub fn run_wallpaper_vault(args: &[String]) {
    if args.is_empty() || args[0] != "save" {
        eprintln!("Uso: qs-helper wallpaper-vault save --vault-dir <dir> --file <src> --original <orig> [--is-video] [--monitor <m> | --monitors m1,m2] [--set-global] [--max-bytes <N>]");
        std::process::exit(1);
    }

    let mut vault_dir = PathBuf::new();
    let mut src_file = PathBuf::new();
    let mut original = String::new();
    let mut is_video = false;
    let mut monitors: Vec<String> = Vec::new();
    let mut set_global = false;
    let mut max_bytes = DEFAULT_VAULT_MAX_BYTES;

    let mut i = 1;
    while i < args.len() {
        match args[i].as_str() {
            "--vault-dir" if i + 1 < args.len() => {
                vault_dir = PathBuf::from(&args[i + 1]);
                i += 2;
            }
            "--file" if i + 1 < args.len() => {
                src_file = PathBuf::from(&args[i + 1]);
                i += 2;
            }
            "--original" if i + 1 < args.len() => {
                original = args[i + 1].clone();
                i += 2;
            }
            "--is-video" => {
                is_video = true;
                i += 1;
            }
            "--monitor" if i + 1 < args.len() => {
                let m = args[i + 1].trim();
                if !m.is_empty() && !monitors.iter().any(|x| x == m) {
                    monitors.push(m.to_string());
                }
                i += 2;
            }
            "--monitors" if i + 1 < args.len() => {
                for m in args[i + 1].split(|c: char| c == ',' || c.is_whitespace()) {
                    let t = m.trim();
                    if !t.is_empty() && !monitors.iter().any(|x| x == t) {
                        monitors.push(t.to_string());
                    }
                }
                i += 2;
            }
            "--set-global" => {
                set_global = true;
                i += 1;
            }
            "--max-bytes" if i + 1 < args.len() => {
                match args[i + 1].parse::<u64>() {
                    Ok(n) => max_bytes = n,
                    Err(_) => {
                        eprintln!("Error: --max-bytes inválido '{}'", args[i + 1]);
                        std::process::exit(1);
                    }
                }
                i += 2;
            }
            other => {
                eprintln!("Error: argumento desconocido '{}'", other);
                std::process::exit(1);
            }
        }
    }

    if vault_dir.as_os_str().is_empty() || src_file.as_os_str().is_empty() {
        eprintln!("Error: --vault-dir y --file son obligatorios");
        std::process::exit(1);
    }
    if original.is_empty() {
        original = src_file.to_string_lossy().into_owned();
    }

    let result = save_to_vault(
        &vault_dir,
        &src_file,
        &original,
        is_video,
        &monitors,
        set_global,
        max_bytes,
    );
    println!("{}", result);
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

    #[test]
    fn test_vault_dedupes_across_monitors_and_survives_delete() {
        let dir = temp_dir("vault_dedup");
        let vault = dir.join("vault");
        let src = dir.join("wall.png");
        let src_copy = dir.join("wall_copy.png");
        fs::write(&src, b"same-image-bytes-12345").unwrap();
        fs::write(&src_copy, b"same-image-bytes-12345").unwrap();

        let r1 = save_to_vault(
            &vault,
            &src,
            &src.to_string_lossy(),
            false,
            &["HDMI-A-1".into()],
            true,
            1024,
        );
        assert_eq!(r1["saved"], true);
        assert_eq!(r1["deduped"], false);
        let b1 = r1["backup"].as_str().unwrap().to_string();

        // Same content from a different path for 2 more monitors -> 1 physical object
        let r2 = save_to_vault(
            &vault,
            &src_copy,
            &src_copy.to_string_lossy(),
            false,
            &["DP-1".into(), "eDP-1".into()],
            false,
            1024,
        );
        assert_eq!(r2["saved"], true);
        assert_eq!(r2["deduped"], true);
        assert_eq!(r2["backup"].as_str().unwrap(), b1);

        let obj_count = fs::read_dir(vault.join("objects")).unwrap().count();
        assert_eq!(obj_count, 1);

        // Deleting originals keeps backup alive with exact bytes
        fs::remove_file(&src).unwrap();
        fs::remove_file(&src_copy).unwrap();
        assert_eq!(fs::read(&b1).unwrap(), b"same-image-bytes-12345");
        assert_eq!(
            fs::read_to_string(vault.join("fallback_DP-1")).unwrap().trim(),
            b1
        );

        let _ = fs::remove_dir_all(&dir);
    }

    #[test]
    fn test_vault_enforces_max_bytes_and_prunes_unreferenced() {
        let dir = temp_dir("vault_cap");
        let vault = dir.join("vault");
        let a = dir.join("a.png");
        let b = dir.join("b.png");
        fs::write(&a, vec![1u8; 60]).unwrap();
        fs::write(&b, vec![2u8; 60]).unwrap();

        let ra = save_to_vault(&vault, &a, "a.png", false, &["M1".into()], false, 100);
        assert_eq!(ra["saved"], true);
        let ba = PathBuf::from(ra["backup"].as_str().unwrap());

        std::thread::sleep(Duration::from_millis(10));

        // Saving b (60B) on M2 exceeds 100B cap -> evicts older M1 (60B)
        let rb = save_to_vault(&vault, &b, "b.png", false, &["M2".into()], false, 100);
        assert_eq!(rb["saved"], true);
        assert_eq!(rb["totalBytes"], 60);
        assert!(!ba.exists());
        assert_eq!(fs::read_to_string(vault.join("fallback_M1")).unwrap(), "");
        assert!(Path::new(rb["backup"].as_str().unwrap()).exists());

        // Replacing M2 with video frame.png prunes b.png immediately
        let vf = dir.join("frame.png");
        fs::write(&vf, b"pngframe").unwrap();
        let rv = save_to_vault(&vault, &vf, "movie.mp4", true, &["M2".into()], false, 100);
        assert_eq!(rv["saved"], true);
        assert!(rv["backup"].as_str().unwrap().ends_with(".png"));
        assert!(!Path::new(rb["backup"].as_str().unwrap()).exists());

        let _ = fs::remove_dir_all(&dir);
    }
}
