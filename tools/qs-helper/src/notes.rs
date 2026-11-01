use serde::{Deserialize, Serialize};
use std::collections::HashMap;
use std::fs::{self, File};
use std::io::Read;
use std::path::Path;
use std::process::Command;
use std::time::{SystemTime, UNIX_EPOCH};
use walkdir::WalkDir;

#[derive(Serialize, Deserialize, Clone, Debug)]
pub struct NoteMeta {
    pub key: String,
    pub slug: String,
    pub id: String,
    #[serde(rename = "fileName")]
    pub file_name: String,
    #[serde(rename = "filePath")]
    pub file_path: String,
    #[serde(rename = "fileModified")]
    pub file_modified: String,
    pub mtime: f64,
    pub size: u64,
    #[serde(rename = "isFolderNote")]
    pub is_folder_note: bool,
    #[serde(rename = "baseFolder")]
    pub base_folder: String,
    pub title: String,
    pub subtitle: String,
    pub tags: Vec<String>,
    pub pinned: bool,
    pub color: String,
    pub created: String,
    pub modified: String,
    #[serde(rename = "previewImages")]
    pub preview_images: Vec<String>,
    pub hash: u32,
}

#[derive(Serialize, Deserialize, Clone, Debug)]
pub struct ImageDims {
    pub width: u32,
    pub height: u32,
}

#[derive(Serialize, Deserialize, Debug)]
pub struct NotesIndexResponse {
    pub ok: bool,
    pub notes: Vec<NoteMeta>,
    pub images: HashMap<String, ImageDims>,
}

pub fn run(args: &[String]) {
    if args.is_empty() {
        eprintln!("Uso: qs-helper notes <index | paste-image | image-dims> [args...]");
        std::process::exit(1);
    }

    match args[0].as_str() {
        "index" => {
            if args.len() < 2 {
                eprintln!("Uso: qs-helper notes index <notes_dir>");
                std::process::exit(1);
            }
            cmd_index(&args[1]);
        }
        "paste-image" => {
            if args.len() < 3 {
                eprintln!("Uso: qs-helper notes paste-image <assets_dir> <base_name> [rel_prefix]");
                std::process::exit(1);
            }
            let rel_prefix = if args.len() >= 4 { &args[3] } else { "assets/" };
            cmd_paste_image(&args[1], &args[2], rel_prefix);
        }
        "image-dims" => {
            if args.len() < 2 {
                eprintln!("Uso: qs-helper notes image-dims <image_path>");
                std::process::exit(1);
            }
            cmd_image_dims(&args[1]);
        }
        unknown => {
            eprintln!("Subcomando desconocido: notes {}", unknown);
            std::process::exit(1);
        }
    }
}

// ── 1. Indexación de notas y dimensiones de imágenes ─────────────────────────

fn cmd_index(notes_dir_str: &str) {
    let notes_dir = Path::new(notes_dir_str);
    if !notes_dir.exists() || !notes_dir.is_dir() {
        let resp = NotesIndexResponse {
            ok: false,
            notes: Vec::new(),
            images: HashMap::new(),
        };
        println!("{}", serde_json::to_string(&resp).unwrap_or_default());
        return;
    }

    let mut notes = Vec::new();
    let mut images = HashMap::new();

    let walker = WalkDir::new(notes_dir).into_iter().filter_entry(|e| {
        let name = e.file_name().to_string_lossy();
        // Omitir directorios y archivos ocultos (.git, .trash, .obsidian, etc.)
        if name.starts_with('.') && name != "." {
            return false;
        }
        true
    });

    for entry in walker.filter_map(|e| e.ok()) {
        let path = entry.path();
        if !path.is_file() {
            continue;
        }

        let ext = path
            .extension()
            .and_then(|e| e.to_str())
            .unwrap_or("")
            .to_lowercase();

        let rel_path = match path.strip_prefix(notes_dir) {
            Ok(p) => p.to_string_lossy().to_string(),
            Err(_) => continue,
        };

        if ext == "md" || ext == "txt" {
            if let Some(meta) = parse_note_meta(notes_dir, path, &rel_path) {
                notes.push(meta);
            }
        } else if matches!(
            ext.as_str(),
            "png" | "jpg" | "jpeg" | "webp" | "gif" | "bmp" | "svg"
        ) {
            if let Some(dims) = parse_image_dimensions(path) {
                images.insert(rel_path, dims);
            }
        }
    }

    // Ordenar notas: fijadas primero, luego por fecha de modificación descendente
    notes.sort_by(|a, b| {
        b.pinned
            .cmp(&a.pinned)
            .then_with(|| b.mtime.partial_cmp(&a.mtime).unwrap_or(std::cmp::Ordering::Equal))
    });

    let resp = NotesIndexResponse {
        ok: true,
        notes,
        images,
    };

    println!("{}", serde_json::to_string(&resp).unwrap_or_default());
}

