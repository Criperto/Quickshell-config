use serde::Serialize;
use std::collections::{HashMap, HashSet};
use std::env;
use std::fs;
use std::os::unix::fs::PermissionsExt;
use std::path::{Path, PathBuf};
use walkdir::WalkDir;

use crate::utils::{home_dir, xdg_cache_home, xdg_config_home};

#[derive(Serialize)]
#[serde(rename_all = "camelCase")]
struct DepIssue {
    bin: &'static str,
    pkg: &'static str,
    repo: &'static str,
    feature: &'static str,
}

#[derive(Serialize)]
#[serde(rename_all = "camelCase")]
struct AssetIssue {
    id: &'static str,
    path: String,
    feature: &'static str,
}

#[derive(Serialize)]
#[serde(rename_all = "camelCase")]
struct DoctorReport {
    ok: bool,
    missing_core: Vec<DepIssue>,
    missing_optional: Vec<DepIssue>,
    missing_assets: Vec<AssetIssue>,
    available_bins: HashMap<String, bool>,
    terminals: Vec<String>,
    pkg_manager: Option<String>,
    setup_script: Option<String>,
}

struct BinSpec {
    bin: &'static str,
    pkg: &'static str,
    repo: &'static str,
    feature: &'static str,
}

const CORE_BINS: &[BinSpec] = &[
    BinSpec { bin: "qs", pkg: "quickshell", repo: "aur", feature: "CripertoShell (Quickshell)" },
    BinSpec { bin: "hyprctl", pkg: "hyprland", repo: "pacman", feature: "Hyprland compositor" },
    BinSpec { bin: "inotifywait", pkg: "inotify-tools", repo: "pacman", feature: "File & state watchers" },
    BinSpec { bin: "jq", pkg: "jq", repo: "pacman", feature: "Wallpaper & Hyprland scripts" },
    BinSpec { bin: "matugen", pkg: "matugen", repo: "pacman", feature: "Material You color theming" },
    BinSpec { bin: "pactl", pkg: "libpulse", repo: "pacman", feature: "Audio volume & device control" },
    BinSpec { bin: "pw-dump", pkg: "pipewire", repo: "pacman", feature: "PipeWire audio & privacy detection" },
    BinSpec { bin: "gdbus", pkg: "glib2", repo: "pacman", feature: "D-Bus portals & system queries" },
    BinSpec { bin: "gsettings", pkg: "glib2", repo: "pacman", feature: "GTK theme & icon settings" },
];

const OPTIONAL_BINS: &[BinSpec] = &[
    BinSpec { bin: "nmcli", pkg: "networkmanager", repo: "pacman", feature: "Wi-Fi & network panel" },
    BinSpec { bin: "bluetoothctl", pkg: "bluez-utils", repo: "pacman", feature: "Bluetooth panel" },
    BinSpec { bin: "hyprsunset", pkg: "hyprsunset", repo: "pacman", feature: "Blue light filter" },
    BinSpec { bin: "hypridle", pkg: "hypridle", repo: "pacman", feature: "Idle & auto-lock" },
    BinSpec { bin: "cliphist", pkg: "cliphist", repo: "pacman", feature: "Clipboard history" },
    BinSpec { bin: "wl-copy", pkg: "wl-clipboard", repo: "pacman", feature: "Clipboard copy" },
    BinSpec { bin: "grim", pkg: "grim", repo: "pacman", feature: "Screenshots & color picker" },
    BinSpec { bin: "gpu-screen-recorder", pkg: "gpu-screen-recorder", repo: "aur", feature: "GPU screen recording" },
    BinSpec { bin: "wf-recorder", pkg: "wf-recorder", repo: "pacman", feature: "Software screen recording" },
    BinSpec { bin: "ffmpeg", pkg: "ffmpeg", repo: "pacman", feature: "Media & video thumbnails" },
    BinSpec { bin: "qalc", pkg: "libqalculate", repo: "pacman", feature: "Launcher calculator" },
    BinSpec { bin: "powerprofilesctl", pkg: "power-profiles-daemon", repo: "pacman", feature: "Power profiles" },
    BinSpec { bin: "playerctl", pkg: "playerctl", repo: "pacman", feature: "Media player controls" },
    BinSpec { bin: "notify-send", pkg: "libnotify", repo: "pacman", feature: "System notifications" },
    BinSpec { bin: "pkexec", pkg: "polkit", repo: "pacman", feature: "Privilege escalation" },
    BinSpec { bin: "brightnessctl", pkg: "brightnessctl", repo: "pacman", feature: "Screen brightness control" },
    BinSpec { bin: "qrencode", pkg: "qrencode", repo: "pacman", feature: "Wi-Fi QR code sharing" },
    BinSpec { bin: "fuser", pkg: "psmisc", repo: "pacman", feature: "Camera & audio device usage" },
    BinSpec { bin: "killall", pkg: "psmisc", repo: "pacman", feature: "Process cleanup" },
    BinSpec { bin: "lspci", pkg: "pciutils", repo: "pacman", feature: "GPU hardware detection" },
    BinSpec { bin: "iw", pkg: "iw", repo: "pacman", feature: "Wi-Fi signal diagnostics" },
    BinSpec { bin: "curl", pkg: "curl", repo: "pacman", feature: "Weather & online search" },
    BinSpec { bin: "cargo", pkg: "rust", repo: "pacman", feature: "Building qs-helper" },
    BinSpec { bin: "fd", pkg: "fd", repo: "pacman", feature: "Fast file search in AppLauncher (~ /)" },
    BinSpec { bin: "wtype", pkg: "wtype", repo: "pacman", feature: "Direct clipboard paste (Shift+Enter)" },
];

