use serde::{Deserialize, Serialize};
use serde_json::Value;
use std::collections::HashMap;
use std::env;
use std::fs;
use std::io::Read;
use std::path::{Path, PathBuf};
use std::process::Command;

#[derive(Serialize, Deserialize, Clone)]
struct SpecialColors {
    background: String,
    foreground: String,
    cursor: String,
}

#[derive(Serialize, Deserialize, Clone)]
struct WalColorsJson {
    #[serde(default)]
    checksum: String,
    #[serde(default)]
    wallpaper: String,
    #[serde(default = "default_alpha")]
    alpha: String,
    #[serde(default, skip_serializing_if = "String::is_empty")]
    resolved_scheme: String,
    special: SpecialColors,
    colors: HashMap<String, String>,
}

fn default_alpha() -> String {
    "100".to_string()
}

fn default_cache_dir() -> PathBuf {
    crate::utils::xdg_cache_home()
        .unwrap_or_else(env::temp_dir)
        .join("wal")
}

fn default_matugen_config() -> PathBuf {
    crate::utils::xdg_config_home()
        .unwrap_or_else(|| PathBuf::from("/etc/xdg"))
        .join("matugen")
        .join("config.toml")
}

fn parse_hex_rgb(hex: &str) -> Option<(u8, u8, u8)> {
    let h = hex.trim().trim_start_matches('#');
    if h.len() != 6 {
        return None;
    }
    let r = u8::from_str_radix(&h[0..2], 16).ok()?;
    let g = u8::from_str_radix(&h[2..4], 16).ok()?;
    let b = u8::from_str_radix(&h[4..6], 16).ok()?;
    Some((r, g, b))
}

fn format_hex_rgb(r: u8, g: u8, b: u8) -> String {
    format!("#{:02x}{:02x}{:02x}", r, g, b)
}

fn channel_spread(hex: &str) -> Option<u8> {
    let (r, g, b) = parse_hex_rgb(hex)?;
    Some(r.max(g).max(b) - r.min(g).min(b))
}

fn rgb_lightness(hex: &str) -> Option<f64> {
    let (r, g, b) = parse_hex_rgb(hex)?;
    let max_c = r.max(g).max(b) as f64;
    let min_c = r.min(g).min(b) as f64;
    Some((max_c + min_c) / 510.0)
}

fn is_achromatic_tol(hex: &str, tol: u8) -> bool {
    channel_spread(hex).map(|d| d <= tol).unwrap_or(false)
}

fn is_achromatic(hex: &str) -> bool {
    is_achromatic_tol(hex, 3)
}

fn to_pure_grey(hex: &str) -> String {
    let Some((r, g, b)) = parse_hex_rgb(hex) else {
        return hex.to_string();
    };
    if r == g && g == b {
        return hex.to_string();
    }
    let y = (0.2126 * r as f64 + 0.7152 * g as f64 + 0.0722 * b as f64)
        .round()
        .clamp(0.0, 255.0) as u8;
    format_hex_rgb(y, y, y)
}

fn at_lightness(hex: &str, target_l: f64) -> String {
    let Some((r, g, b)) = parse_hex_rgb(hex) else {
        return hex.to_string();
    };
    let rf = r as f64 / 255.0;
    let gf = g as f64 / 255.0;
    let bf = b as f64 / 255.0;
    let max_c = rf.max(gf).max(bf);
    let min_c = rf.min(gf).min(bf);
    let d = max_c - min_c;
    let l = (max_c + min_c) / 2.0;

    let (h, s) = if d.abs() < 1e-9 {
        (0.0, 0.0)
    } else {
        let s = if l > 0.5 {
            d / (2.0 - max_c - min_c)
        } else {
            d / (max_c + min_c)
        };
        let mut h = if (max_c - rf).abs() < 1e-9 {
            (gf - bf) / d + if gf < bf { 6.0 } else { 0.0 }
        } else if (max_c - gf).abs() < 1e-9 {
            (bf - rf) / d + 2.0
        } else {
            (rf - gf) / d + 4.0
        };
        h /= 6.0;
        (h, s)
    };

    let l_clamped = target_l.clamp(0.0, 1.0);
    if s.abs() < 1e-9 {
        let v = (l_clamped * 255.0).round() as u8;
        return format_hex_rgb(v, v, v);
    }

    let q = if l_clamped < 0.5 {
        l_clamped * (1.0 + s)
    } else {
        l_clamped + s - l_clamped * s
    };
    let p = 2.0 * l_clamped - q;

    fn hue2rgb(p: f64, q: f64, mut t: f64) -> f64 {
        if t < 0.0 {
            t += 1.0;
        }
        if t > 1.0 {
            t -= 1.0;
        }
        if t < 1.0 / 6.0 {
            return p + (q - p) * 6.0 * t;
        }
        if t < 1.0 / 2.0 {
            return q;
        }
        if t < 2.0 / 3.0 {
            return p + (q - p) * (2.0 / 3.0 - t) * 6.0;
        }
        p
    }

    let nr = (hue2rgb(p, q, h + 1.0 / 3.0) * 255.0).round().clamp(0.0, 255.0) as u8;
    let ng = (hue2rgb(p, q, h) * 255.0).round().clamp(0.0, 255.0) as u8;
    let nb = (hue2rgb(p, q, h - 1.0 / 3.0) * 255.0).round().clamp(0.0, 255.0) as u8;
    format_hex_rgb(nr, ng, nb)
}