fn parse_note_meta(notes_dir: &Path, file_path: &Path, rel_path: &str) -> Option<NoteMeta> {
    let metadata = fs::metadata(file_path).ok()?;
    let size = metadata.len();
    let mtime_sys = metadata.modified().unwrap_or(SystemTime::now());
    let mtime_epoch = mtime_sys
        .duration_since(UNIX_EPOCH)
        .unwrap_or_default()
        .as_secs_f64();

    // Formatear fecha YYYY-MM-DD HH:MM:SS
    let file_modified = format_system_time(mtime_sys);

    // Leer encabezado del archivo (primeros 8KB) para metadatos rápidos
    let mut f = File::open(file_path).ok()?;
    let mut buf = vec![0u8; 8192.min(size as usize)];
    let bytes_read = f.read(&mut buf).ok()?;
    let head = String::from_utf8_lossy(&buf[..bytes_read]);

    let parent_path = file_path.parent().unwrap_or(notes_dir);
    let parent_name = parent_path
        .file_name()
        .and_then(|n| n.to_str())
        .unwrap_or("");
    let file_stem = file_path
        .file_stem()
        .and_then(|s| s.to_str())
        .unwrap_or("");

    // Determinar si es folder-note
    let is_folder_note = parent_path != notes_dir && parent_name == file_stem;
    let base_folder = if is_folder_note {
        parent_path.to_string_lossy().to_string()
    } else {
        notes_dir.to_string_lossy().to_string()
    };

    let slug = if is_folder_note {
        parent_name.to_string()
    } else {
        file_stem.to_string()
    };

    let (front_matter, body_start) = extract_front_matter(&head);
    let mut title = front_matter.get("title").cloned().unwrap_or_default();
    let tags = front_matter
        .get("tags")
        .map(|t| parse_tags(t))
        .unwrap_or_default();
    let pinned = front_matter
        .get("pinned")
        .map(|p| p == "true" || p == "yes" || p == "1")
        .unwrap_or(false);
    let color = front_matter.get("color").cloned().unwrap_or_default();
    let created = front_matter
        .get("created")
        .cloned()
        .unwrap_or_else(|| file_modified.clone());
    let modified = front_matter
        .get("modified")
        .cloned()
        .unwrap_or_else(|| file_modified.clone());

    // Si no hay título en frontmatter, extraer de primer heading `# Titulo`
    let body_text = &head[body_start..];
    if title.is_empty() {
        for line in body_text.lines() {
            let trimmed = line.trim();
            if let Some(h) = trimmed.strip_prefix('#') {
                let heading = h.trim_start_matches('#').trim();
                if !heading.is_empty() {
                    title = heading.to_string();
                    break;
                }
            }
        }
    }
    if title.is_empty() {
        title = slug.replace('_', " ").replace('-', " ");
    }

    // Extraer subtítulo / resumen (primera línea de texto con contenido real)
    let mut subtitle = String::new();
    for line in body_text.lines() {
        let trimmed = line.trim();
        if trimmed.is_empty() || trimmed.starts_with('#') || trimmed.starts_with("```") {
            continue;
        }
        let clean = clean_markdown_inline(trimmed);
        if !clean.is_empty() {
            subtitle = if clean.chars().count() > 120 {
                clean.chars().take(120).collect::<String>() + "…"
            } else {
                clean
            };
            break;
        }
    }

    // Extraer imágenes referenciadas en el markdown
    let mut preview_images = Vec::new();
    for line in body_text.lines() {
        let mut rem = line;
        while let Some(start) = rem.find("![") {
            if let Some(paren_start) = rem[start..].find("](") {
                let link_start = start + paren_start + 2;
                if let Some(paren_end) = rem[link_start..].find(')') {
                    let link = rem[link_start..link_start + paren_end].trim();
                    let url = link.split_whitespace().next().unwrap_or(link);
                    if !url.is_empty() && !url.starts_with("http://") && !url.starts_with("https://") {
                        preview_images.push(url.to_string());
                        if preview_images.len() >= 6 {
                            break;
                        }
                    }
                    rem = &rem[link_start + paren_end + 1..];
                    continue;
                }
            }
            break;
        }
        if preview_images.len() >= 6 {
            break;
        }
    }

    let hash = compute_simple_hash(&head);

    Some(NoteMeta {
        key: rel_path.to_string(),
        slug: slug.clone(),
        id: slug,
        file_name: rel_path.to_string(),
        file_path: file_path.to_string_lossy().to_string(),
        file_modified,
        mtime: mtime_epoch,
        size,
        is_folder_note,
        base_folder,
        title,
        subtitle,
        tags,
        pinned,
        color,
        created,
        modified,
        preview_images,
        hash,
    })
}

