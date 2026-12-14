use serde::{Deserialize, Serialize};
use std::env;
use std::fs::{self, OpenOptions};
use std::io::{BufRead, BufReader, Write};
use std::os::unix::fs::OpenOptionsExt;
use std::os::unix::net::UnixStream;
use std::path::{Path, PathBuf};
use std::process::{self, Command};
use std::thread;
use std::time::Duration;
use zbus::blocking::Connection;

#[derive(Debug, Clone, Serialize, Deserialize, PartialEq, Eq)]
pub struct OutputEntry {
    pub id: String,
    pub name: String,
    pub x: i32,
    pub y: i32,
    pub width: u32,
    pub height: u32,
}

#[derive(Debug, Clone, Serialize, Deserialize, PartialEq, Eq)]
pub struct WindowEntry {
    pub handle: String,
    pub class: String,
    pub title: String,
    pub address: String,
}

#[derive(Debug, Clone, Serialize, Deserialize, PartialEq, Eq)]
#[serde(rename_all = "camelCase")]
pub struct WorkspaceEntry {
    pub id: String,
    pub name: String,
    pub output_id: String,
    pub output_name: String,
    pub kind: String,
}

#[derive(Debug, Serialize)]
#[serde(rename_all = "camelCase")]
struct PickerPayload {
    allow_token: bool,
    outputs: Vec<OutputEntry>,
    windows: Vec<WindowEntry>,
    workspaces: Vec<WorkspaceEntry>,
}

#[derive(Debug, Deserialize, PartialEq, Eq)]
#[serde(rename_all = "camelCase")]
struct PickerResponse {
    status: String,
    #[serde(default)]
    kind: String,
    #[serde(default)]
    id: String,
    #[serde(default)]
    remember: bool,
}

pub fn parse_outputs(raw: &str) -> Vec<OutputEntry> {
    let mut out = Vec::new();
    for entry in raw.split(';') {
        let trimmed = entry.trim();
        if trimmed.is_empty() {
            continue;
        }
        let parts: Vec<&str> = trimmed.split(':').collect();
        if parts.len() < 6 {
            continue;
        }
        let x = parts[2].trim().parse::<i32>().unwrap_or(0);
        let y = parts[3].trim().parse::<i32>().unwrap_or(0);
        let width = parts[4].trim().parse::<u32>().unwrap_or(0);
        let height = parts[5].trim().parse::<u32>().unwrap_or(0);
        let name = parts[1].trim().to_string();
        if name.is_empty() {
            continue;
        }
        out.push(OutputEntry {
            id: parts[0].trim().to_string(),
            name,
            x,
            y,
            width,
            height,
        });
    }
    out
}

fn decimal_addr_to_hex(raw: &str) -> String {
    let trimmed = raw.trim();
    if trimmed.is_empty() {
        return String::new();
    }
    if trimmed.starts_with("0x") || trimmed.starts_with("0X") {
        return trimmed.to_ascii_lowercase();
    }
    match trimmed.parse::<u64>() {
        Ok(val) => format!("0x{:x}", val),
        Err(_) => String::new(),
    }
}

pub fn parse_windows(raw: &str) -> Vec<WindowEntry> {
    let mut out = Vec::new();
    for chunk in raw.split("[HA>]") {
        if chunk.is_empty() {
            continue;
        }
        let Some((handle, rest_after_hc)) = chunk.split_once("[HC>]") else {
            continue;
        };
        let Some((class, rest_after_ht)) = rest_after_hc.split_once("[HT>]") else {
            continue;
        };
        let Some((title, dec_addr)) = rest_after_ht.split_once("[HE>]") else {
            continue;
        };
        let handle_trim = handle.trim();
        if handle_trim.is_empty() {
            continue;
        }
        out.push(WindowEntry {
            handle: handle_trim.to_string(),
            class: class.to_string(),
            title: title.to_string(),
            address: decimal_addr_to_hex(dec_addr),
        });
    }
    out
}