fn pal_tone(root: &Value, palette: &str, tone: &str, fallback: &str) -> String {
    root.get("palettes")
        .and_then(|p| p.get(palette))
        .and_then(|pal| pal.get(tone))
        .and_then(|t| t.get("color"))
        .and_then(|c| c.as_str())
        .map(|s| s.to_string())
        .unwrap_or_else(|| fallback.to_string())
}

fn color_val(root: &Value, key: &str, mode: &str, fallback: &str) -> String {
    root.get("colors")
        .and_then(|c| c.get(key))
        .and_then(|obj| {
            obj.get(mode)
                .or_else(|| obj.get("default"))
                .and_then(|m| m.get("color"))
        })
        .and_then(|s| s.as_str())
        .map(|s| s.to_string())
        .unwrap_or_else(|| fallback.to_string())
}

fn build_16_from_matugen(
    matugen_json: &Value,
    mode: &str,
    scheme: &str,
    resolved_scheme: &str,
    source_label: &str,
) -> WalColorsJson {
    let primary_scheme_color = color_val(matugen_json, "primary", mode, "#ffffff");
    let secondary_scheme_color = color_val(matugen_json, "secondary", mode, "#c6c6c6");
    let mono = scheme == "scheme-monochrome"
        || resolved_scheme == "monochrome"
        || (is_achromatic(&primary_scheme_color) && is_achromatic(&secondary_scheme_color));

    let mut cols: Vec<String> = Vec::with_capacity(16);

    if mono {
        if mode == "light" {
            cols.push(pal_tone(matugen_json, "neutral", "95", "#f2f2f2")); // 0
            cols.push(pal_tone(matugen_json, "neutral", "25", "#3a3a3a")); // 1
            cols.push(pal_tone(matugen_json, "neutral", "35", "#545454")); // 2
            cols.push(pal_tone(matugen_json, "neutral", "40", "#5e5e5e")); // 3
            cols.push(pal_tone(matugen_json, "neutral", "50", "#767676")); // 4
            cols.push(pal_tone(matugen_json, "neutral", "60", "#909090")); // 5
            cols.push(pal_tone(matugen_json, "neutral", "70", "#ababab")); // 6
            cols.push(pal_tone(matugen_json, "neutral", "20", "#303030")); // 7
            cols.push(pal_tone(matugen_json, "neutral", "80", "#c6c6c6")); // 8
            cols.push(pal_tone(matugen_json, "neutral", "15", "#262626")); // 9
            cols.push(pal_tone(matugen_json, "neutral", "25", "#3a3a3a")); // 10
            cols.push(pal_tone(matugen_json, "neutral", "35", "#545454")); // 11
            cols.push(pal_tone(matugen_json, "neutral", "40", "#5e5e5e")); // 12
            cols.push(pal_tone(matugen_json, "neutral", "30", "#474747")); // 13
            cols.push(pal_tone(matugen_json, "neutral", "40", "#5e5e5e")); // 14
            cols.push(pal_tone(matugen_json, "neutral", "10", "#1b1b1b")); // 15
        } else {
            cols.push(pal_tone(matugen_json, "neutral", "15", "#242424")); // 0
            cols.push(pal_tone(matugen_json, "neutral", "80", "#c6c6c6")); // 1
            cols.push(pal_tone(matugen_json, "neutral", "70", "#ababab")); // 2
            cols.push(pal_tone(matugen_json, "neutral", "60", "#909090")); // 3
            cols.push(pal_tone(matugen_json, "neutral", "50", "#767676")); // 4
            cols.push(pal_tone(matugen_json, "neutral", "40", "#5e5e5e")); // 5
            cols.push(pal_tone(matugen_json, "neutral", "35", "#545454")); // 6
            cols.push(pal_tone(matugen_json, "neutral", "80", "#c6c6c6")); // 7
            cols.push(pal_tone(matugen_json, "neutral", "25", "#3a3a3a")); // 8
            cols.push(pal_tone(matugen_json, "neutral", "95", "#f2f2f2")); // 9
            cols.push(pal_tone(matugen_json, "neutral", "80", "#c6c6c6")); // 10
            cols.push(pal_tone(matugen_json, "neutral", "70", "#ababab")); // 11
            cols.push(pal_tone(matugen_json, "neutral", "60", "#909090")); // 12
            cols.push(pal_tone(matugen_json, "neutral", "70", "#ababab")); // 13
            cols.push(pal_tone(matugen_json, "neutral", "50", "#767676")); // 14
            cols.push(pal_tone(matugen_json, "neutral", "95", "#f2f2f2")); // 15
        }
        for c in cols.iter_mut() {
            *c = to_pure_grey(c);
        }
    } else if mode == "light" {
        let accent = pal_tone(matugen_json, "primary", "60", "#6890df");
        let bg_tinted = at_lightness(&accent, 0.84);
        let bg_alt_tinted = at_lightness(&accent, 0.76);
        cols.push(bg_tinted); // 0
        cols.push(pal_tone(matugen_json, "primary", "40", "#325da8")); // 1
        cols.push(pal_tone(matugen_json, "secondary", "40", "#575a7d")); // 2
        cols.push(pal_tone(matugen_json, "tertiary", "40", "#64598c")); // 3
        cols.push(pal_tone(matugen_json, "primary", "50", "#4c76c4")); // 4
        cols.push(pal_tone(matugen_json, "secondary", "50", "#707397")); // 5
        cols.push(pal_tone(matugen_json, "tertiary", "50", "#7d72a6")); // 6
        cols.push(pal_tone(matugen_json, "neutral", "15", "#26262a")); // 7
        cols.push(bg_alt_tinted); // 8
        cols.push(pal_tone(matugen_json, "primary", "30", "#174590")); // 9
        cols.push(pal_tone(matugen_json, "secondary", "30", "#3f4364")); // 10
        cols.push(pal_tone(matugen_json, "tertiary", "30", "#4c4173")); // 11
        cols.push(pal_tone(matugen_json, "primary", "40", "#325da8")); // 12
        cols.push(pal_tone(matugen_json, "error", "40", "#ba1a1a")); // 13
        cols.push(pal_tone(matugen_json, "error", "50", "#de3730")); // 14
        cols.push(pal_tone(matugen_json, "neutral", "10", "#1b1b1f")); // 15
    } else {
        let bg_surface = color_val(
            matugen_json,
            "surface_container",
            mode,
            &pal_tone(matugen_json, "neutral", "15", "#201f24"),
        );
        cols.push(bg_surface); // 0
        cols.push(pal_tone(matugen_json, "primary", "60", "#6890df")); // 1
        cols.push(pal_tone(matugen_json, "secondary", "60", "#898cb2")); // 2
        cols.push(pal_tone(matugen_json, "tertiary", "60", "#978bc1")); // 3
        cols.push(pal_tone(matugen_json, "primary", "40", "#325da8")); // 4
        cols.push(pal_tone(matugen_json, "secondary", "40", "#575a7d")); // 5
        cols.push(pal_tone(matugen_json, "tertiary", "40", "#64598c")); // 6
        cols.push(pal_tone(matugen_json, "neutral_variant", "80", "#c3c6d3")); // 7
        cols.push(pal_tone(matugen_json, "neutral", "25", "#3b3a3f")); // 8
        cols.push(pal_tone(matugen_json, "primary", "80", "#adc6ff")); // 9
        cols.push(pal_tone(matugen_json, "secondary", "80", "#c1c4eb")); // 10
        cols.push(pal_tone(matugen_json, "tertiary", "80", "#ccbff7")); // 11
        cols.push(pal_tone(matugen_json, "primary", "70", "#89abfc")); // 12
        cols.push(pal_tone(matugen_json, "error", "60", "#ff5449")); // 13
        cols.push(pal_tone(matugen_json, "error", "40", "#ba1a1a")); // 14
        cols.push(pal_tone(matugen_json, "neutral", "95", "#f2f0f4")); // 15
    }

    let mut map = HashMap::new();
    for (i, c) in cols.iter().enumerate() {
        map.insert(format!("color{}", i), c.clone());
    }

    let effective_resolved = if mono {
        "monochrome".to_string()
    } else if !resolved_scheme.is_empty() {
        resolved_scheme.to_string()
    } else {
        strip_scheme_prefix(scheme)
    };

    WalColorsJson {
        checksum: "matugen".to_string(),
        wallpaper: source_label.to_string(),
        alpha: "100".to_string(),
        resolved_scheme: effective_resolved,
        special: SpecialColors {
            background: cols[0].clone(),
            foreground: cols[7].clone(),
            cursor: cols[7].clone(),
        },
        colors: map,
    }
}