fn extract_front_matter(text: &str) -> (HashMap<String, String>, usize) {
    let mut map = HashMap::new();
    let trimmed = text.trim_start();
    if !trimmed.starts_with("---") {
        return (map, 0);
    }

    let rest = &trimmed[3..];
    let end_idx = match rest.find("\n---") {
        Some(idx) => idx,
        None => return (map, 0),
    };

    let yaml_block = &rest[..end_idx];
    let body_offset = (text.len() - trimmed.len()) + 3 + end_idx + 4;

    for line in yaml_block.lines() {
        let line_trim = line.trim();
        if line_trim.is_empty() || line_trim.starts_with('#') {
            continue;
        }
        if let Some((k, v)) = line_trim.split_once(':') {
            let key = k.trim().to_lowercase();
            let val = v.trim().trim_matches('"').trim_matches('\'').to_string();
            map.insert(key, val);
        }
    }

    (map, body_offset)
}

fn parse_tags(raw: &str) -> Vec<String> {
    let trimmed = raw.trim();
    if trimmed.starts_with('[') && trimmed.ends_with(']') {
        trimmed[1..trimmed.len() - 1]
            .split(',')
            .map(|s| s.trim().trim_matches('"').trim_matches('\'').to_string())
            .filter(|s| !s.is_empty())
            .collect()
    } else {
        trimmed
            .split_whitespace()
            .map(|s| s.trim_start_matches('#').to_string())
            .filter(|s| !s.is_empty())
            .collect()
    }
}

fn clean_markdown_inline(text: &str) -> String {
    let mut res = String::new();
    let mut chars = text.chars().peekable();
    while let Some(c) = chars.next() {
        match c {
            '*' | '_' | '~' | '`' => continue,
            '[' => {
                // Link text: omitir brackets
                continue;
            }
            ']' => {
                // Si le sigue (url), saltar la url
                if chars.peek() == Some(&'(') {
                    chars.next();
                    for c2 in chars.by_ref() {
                        if c2 == ')' {
                            break;
                        }
                    }
                }
            }
            _ => res.push(c),
        }
    }
    res.trim().to_string()
}

fn compute_simple_hash(s: &str) -> u32 {
    let mut hash: u32 = 5381;
    for b in s.bytes() {
        hash = ((hash << 5).wrapping_add(hash)).wrapping_add(b as u32);
    }
    hash
}

fn format_system_time(time: SystemTime) -> String {
    let dur = time.duration_since(UNIX_EPOCH).unwrap_or_default();
    let secs = dur.as_secs();
    // Conversión UTC aproximada
    let days = secs / 86400;
    let rem_secs = secs % 86400;
    let hours = rem_secs / 3600;
    let minutes = (rem_secs % 3600) / 60;
    let seconds = rem_secs % 60;

    // Algoritmo de calendario civil
    let (year, month, day) = days_to_ymd(days);
    format!(
        "{:04}-{:02}-{:02} {:02}:{:02}:{:02}",
        year, month, day, hours, minutes, seconds
    )
}

fn days_to_ymd(days_since_epoch: u64) -> (i64, u8, u8) {
    let z = days_since_epoch as i64 + 719468;
    let era = if z >= 0 { z } else { z - 146096 } / 146097;
    let doe = (z - era * 146097) as u64;
    let yoe = (doe - doe / 1460 + doe / 36524 - doe / 146096) / 365;
    let y = yoe as i64 + era * 400;
    let doy = doe - (365 * yoe + yoe / 4 - yoe / 100);
    let mp = (5 * doy + 2) / 153;
    let d = (doy - (153 * mp + 2) / 5 + 1) as u8;
    let m = (if mp < 10 { mp + 3 } else { mp - 9 }) as u8;
    let y = if m <= 2 { y + 1 } else { y };
    (y, m, d)
}

// ── 2. Decodificación de cabeceras de dimensiones de imágenes ────────────────

