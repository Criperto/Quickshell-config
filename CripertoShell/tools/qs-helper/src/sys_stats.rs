use crate::utils;
use serde::{Deserialize, Serialize};
use std::fs;
use std::path::Path;
use std::time::{SystemTime, UNIX_EPOCH};

#[derive(Serialize, Deserialize, Default)]
struct PrevSnapshot {
    ts_ms: u128,
    cpu_total: u64,
    cpu_idle: u64,
    net_rx_bytes: u64,
    net_tx_bytes: u64,
}

#[derive(Serialize)]
#[serde(rename_all = "camelCase")]
struct SysStatsOut {
    cpu: f64,
    ram: f64,
    ram_used_mb: u64,
    ram_total_mb: u64,
    temp: f64,
    has_temp: bool,
    net_rx_kbps: f64,
    net_tx_kbps: f64,
}

fn read_cpu_ticks() -> (u64, u64) {
    let Ok(content) = fs::read_to_string("/proc/stat") else {
        return (0, 0);
    };
    let Some(first_line) = content.lines().next() else {
        return (0, 0);
    };
    if !first_line.starts_with("cpu ") {
        return (0, 0);
    }
    let nums: Vec<u64> = first_line
        .split_whitespace()
        .skip(1)
        .filter_map(|s| s.parse::<u64>().ok())
        .collect();
    if nums.len() < 4 {
        return (0, 0);
    }
    let total: u64 = nums.iter().sum();
    let idle = nums[3].saturating_add(nums.get(4).copied().unwrap_or(0));
    (total, idle)
}

fn read_ram() -> (f64, u64, u64) {
    let Ok(content) = fs::read_to_string("/proc/meminfo") else {
        return (0.0, 0, 0);
    };
    let mut total_kb: u64 = 0;
    let mut avail_kb: u64 = 0;
    for line in content.lines() {
        if let Some(rest) = line.strip_prefix("MemTotal:") {
            if let Some(val) = rest.split_whitespace().next().and_then(|s| s.parse::<u64>().ok()) {
                total_kb = val;
            }
        } else if let Some(rest) = line.strip_prefix("MemAvailable:") {
            if let Some(val) = rest.split_whitespace().next().and_then(|s| s.parse::<u64>().ok()) {
                avail_kb = val;
            }
        }
        if total_kb > 0 && avail_kb > 0 {
            break;
        }
    }
    if total_kb == 0 {
        return (0.0, 0, 0);
    }
    let used_kb = total_kb.saturating_sub(avail_kb);
    let pct = ((used_kb as f64 / total_kb as f64) * 1000.0).round() / 10.0;
    (pct, used_kb / 1024, total_kb / 1024)
}

fn read_cpu_temp() -> (f64, bool) {
    let hwmon_dir = Path::new("/sys/class/hwmon");
    let Ok(entries) = fs::read_dir(hwmon_dir) else {
        return (0.0, false);
    };
    let preferred = ["coretemp", "k10temp", "zenpower", "thinkpad", "acpitz"];
    let mut fallback: Option<f64> = None;

    let mut dirs: Vec<_> = entries.filter_map(|e| e.ok()).collect();
    dirs.sort_by_key(|e| e.file_name());

    for entry in dirs {
        let p = entry.path();
        let name = fs::read_to_string(p.join("name"))
            .unwrap_or_default()
            .trim()
            .to_lowercase();

        let temp_path = p.join("temp1_input");
        let Ok(raw) = fs::read_to_string(&temp_path) else {
            continue;
        };
        let Ok(millideg) = raw.trim().parse::<i64>() else {
            continue;
        };
        if millideg <= 0 || millideg > 150_000 {
            continue;
        }
        let deg = ((millideg as f64 / 100.0).round()) / 10.0;
        if preferred.iter().any(|pref| name.contains(pref)) {
            return (deg, true);
        }
        if fallback.is_none() {
            fallback = Some(deg);
        }
    }

    match fallback {
        Some(deg) => (deg, true),
        None => (0.0, false),
    }
}

fn read_net_bytes() -> (u64, u64) {
    let Ok(content) = fs::read_to_string("/proc/net/dev") else {
        return (0, 0);
    };
    let mut rx: u64 = 0;
    let mut tx: u64 = 0;
    for line in content.lines().skip(2) {
        let Some((iface, rest)) = line.split_once(':') else {
            continue;
        };
        let iface_name = iface.trim();
        if iface_name == "lo" || iface_name.is_empty() {
            continue;
        }
        let cols: Vec<u64> = rest
            .split_whitespace()
            .filter_map(|s| s.parse::<u64>().ok())
            .collect();
        if cols.len() >= 9 {
            rx = rx.saturating_add(cols[0]);
            tx = tx.saturating_add(cols[8]);
        }
    }
    (rx, tx)
}

pub fn run(_args: &[String]) {
    let now_ms = SystemTime::now()
        .duration_since(UNIX_EPOCH)
        .map(|d| d.as_millis())
        .unwrap_or(0);

    let (cpu_total, cpu_idle) = read_cpu_ticks();
    let (ram_pct, ram_used_mb, ram_total_mb) = read_ram();
    let (temp, has_temp) = read_cpu_temp();
    let (net_rx, net_tx) = read_net_bytes();

    let snap_path = utils::runtime_dir().join("qs-sys-stats-prev.json");
    let prev: PrevSnapshot = fs::read_to_string(&snap_path)
        .ok()
        .and_then(|s| serde_json::from_str(&s).ok())
        .unwrap_or_default();

    let mut cpu_pct = 0.0;
    if prev.cpu_total > 0 && cpu_total > prev.cpu_total {
        let d_total = cpu_total - prev.cpu_total;
        let d_idle = cpu_idle.saturating_sub(prev.cpu_idle);
        let active = d_total.saturating_sub(d_idle);
        cpu_pct = (((active as f64 / d_total as f64) * 1000.0).round() / 10.0).clamp(0.0, 100.0);
    }

    let mut rx_kbps = 0.0;
    let mut tx_kbps = 0.0;
    if prev.ts_ms > 0 && now_ms > prev.ts_ms {
        let dt_sec = (now_ms - prev.ts_ms) as f64 / 1000.0;
        if dt_sec > 0.05 && dt_sec < 60.0 {
            if net_rx >= prev.net_rx_bytes {
                rx_kbps = (((net_rx - prev.net_rx_bytes) as f64 / 1024.0 / dt_sec) * 10.0).round() / 10.0;
            }
            if net_tx >= prev.net_tx_bytes {
                tx_kbps = (((net_tx - prev.net_tx_bytes) as f64 / 1024.0 / dt_sec) * 10.0).round() / 10.0;
            }
        }
    }

    let next = PrevSnapshot {
        ts_ms: now_ms,
        cpu_total,
        cpu_idle,
        net_rx_bytes: net_rx,
        net_tx_bytes: net_tx,
    };
    if let Ok(json_snap) = serde_json::to_string(&next) {
        let _ = utils::atomic_write(&snap_path, &json_snap);
    }

    let out = SysStatsOut {
        cpu: cpu_pct,
        ram: ram_pct,
        ram_used_mb,
        ram_total_mb,
        temp,
        has_temp,
        net_rx_kbps: rx_kbps,
        net_tx_kbps: tx_kbps,
    };
    println!("{}", serde_json::to_string(&out).unwrap_or_else(|_| "{}".to_string()));
}