fn write_and_render(
    wal_data: &WalColorsJson,
    out_dir: &Path,
    matugen_cfg: &Path,
    no_render: bool,
) -> Result<(), String> {
    fs::create_dir_all(out_dir).map_err(|e| format!("mkdir {}: {}", out_dir.display(), e))?;

    let colors_json_path = out_dir.join("colors.json");
    let colors_json_str = serde_json::to_string_pretty(wal_data)
        .map_err(|e| format!("serialize colors.json: {}", e))?;
    crate::utils::atomic_write(&colors_json_path, &colors_json_str)?;

    let mut matugen_colors_map = serde_json::Map::new();
    let mut insert_color = |name: &str, hex: &str| {
        let mut def_map = serde_json::Map::new();
        def_map.insert("color".to_string(), Value::String(hex.to_string()));
        let mut mode_map = serde_json::Map::new();
        mode_map.insert("default".to_string(), Value::Object(def_map));
        matugen_colors_map.insert(name.to_string(), Value::Object(mode_map));
    };

    insert_color("background", &wal_data.special.background);
    insert_color("foreground", &wal_data.special.foreground);
    insert_color("cursor", &wal_data.special.cursor);
    for i in 0..16 {
        let key = format!("color{}", i);
        let val = wal_data
            .colors
            .get(&key)
            .map(|s| s.as_str())
            .unwrap_or("#000000");
        insert_color(&key, val);
    }

    let mut root_obj = serde_json::Map::new();
    root_obj.insert("colors".to_string(), Value::Object(matugen_colors_map));
    root_obj.insert(
        "wallpaper".to_string(),
        Value::String(wal_data.wallpaper.clone()),
    );

    let matugen_json_path = out_dir.join("matugen_colors.json");
    let matugen_json_str = serde_json::to_string_pretty(&Value::Object(root_obj))
        .map_err(|e| format!("serialize matugen_colors.json: {}", e))?;
    crate::utils::atomic_write(&matugen_json_path, &matugen_json_str)?;

    if !no_render && matugen_cfg.is_file() {
        let status = Command::new("matugen")
            .arg("json")
            .arg(&matugen_json_path)
            .arg("-c")
            .arg(matugen_cfg)
            .arg("-q")
            .status()
            .map_err(|e| format!("run matugen json: {}", e))?;
        if !status.success() {
            return Err(format!("matugen json exited with status {:?}", status.code()));
        }
    }

    Ok(())
}