pub fn parse_image_dimensions(path: &Path) -> Option<ImageDims> {
    let mut f = File::open(path).ok()?;
    let mut buf = [0u8; 1024];
    let n = f.read(&mut buf).ok()?;
    if n < 8 {
        return None;
    }

    // 1. PNG: 89 50 4E 47 0D 0A 1A 0A -> IHDR a partir del byte 12
    if buf.starts_with(b"\x89PNG\r\n\x1a\n") && n >= 24 {
        let width = u32::from_be_bytes([buf[16], buf[17], buf[18], buf[19]]);
        let height = u32::from_be_bytes([buf[20], buf[21], buf[22], buf[23]]);
        return Some(ImageDims { width, height });
    }

    // 2. GIF: GIF87a o GIF89a
    if (buf.starts_with(b"GIF87a") || buf.starts_with(b"GIF89a")) && n >= 10 {
        let width = u16::from_le_bytes([buf[6], buf[7]]) as u32;
        let height = u16::from_le_bytes([buf[8], buf[9]]) as u32;
        return Some(ImageDims { width, height });
    }

    // 3. BMP: BM
    if buf.starts_with(b"BM") && n >= 26 {
        let width = u32::from_le_bytes([buf[18], buf[19], buf[20], buf[21]]);
        let height_i32 = i32::from_le_bytes([buf[22], buf[23], buf[24], buf[25]]);
        let height = height_i32.unsigned_abs();
        return Some(ImageDims { width, height });
    }

    // 4. WebP: RIFF .... WEBP
    if buf.starts_with(b"RIFF") && n >= 30 && &buf[8..12] == b"WEBP" {
        if &buf[12..16] == b"VP8 " && n >= 30 {
            // Lossy VP8
            let width = ((buf[26] as u32) | ((buf[27] as u32) << 8)) & 0x3fff;
            let height = ((buf[28] as u32) | ((buf[29] as u32) << 8)) & 0x3fff;
            return Some(ImageDims { width, height });
        } else if &buf[12..16] == b"VP8L" && n >= 25 {
            // Lossless VP8L
            let b0 = buf[21] as u32;
            let b1 = buf[22] as u32;
            let b2 = buf[23] as u32;
            let b3 = buf[24] as u32;
            let width = 1 + (b0 | ((b1 & 0x3f) << 8));
            let height = 1 + (((b1 >> 6) | (b2 << 2) | ((b3 & 0x0f) << 10)));
            return Some(ImageDims { width, height });
        } else if &buf[12..16] == b"VP8X" && n >= 30 {
            // Extended VP8X
            let width = 1 + (buf[24] as u32 | ((buf[25] as u32) << 8) | ((buf[26] as u32) << 16));
            let height = 1 + (buf[27] as u32 | ((buf[28] as u32) << 8) | ((buf[29] as u32) << 16));
            return Some(ImageDims { width, height });
        }
    }

    // 5. JPEG: FF D8
    if buf.starts_with(b"\xFF\xD8") {
        let mut idx = 2;
        while idx + 4 < n {
            if buf[idx] != 0xFF {
                break;
            }
            let marker = buf[idx + 1];
            idx += 2;
            if marker == 0xD9 || marker == 0xDA {
                // Fin de imagen o inicio de escaneo
                break;
            }
            if idx + 2 > n {
                break;
            }
            let len = u16::from_be_bytes([buf[idx], buf[idx + 1]]) as usize;
            // SOF0, SOF1, SOF2
            if marker == 0xC0 || marker == 0xC1 || marker == 0xC2 {
                if idx + 7 <= n {
                    let height = u16::from_be_bytes([buf[idx + 3], buf[idx + 4]]) as u32;
                    let width = u16::from_be_bytes([buf[idx + 5], buf[idx + 6]]) as u32;
                    return Some(ImageDims { width, height });
                }
                break;
            }
            idx += len;
        }
    }

    // 6. SVG: XML con viewBox o width/height
    let s = String::from_utf8_lossy(&buf);
    if s.contains("<svg") {
        if let Some(vb_idx) = s.find("viewBox=") {
            let quote = s[vb_idx + 8..].chars().next().unwrap_or('"');
            let rest = &s[vb_idx + 9..];
            if let Some(end_q) = rest.find(quote) {
                let parts: Vec<&str> = rest[..end_q].split_whitespace().collect();
                if parts.len() >= 4 {
                    let w: f64 = parts[2].parse().unwrap_or(0.0);
                    let h: f64 = parts[3].parse().unwrap_or(0.0);
                    if w > 0.0 && h > 0.0 {
                        return Some(ImageDims {
                            width: w.ceil() as u32,
                            height: h.ceil() as u32,
                        });
                    }
                }
            }
        }
        // Fallback para SVG genérico
        return Some(ImageDims {
            width: 256,
            height: 256,
        });
    }

    None
}

fn cmd_image_dims(path_str: &str) {
    let p = Path::new(path_str);
    if let Some(dims) = parse_image_dimensions(p) {
        println!("{}", serde_json::to_string(&dims).unwrap_or_default());
    } else {
        eprintln!("No se pudieron leer dimensiones de {}", path_str);
        std::process::exit(1);
    }
}

