use std::io::{BufRead, BufReader, Write};
use std::os::unix::net::UnixStream;
use std::process;
use std::time::Duration;

/// Connects to SlurpApplet's UNIX socket, sends a single-line request payload,
/// and prints the selected region (without the `SELECTION:` prefix) to stdout.
/// Exits with code 2 when the socket is unreachable so callers can fall back cleanly.
pub fn run(args: &[String]) {
    if args.is_empty() {
        eprintln!("Uso: qs-helper slurp-call <socket_path> [payload_json]");
        process::exit(1);
    }

    let sock_path = &args[0];
    let payload = args.get(1).map(|s| s.as_str()).unwrap_or("{}");

    let mut stream = match UnixStream::connect(sock_path) {
        Ok(s) => s,
        Err(_) => process::exit(2),
    };

    let _ = stream.set_write_timeout(Some(Duration::from_millis(500)));
    let _ = stream.set_read_timeout(None);

    let clean_payload = payload.replace(['\r', '\n'], "");
    if stream.write_all(clean_payload.as_bytes()).is_err()
        || stream.write_all(b"\n").is_err()
        || stream.flush().is_err()
    {
        process::exit(2);
    }

    let mut reader = BufReader::new(stream);
    let mut line = String::new();
    match reader.read_line(&mut line) {
        Ok(0) => process::exit(0),
        Ok(_) => {
            let trimmed = line.trim_end_matches(['\r', '\n']);
            if let Some(sel) = trimmed.strip_prefix("SELECTION:") {
                let sel_trimmed = sel.trim();
                if !sel_trimmed.is_empty() {
                    println!("{}", sel_trimmed);
                }
            }
            process::exit(0);
        }
        Err(_) => process::exit(0),
    }
}
