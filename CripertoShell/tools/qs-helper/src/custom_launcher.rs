use std::env;
use std::fs::{self, OpenOptions};
use std::io::{self, BufRead, BufReader, IsTerminal, Read, Write};
use std::os::unix::fs::OpenOptionsExt;
use std::os::unix::net::UnixStream;
use std::os::unix::process::CommandExt;
use std::path::{Path, PathBuf};
use std::process::{self, Command};
use std::sync::atomic::{AtomicU64, Ordering};
use std::time::{Duration, SystemTime, UNIX_EPOCH};

use serde_json::{Map, Value};

use crate::utils;

const MAX_STDIN_BYTES: usize = 16 * 1024 * 1024;
const INLINE_STDIN_MAX_BYTES: usize = 32 * 1024;

static STDIN_TMP_SEQ: AtomicU64 = AtomicU64::new(0);

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
enum Action {
    Open,
    Close,
    Status,
    Reload,
}

#[derive(Debug, Clone, PartialEq, Eq)]
struct CliOptions {
    action: Action,
    wait: bool,
    print_output: bool,
    dmenu: bool,
    force_standalone: bool,
    extra_json: Option<String>,
    show_help: bool,
}

impl Default for CliOptions {
    fn default() -> Self {
        Self {
            action: Action::Open,
            wait: false,
            print_output: false,
            dmenu: false,
            force_standalone: false,
            extra_json: None,
            show_help: false,
        }
    }
}

#[derive(Debug, Clone, PartialEq, Eq)]
enum StdinMode<'a> {
    Empty,
    Inline(&'a str),
    TempFile,
}

#[derive(Debug, Clone, PartialEq, Eq)]
struct StdinPrepareOutcome {
    created_temp_file: Option<PathBuf>,
    had_non_empty_stdin: bool,
}

#[derive(Debug, Clone, PartialEq, Eq)]
struct SocketOutcome {
    exit_code: i32,
    stdout_output: Option<String>,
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

fn resolve_cfg_name() -> String {
    env::var("QS_CONFIG_NAME")
        .ok()
        .map(|s| s.trim().to_string())
        .filter(|s| !s.is_empty())
        .unwrap_or_else(|| "CripertoShell".to_string())
}

fn cleanup_temp_file(path: &Option<PathBuf>) {
    if let Some(p) = path {
        let _ = fs::remove_file(p);
    }
}

fn is_valid_custom_key(key: &str) -> bool {
    let Some(suffix) = key.strip_prefix("CUSTOM_") else {
        return false;
    };
    !suffix.is_empty()
        && suffix
            .bytes()
            .all(|b| b.is_ascii_alphanumeric() || b == b'_')
}

fn has_non_empty_str(data: &Map<String, Value>, key: &str) -> bool {
    match data.get(key) {
        Some(Value::String(s)) => !s.trim().is_empty(),
        _ => false,
    }
}

fn should_read_stdin(stdin_is_terminal: bool, dmenu: bool, data: &Map<String, Value>) -> bool {
    if stdin_is_terminal {
        return false;
    }
    if data.contains_key("_stdinData")
        || data.contains_key("_stdinFile")
        || has_non_empty_str(data, "CUSTOM_STDIN_FILE")
    {
        return false;
    }
    if !dmenu
        && data
            .get("CUSTOM_FORMAT")
            .and_then(|v| v.as_str())
            .map(|s| s.trim_start().starts_with('f'))
            .unwrap_or(false)
    {
        return false;
    }
    if dmenu {
        return true;
    }
    !has_non_empty_str(data, "CUSTOM_LIST_CMD")
        && !has_non_empty_str(data, "CUSTOM_EXEC_SEARCH_CMD")
}

fn classify_stdin_bytes(bytes: &[u8]) -> StdinMode<'_> {
    if bytes.is_empty() {
        return StdinMode::Empty;
    }
    if bytes.len() <= INLINE_STDIN_MAX_BYTES && !bytes.contains(&0) {
        if let Ok(s) = std::str::from_utf8(bytes) {
            return StdinMode::Inline(s);
        }
    }
    StdinMode::TempFile
}

fn read_stdin_capped<R: Read>(reader: R, max_bytes: usize) -> io::Result<Vec<u8>> {
    let mut buf = Vec::new();
    let limit = (max_bytes as u64).saturating_add(1);
    reader.take(limit).read_to_end(&mut buf)?;
    if buf.len() > max_bytes {
        buf.truncate(max_bytes);
        eprintln!(
            "Aviso: entrada estándar truncada a {} MiB",
            max_bytes / (1024 * 1024)
        );
    }
    Ok(buf)
}