const TERMINAL_CANDIDATES: &[&str] = &[
    "xdg-terminal-exec",
    "kitty",
    "ghostty",
    "alacritty",
    "foot",
    "wezterm",
    "konsole",
    "gnome-terminal",
    "xterm",
];

const PKG_MANAGERS: &[&str] = &["paru", "yay", "pacman"];

fn xdg_state_home() -> Option<PathBuf> {
    if let Ok(xdg) = env::var("XDG_STATE_HOME") {
        let trimmed = xdg.trim();
        if !trimmed.is_empty() {
            return Some(PathBuf::from(trimmed));
        }
    }
    home_dir().map(|h| h.join(".local").join("state"))
}

fn is_executable_file(path: &Path) -> bool {
    fs::metadata(path)
        .map(|m| m.is_file() && (m.permissions().mode() & 0o111) != 0)
        .unwrap_or(false)
}

fn scan_path_bins(targets: &HashSet<String>) -> HashSet<String> {
    let mut bins = HashSet::with_capacity(targets.len());
    let mut visited_dirs = HashSet::new();
    let Some(path_os) = env::var_os("PATH") else {
        return bins;
    };

    for dir in env::split_paths(&path_os) {
        if dir.as_os_str().is_empty() || !visited_dirs.insert(dir.clone()) {
            continue;
        }
        let Ok(entries) = fs::read_dir(&dir) else {
            continue;
        };
        for entry in entries.flatten() {
            let Ok(name) = entry.file_name().into_string() else {
                continue;
            };
            if !targets.contains(&name) || bins.contains(&name) {
                continue;
            }
            if is_executable_file(&entry.path()) {
                bins.insert(name);
            }
        }
    }
    bins
}

fn resolve_bin_token(raw: &str, path_bins: &HashSet<String>) -> Option<String> {
    let token = raw.split_whitespace().next()?.trim();
    if token.is_empty() {
        return None;
    }
    if token.contains('/') {
        if is_executable_file(Path::new(token)) {
            return Some(token.to_string());
        }
        return None;
    }
    if path_bins.contains(token) {
        return Some(token.to_string());
    }
    None
}

fn extract_lua_terminal(content: &str) -> Option<String> {
    let mut last: Option<String> = None;
    for raw_line in content.lines() {
        let trimmed = raw_line.trim();
        if trimmed.is_empty() || trimmed.starts_with("--") {
            continue;
        }
        // Match hl.env("TERMINAL", "kitty") or hl.env('TERMINAL', 'kitty')
        if let Some(pos) = trimmed.find("hl.env(") {
            let rest = &trimmed[pos + 7..];
            if let Some((arg1, arg2)) = rest.split_once(',') {
                let k = arg1.trim().trim_matches(|c| c == '"' || c == '\'');
                if k == "TERMINAL" {
                    let v_part = arg2.split(')').next().unwrap_or("").trim();
                    let v = v_part.trim_matches(|c| c == '"' || c == '\'').trim();
                    if !v.is_empty() && v != "auto" && v != "default" {
                        last = Some(v.to_string());
                    }
                }
            }
        }
    }
    last
}