struct MatugenDryOutput {
    json: Value,
    resolved_variant: String,
    ranked_colors: Vec<String>,
}

fn variant_to_slug(variant: &str) -> String {
    match variant.trim() {
        "SchemeTonalSpot" => "tonal-spot".to_string(),
        "SchemeVibrant" => "vibrant".to_string(),
        "SchemeExpressive" => "expressive".to_string(),
        "SchemeContent" => "content".to_string(),
        "SchemeFidelity" => "fidelity".to_string(),
        "SchemeFruitSalad" => "fruit-salad".to_string(),
        "SchemeRainbow" => "rainbow".to_string(),
        "SchemeNeutral" => "neutral".to_string(),
        "SchemeMonochrome" => "monochrome".to_string(),
        other => strip_scheme_prefix(other),
    }
}

fn strip_scheme_prefix(s: &str) -> String {
    let lower = s.trim().to_lowercase();
    if let Some(rest) = lower.strip_prefix("scheme-") {
        return rest.to_string();
    }
    if lower.is_empty() || lower == "smart" || lower == "auto" {
        return "tonal-spot".to_string();
    }
    lower
}

fn parse_matugen_stderr(stderr: &str) -> (String, Vec<String>) {
    let mut resolved_variant = String::new();
    let mut ranked_colors: Vec<String> = Vec::new();
    for line in stderr.lines() {
        if let Some(pos) = line.find("variant=") {
            let v: String = line[pos + "variant=".len()..]
                .trim_start()
                .chars()
                .take_while(|c| c.is_ascii_alphanumeric() || *c == '-')
                .collect();
            let slug = variant_to_slug(&v);
            if !slug.is_empty() {
                resolved_variant = slug;
            }
        }
        if line.contains("matugen::color::color") && line.contains('#') {
            if let Some(hash_pos) = line.rfind('#') {
                let token: String = line[hash_pos..].chars().take(7).collect();
                if token.len() == 7 && parse_hex_rgb(&token).is_some() {
                    ranked_colors.push(token.to_lowercase());
                }
            }
        }
    }
    (resolved_variant, ranked_colors)
}

fn should_force_monochrome_for_smart(
    ranked: &[String],
    matugen_json: &Value,
    mode: &str,
    resolved_variant: &str,
) -> bool {
    if resolved_variant == "monochrome" {
        return true;
    }
    let prim = color_val(matugen_json, "primary", mode, "#ffffff");
    let sec = color_val(matugen_json, "secondary", mode, "#c6c6c6");
    if is_achromatic_tol(&prim, 8) && is_achromatic_tol(&sec, 8) {
        return true;
    }
    if resolved_variant == "neutral" && is_achromatic_tol(&prim, 22) {
        return true;
    }
    if ranked.is_empty() {
        return false;
    }
    let spreads: Vec<u8> = ranked.iter().filter_map(|c| channel_spread(c)).collect();
    if spreads.is_empty() {
        return false;
    }
    let max_spread = *spreads.iter().max().unwrap_or(&0);
    if max_spread <= 22 {
        return true;
    }
    // White / near-white dominant background (e.g., white-grey 3D checkerboards with faint shadows)
    let first_spread = spreads[0];
    let first_lightness = rgb_lightness(&ranked[0]).unwrap_or(0.0);
    if first_spread <= 20 && first_lightness >= 0.65 && max_spread <= 32 {
        return true;
    }
    false
}

fn run_matugen_dry_meta(subcmd: &[&str], mode: &str, scheme: &str) -> Result<MatugenDryOutput, String> {
    let mut cmd = Command::new("matugen");
    for arg in subcmd {
        cmd.arg(arg);
    }
    cmd.arg("--source-color-index")
        .arg("0")
        .arg("--fallback-color")
        .arg("#808080")
        .arg("--dry-run")
        .arg("-d")
        .arg("-j")
        .arg("hex")
        .arg("-m")
        .arg(mode)
        .arg("-t")
        .arg(scheme);

    let out = cmd.output().map_err(|e| format!("exec matugen: {}", e))?;
    if !out.status.success() {
        let err = String::from_utf8_lossy(&out.stderr);
        return Err(format!("matugen failed: {}", err.trim()));
    }
    let json: Value =
        serde_json::from_slice(&out.stdout).map_err(|e| format!("parse matugen json: {}", e))?;
    let stderr_str = String::from_utf8_lossy(&out.stderr);
    let (resolved_variant, ranked_colors) = parse_matugen_stderr(&stderr_str);
    Ok(MatugenDryOutput {
        json,
        resolved_variant,
        ranked_colors,
    })
}