fn write_stdin_temp_file_in(dir: &Path, bytes: &[u8]) -> Result<PathBuf, String> {
    fs::create_dir_all(dir).map_err(|e| format!("mkdir {}: {}", dir.display(), e))?;
    let base_ts = SystemTime::now()
        .duration_since(UNIX_EPOCH)
        .map(|d| d.as_nanos())
        .unwrap_or(0);
    let seq = STDIN_TMP_SEQ.fetch_add(1, Ordering::Relaxed) as u128;
    let timestamp = base_ts.saturating_add(seq);
    let pid = process::id();

    let part_path = dir.join(format!("qs-cl-stdin-{}-{}.tmp.part", pid, timestamp));
    let final_path = dir.join(format!("qs-cl-stdin-{}-{}.tmp", pid, timestamp));

    let write_res: Result<(), String> = (|| {
        let mut file = OpenOptions::new()
            .write(true)
            .create_new(true)
            .mode(0o600)
            .open(&part_path)
            .map_err(|e| format!("create {}: {}", part_path.display(), e))?;
        file.write_all(bytes)
            .map_err(|e| format!("write {}: {}", part_path.display(), e))?;
        file.flush()
            .map_err(|e| format!("flush {}: {}", part_path.display(), e))?;
        drop(file);
        fs::rename(&part_path, &final_path)
            .map_err(|e| format!("rename {}: {}", final_path.display(), e))?;
        Ok(())
    })();

    if let Err(err) = write_res {
        let _ = fs::remove_file(&part_path);
        return Err(err);
    }

    Ok(final_path)
}

fn apply_stdin_bytes_to_data(
    bytes: &[u8],
    dmenu: bool,
    data: &mut Map<String, Value>,
    temp_dir: &Path,
) -> Result<StdinPrepareOutcome, String> {
    match classify_stdin_bytes(bytes) {
        StdinMode::Empty => Ok(StdinPrepareOutcome {
            created_temp_file: None,
            had_non_empty_stdin: false,
        }),
        StdinMode::Inline(text) => {
            if dmenu {
                data.remove("CUSTOM_LIST_CMD");
                data.remove("CUSTOM_EXEC_SEARCH_CMD");
            }
            data.insert("_stdinData".to_string(), Value::String(text.to_string()));
            Ok(StdinPrepareOutcome {
                created_temp_file: None,
                had_non_empty_stdin: true,
            })
        }
        StdinMode::TempFile => {
            let tmp_path = write_stdin_temp_file_in(temp_dir, bytes)?;
            if dmenu {
                data.remove("CUSTOM_LIST_CMD");
                data.remove("CUSTOM_EXEC_SEARCH_CMD");
            }
            data.insert(
                "_stdinFile".to_string(),
                Value::String(tmp_path.to_string_lossy().into_owned()),
            );
            Ok(StdinPrepareOutcome {
                created_temp_file: Some(tmp_path),
                had_non_empty_stdin: true,
            })
        }
    }
}

fn parse_args(args: &[String]) -> Result<CliOptions, String> {
    let mut opts = CliOptions::default();
    let mut i = 0;
    while i < args.len() {
        match args[i].as_str() {
            "--close" => opts.action = Action::Close,
            "--status" => opts.action = Action::Status,
            "--reload" => opts.action = Action::Reload,
            "--wait" => opts.wait = true,
            "--print" => {
                opts.print_output = true;
                opts.wait = true;
            }
            "--dmenu" => {
                opts.dmenu = true;
                opts.wait = true;
                opts.print_output = true;
            }
            "--standalone" => opts.force_standalone = true,
            "--json" => {
                i += 1;
                if i >= args.len() {
                    return Err("Error: --json requiere un argumento JSON".to_string());
                }
                opts.extra_json = Some(args[i].clone());
            }
            "-h" | "--help" => {
                opts.show_help = true;
                return Ok(opts);
            }
            other => {
                return Err(format!("Error: opción desconocida '{}'", other));
            }
        }
        i += 1;
    }
    Ok(opts)
}