pub fn parse_workspaces(
    v3: Option<&str>,
    v2: Option<&str>,
    v1: Option<&str>,
) -> Vec<WorkspaceEntry> {
    if let Some(raw_v3) = v3.filter(|s| !s.trim().is_empty()) {
        let mut out = Vec::new();
        for chunk in raw_v3.split("[HE>]") {
            if chunk.is_empty() {
                continue;
            }
            let Some((name, rest_after_hn)) = chunk.split_once("[HN>]") else {
                continue;
            };
            let (ids_part, mon_part) = match rest_after_hn.split_once("[HM>]") {
                Some((a, b)) => (a, b),
                None => (rest_after_hn, ""),
            };
            let ws_id = ids_part
                .rsplit_once(':')
                .map(|(_, id)| id.trim())
                .unwrap_or_else(|| ids_part.trim());
            if ws_id.is_empty() {
                continue;
            }
            let mon_parts: Vec<&str> = mon_part.split(':').collect();
            let (output_id, output_name) = if mon_parts.len() >= 3 {
                (mon_parts[1].trim().to_string(), mon_parts[2].trim().to_string())
            } else if mon_parts.len() == 2 {
                (mon_parts[0].trim().to_string(), mon_parts[1].trim().to_string())
            } else {
                (String::new(), mon_part.trim().to_string())
            };
            out.push(WorkspaceEntry {
                id: ws_id.to_string(),
                name: name.to_string(),
                output_id,
                output_name,
                kind: "workspace-id".to_string(),
            });
        }
        if !out.is_empty() {
            return out;
        }
    }

    if let Some(raw_v2) = v2.filter(|s| !s.trim().is_empty()) {
        let mut out = Vec::new();
        for entry in raw_v2.split(';') {
            let trimmed = entry.trim();
            if trimmed.is_empty() {
                continue;
            }
            let parts: Vec<&str> = trimmed.splitn(3, ':').collect();
            if parts.len() < 3 {
                continue;
            }
            let ws_id = parts[1].trim();
            if ws_id.is_empty() {
                continue;
            }
            out.push(WorkspaceEntry {
                id: ws_id.to_string(),
                name: parts[2].to_string(),
                output_id: String::new(),
                output_name: String::new(),
                kind: "workspace-id".to_string(),
            });
        }
        if !out.is_empty() {
            return out;
        }
    }

    if let Some(raw_v1) = v1.filter(|s| !s.trim().is_empty()) {
        let mut out = Vec::new();
        for name in raw_v1.split("[HN>]") {
            let trimmed = name.trim();
            if trimmed.is_empty() {
                continue;
            }
            out.push(WorkspaceEntry {
                id: trimmed.to_string(),
                name: trimmed.to_string(),
                output_id: String::new(),
                output_name: String::new(),
                kind: "workspace".to_string(),
            });
        }
        return out;
    }

    Vec::new()
}

pub fn format_selection(remember: bool, kind: &str, id: &str) -> String {
    let flag = if remember { "r" } else { "" };
    format!("[SELECTION]{}/{}:{}", flag, kind, id)
}

pub fn parse_slurp_region(raw: &str, outputs: &[OutputEntry]) -> Option<String> {
    let line = raw.lines().next()?.trim();
    if line.is_empty() || line.eq_ignore_ascii_case("CANCEL") {
        return None;
    }

    if let Some(rest) = line.strip_prefix("WIN:") {
        let trimmed = rest.trim();
        let (mon_raw, coords_part) = if let Some(first_space) = trimmed.find(char::is_whitespace) {
            let candidate_prefix = &trimmed[..first_space];
            if candidate_prefix.contains(',') {
                ("", trimmed)
            } else {
                (candidate_prefix.trim(), trimmed[first_space..].trim())
            }
        } else {
            return None;
        };
        let (x, y, w, h) = parse_xy_wh(coords_part)?;
        let mon_entry = if !mon_raw.is_empty() {
            outputs.iter().find(|o| o.name == mon_raw)
        } else {
            outputs.iter().find(|o| {
                x >= o.x
                    && y >= o.y
                    && x < o.x + o.width as i32
                    && y < o.y + o.height as i32
            })
        }
        .or_else(|| outputs.first());

        let mon_name = if !mon_raw.is_empty() {
            mon_raw.to_string()
        } else if let Some(m) = mon_entry {
            m.name.clone()
        } else {
            return None;
        };

        let (mon_x, mon_y) = mon_entry.map(|m| (m.x, m.y)).unwrap_or((0, 0));
        let rel_x = (x - mon_x).max(0);
        let rel_y = (y - mon_y).max(0);
        return Some(format!("{}@{},{},{},{}", mon_name, rel_x, rel_y, w, h));
    }

    if let Some((first, second)) = line.split_once(char::is_whitespace) {
        if first.contains(',') {
            let (x, y, w, h) = parse_xy_wh(line)?;
            let mon_name = outputs.first()?.name.as_str();
            return Some(format!("{}@{},{},{},{}", mon_name, x, y, w, h));
        }
        let mon_name = first.trim();
        let (x, y, w, h) = parse_xy_wh(second.trim())?;
        if mon_name.is_empty() {
            return None;
        }
        return Some(format!("{}@{},{},{},{}", mon_name, x.max(0), y.max(0), w, h));
    }

    None
}

