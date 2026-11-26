use std::env;
use std::fs;
use std::io::{BufRead, BufReader, Write};
use std::os::unix::net::UnixStream;
use std::os::unix::process::CommandExt;
use std::path::{Path, PathBuf};
use std::process::{self, Command};
use std::time::Duration;

use serde_json::{Map, Value};

use crate::utils;

enum Action {
    Open,
    Close,
    Status,
}

fn runtime_dir() -> PathBuf {
    if let Ok(v) = env::var("XDG_RUNTIME_DIR") {
        let trimmed = v.trim();
        if !trimmed.is_empty() {
            return PathBuf::from(trimmed);
        }
    }
    PathBuf::from("/dev/shm")
}

fn socket_path() -> PathBuf {
    runtime_dir().join("qs-custom-launcher.sock")
}

fn lock_path() -> PathBuf {
    runtime_dir().join("qs-custom-launcher.lock")
}

fn find_standalone_qml() -> Option<PathBuf> {
    if let Some(cfg) = utils::xdg_config_home() {
        let candidate = cfg.join("quickshell/CripertoShell/modules/launcher/custom-launcher.qml");
        if candidate.is_file() {
            return Some(candidate);
        }
    }
    if let Ok(exe) = env::current_exe() {
        if let Ok(canon) = fs::canonicalize(&exe) {
            // .../CripertoShell/tools/qs-helper/target/release/qs-helper or .../CripertoShell/bin/qs-helper
            for anc in canon.ancestors() {
                let candidate = anc.join("modules/launcher/custom-launcher.qml");
                if candidate.is_file() {
                    return Some(candidate);
                }
            }
        }
    }
    None
}

fn build_qml_import_path(qml_path: &Path) -> String {
    let mut parts: Vec<String> = Vec::new();
    // qml_path = <shell_parent>/CripertoShell/modules/launcher/custom-launcher.qml
    if let Some(shell_root) = qml_path.parent().and_then(|p| p.parent()).and_then(|p| p.parent()) {
        if let Some(quickshell_dir) = shell_root.parent() {
            parts.push(quickshell_dir.to_string_lossy().into_owned());
            if let Some(cfg_dir) = quickshell_dir.parent() {
                parts.push(cfg_dir.to_string_lossy().into_owned());
            }
        }
    }
    if let Ok(existing) = env::var("QML_IMPORT_PATH") {
        for entry in existing.split(':').filter(|s| !s.is_empty()) {
            if !parts.iter().any(|p| p == entry) {
                parts.push(entry.to_string());
            }
        }
    }
    parts.join(":")
}

fn send_socket_request(payload: &str, read_timeout: Option<Duration>) -> Option<String> {
    let mut stream = UnixStream::connect(socket_path()).ok()?;
    let _ = stream.set_write_timeout(Some(Duration::from_millis(500)));
    let _ = stream.set_read_timeout(read_timeout);

    let clean = payload.replace(['\r', '\n'], "");
    if stream.write_all(clean.as_bytes()).is_err()
        || stream.write_all(b"\n").is_err()
        || stream.flush().is_err()
    {
        return None;
    }

    let mut reader = BufReader::new(stream);
    let mut line = String::new();
    match reader.read_line(&mut line) {
        Ok(0) => Some(String::new()),
        Ok(_) => Some(line.trim_end_matches(['\r', '\n']).to_string()),
        Err(_) => None,
    }
}

fn exec_standalone(data: &Map<String, Value>) -> ! {
    let Some(qml_path) = find_standalone_qml() else {
        eprintln!("Error: no se encontró modules/launcher/custom-launcher.qml para fallback standalone");
        process::exit(1);
    };

    let mut cmd = Command::new("qs");
    cmd.env_remove("QS_CONFIG_NAME");
    let import_path = build_qml_import_path(&qml_path);
    if !import_path.is_empty() {
        cmd.env("QML_IMPORT_PATH", import_path);
    }

    for (k, v) in data {
        match v {
            Value::String(s) => {
                cmd.env(k, s);
            }
            Value::Bool(b) => {
                cmd.env(k, if *b { "1" } else { "0" });
            }
            Value::Number(n) => {
                cmd.env(k, n.to_string());
            }
            _ => {}
        }
    }

    cmd.arg("-p").arg(&qml_path);
    let err = cmd.exec();
    eprintln!("Error ejecutando fallback qs -p {}: {}", qml_path.display(), err);
    process::exit(1);
}

fn handle_close() -> ! {
    let _ = fs::remove_file(lock_path());
    if send_socket_request(
        "{\"_action\":\"close\"}",
        Some(Duration::from_millis(500)),
    )
    .is_none()
    {
        let cfg_name = env::var("QS_CONFIG_NAME")
            .ok()
            .map(|s| s.trim().to_string())
            .filter(|s| !s.is_empty())
            .unwrap_or_else(|| "CripertoShell".to_string());
        let _ = Command::new("qs")
            .args(["-c", &cfg_name, "ipc", "call", "customLauncher", "close"])
            .output();
    }
    process::exit(0);
}