fn parse_socket_response(resp: &str, wait: bool, print_output: bool) -> Option<SocketOutcome> {
    let trimmed = resp.trim();
    if let Ok(Value::Object(map)) = serde_json::from_str::<Value>(trimmed) {
        let status = map.get("status").and_then(|v| v.as_str()).unwrap_or("");
        let default_code = match status {
            "cancelled" | "error" => 1,
            _ => 0,
        };
        let exit_code = map
            .get("code")
            .and_then(|v| v.as_i64())
            .and_then(|c| i32::try_from(c).ok())
            .unwrap_or(default_code);

        let should_print = print_output
            && status != "cancelled"
            && (status == "selected"
                || status == "custom_key"
                || exit_code == 0
                || (10..=18).contains(&exit_code));

        let stdout_output = if should_print {
            map.get("output")
                .and_then(|v| v.as_str())
                .map(|s| s.to_string())
        } else {
            None
        };

        return Some(SocketOutcome {
            exit_code,
            stdout_output,
        });
    }

    if trimmed == "OK" || trimmed == "DONE" {
        return Some(SocketOutcome {
            exit_code: 0,
            stdout_output: None,
        });
    }

    if wait && trimmed.is_empty() {
        return Some(SocketOutcome {
            exit_code: 1,
            stdout_output: None,
        });
    }

    None
}