fn parse_xy_wh(s: &str) -> Option<(i32, i32, u32, u32)> {
    let mut parts = s.split_whitespace();
    let xy = parts.next()?;
    let wh = parts.next()?;
    let (xs, ys) = xy.split_once(',')?;
    let (ws, hs) = wh.split_once('x')?;
    let x = xs.trim().parse::<i32>().ok()?;
    let y = ys.trim().parse::<i32>().ok()?;
    let w = ws.trim().parse::<u32>().ok()?;
    let h = hs.trim().parse::<u32>().ok()?;
    if w == 0 || h == 0 {
        return None;
    }
    Some((x, y, w, h))
}

fn shell_dir() -> PathBuf {
    if let Ok(cfg) = env::var("XDG_CONFIG_HOME") {
        if !cfg.trim().is_empty() {
            return PathBuf::from(cfg).join("quickshell/CripertoShell");
        }
    }
    let home = env::var("HOME").unwrap_or_else(|_| "/tmp".to_string());
    PathBuf::from(home).join(".config/quickshell/CripertoShell")
}

fn resolve_qs_slurp() -> Option<PathBuf> {
    let mut candidates = vec![shell_dir().join("scripts/cli/qs-slurp")];
    if let Ok(home) = env::var("HOME") {
        candidates.push(PathBuf::from(home).join(".local/bin/qs-slurp"));
    }
    candidates.push(PathBuf::from("/usr/local/bin/qs-slurp"));

    for c in candidates {
        if c.is_file() {
            return Some(c);
        }
    }

    if let Ok(path_env) = env::var("PATH") {
        for dir in env::split_paths(&path_env) {
            let cand = dir.join("qs-slurp");
            if cand.is_file() {
                return Some(cand);
            }
        }
    }
    None
}

fn invoke_qs_slurp(outputs: &[OutputEntry]) -> Option<String> {
    let qs_slurp = resolve_qs_slurp()?;
    let mut cmd = Command::new(qs_slurp);
    if !outputs.is_empty() {
        let mons: Vec<&str> = outputs.iter().map(|o| o.name.as_str()).collect();
        cmd.env("QS_SLURP_MONITORS", mons.join("\n"));
    }
    let output = cmd.output().ok()?;
    if !output.status.success() {
        return None;
    }
    let text = String::from_utf8_lossy(&output.stdout);
    parse_slurp_region(&text, outputs)
}

fn query_resident_picker(sock_path: &Path, payload_json: &str) -> Result<PickerResponse, ()> {
    let mut stream = UnixStream::connect(sock_path).map_err(|_| ())?;
    let _ = stream.set_write_timeout(Some(Duration::from_millis(500)));
    let _ = stream.set_read_timeout(None);

    let clean = payload_json.replace(['\r', '\n'], "");
    stream.write_all(clean.as_bytes()).map_err(|_| ())?;
    stream.write_all(b"\n").map_err(|_| ())?;
    stream.flush().map_err(|_| ())?;

    let mut reader = BufReader::new(stream);
    let mut line = String::new();
    let n = reader.read_line(&mut line).map_err(|_| ())?;
    if n == 0 {
        return Ok(PickerResponse {
            status: "cancel".to_string(),
            kind: String::new(),
            id: String::new(),
            remember: false,
        });
    }
    serde_json::from_str::<PickerResponse>(line.trim()).map_err(|_| ())
}