fn read_hyprland_conf_terminal() -> Option<String> {
    let cfg = xdg_config_home()?;
    for rel in ["hypr/local/env.local.lua", "hypr/defaults/env.lua"] {
        let lua_path = cfg.join(rel);
        if let Ok(content) = fs::read_to_string(&lua_path) {
            if let Some(term) = extract_lua_terminal(&content) {
                return Some(term);
            }
        }
    }

    let conf = cfg.join("cripertoshell").join("hyprland.conf");
    let content = fs::read_to_string(conf).ok()?;
    let mut last: Option<String> = None;

    for raw_line in content.lines() {
        let trimmed = raw_line.trim();
        if trimmed.is_empty() || trimmed.starts_with('#') {
            continue;
        }
        let Some((lhs, rhs)) = trimmed.split_once('=') else {
            continue;
        };
        let key = lhs.trim().trim_start_matches('$').to_ascii_lowercase();
        if key != "terminal" {
            continue;
        }
        let mut val = rhs;
        if let Some(comment_idx) = val.find(" #") {
            val = &val[..comment_idx];
        }
        let mut val = val.trim();
        if ((val.starts_with('"') && val.ends_with('"'))
            || (val.starts_with('\'') && val.ends_with('\'')))
            && val.len() >= 2
        {
            val = &val[1..val.len() - 1];
        }
        let val = val.trim();
        if !val.is_empty() && val != "auto" && val != "default" {
            last = Some(val.to_string());
        }
    }
    last
}

fn detect_terminals(
    conf_term: Option<&str>,
    env_term: Option<&str>,
    path_bins: &HashSet<String>,
    available_bins: &mut HashMap<String, bool>,
) -> Vec<String> {
    let mut out = Vec::new();
    let mut seen = HashSet::new();

    if let Some(cfg_term) = conf_term {
        if let Some(resolved) = resolve_bin_token(cfg_term, path_bins) {
            if seen.insert(resolved.clone()) {
                available_bins.insert(resolved.clone(), true);
                out.push(resolved);
            }
        }
    }

    if let Some(env_t) = env_term {
        if let Some(resolved) = resolve_bin_token(env_t, path_bins) {
            if seen.insert(resolved.clone()) {
                available_bins.insert(resolved.clone(), true);
                out.push(resolved);
            }
        }
    }

    for &cand in TERMINAL_CANDIDATES {
        if path_bins.contains(cand) {
            available_bins.insert(cand.to_string(), true);
            if seen.insert(cand.to_string()) {
                out.push(cand.to_string());
            }
        }
    }

    out
}

fn detect_xdg_portal() -> bool {
    let portals_dir = Path::new("/usr/share/xdg-desktop-portal/portals");
    if let Ok(entries) = fs::read_dir(portals_dir) {
        for entry in entries.flatten() {
            if entry
                .path()
                .extension()
                .and_then(|e| e.to_str())
                .map(|e| e.eq_ignore_ascii_case("portal"))
                .unwrap_or(false)
            {
                return true;
            }
        }
    }
    Path::new("/usr/lib/xdg-desktop-portal").exists()
}

fn detect_google_sans_font() -> bool {
    let mut dirs = vec![PathBuf::from("/usr/share/fonts")];
    if let Some(data_home) = crate::utils::xdg_data_home() {
        dirs.push(data_home.join("fonts"));
    }
    if let Some(home) = home_dir() {
        dirs.push(home.join(".fonts"));
    }

    for dir in dirs {
        if !dir.is_dir() {
            continue;
        }
        for entry in WalkDir::new(&dir)
            .max_depth(4)
            .follow_links(true)
            .into_iter()
            .flatten()
        {
            if let Some(name) = entry.file_name().to_str() {
                let lower = name.to_ascii_lowercase();
                if lower.contains("googlesans") || lower.contains("google-sans") {
                    return true;
                }
            }
        }
    }
    false
}

fn detect_setup_script() -> Option<String> {
    if let Some(state_home) = xdg_state_home() {
        let marker = state_home.join("criperto-os").join("installer-dir");
        if let Ok(raw) = fs::read_to_string(marker) {
            let trimmed = raw.trim();
            if !trimmed.is_empty() {
                let candidate = PathBuf::from(trimmed).join("setup.sh");
                if candidate.is_file() {
                    return Some(candidate.to_string_lossy().into_owned());
                }
            }
        }
    }

    if let Some(home) = home_dir() {
        let candidates = [
            home.join("CripertoShell").join("setup.sh"),
            home.join("Proyectos").join("OS").join("setup.sh"),
            home.join(".cache").join("criperto-repos").join("CripertoShell").join("setup.sh"),
        ];
        for cand in candidates {
            if cand.is_file() {
                return Some(cand.to_string_lossy().into_owned());
            }
        }
    }
    None
}