fn run_matugen_dry(subcmd: &[&str], mode: &str, scheme: &str) -> Result<Value, String> {
    run_matugen_dry_meta(subcmd, mode, scheme).map(|m| m.json)
}

fn normalize_scheme(raw: &str) -> String {
    let s = raw.trim().to_lowercase();
    if s.is_empty() || s == "auto" || s == "smart" {
        return "scheme-smart".to_string();
    }
    if s.starts_with("scheme-") {
        return s;
    }
    format!("scheme-{}", s)
}

fn detect_image_ext(path: &Path) -> Option<&'static str> {
    if let Some(ext) = path.extension().and_then(|e| e.to_str()) {
        let lower = ext.to_lowercase();
        if matches!(lower.as_str(), "png" | "jpg" | "jpeg" | "webp" | "gif" | "bmp") {
            return None; // Already has a recognized extension
        }
    }
    let mut f = fs::File::open(path).ok()?;
    let mut buf = [0u8; 16];
    let n = f.read(&mut buf).ok()?;
    if n >= 8 && &buf[0..8] == b"\x89PNG\r\n\x1a\n" {
        return Some("png");
    }
    if n >= 3 && &buf[0..3] == b"\xff\xd8\xff" {
        return Some("jpg");
    }
    if n >= 12 && &buf[0..4] == b"RIFF" && &buf[8..12] == b"WEBP" {
        return Some("webp");
    }
    if n >= 6 && (&buf[0..6] == b"GIF87a" || &buf[0..6] == b"GIF89a") {
        return Some("gif");
    }
    if n >= 2 && &buf[0..2] == b"BM" {
        return Some("bmp");
    }
    None
}

fn run_media_accent(target: &str) {
    let json_val = if target.starts_with("http://") || target.starts_with("https://") {
        run_matugen_dry(&["web-image", target], "dark", "scheme-smart")
    } else {
        let raw_path = target.strip_prefix("file://").unwrap_or(target);
        let decoded = crate::utils::percent_decode(raw_path);
        let path = PathBuf::from(&decoded);
        let mut temp_link: Option<PathBuf> = None;
        let query_path = if let Some(ext) = detect_image_ext(&path) {
            let abs = fs::canonicalize(&path).unwrap_or_else(|_| path.clone());
            let link = env::temp_dir().join(format!("qs_art_probe_{}.{}", std::process::id(), ext));
            let _ = fs::remove_file(&link);
            if std::os::unix::fs::symlink(&abs, &link).is_ok() {
                temp_link = Some(link.clone());
                link.to_string_lossy().to_string()
            } else {
                decoded
            }
        } else {
            decoded
        };
        let res = run_matugen_dry(&["image", &query_path], "dark", "scheme-smart");
        if let Some(link) = temp_link {
            let _ = fs::remove_file(link);
        }
        res
    };

    let Ok(data) = json_val else {
        std::process::exit(1);
    };

    let prim = color_val(&data, "primary", "dark", "#ffffff");
    let sec = color_val(&data, "secondary", "dark", "#c6c6c6");
    let chosen = if is_achromatic(&prim) && is_achromatic(&sec) {
        if prim.is_empty() { "#e3e3e3".to_string() } else { prim }
    } else {
        pal_tone(&data, "primary", "70", &prim)
    };

    let out = serde_json::json!({ "accent": chosen });
    println!("{}", out);
}