// ── 3. Pegado de imagen atómico y nativo en Wayland ──────────────────────────

fn cmd_paste_image(assets_dir_str: &str, base_name: &str, rel_prefix: &str) {
    let assets_dir = Path::new(assets_dir_str);
    if let Err(e) = fs::create_dir_all(assets_dir) {
        eprintln!("Error creando directorio assets {}: {}", assets_dir_str, e);
        std::process::exit(1);
    }

    // Listar tipos MIME del portapapeles
    let output = match Command::new("wl-paste").arg("-l").output() {
        Ok(out) => out,
        Err(e) => {
            eprintln!("Error ejecutando wl-paste -l: {}", e);
            std::process::exit(1);
        }
    };

    let types_str = String::from_utf8_lossy(&output.stdout);
    let mut selected_mime = "";
    let mut ext = "png";

    for line in types_str.lines() {
        let t = line.trim();
        match t.to_lowercase().as_str() {
            "image/png" => {
                selected_mime = "image/png";
                ext = "png";
                break;
            }
            "image/jpeg" | "image/jpg" => {
                selected_mime = t;
                ext = "jpg";
                break;
            }
            "image/webp" => {
                selected_mime = "image/webp";
                ext = "webp";
                break;
            }
            "image/gif" => {
                selected_mime = "image/gif";
                ext = "gif";
                break;
            }
            "image/svg+xml" => {
                selected_mime = "image/svg+xml";
                ext = "svg";
                break;
            }
            "image/bmp" | "image/x-bmp" | "image/x-ms-bmp" => {
                selected_mime = t;
                ext = "bmp";
                break;
            }
            _ => {}
        }
    }

    if !selected_mime.is_empty() {
        let dest_filename = format!("{}.{}", base_name, ext);
        let dest_path = assets_dir.join(&dest_filename);
        let tmp_path = assets_dir.join(format!("{}.{}.tmp", base_name, ext));

        let dump = Command::new("wl-paste")
            .arg("-t")
            .arg(selected_mime)
            .output();

        if let Ok(dump_out) = dump {
            if dump_out.status.success() && !dump_out.stdout.is_empty() {
                if fs::write(&tmp_path, &dump_out.stdout).is_ok() {
                    if fs::rename(&tmp_path, &dest_path).is_ok() {
                        println!("{}{}", rel_prefix, dest_filename);
                        return;
                    }
                }
                let _ = fs::remove_file(&tmp_path);
            }
        }
    }

    // Si no es imagen cruda, verificar si es text/uri-list
    if types_str.contains("text/uri-list") {
        if let Ok(uri_out) = Command::new("wl-paste").arg("-t").arg("text/uri-list").output() {
            if uri_out.status.success() {
                let uri_str = String::from_utf8_lossy(&uri_out.stdout);
                if let Some(first_line) = uri_str.lines().find(|l| !l.trim().is_empty()) {
                    let decoded_path = decode_uri_file(first_line.trim());
                    let src_path = Path::new(&decoded_path);
                    if src_path.is_file() {
                        let src_ext = src_path
                            .extension()
                            .and_then(|e| e.to_str())
                            .unwrap_or("")
                            .to_lowercase();
                        if matches!(
                            src_ext.as_str(),
                            "png" | "jpg" | "jpeg" | "webp" | "gif" | "bmp" | "svg"
                        ) {
                            let dest_filename = format!("{}.{}", base_name, src_ext);
                            let dest_path = assets_dir.join(&dest_filename);
                            if fs::copy(src_path, &dest_path).is_ok() {
                                println!("{}{}", rel_prefix, dest_filename);
                                return;
                            }
                        }
                    }
                }
            }
        }
    }

    eprintln!("No se encontró imagen válida en el portapapeles.");
    std::process::exit(1);
}

fn decode_uri_file(uri: &str) -> String {
    let raw = if let Some(stripped) = uri.strip_prefix("file://") {
        stripped
    } else {
        uri
    };

    // Percent-decoding seguro
    let mut bytes = Vec::new();
    let mut chars = raw.bytes();
    while let Some(b) = chars.next() {
        if b == b'%' {
            let h1 = chars.next().unwrap_or(0);
            let h2 = chars.next().unwrap_or(0);
            if let Ok(val) = u8::from_str_radix(
                &format!("{}{}", h1 as char, h2 as char),
                16,
            ) {
                bytes.push(val);
                continue;
            }
        }
        bytes.push(b);
    }
    String::from_utf8_lossy(&bytes).to_string()
}
