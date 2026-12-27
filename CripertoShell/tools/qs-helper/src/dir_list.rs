use crate::utils;
use serde::Serialize;
use std::fs;
use std::path::PathBuf;
use std::time::UNIX_EPOCH;

#[derive(Serialize)]
#[serde(rename_all = "camelCase")]
struct DirEntryOut {
    name: String,
    path: String,
    is_dir: bool,
    ext: String,
    size: u64,
    mtime: u64,
}

#[derive(Serialize)]
#[serde(rename_all = "camelCase")]
struct DirListOut {
    path: String,
    exists: bool,
    entries: Vec<DirEntryOut>,
    #[serde(skip_serializing_if = "Option::is_none")]
    error: Option<String>,
}

fn expand_path(raw: &str) -> PathBuf {
    let trimmed = raw.trim();
    if trimmed == "~" || trimmed == "$HOME" {
        return utils::home_dir().unwrap_or_else(|| PathBuf::from("/"));
    }
    if let Some(rest) = trimmed.strip_prefix("~/") {
        if let Some(home) = utils::home_dir() {
            return home.join(rest);
        }
    }
    if let Some(rest) = trimmed.strip_prefix("$HOME/") {
        if let Some(home) = utils::home_dir() {
            return home.join(rest);
        }
    }
    PathBuf::from(trimmed)
}

pub fn run(args: &[String]) {
    if args.is_empty() {
        eprintln!("Uso: qs-helper dir-list <path> [--limit N] [--sort name|mtime]");
        std::process::exit(1);
    }

    let mut raw_path = String::new();
    let mut limit: usize = 24;
    let mut sort_by_mtime = false;

    let mut i = 0;
    while i < args.len() {
        match args[i].as_str() {
            "--limit" => {
                if i + 1 < args.len() {
                    if let Ok(n) = args[i + 1].parse::<usize>() {
                        limit = n.clamp(1, 200);
                    }
                    i += 2;
                    continue;
                }
            }
            "--sort" => {
                if i + 1 < args.len() {
                    sort_by_mtime = args[i + 1] == "mtime";
                    i += 2;
                    continue;
                }
            }
            arg => {
                if raw_path.is_empty() && !arg.starts_with("--") {
                    raw_path = arg.to_string();
                }
            }
        }
        i += 1;
    }

    if raw_path.trim().is_empty() {
        eprintln!("Uso: qs-helper dir-list <path> [--limit N] [--sort name|mtime]");
        std::process::exit(1);
    }

    let target = expand_path(&raw_path);
    let abs_str = target.to_string_lossy().to_string();
    if !target.exists() || !target.is_dir() {
        let out = DirListOut {
            path: abs_str,
            exists: false,
            entries: Vec::new(),
            error: None,
        };
        println!("{}", serde_json::to_string(&out).unwrap_or_else(|_| "{}".to_string()));
        return;
    }

    let rd = match fs::read_dir(&target) {
        Ok(r) => r,
        Err(e) => {
            let out = DirListOut {
                path: abs_str,
                exists: true,
                entries: Vec::new(),
                error: Some(e.to_string()),
            };
            println!("{}", serde_json::to_string(&out).unwrap_or_else(|_| "{}".to_string()));
            return;
        }
    };

    struct SortItem {
        name: String,
        name_lower: String,
        path: PathBuf,
        is_dir: bool,
        meta: Option<fs::Metadata>,
        mtime: u64,
    }

    let mut items = Vec::new();
    for entry in rd.filter_map(|e| e.ok()) {
        let fname = entry.file_name().to_string_lossy().to_string();
        if fname.starts_with('.') {
            continue;
        }
        let ep = entry.path();
        let name_lower = fname.to_lowercase();

        if sort_by_mtime {
            let sym_meta = match fs::symlink_metadata(&ep) {
                Ok(m) => m,
                Err(_) => continue,
            };
            let meta = if sym_meta.file_type().is_symlink() {
                match fs::metadata(&ep) {
                    Ok(m) => m,
                    Err(_) => continue, // broken symlink
                }
            } else {
                sym_meta
            };
            let is_dir = meta.is_dir();
            let mtime = meta
                .modified()
                .ok()
                .and_then(|t| t.duration_since(UNIX_EPOCH).ok())
                .map(|d| d.as_secs())
                .unwrap_or(0);
            items.push(SortItem {
                name: fname,
                name_lower,
                path: ep,
                is_dir,
                meta: Some(meta),
                mtime,
            });
        } else {
            let ft = match entry.file_type() {
                Ok(ft) => ft,
                Err(_) => continue,
            };
            let (is_dir, meta) = if ft.is_symlink() {
                match fs::metadata(&ep) {
                    Ok(m) => (m.is_dir(), Some(m)),
                    Err(_) => continue, // broken symlink
                }
            } else {
                (ft.is_dir(), None)
            };
            items.push(SortItem {
                name: fname,
                name_lower,
                path: ep,
                is_dir,
                meta,
                mtime: 0,
            });
        }
    }

    if sort_by_mtime {
        items.sort_by(|a, b| {
            b.mtime
                .cmp(&a.mtime)
                .then_with(|| a.name_lower.cmp(&b.name_lower))
        });
    } else {
        items.sort_by(|a, b| {
            b.is_dir
                .cmp(&a.is_dir)
                .then_with(|| a.name_lower.cmp(&b.name_lower))
        });
    }

    items.truncate(limit);

    let entries: Vec<DirEntryOut> = items
        .into_iter()
        .map(|it| {
            let meta = it.meta.or_else(|| fs::metadata(&it.path).ok());
            let size = meta.as_ref().map(|m| m.len()).unwrap_or(0);
            let mtime = if sort_by_mtime {
                it.mtime
            } else {
                meta.as_ref()
                    .and_then(|m| m.modified().ok())
                    .and_then(|t| t.duration_since(UNIX_EPOCH).ok())
                    .map(|d| d.as_secs())
                    .unwrap_or(0)
            };
            let ext = if it.is_dir {
                String::new()
            } else {
                it.path
                    .extension()
                    .and_then(|e| e.to_str())
                    .unwrap_or("")
                    .to_lowercase()
            };
            DirEntryOut {
                name: it.name,
                path: it.path.to_string_lossy().to_string(),
                is_dir: it.is_dir,
                ext,
                size,
                mtime,
            }
        })
        .collect();

    let out = DirListOut {
        path: abs_str,
        exists: true,
        entries,
        error: None,
    };
    println!("{}", serde_json::to_string(&out).unwrap_or_else(|_| "{}".to_string()));
}
