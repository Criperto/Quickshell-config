use regex::Regex;
use serde::Serialize;
use std::collections::HashSet;
use std::io::Read;
use std::process::{Command, Stdio};
use std::sync::OnceLock;
use std::time::{Duration, Instant};

fn battery_regex() -> &'static Regex {
    static RE: OnceLock<Regex> = OnceLock::new();
    RE.get_or_init(|| Regex::new(r"\((\d+)\)").unwrap())
}

#[derive(Serialize)]
struct BluetoothDevice {
    address: String,
    name: String,
    icon: String,
    connected: bool,
    paired: bool,
    battery: i32,
}

#[derive(Serialize)]
struct BluetoothStatus {
    available: bool,
    enabled: bool,
    discovering: bool,
    pairable: bool,
    #[serde(rename = "adapterName")]
    adapter_name: String,
    devices: Vec<BluetoothDevice>,
}

fn run_cmd(args: &[&str]) -> String {
    if args.is_empty() {
        return String::new();
    }
    let Ok(mut child) = Command::new(args[0])
        .args(&args[1..])
        .env("LC_ALL", "C")
        .stdout(Stdio::piped())
        .stderr(Stdio::null())
        .spawn()
    else {
        return String::new();
    };

    let deadline = Instant::now() + Duration::from_secs(5);
    loop {
        match child.try_wait() {
            Ok(Some(_)) => {
                let mut buf = Vec::new();
                if let Some(mut out) = child.stdout.take() {
                    let _ = out.read_to_end(&mut buf);
                }
                return String::from_utf8_lossy(&buf).trim().to_string();
            }
            Ok(None) => {
                if Instant::now() >= deadline {
                    let _ = child.kill();
                    let _ = child.wait();
                    return String::new();
                }
                std::thread::sleep(Duration::from_millis(20));
            }
            Err(_) => {
                let _ = child.kill();
                let _ = child.wait();
                return String::new();
            }
        }
    }
}

fn has_sysfs_hci() -> bool {
    let Ok(entries) = std::fs::read_dir("/sys/class/bluetooth") else {
        return false;
    };
    for entry in entries.flatten() {
        if let Some(name) = entry.file_name().to_str() {
            if let Some(rest) = name.strip_prefix("hci") {
                if !rest.is_empty() && rest.chars().all(|c| c.is_ascii_digit()) {
                    return true;
                }
            }
        }
    }
    false
}

fn get_state() -> BluetoothStatus {
    let show_out = run_cmd(&["bluetoothctl", "show"]);
    let has_controller = show_out
        .lines()
        .any(|l| l.trim_start().starts_with("Controller "));
    let has_sysfs = has_sysfs_hci();

    let mut available = has_controller;
    let mut powered = false;
    let mut name = String::new();
    let mut discovering = false;
    let mut pairable = false;

    if has_controller {
        for line in show_out.lines() {
            let s = line.trim();
            if let Some(rest) = s.strip_prefix("Powered:") {
                powered = rest.trim() == "yes";
            } else if let Some(rest) = s.strip_prefix("Alias:") {
                name = rest.trim().to_string();
            } else if let Some(rest) = s.strip_prefix("Discovering:") {
                discovering = rest.trim() == "yes";
            } else if let Some(rest) = s.strip_prefix("Pairable:") {
                pairable = rest.trim() == "yes";
            }
        }
    } else if has_sysfs {
        available = true;
        let rfkill_out = run_cmd(&["rfkill", "list", "bluetooth"]);
        if !rfkill_out.is_empty() {
            powered =
                rfkill_out.contains("Soft blocked: no") && rfkill_out.contains("Hard blocked: no");
        }
    }

    let mut paired_list: Vec<(String, String)> = Vec::new();
    if powered {
        let paired_out = run_cmd(&["bluetoothctl", "devices", "Paired"]);
        for line in paired_out.lines() {
            let parts: Vec<&str> = line.trim().splitn(3, ' ').collect();
            if parts.len() >= 3 && parts[0] == "Device" {
                paired_list.push((parts[1].to_uppercase(), parts[2].to_string()));
            }
        }
    }

    let mut connected_macs = HashSet::new();
    if powered {
        let conn_out = run_cmd(&["bluetoothctl", "devices", "Connected"]);
        for line in conn_out.lines() {
            let parts: Vec<&str> = line.trim().splitn(3, ' ').collect();
            if parts.len() >= 2 && parts[0] == "Device" {
                connected_macs.insert(parts[1].to_uppercase());
            }
        }
    }

    let batt_re = battery_regex();
    let mut devices = Vec::new();

    for (mac, dev_name) in paired_list {
        let is_conn = connected_macs.contains(&mac);
        let mut icon = String::new();
        let mut battery = -1;

        if is_conn {
            let info_out = run_cmd(&["bluetoothctl", "info", &mac]);
            for iline in info_out.lines() {
                let s = iline.trim();
                if let Some(rest) = s.strip_prefix("Icon:") {
                    icon = rest.trim().to_string();
                } else if let Some(rest) = s.strip_prefix("Battery Percentage:") {
                    if let Some(caps) = batt_re.captures(rest) {
                        if let Some(m) = caps.get(1) {
                            battery = m.as_str().parse::<i32>().unwrap_or(-1);
                        }
                    }
                }
            }
        }

        devices.push(BluetoothDevice {
            address: mac,
            name: dev_name,
            icon,
            connected: is_conn,
            paired: true,
            battery,
        });
    }

    // Sort: connected first, then alphabetically by name
    devices.sort_by(|a, b| {
        b.connected
            .cmp(&a.connected)
            .then_with(|| a.name.to_lowercase().cmp(&b.name.to_lowercase()))
    });

    BluetoothStatus {
        available,
        enabled: powered,
        discovering,
        pairable,
        adapter_name: name,
        devices,
    }
}

pub fn run(args: &[String]) {
    let sub = args.first().map(|s| s.as_str()).unwrap_or("--status");

    match sub {
        "--status" | "status" => {
            let state = get_state();
            if let Ok(json_str) = serde_json::to_string(&state) {
                println!("{}", json_str);
            }
        }
        "--toggle" | "toggle" => {
            let cur = get_state();
            let new_state = if cur.enabled { "off" } else { "on" };
            run_cmd(&["bluetoothctl", "power", new_state]);
            let state = get_state();
            if let Ok(json_str) = serde_json::to_string(&state) {
                println!("{}", json_str);
            }
        }
        "--power" | "power" => {
            if let Some(state_arg) = args.get(1) {
                if state_arg == "on" || state_arg == "off" {
                    run_cmd(&["bluetoothctl", "power", state_arg]);
                }
            }
            let state = get_state();
            if let Ok(json_str) = serde_json::to_string(&state) {
                println!("{}", json_str);
            }
        }
        "--connect" | "connect" => {
            if let Some(mac) = args.get(1) {
                run_cmd(&["bluetoothctl", "connect", mac]);
            }
            let state = get_state();
            if let Ok(json_str) = serde_json::to_string(&state) {
                println!("{}", json_str);
            }
        }
        "--disconnect" | "disconnect" => {
            if let Some(mac) = args.get(1) {
                run_cmd(&["bluetoothctl", "disconnect", mac]);
            }
            let state = get_state();
            if let Ok(json_str) = serde_json::to_string(&state) {
                println!("{}", json_str);
            }
        }
        _ => {
            let state = get_state();
            if let Ok(json_str) = serde_json::to_string(&state) {
                println!("{}", json_str);
            }
        }
    }
}