fn handle_status() -> ! {
    if let Some(resp) = send_socket_request(
        "{\"_action\":\"status\"}",
        Some(Duration::from_millis(500)),
    ) {
        if resp == "ACTIVE" {
            println!("active");
            process::exit(0);
        }
        process::exit(1);
    }

    let cfg_name = env::var("QS_CONFIG_NAME")
        .ok()
        .map(|s| s.trim().to_string())
        .filter(|s| !s.is_empty())
        .unwrap_or_else(|| "CripertoShell".to_string());
    if let Ok(out) = Command::new("qs")
        .args(["-c", &cfg_name, "ipc", "call", "customLauncher", "isActive"])
        .output()
    {
        if out.status.success() {
            let s = String::from_utf8_lossy(&out.stdout);
            if s.trim() == "true" {
                println!("active");
                process::exit(0);
            }
            process::exit(1);
        }
    }

    if let Ok(pid_raw) = fs::read_to_string(lock_path()) {
        let pid = pid_raw.trim();
        if !pid.is_empty() && Path::new("/proc").join(pid).exists() {
            println!("active");
            process::exit(0);
        }
    }
    process::exit(1);
}

pub fn run(args: &[String]) {
    let mut action = Action::Open;
    let mut wait = false;
    let mut force_standalone = false;
    let mut extra_json: Option<String> = None;

    let mut i = 0;
    while i < args.len() {
        match args[i].as_str() {
            "--close" => action = Action::Close,
            "--status" => action = Action::Status,
            "--wait" => wait = true,
            "--standalone" => force_standalone = true,
            "--json" => {
                i += 1;
                if i >= args.len() {
                    eprintln!("Error: --json requiere un argumento JSON");
                    process::exit(1);
                }
                extra_json = Some(args[i].clone());
            }
            "-h" | "--help" => {
                println!("Uso: qs-helper custom-launcher [--close | --status | --wait | --standalone | --json <json>]");
                process::exit(0);
            }
            other => {
                eprintln!("Error: opción desconocida '{}'", other);
                process::exit(1);
            }
        }
        i += 1;
    }

    match action {
        Action::Close => handle_close(),
        Action::Status => handle_status(),
        Action::Open => {}
    }

    let mut data: Map<String, Value> = if let Some(raw) = extra_json {
        match serde_json::from_str::<Value>(&raw) {
            Ok(Value::Object(m)) => m,
            Ok(_) => {
                eprintln!("Error: --json debe ser un objeto JSON");
                process::exit(1);
            }
            Err(e) => {
                eprintln!("Error parseando --json: {}", e);
                process::exit(1);
            }
        }
    } else {
        Map::new()
    };

    for (k, v) in env::vars() {
        if k.starts_with("CUSTOM_") && !data.contains_key(&k) {
            data.insert(k, Value::String(v));
        }
    }

    if !data.contains_key("CUSTOM_CWD") {
        if let Ok(cwd) = env::current_dir() {
            data.insert(
                "CUSTOM_CWD".to_string(),
                Value::String(cwd.to_string_lossy().into_owned()),
            );
        }
    }

    if !force_standalone {
        let mut envelope = Map::new();
        envelope.insert("_action".to_string(), Value::String("open".to_string()));
        envelope.insert("_wait".to_string(), Value::Bool(wait));
        envelope.insert("data".to_string(), Value::Object(data.clone()));
        let payload = serde_json::to_string(&envelope).unwrap_or_else(|_| "{}".to_string());

        let timeout = if wait {
            None
        } else {
            Some(Duration::from_millis(800))
        };

        if let Some(resp) = send_socket_request(&payload, timeout) {
            if resp == "OK" || resp == "DONE" || (wait && resp.is_empty()) {
                process::exit(0);
            }
        }

        // Respaldo residente por IPC estándar si el socket UNIX aún no está armado (ej. justo tras reload)
        if !wait {
            let cfg_name = env::var("QS_CONFIG_NAME")
                .ok()
                .map(|s| s.trim().to_string())
                .filter(|s| !s.is_empty())
                .unwrap_or_else(|| "CripertoShell".to_string());
            let data_json = serde_json::to_string(&data).unwrap_or_else(|_| "{}".to_string());
            if let Ok(out) = Command::new("qs")
                .args(["-c", &cfg_name, "ipc", "call", "customLauncher", "open", &data_json])
                .output()
            {
                if out.status.success() {
                    process::exit(0);
                }
            }
        }
    }

    exec_standalone(&data);
}