fn print_help() {
    println!("Uso: qs-helper custom-launcher [OPCIONES]");
    println!("\nOpciones:");
    println!("  --dmenu               Modo dmenu (espera selección, imprime a stdout y lee stdin si es pipe)");
    println!("  --print               Imprime la selección recibida a stdout (incluso con CUSTOM_EXEC_CMD)");
    println!("  --wait                Espera a que el usuario seleccione o cancele");
    println!("  --reload              Recarga la lista del CustomLauncher activo");
    println!("  --close               Cierra el CustomLauncher activo");
    println!("  --status              Consulta si el CustomLauncher está activo");
    println!("  --standalone          Fuerza ejecución aislada (qs -p custom-launcher.qml)");
    println!("  --json <json>         Inyecta o sobreescribe claves CUSTOM_* en formato JSON");
    println!("  -h, --help            Muestra esta ayuda");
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

fn exec_standalone(data: &Map<String, Value>, mut created_temp_file: Option<PathBuf>) -> ! {
    let Some(qml_path) = find_standalone_qml() else {
        cleanup_temp_file(&created_temp_file);
        eprintln!("Error: no se encontró modules/launcher/custom-launcher.qml para fallback standalone");
        process::exit(1);
    };

    let mut cmd = Command::new("qs");
    cmd.env_remove("QS_CONFIG_NAME");
    cmd.env_remove("CUSTOM_STDIN_FILE");
    cmd.env_remove("CUSTOM_PRINT");

    let import_path = build_qml_import_path(&qml_path);
    if !import_path.is_empty() {
        cmd.env("QML_IMPORT_PATH", import_path);
    }

    if let Some(Value::String(path)) = data.get("_stdinFile") {
        cmd.env("CUSTOM_STDIN_FILE", path);
    } else if let Some(Value::String(inline_data)) = data.get("_stdinData") {
        match write_stdin_temp_file_in(&runtime_dir(), inline_data.as_bytes()) {
            Ok(tmp_path) => {
                cmd.env("CUSTOM_STDIN_FILE", &tmp_path);
                created_temp_file = Some(tmp_path);
            }
            Err(err) => {
                cleanup_temp_file(&created_temp_file);
                eprintln!("Error creando archivo temporal para stdin standalone: {}", err);
                process::exit(1);
            }
        }
    }

    if data.get("_print").and_then(|v| v.as_bool()) == Some(true) {
        cmd.env("CUSTOM_PRINT", "1");
    }

    for (k, v) in data {
        if k == "_stdinData" || k == "_stdinFile" || k == "_print" {
            continue;
        }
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

    if created_temp_file.is_some() {
        match cmd.status() {
            Ok(status) => {
                cleanup_temp_file(&created_temp_file);
                process::exit(status.code().unwrap_or(1));
            }
            Err(err) => {
                cleanup_temp_file(&created_temp_file);
                eprintln!("Error ejecutando fallback qs -p {}: {}", qml_path.display(), err);
                process::exit(1);
            }
        }
    } else {
        let err = cmd.exec();
        eprintln!("Error ejecutando fallback qs -p {}: {}", qml_path.display(), err);
        process::exit(1);
    }
}

fn handle_close() -> ! {
    let _ = fs::remove_file(lock_path());
    if send_socket_request(
        "{\"_action\":\"close\"}",
        Some(Duration::from_millis(500)),
    )
    .is_none()
    {
        let cfg_name = resolve_cfg_name();
        let _ = Command::new("qs")
            .args(["-c", &cfg_name, "ipc", "call", "customLauncher", "close"])
            .output();
    }
    process::exit(0);
}

fn handle_reload() -> ! {
    if send_socket_request(
        "{\"_action\":\"reload\"}",
        Some(Duration::from_millis(500)),
    )
    .is_none()
    {
        let cfg_name = resolve_cfg_name();
        let _ = Command::new("qs")
            .args(["-c", &cfg_name, "ipc", "call", "customLauncher", "reloadList"])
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

    let cfg_name = resolve_cfg_name();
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
    let opts = match parse_args(args) {
        Ok(o) => o,
        Err(msg) => {
            eprintln!("{}", msg);
            process::exit(1);
        }
    };

    if opts.show_help {
        print_help();
        process::exit(0);
    }

    match opts.action {
        Action::Close => handle_close(),
        Action::Status => handle_status(),
        Action::Reload => handle_reload(),
        Action::Open => {}
    }

    let mut wait = opts.wait;
    let mut print_output = opts.print_output;

    let mut data: Map<String, Value> = if let Some(raw) = opts.extra_json {
        match serde_json::from_str::<Value>(&raw) {
            Ok(Value::Object(m)) => m
                .into_iter()
                .filter(|(k, _)| {
                    is_valid_custom_key(k)
                        && k != "CUSTOM_STDIN_FILE"
                        && k != "CUSTOM_PRINT"
                })
                .collect(),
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
        if is_valid_custom_key(&k)
            && k != "CUSTOM_STDIN_FILE"
            && k != "CUSTOM_PRINT"
            && !data.contains_key(&k)
        {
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

    let mut created_temp_file: Option<PathBuf> = None;
    let stdin_is_terminal = io::stdin().is_terminal();
    if should_read_stdin(stdin_is_terminal, opts.dmenu, &data) {
        let bytes = match read_stdin_capped(io::stdin().lock(), MAX_STDIN_BYTES) {
            Ok(b) => b,
            Err(e) => {
                eprintln!("Error leyendo stdin: {}", e);
                process::exit(1);
            }
        };

        match apply_stdin_bytes_to_data(&bytes, opts.dmenu, &mut data, &runtime_dir()) {
            Ok(outcome) => {
                created_temp_file = outcome.created_temp_file;
                if outcome.had_non_empty_stdin && !has_non_empty_str(&data, "CUSTOM_EXEC_CMD") {
                    wait = true;
                    print_output = true;
                }
            }
            Err(e) => {
                eprintln!("Error preparando entrada desde stdin: {}", e);
                process::exit(1);
            }
        }
    }

    if data.get("_print").and_then(|v| v.as_bool()) == Some(true) {
        wait = true;
        print_output = true;
    }
    if print_output {
        data.insert("_print".to_string(), Value::Bool(true));
    }

    if !opts.force_standalone {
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
            if let Some(outcome) = parse_socket_response(&resp, wait, print_output) {
                if wait {
                    cleanup_temp_file(&created_temp_file);
                }
                if let Some(out) = outcome.stdout_output {
                    println!("{}", out);
                }
                process::exit(outcome.exit_code);
            }
        }

        // Respaldo residente por IPC estándar si el socket UNIX aún no está armado (ej. justo tras reload)
        if !wait {
            let cfg_name = resolve_cfg_name();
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

    exec_standalone(&data, created_temp_file);
}

#[cfg(test)]
mod tests {
    use super::*;

    fn svec(items: &[&str]) -> Vec<String> {
        items.iter().map(|s| s.to_string()).collect()
    }

    #[test]
    fn test_parse_args_flags() {
        let def = parse_args(&svec(&[])).unwrap();
        assert_eq!(def.action, Action::Open);
        assert!(!def.wait);
        assert!(!def.print_output);
        assert!(!def.dmenu);
        assert!(!def.force_standalone);
        assert!(!def.show_help);

        let dmenu = parse_args(&svec(&["--dmenu"])).unwrap();
        assert_eq!(dmenu.action, Action::Open);
        assert!(dmenu.dmenu);
        assert!(dmenu.wait);
        assert!(dmenu.print_output);

        let print = parse_args(&svec(&["--print"])).unwrap();
        assert_eq!(print.action, Action::Open);
        assert!(print.print_output);
        assert!(print.wait);
        assert!(!print.dmenu);

        let reload = parse_args(&svec(&["--reload"])).unwrap();
        assert_eq!(reload.action, Action::Reload);

        let close = parse_args(&svec(&["--close"])).unwrap();
        assert_eq!(close.action, Action::Close);

        let status = parse_args(&svec(&["--status"])).unwrap();
        assert_eq!(status.action, Action::Status);

        let combo = parse_args(&svec(&[
            "--standalone",
            "--wait",
            "--json",
            "{\"CUSTOM_LINES\":5}",
        ]))
        .unwrap();
        assert!(combo.force_standalone);
        assert!(combo.wait);
        assert_eq!(combo.extra_json.as_deref(), Some("{\"CUSTOM_LINES\":5}"));

        let help = parse_args(&svec(&["--help"])).unwrap();
        assert!(help.show_help);

        assert!(parse_args(&svec(&["--json"])).is_err());
        assert!(parse_args(&svec(&["--unknown-flag"])).is_err());
    }

    #[test]
    fn test_parse_socket_response_structured_and_legacy() {
        let sel_print = parse_socket_response(
            r#"{"status":"selected","output":"Firefox","code":0}"#,
            true,
            true,
        )
        .unwrap();
        assert_eq!(sel_print.exit_code, 0);
        assert_eq!(sel_print.stdout_output.as_deref(), Some("Firefox"));

        let sel_no_print = parse_socket_response(
            r#"{"status":"selected","output":"Firefox","code":0}"#,
            true,
            false,
        )
        .unwrap();
        assert_eq!(sel_no_print.exit_code, 0);
        assert_eq!(sel_no_print.stdout_output, None);

        let sel_default_code =
            parse_socket_response(r#"{"status":"selected","output":"item"}"#, true, true).unwrap();
        assert_eq!(sel_default_code.exit_code, 0);
        assert_eq!(sel_default_code.stdout_output.as_deref(), Some("item"));

        let cancelled = parse_socket_response(
            r#"{"status":"cancelled","output":"ignored","code":1}"#,
            true,
            true,
        )
        .unwrap();
        assert_eq!(cancelled.exit_code, 1);
        assert_eq!(cancelled.stdout_output, None);

        let cancelled_default =
            parse_socket_response(r#"{"status":"cancelled"}"#, true, true).unwrap();
        assert_eq!(cancelled_default.exit_code, 1);
        assert_eq!(cancelled_default.stdout_output, None);

        let custom_key = parse_socket_response(
            r#"{"status":"custom_key","output":"alpha","code":12}"#,
            true,
            true,
        )
        .unwrap();
        assert_eq!(custom_key.exit_code, 12);
        assert_eq!(custom_key.stdout_output.as_deref(), Some("alpha"));

        let custom_key_no_print = parse_socket_response(
            r#"{"status":"custom_key","output":"alpha","code":10}"#,
            true,
            false,
        )
        .unwrap();
        assert_eq!(custom_key_no_print.exit_code, 10);
        assert_eq!(custom_key_no_print.stdout_output, None);

        let legacy_ok = parse_socket_response("OK", false, false).unwrap();
        assert_eq!(legacy_ok.exit_code, 0);
        assert_eq!(legacy_ok.stdout_output, None);

        let legacy_done = parse_socket_response("DONE", true, true).unwrap();
        assert_eq!(legacy_done.exit_code, 0);
        assert_eq!(legacy_done.stdout_output, None);

        let wait_empty = parse_socket_response("", true, true).unwrap();
        assert_eq!(wait_empty.exit_code, 1);
        assert_eq!(wait_empty.stdout_output, None);

        assert_eq!(parse_socket_response("", false, false), None);
        assert_eq!(parse_socket_response("ERR", true, true), None);
    }

    #[test]
    fn test_is_valid_custom_key_filters_injections() {
        assert!(is_valid_custom_key("CUSTOM_LINES"));
        assert!(is_valid_custom_key("CUSTOM_KEY_CUSTOM_1"));
        assert!(!is_valid_custom_key("CUSTOM_"));
        assert!(!is_valid_custom_key("LD_PRELOAD"));
        assert!(!is_valid_custom_key("_stdinFile"));
        assert!(!is_valid_custom_key("CUSTOM_BAD-KEY"));
    }

    #[test]
    fn test_should_read_stdin_logic() {
        let mut data = Map::new();
        assert!(!should_read_stdin(true, false, &data));
        assert!(!should_read_stdin(true, true, &data));
        assert!(should_read_stdin(false, false, &data));

        data.insert("CUSTOM_FORMAT".to_string(), Value::String("f".to_string()));
        assert!(!should_read_stdin(false, false, &data));
        assert!(should_read_stdin(false, true, &data));
        data.remove("CUSTOM_FORMAT");

        data.insert("CUSTOM_LIST_CMD".to_string(), Value::String("".to_string()));
        data.insert(
            "CUSTOM_EXEC_SEARCH_CMD".to_string(),
            Value::String("   ".to_string()),
        );
        assert!(should_read_stdin(false, false, &data));

        data.insert(
            "CUSTOM_LIST_CMD".to_string(),
            Value::String("ls -1".to_string()),
        );
        assert!(!should_read_stdin(false, false, &data));
        assert!(should_read_stdin(false, true, &data));

        data.remove("CUSTOM_LIST_CMD");
        data.insert(
            "CUSTOM_EXEC_SEARCH_CMD".to_string(),
            Value::String("rg \"$1\"".to_string()),
        );
        assert!(!should_read_stdin(false, false, &data));
        assert!(should_read_stdin(false, true, &data));

        data.insert(
            "_stdinData".to_string(),
            Value::String("preloaded\n".to_string()),
        );
        assert!(!should_read_stdin(false, true, &data));

        data.remove("_stdinData");
        data.insert(
            "_stdinFile".to_string(),
            Value::String("/tmp/existing".to_string()),
        );
        assert!(!should_read_stdin(false, true, &data));
    }

    #[test]
    fn test_classify_stdin_bytes_decisions() {
        assert_eq!(classify_stdin_bytes(b""), StdinMode::Empty);
        assert_eq!(
            classify_stdin_bytes(b"a\nb\nc\n"),
            StdinMode::Inline("a\nb\nc\n")
        );

        let exact_limit = vec![b'a'; INLINE_STDIN_MAX_BYTES];
        assert!(matches!(
            classify_stdin_bytes(&exact_limit),
            StdinMode::Inline(_)
        ));

        let over_limit = vec![b'a'; INLINE_STDIN_MAX_BYTES + 1];
        assert_eq!(classify_stdin_bytes(&over_limit), StdinMode::TempFile);

        assert_eq!(classify_stdin_bytes(b"a\0b\0c"), StdinMode::TempFile);
        assert_eq!(classify_stdin_bytes(&[0xff, 0xfe, b'x']), StdinMode::TempFile);
    }

    #[test]
    fn test_apply_stdin_bytes_to_data_inline_and_tempfile() {
        let tmp_dir = env::temp_dir().join(format!("qs-cl-test-{}", process::id()));

        let mut inline_data = Map::new();
        inline_data.insert(
            "CUSTOM_LIST_CMD".to_string(),
            Value::String("echo old".to_string()),
        );
        let inline_outcome =
            apply_stdin_bytes_to_data(b"one\ntwo\n", true, &mut inline_data, &tmp_dir).unwrap();
        assert_eq!(inline_outcome.created_temp_file, None);
        assert!(inline_outcome.had_non_empty_stdin);
        assert_eq!(
            inline_data.get("_stdinData").and_then(|v| v.as_str()),
            Some("one\ntwo\n")
        );
        assert!(!inline_data.contains_key("_stdinFile"));
        assert!(!inline_data.contains_key("CUSTOM_LIST_CMD"));

        let mut nul_data = Map::new();
        let nul_outcome =
            apply_stdin_bytes_to_data(b"item1\0item2\0", false, &mut nul_data, &tmp_dir).unwrap();
        let tmp_path = nul_outcome.created_temp_file.expect("temp file created");
        assert!(nul_outcome.had_non_empty_stdin);
        assert_eq!(
            nul_data.get("_stdinFile").and_then(|v| v.as_str()),
            Some(tmp_path.to_string_lossy().as_ref())
        );
        assert!(!nul_data.contains_key("_stdinData"));
        assert_eq!(fs::read(&tmp_path).unwrap(), b"item1\0item2\0");

        let _ = fs::remove_file(&tmp_path);
        let _ = fs::remove_dir_all(&tmp_dir);
    }

    #[test]
    fn test_read_stdin_capped() {
        let small = io::Cursor::new(b"hello".to_vec());
        assert_eq!(read_stdin_capped(small, 16).unwrap(), b"hello");

        let big = io::Cursor::new(vec![b'z'; 64]);
        assert_eq!(read_stdin_capped(big, 10).unwrap().len(), 10);
    }
}