pub fn run_theme(args: &[String]) {
    if args.is_empty() {
        eprintln!("Uso: qs-helper theme <image|color|json|media-accent> <valor> [--mode dark|light] [--scheme <scheme>] [--config <path>] [--out-dir <dir>] [--no-render]");
        std::process::exit(1);
    }

    let action = args[0].as_str();
    if action == "media-accent" {
        if args.len() < 2 || args[1].trim().is_empty() {
            eprintln!("Error: falta ruta o URL para media-accent");
            std::process::exit(1);
        }
        run_media_accent(&args[1]);
        return;
    }
    let mut target = String::new();
    let mut mode = "dark".to_string();
    let mut scheme = "scheme-smart".to_string();
    let mut config_path = default_matugen_config();
    let mut out_dir = default_cache_dir();
    let mut no_render = false;

    let mut i = 1;
    while i < args.len() {
        match args[i].as_str() {
            "--mode" | "-m" => {
                if i + 1 < args.len() {
                    mode = if args[i + 1] == "light" {
                        "light".to_string()
                    } else {
                        "dark".to_string()
                    };
                    i += 2;
                } else {
                    i += 1;
                }
            }
            "--scheme" | "-t" => {
                if i + 1 < args.len() {
                    scheme = normalize_scheme(&args[i + 1]);
                    i += 2;
                } else {
                    i += 1;
                }
            }
            "--config" | "-c" => {
                if i + 1 < args.len() {
                    config_path = PathBuf::from(&args[i + 1]);
                    i += 2;
                } else {
                    i += 1;
                }
            }
            "--out-dir" => {
                if i + 1 < args.len() {
                    out_dir = PathBuf::from(&args[i + 1]);
                    i += 2;
                } else {
                    i += 1;
                }
            }
            "--no-render" => {
                no_render = true;
                i += 1;
            }
            other => {
                if target.is_empty() {
                    target = other.to_string();
                }
                i += 1;
            }
        }
    }

    if target.is_empty() {
        eprintln!("Error: falta el argumento principal (<ruta|hex|json>)");
        std::process::exit(1);
    }

    let result: Result<WalColorsJson, String> = match action {
        "image" => {
            let abs = fs::canonicalize(&target)
                .map(|p| p.to_string_lossy().to_string())
                .unwrap_or_else(|_| target.clone());
            run_matugen_dry_meta(&["image", &target], &mode, &scheme).and_then(|meta| {
                let mut resolved = if meta.resolved_variant.is_empty() {
                    strip_scheme_prefix(&scheme)
                } else {
                    meta.resolved_variant.clone()
                };
                if scheme == "scheme-smart"
                    && should_force_monochrome_for_smart(
                        &meta.ranked_colors,
                        &meta.json,
                        &mode,
                        &resolved,
                    )
                {
                    resolved = "monochrome".to_string();
                    let mono_json = if meta.resolved_variant == "monochrome" {
                        meta.json
                    } else {
                        run_matugen_dry(&["image", &target], &mode, "scheme-monochrome")?
                    };
                    Ok(build_16_from_matugen(
                        &mono_json,
                        &mode,
                        "scheme-monochrome",
                        &resolved,
                        &abs,
                    ))
                } else {
                    Ok(build_16_from_matugen(
                        &meta.json,
                        &mode,
                        &scheme,
                        &resolved,
                        &abs,
                    ))
                }
            })
        }
        "color" => {
            if scheme == "scheme-smart" {
                scheme = "scheme-vibrant".to_string();
            }
            let resolved = strip_scheme_prefix(&scheme);
            run_matugen_dry(&["color", "hex", &target], &mode, &scheme)
                .map(|v| build_16_from_matugen(&v, &mode, &scheme, &resolved, "custom"))
        }
        "json" => fs::read_to_string(&target)
            .map_err(|e| format!("read {}: {}", target, e))
            .and_then(|txt| {
                let mut parsed: WalColorsJson =
                    serde_json::from_str(&txt).map_err(|e| format!("parse {}: {}", target, e))?;
                if parsed.wallpaper.is_empty() {
                    parsed.wallpaper = "custom".to_string();
                }
                if parsed.checksum.is_empty() {
                    parsed.checksum = "custom".to_string();
                }
                Ok(parsed)
            }),
        other => {
            eprintln!("Error: acción desconocida '{}' (use image|color|json)", other);
            std::process::exit(1);
        }
    };

    let wal_data = match result {
        Ok(d) => d,
        Err(e) => {
            eprintln!("Error [theme]: {}", e);
            std::process::exit(1);
        }
    };

    if let Err(e) = write_and_render(&wal_data, &out_dir, &config_path, no_render) {
        eprintln!("Error [theme]: {}", e);
        std::process::exit(1);
    }

    if let Ok(summary) = serde_json::to_string(&wal_data) {
        println!("{}", summary);
    }
}

pub fn run_has_alpha(args: &[String]) {
    if args.is_empty() {
        println!("0");
        return;
    }
    let path = Path::new(&args[0]);
    let has = detect_alpha(path).unwrap_or(false);
    println!("{}", if has { "1" } else { "0" });
}

