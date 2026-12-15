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
}

fn expand_path(raw: &str) -> PathBuf {
    let trimmed = raw.trim();
    if trimmed == "~" {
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

    let target = expand_path(&raw_path);
    let abs_str = target.to_string_lossy().to_string();
    if !target.exists() || !target.is_dir() {
        let out = DirListOut {
            path: abs_str,
            exists: false,
            entries: Vec::new(),
        };
        println!("{}", serde_json::to_string(&out).unwrap_or_else(|_| "{}".to_string()));
        return;
    }

    let mut items = Vec::new();
    if let Ok(rd) = fs::read_dir(&target) {
        for entry in rd.filter_map(|e| e.ok()) {
            let fname = entry.file_name().to_string_lossy().to_string();
            if fname.starts_with('.') {
                continue;
            }
            let ep = entry.path();
            let meta = fs::metadata(&ep).ok();
            let is_dir = meta.as_ref().map(|m| m.is_dir()).unwrap_or(false);
            let size = meta.as_ref().map(|m| m.len()).unwrap_or(0);
            let mtime = meta
                .as_ref()
                .and_then(|m| m.modified().ok())
                .and_then(|t| t.duration_since(UNIX_EPOCH).ok())
                .map(|d| d.as_secs())
                .unwrap_or(0);
            let ext = if is_dir {
                String::new()
            } else {
                ep.extension()
                    .and_then(|e| e.to_str())
                    .unwrap_or("")
                    .to_lowercase()
            };

            items.push(DirEntryOut {
                name: fname,
                path: ep.to_string_lossy().to_string(),
                is_dir,
                ext,
                size,
                mtime,
            });
        }
    }

    if sort_by_mtime {
        items.sort_by(|a, b| {
            b.mtime
                .cmp(&a.mtime)
                .then_with(|| a.name.to_lowercase().cmp(&b.name.to_lowercase()))
        });
    } else {
        items.sort_by(|a, b| {
            b.is_dir
                .cmp(&a.is_dir)
                .then_with(|| a.name.to_lowercase().cmp(&b.name.to_lowercase()))
        });
    }

    items.truncate(limit);

    let out = DirListOut {
        path: abs_str,
        exists: true,
        entries: items,
    };
    println!("{}", serde_json::to_string(&out).unwrap_or_else(|_| "{}".to_string()));
}