fn query_standalone_picker(payload_json: &str) -> Option<PickerResponse> {
    let rt = crate::utils::runtime_dir();
    let _ = fs::create_dir_all(&rt);
    let nonce = std::time::SystemTime::now()
        .duration_since(std::time::UNIX_EPOCH)
        .map(|d| d.as_nanos())
        .unwrap_or(0);
    let tmp_path = rt.join(format!("qs-sp-payload-{}-{}.json", process::id(), nonce));
    {
        let mut f = OpenOptions::new()
            .write(true)
            .create_new(true)
            .mode(0o600)
            .open(&tmp_path)
            .ok()?;
        f.write_all(payload_json.as_bytes()).ok()?;
        f.flush().ok()?;
    }

    let qml_entry = shell_dir().join("modules/sharepicker/shell.qml");
    let cfg_root = shell_dir()
        .parent()
        .map(|p| p.to_path_buf())
        .unwrap_or_else(|| PathBuf::from("/tmp"));
    let cfg_parent = cfg_root
        .parent()
        .map(|p| p.to_path_buf())
        .unwrap_or_else(|| PathBuf::from("/tmp"));
    let import_path = format!("{}:{}", cfg_root.display(), cfg_parent.display());

    let output = Command::new("qs")
        .arg("-p")
        .arg(qml_entry)
        .env_remove("QS_CONFIG_NAME")
        .env("NO_COLOR", "1")
        .env("QML_IMPORT_PATH", import_path)
        .env("QS_SHARE_PICKER_PAYLOAD_FILE", &tmp_path)
        .output()
        .ok();

    let _ = fs::remove_file(&tmp_path);

    let output = output?;
    let stdout = String::from_utf8_lossy(&output.stdout);
    for line in stdout.lines() {
        if let Some(json_str) = line.strip_prefix("SELECTION_JSON:") {
            if let Ok(resp) = serde_json::from_str::<PickerResponse>(json_str.trim()) {
                return Some(resp);
            }
        }
    }
    None
}

fn clear_screencast_tokens() -> Result<usize, String> {
    let conn = Connection::session().map_err(|e| format!("dbus session: {}", e))?;
    let proxy = zbus::blocking::Proxy::new(
        &conn,
        "org.freedesktop.impl.portal.PermissionStore",
        "/org/freedesktop/impl/portal/PermissionStore",
        "org.freedesktop.impl.portal.PermissionStore",
    )
    .map_err(|e| format!("permission store proxy: {}", e))?;

    let ids: Vec<String> = proxy
        .call("List", &("screencast",))
        .map_err(|e| format!("PermissionStore.List: {}", e))?;

    let mut cleared = 0usize;
    for id in ids {
        if proxy.call::<_, _, ()>("Delete", &("screencast", id.as_str())).is_ok() {
            cleared += 1;
        }
    }
    Ok(cleared)
}

