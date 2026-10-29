use std::collections::HashMap;
use std::process;
use std::time::Duration;
use zbus::blocking::Connection;
use zbus::zvariant::{ObjectPath, OwnedValue, Value};

pub fn run(args: &[String]) {
    let mut title = "Seleccionar archivo".to_string();
    let mut accept_label = "Elegir".to_string();
    let mut multiple = false;
    let mut directory = false;
    let mut save = false;
    let mut current_name: Option<String> = None;
    let mut filters: Vec<String> = Vec::new();

    let mut i = 0;
    while i < args.len() {
        let a = &args[i];
        if a == "--title" && i + 1 < args.len() {
            title = args[i + 1].clone();
            i += 2;
        } else if a == "--accept-label" && i + 1 < args.len() {
            accept_label = args[i + 1].clone();
            i += 2;
        } else if a == "--filter" && i + 1 < args.len() {
            filters.push(args[i + 1].clone());
            i += 2;
        } else if a == "--current-name" && i + 1 < args.len() {
            current_name = Some(args[i + 1].clone());
            i += 2;
        } else if a == "--multiple" {
            multiple = true;
            i += 1;
        } else if a == "--directory" {
            directory = true;
            i += 1;
        } else if a == "--save" {
            save = true;
            i += 1;
        } else if !a.starts_with("--") && i == 0 {
            // Legacy positional title
            title = a.clone();
            i += 1;
        } else {
            i += 1;
        }
    }

    if filters.is_empty() && !directory && !save {
        filters.push("Imágenes:*.png:*.jpg:*.jpeg:*.webp:*.bmp:*.gif:*.tiff:*.avif".to_string());
    }

    let conn = match Connection::session() {
        Ok(c) => c,
        Err(_) => return,
    };

    let token = format!("qs_{}_{}", process::id(), std::time::SystemTime::now().duration_since(std::time::UNIX_EPOCH).map(|d| d.as_millis()).unwrap_or(0));
    let unique_name = conn.unique_name().map(|n| n.as_str()).unwrap_or("");
    let sender_token = unique_name.trim_start_matches(':').replace('.', "_");
    let request_path = format!("/org/freedesktop/portal/desktop/request/{}/{}", sender_token, token);

    // Build options dictionary
    let mut options: HashMap<&str, Value> = HashMap::new();
    options.insert("handle_token", Value::from(token.as_str()));
    options.insert("accept_label", Value::from(accept_label.as_str()));
    if multiple {
        options.insert("multiple", Value::from(true));
    }
    if directory {
        options.insert("directory", Value::from(true));
    }
    if let Some(ref cname) = current_name {
        options.insert("current_name", Value::from(cname.as_str()));
    }

    // Build filters: a(sa(us))
    if !filters.is_empty() {
        let mut filter_tuples: Vec<Value> = Vec::new();
        for f in &filters {
            let parts: Vec<&str> = f.split(':').collect();
            let label = parts[0];
            let patterns: Vec<&str> = if parts.len() > 1 {
                parts[1..].to_vec()
            } else {
                vec!["*"]
            };

            let mut pattern_tuples: Vec<Value> = Vec::new();
            for pat in patterns {
                if !pat.is_empty() {
                    // (0u32, glob_string)
                    pattern_tuples.push(Value::from((0u32, pat)));
                }
            }

            if !pattern_tuples.is_empty() {
                filter_tuples.push(Value::from((label, pattern_tuples)));
            }
        }
        if !filter_tuples.is_empty() {
            options.insert("filters", Value::from(filter_tuples));
        }
    }

    let method = if directory {
        "OpenFile"
    } else if save {
        "SaveFile"
    } else {
        "OpenFile"
    };

    let parent_window = "";
    let call_args = (parent_window, title.as_str(), options);

    // Call portal
    let reply_msg = conn.call_method(
        Some("org.freedesktop.portal.Desktop"),
        "/org/freedesktop/portal/desktop",
        Some("org.freedesktop.portal.FileChooser"),
        method,
        &call_args,
    );

    let actual_path = match reply_msg {
        Ok(m) => m
            .body()
            .deserialize::<ObjectPath<'_>>()
            .map(|p| p.to_string())
            .unwrap_or(request_path),
        Err(_) => request_path,
    };

    // Listen for Response signal on actual_path
    let rule = format!(
        "type='signal',sender='org.freedesktop.portal.Desktop',interface='org.freedesktop.portal.Request',member='Response',path='{}'",
        actual_path
    );

    let _ = conn.call_method(
        Some("org.freedesktop.DBus"),
        "/org/freedesktop/DBus",
        Some("org.freedesktop.DBus"),
        "AddMatch",
        &(rule.as_str(),),
    );

    // Wait for signal with timeout
    let timeout = Duration::from_secs(300);
    let start = std::time::Instant::now();

    for msg in zbus::blocking::MessageIterator::from(&conn) {
        if start.elapsed() > timeout {
            break;
        }
        if let Ok(m) = msg {
            let header = m.header();
            if let Some(member) = header.member() {
                if member.as_str() == "Response" {
                    if let Some(path) = header.path() {
                        if path.as_str() == actual_path {
                            // Body: (uint32 response, dict results)
                            if let Ok((resp_code, results)) =
                                m.body().deserialize::<(u32, HashMap<String, OwnedValue>)>()
                            {
                                if resp_code == 0 {
                                    if let Some(uris_val) = results.get("uris") {
                                        if let Value::Array(arr) = &**uris_val {
                                            for v in arr.iter() {
                                                if let Value::Str(s) = v {
                                                    let uri = s.as_str();
                                                    let p = if let Some(rest) = uri.strip_prefix("file://") {
                                                        urlencoding_decode(rest)
                                                    } else {
                                                        uri.to_string()
                                                    };
                                                    println!("{}", p);
                                                }
                                            }
                                        }
                                    }
                                }
                                break;
                            }
                        }
                    }
                }
            }
        }
    }
}

fn urlencoding_decode(s: &str) -> String {
    let mut bytes = Vec::new();
    let in_bytes = s.as_bytes();
    let mut i = 0;
    while i < in_bytes.len() {
        if in_bytes[i] == b'%' && i + 2 < in_bytes.len() {
            if let Ok(b) = u8::from_str_radix(&s[i + 1..i + 3], 16) {
                bytes.push(b);
                i += 3;
                continue;
            }
        }
        bytes.push(in_bytes[i]);
        i += 1;
    }
    String::from_utf8_lossy(&bytes).to_string()
}