fn detect_alpha(path: &Path) -> Option<bool> {
    let mut file = fs::File::open(path).ok()?;
    let mut buf = vec![0u8; 65536];
    let n = file.read(&mut buf).ok()?;
    buf.truncate(n);

    // PNG: 89 50 4E 47 0D 0A 1A 0A
    if buf.len() >= 26 && &buf[0..8] == b"\x89PNG\r\n\x1a\n" {
        let color_type = buf[25];
        if color_type == 4 || color_type == 6 {
            return Some(true);
        }
        // Scan chunks for tRNS before IDAT
        let mut pos = 8usize;
        while pos + 12 <= buf.len() {
            let len = u32::from_be_bytes([buf[pos], buf[pos + 1], buf[pos + 2], buf[pos + 3]]) as usize;
            let ctype = &buf[pos + 4..pos + 8];
            if ctype == b"tRNS" {
                return Some(true);
            }
            if ctype == b"IDAT" || ctype == b"IEND" {
                break;
            }
            pos = pos.saturating_add(12).saturating_add(len);
        }
        return Some(false);
    }

    // WebP: RIFF....WEBP
    if buf.len() >= 16 && &buf[0..4] == b"RIFF" && &buf[8..12] == b"WEBP" {
        let mut pos = 12usize;
        while pos + 8 <= buf.len() {
            let ctype = &buf[pos..pos + 4];
            let len = u32::from_le_bytes([buf[pos + 4], buf[pos + 5], buf[pos + 6], buf[pos + 7]]) as usize;
            if ctype == b"VP8X" && pos + 9 <= buf.len() {
                if (buf[pos + 8] & 0x10) != 0 {
                    return Some(true);
                }
            } else if ctype == b"ALPH" {
                return Some(true);
            }
            let padded = len + (len & 1);
            pos = pos.saturating_add(8).saturating_add(padded);
        }
        return Some(false);
    }

    // GIF: GIF87a / GIF89a
    if buf.len() >= 13 && (&buf[0..6] == b"GIF87a" || &buf[0..6] == b"GIF89a") {
        let packed = buf[10];
        let mut pos = 13usize;
        if (packed & 0x80) != 0 {
            let gct_size = 3 * (1usize << ((packed & 0x07) + 1));
            pos = pos.saturating_add(gct_size);
        }
        while pos < buf.len() {
            match buf[pos] {
                0x21 => {
                    // Extension
                    if pos + 2 >= buf.len() {
                        break;
                    }
                    let label = buf[pos + 1];
                    pos += 2;
                    if label == 0xF9 && pos + 1 < buf.len() {
                        // Graphic Control Extension: block size, packed flags
                        if (buf[pos + 1] & 0x01) != 0 {
                            return Some(true);
                        }
                    }
                    while pos < buf.len() {
                        let sub_len = buf[pos] as usize;
                        pos += 1;
                        if sub_len == 0 {
                            break;
                        }
                        pos = pos.saturating_add(sub_len);
                    }
                }
                0x2C | 0x3B => break,
                _ => break,
            }
        }
        return Some(false);
    }

    Some(false)
}