pub fn run(args: &[String]) {
    if args.iter().any(|a| a == "--clear-tokens") {
        match clear_screencast_tokens() {
            Ok(n) => {
                println!("{{\"cleared\":{}}}", n);
                process::exit(0);
            }
            Err(e) => {
                eprintln!("share-picker --clear-tokens: {}", e);
                process::exit(1);
            }
        }
    }

    let allow_token = args.iter().any(|a| a == "--allow-token");

    let outputs = env::var("XDPH_OUTPUT_SHARING_LIST")
        .map(|s| parse_outputs(&s))
        .unwrap_or_default();
    let windows = env::var("XDPH_WINDOW_SHARING_LIST")
        .map(|s| parse_windows(&s))
        .unwrap_or_default();
    let ws_v3 = env::var("XDPH_WORKSPACE_SHARING_LIST_V3").ok();
    let ws_v2 = env::var("XDPH_WORKSPACE_SHARING_LIST_V2").ok();
    let ws_v1 = env::var("XDPH_WORKSPACE_SHARING_LIST").ok();
    let workspaces = parse_workspaces(ws_v3.as_deref(), ws_v2.as_deref(), ws_v1.as_deref());

    let payload = PickerPayload {
        allow_token,
        outputs: outputs.clone(),
        windows,
        workspaces,
    };

    let payload_json = match serde_json::to_string(&payload) {
        Ok(j) => j,
        Err(e) => {
            eprintln!("share-picker: error serializando payload: {}", e);
            process::exit(1);
        }
    };

    let sock_path = env::var("QS_SHARE_PICKER_SOCK")
        .map(PathBuf::from)
        .unwrap_or_else(|_| crate::utils::runtime_dir().join("qs-share-picker.sock"));

    loop {
        let resp = if sock_path.exists() {
            match query_resident_picker(&sock_path, &payload_json) {
                Ok(r) => Some(r),
                Err(_) => query_standalone_picker(&payload_json),
            }
        } else {
            query_standalone_picker(&payload_json)
        };

        let Some(resp) = resp else {
            process::exit(1);
        };

        match resp.status.as_str() {
            "select" => {
                if resp.kind.is_empty() || resp.id.is_empty() {
                    process::exit(1);
                }
                println!("{}", format_selection(resp.remember, &resp.kind, &resp.id));
                process::exit(0);
            }
            "region" => {
                // Esperar a que el PanelWindow del picker desmapee antes de que grim capture
                thread::sleep(Duration::from_millis(90));
                if let Some(region_spec) = invoke_qs_slurp(&outputs) {
                    println!(
                        "{}",
                        format_selection(resp.remember, "region", &region_spec)
                    );
                    process::exit(0);
                }
                // Si el usuario canceló qs-slurp con Esc, reabrir el picker (igual que hyprland-share-picker)
                continue;
            }
            _ => process::exit(1),
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn test_parse_outputs() {
        let raw = "8:HDMI-A-1:0:0:1680:1050;9:DP-1:1680:0:1920:1080;";
        let parsed = parse_outputs(raw);
        assert_eq!(parsed.len(), 2);
        assert_eq!(
            parsed[0],
            OutputEntry {
                id: "8".into(),
                name: "HDMI-A-1".into(),
                x: 0,
                y: 0,
                width: 1680,
                height: 1050
            }
        );
        assert_eq!(parsed[1].name, "DP-1");
        assert_eq!(parsed[1].x, 1680);
    }

    #[test]
    fn test_parse_windows_with_hex_address() {
        let raw = "3491023248[HC>]kitty[HT>]~/.config/quickshell[HE>]94730294519344[HA>]3491217840[HC>]org.gnome.Nautilus[HT>]Proyectos[HE>]94730295861504[HA>]";
        let parsed = parse_windows(raw);
        assert_eq!(parsed.len(), 2);
        assert_eq!(parsed[0].handle, "3491023248");
        assert_eq!(parsed[0].class, "kitty");
        assert_eq!(parsed[0].title, "~/.config/quickshell");
        assert_eq!(parsed[0].address, "0x56281d8de630");
        assert_eq!(parsed[1].handle, "3491217840");
        assert_eq!(parsed[1].class, "org.gnome.Nautilus");
    }

    #[test]
    fn test_parse_workspaces_v3_v2_v1() {
        let v3 = "1[HN>]1:1[HM>]1:8:HDMI-A-1[HE>]2[HN>]1:2[HM>]1:8:HDMI-A-1[HE>]";
        let parsed = parse_workspaces(Some(v3), None, None);
        assert_eq!(parsed.len(), 2);
        assert_eq!(parsed[0].id, "1");
        assert_eq!(parsed[0].name, "1");
        assert_eq!(parsed[0].output_id, "8");
        assert_eq!(parsed[0].output_name, "HDMI-A-1");
        assert_eq!(parsed[0].kind, "workspace-id");

        let v2 = "1:10:special:magic;1:2:2;";
        let parsed_v2 = parse_workspaces(None, Some(v2), None);
        assert_eq!(parsed_v2.len(), 2);
        assert_eq!(parsed_v2[0].id, "10");
        assert_eq!(parsed_v2[0].name, "special:magic");

        let v1 = "1[HN>]2[HN>]";
        let parsed_v1 = parse_workspaces(None, None, Some(v1));
        assert_eq!(parsed_v1.len(), 2);
        assert_eq!(parsed_v1[0].kind, "workspace");
    }

    #[test]
    fn test_format_selection() {
        assert_eq!(
            format_selection(false, "screen", "HDMI-A-1"),
            "[SELECTION]/screen:HDMI-A-1"
        );
        assert_eq!(
            format_selection(true, "window", "3491023248"),
            "[SELECTION]r/window:3491023248"
        );
        assert_eq!(
            format_selection(true, "workspace-id", "1"),
            "[SELECTION]r/workspace-id:1"
        );
    }

    #[test]
    fn test_parse_slurp_region_drag_and_win() {
        let outputs = parse_outputs("8:HDMI-A-1:0:0:1680:1050;9:DP-1:1680:0:1920:1080;");
        assert_eq!(
            parse_slurp_region("DP-1 120,240 800x600", &outputs),
            Some("DP-1@120,240,800,600".to_string())
        );
        assert_eq!(
            parse_slurp_region("WIN:DP-1 1780,100 640x480", &outputs),
            Some("DP-1@100,100,640,480".to_string())
        );
        assert_eq!(parse_slurp_region("CANCEL", &outputs), None);
        assert_eq!(parse_slurp_region("", &outputs), None);
    }
}