pub fn run(args: &[String]) {
    if args.iter().any(|a| a == "-h" || a == "--help") {
        println!("Uso: qs-helper doctor [--json]");
        return;
    }

    let conf_term = read_hyprland_conf_terminal();
    let env_term = env::var("TERMINAL").ok();

    let mut targets: HashSet<String> = CORE_BINS
        .iter()
        .chain(OPTIONAL_BINS.iter())
        .map(|s| s.bin.to_string())
        .collect();
    targets.insert("magick".to_string());
    targets.insert("convert".to_string());
    for &t in TERMINAL_CANDIDATES {
        targets.insert(t.to_string());
    }
    for &pm in PKG_MANAGERS {
        targets.insert(pm.to_string());
    }
    if let Some(ref ct) = conf_term {
        if let Some(tok) = ct.split_whitespace().next() {
            if !tok.is_empty() && !tok.contains('/') {
                targets.insert(tok.to_string());
            }
        }
    }
    if let Some(ref et) = env_term {
        if let Some(tok) = et.split_whitespace().next() {
            if !tok.is_empty() && !tok.contains('/') {
                targets.insert(tok.to_string());
            }
        }
    }

    let path_bins = scan_path_bins(&targets);
    let mut available_bins = HashMap::with_capacity(targets.len());

    let mut missing_core = Vec::new();
    for spec in CORE_BINS {
        if path_bins.contains(spec.bin) {
            available_bins.insert(spec.bin.to_string(), true);
        } else {
            missing_core.push(DepIssue {
                bin: spec.bin,
                pkg: spec.pkg,
                repo: spec.repo,
                feature: spec.feature,
            });
        }
    }

    let mut missing_optional = Vec::new();
    for spec in OPTIONAL_BINS {
        if path_bins.contains(spec.bin) {
            available_bins.insert(spec.bin.to_string(), true);
        } else {
            missing_optional.push(DepIssue {
                bin: spec.bin,
                pkg: spec.pkg,
                repo: spec.repo,
                feature: spec.feature,
            });
        }
    }

    let has_magick = path_bins.contains("magick");
    let has_convert = path_bins.contains("convert");
    if has_magick {
        available_bins.insert("magick".to_string(), true);
    }
    if has_convert {
        available_bins.insert("convert".to_string(), true);
    }
    if !has_magick && !has_convert {
        missing_optional.push(DepIssue {
            bin: "magick",
            pkg: "imagemagick",
            repo: "pacman",
            feature: "Image & wallpaper processing",
        });
    }

    let mut missing_assets = Vec::new();

    let wal_path = xdg_cache_home()
        .unwrap_or_else(|| PathBuf::from("/tmp"))
        .join("wal")
        .join("colors.json");
    let wal_ok = fs::metadata(&wal_path)
        .map(|m| m.is_file() && m.len() > 0)
        .unwrap_or(false);
    if !wal_ok {
        missing_assets.push(AssetIssue {
            id: "wal_colors",
            path: wal_path.to_string_lossy().into_owned(),
            feature: "Material You color palette",
        });
    }

    let record_path = xdg_config_home()
        .unwrap_or_else(|| PathBuf::from("/tmp"))
        .join("hypr")
        .join("scripts")
        .join("record-screen.sh");
    if !fs::metadata(&record_path).map(|m| m.is_file()).unwrap_or(false) {
        missing_assets.push(AssetIssue {
            id: "record_script",
            path: record_path.to_string_lossy().into_owned(),
            feature: "Screen recording script",
        });
    }

    let qs_reload_path = home_dir()
        .map(|h| h.join(".local").join("bin").join("qs-reload"))
        .unwrap_or_else(|| PathBuf::from("~/.local/bin/qs-reload"));
    if !is_executable_file(&qs_reload_path) {
        missing_assets.push(AssetIssue {
            id: "qs_reload",
            path: qs_reload_path.to_string_lossy().into_owned(),
            feature: "Shell reload helper",
        });
    }

    if !detect_xdg_portal() {
        missing_assets.push(AssetIssue {
            id: "xdg_portal",
            path: "/usr/share/xdg-desktop-portal/portals".to_string(),
            feature: "XDG Desktop Portal file picker & screencast",
        });
    }

    if !detect_google_sans_font() {
        missing_assets.push(AssetIssue {
            id: "fonts_google_sans",
            path: "/usr/share/fonts".to_string(),
            feature: "Google Sans UI typography",
        });
    }

    let terminals = detect_terminals(
        conf_term.as_deref(),
        env_term.as_deref(),
        &path_bins,
        &mut available_bins,
    );

    let mut pkg_manager = None;
    for &pm in PKG_MANAGERS {
        if path_bins.contains(pm) {
            available_bins.insert(pm.to_string(), true);
            if pkg_manager.is_none() {
                pkg_manager = Some(pm.to_string());
            }
        }
    }

    let setup_script = detect_setup_script();

    let report = DoctorReport {
        ok: missing_core.is_empty(),
        missing_core,
        missing_optional,
        missing_assets,
        available_bins,
        terminals,
        pkg_manager,
        setup_script,
    };

    match serde_json::to_string(&report) {
        Ok(json) => println!("{}", json),
        Err(e) => {
            eprintln!("Error serializando reporte doctor: {}", e);
            std::process::exit(1);
        }
    }
}