pub fn run_wallpaper_conf(args: &[String]) {
    let mut conf_path = PathBuf::new();
    let mut wall_path = String::new();
    let mut mask_path = String::new();
    let mut target_mon = String::new();
    let mut target_all = false;
    let mut mask_only = false;
    let mut monitors: Vec<String> = Vec::new();
    let mut max_recents: usize = 15;
    let mut set_key_name: Option<String> = None;
    let mut set_key_value = String::new();

    let mut i = 0;
    while i < args.len() {
        match args[i].as_str() {
            "--conf" => {
                if i + 1 < args.len() {
                    conf_path = PathBuf::from(&args[i + 1]);
                    i += 2;
                } else {
                    i += 1;
                }
            }
            "--wallpaper" => {
                if i + 1 < args.len() {
                    wall_path = args[i + 1].clone();
                    i += 2;
                } else {
                    i += 1;
                }
            }
            "--mask" => {
                if i + 1 < args.len() {
                    mask_path = args[i + 1].clone();
                    i += 2;
                } else {
                    i += 1;
                }
            }
            "--monitor" => {
                if i + 1 < args.len() {
                    target_mon = args[i + 1].clone();
                    i += 2;
                } else {
                    i += 1;
                }
            }
            "--monitors" => {
                if i + 1 < args.len() {
                    monitors = args[i + 1]
                        .split(|c: char| c == ',' || c.is_whitespace())
                        .filter(|s| !s.is_empty())
                        .map(|s| s.to_string())
                        .collect();
                    i += 2;
                } else {
                    i += 1;
                }
            }
            "--all" => {
                target_all = true;
                i += 1;
            }
            "--mask-only" => {
                mask_only = true;
                i += 1;
            }
            "--max-recents" => {
                if i + 1 < args.len() {
                    max_recents = args[i + 1].parse().unwrap_or(15);
                    i += 2;
                } else {
                    i += 1;
                }
            }
            "--set-key" => {
                if i + 1 < args.len() {
                    set_key_name = Some(args[i + 1].clone());
                    i += 2;
                } else {
                    i += 1;
                }
            }
            "--value" => {
                if i + 1 < args.len() {
                    set_key_value = args[i + 1].clone();
                    i += 2;
                } else {
                    i += 1;
                }
            }
            _ => {
                i += 1;
            }
        }
    }

    if !conf_path.is_file() {
        return;
    }

    let Ok(raw) = fs::read_to_string(&conf_path) else {
        return;
    };

    let mut lines: Vec<String> = raw.lines().map(|l| l.to_string()).collect();

    let set_key = |lines: &mut Vec<String>, key: &str, val: &str| {
        let mut found = false;
        for line in lines.iter_mut() {
            let trimmed = line.trim_start();
            if let Some(rest) = trimmed.strip_prefix(key) {
                if rest.trim_start().starts_with('=') {
                    *line = format!("{} = {}", key, val);
                    found = true;
                    break;
                }
            }
        }
        if !found {
            lines.push(format!("{} = {}", key, val));
        }
    };

    if let Some(key) = set_key_name {
        if !key.trim().is_empty() {
            set_key(&mut lines, key.trim(), &set_key_value);
        }
    }

    if !mask_only && !wall_path.is_empty() {
        let mut existing_recents: Vec<String> = Vec::new();
        for line in &lines {
            let trimmed = line.trim_start();
            if let Some(rest) = trimmed.strip_prefix("recents") {
                let r = rest.trim_start();
                if let Some(after_eq) = r.strip_prefix('=') {
                    for item in after_eq.split('|') {
                        let s = item.trim();
                        if !s.is_empty() && s != wall_path {
                            existing_recents.push(s.to_string());
                        }
                    }
                    break;
                }
            }
        }
        let mut new_recents = vec![wall_path.clone()];
        for item in existing_recents {
            if new_recents.len() >= max_recents {
                break;
            }
            new_recents.push(item);
        }
        set_key(&mut lines, "recents", &new_recents.join("|"));
    }

    if !target_mon.is_empty() {
        if !mask_only && !wall_path.is_empty() {
            set_key(&mut lines, &format!("monitor.{}.wallpaper", target_mon), &wall_path);
        }
        if !mask_path.is_empty() {
            set_key(&mut lines, &format!("monitor.{}.mask", target_mon), &mask_path);
        }
    } else if target_all {
        for line in lines.iter_mut() {
            let trimmed = line.trim_start();
            if let Some(eq_idx) = trimmed.find('=') {
                let key = trimmed[..eq_idx].trim();
                if key.starts_with("monitor.") {
                    if !mask_only && !wall_path.is_empty() && key.ends_with(".wallpaper") {
                        *line = format!("{} = {}", key, wall_path);
                    } else if !mask_path.is_empty() && key.ends_with(".mask") {
                        *line = format!("{} = {}", key, mask_path);
                    }
                }
            }
        }
        for mon in &monitors {
            if !mask_only && !wall_path.is_empty() {
                set_key(&mut lines, &format!("monitor.{}.wallpaper", mon), &wall_path);
            }
            if !mask_path.is_empty() {
                set_key(&mut lines, &format!("monitor.{}.mask", mon), &mask_path);
            }
        }
    }

    let mut out = lines.join("\n");
    if !out.ends_with('\n') {
        out.push('\n');
    }
    if let Err(e) = crate::utils::atomic_write(&conf_path, &out) {
        eprintln!("Error escribiendo {}: {}", conf_path.display(), e);
        std::process::exit(1);
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn test_at_lightness_preserves_hue_and_sets_lightness() {
        let out = at_lightness("#325da8", 0.84);
        assert!(out.starts_with('#'));
        assert_eq!(out.len(), 7);
        let (r, g, b) = parse_hex_rgb(&out).unwrap();
        assert!(b > r && b > g);
    }

    #[test]
    fn test_achromatic_detection() {
        assert!(is_achromatic("#ffffff"));
        assert!(is_achromatic("#404040"));
        assert!(!is_achromatic("#4d8efe"));
    }

    #[test]
    fn test_build_16_monochrome_uses_neutral_only() {
        let sample = serde_json::json!({
            "colors": {
                "primary": { "dark": { "color": "#ffffff" }, "default": { "color": "#ffffff" } },
                "secondary": { "dark": { "color": "#c6c6c6" }, "default": { "color": "#c6c6c6" } }
            },
            "palettes": {
                "neutral": {
                    "5": { "color": "#101010" },
                    "15": { "color": "#242424" },
                    "25": { "color": "#3a3a3a" },
                    "35": { "color": "#545454" },
                    "40": { "color": "#5e5e5e" },
                    "50": { "color": "#767676" },
                    "60": { "color": "#909090" },
                    "70": { "color": "#ababab" },
                    "80": { "color": "#c6c6c6" },
                    "95": { "color": "#f2f2f2" }
                }
            }
        });
        let wal = build_16_from_matugen(&sample, "dark", "scheme-smart", "monochrome", "/tmp/gray.png");
        assert_eq!(wal.resolved_scheme, "monochrome");
        assert_eq!(wal.colors.get("color0").unwrap(), "#242424");
        assert!(is_achromatic(wal.colors.get("color1").unwrap()));
        assert!(is_achromatic(wal.colors.get("color9").unwrap()));
    }

    #[test]
    fn test_parse_matugen_stderr_and_white_smart_detection() {
        let stderr = "[INFO] Scheme: mode=dark, variant=\x1b[1mSchemeTonalSpot\x1b[0m\n\
                      [DEBUG matugen::color::color] 0: \x1b[32m#f2f4f2\x1b[0m\n\
                      [DEBUG matugen::color::color] 1: #cfd4cf";
        let (variant, ranked) = parse_matugen_stderr(stderr);
        assert_eq!(variant, "tonal-spot");
        assert_eq!(ranked, vec!["#f2f4f2", "#cfd4cf"]);

        let sample = serde_json::json!({
            "colors": {
                "primary": { "dark": { "color": "#b8ccb9" } },
                "secondary": { "dark": { "color": "#c0c8c1" } }
            }
        });
        assert!(should_force_monochrome_for_smart(&ranked, &sample, "dark", &variant));

        let colorful = vec!["#362aa9".to_string(), "#8b439e".to_string()];
        let colorful_json = serde_json::json!({
            "colors": {
                "primary": { "dark": { "color": "#c4c0ff" } },
                "secondary": { "dark": { "color": "#c7c4dc" } }
            }
        });
        assert!(!should_force_monochrome_for_smart(&colorful, &colorful_json, "dark", "tonal-spot"));
    }
}
