use std::env;
use std::fs::{self, File};
use std::io::{BufRead, BufReader, Read, Write};
use std::path::{Path, PathBuf};

const MAGIC: &[u8; 4] = b"Xcur";
const IMAGE_TYPE: u32 = 0xFFFD0002;

fn get_cursor_bases() -> Vec<PathBuf> {
    let home = crate::utils::home_dir();
    let mut bases = Vec::new();
    if let Some(ref h) = home {
        let p1 = h.join(".local/share/icons");
        if p1.is_dir() {
            bases.push(p1);
        }
    }
    let p2 = PathBuf::from("/usr/share/icons");
    if p2.is_dir() {
        bases.push(p2);
    }
    if let Some(ref h) = home {
        let p3 = h.join(".icons");
        if p3.is_dir() {
            bases.push(p3);
        }
    }
    bases
}

fn find_cursor_file(theme: &str, name: &str, bases: &[PathBuf], visited: &mut Vec<String>) -> Option<PathBuf> {
    if visited.iter().any(|v| v == theme) {
        return None;
    }
    visited.push(theme.to_string());

    for base in bases {
        let cdir = base.join(theme).join("cursors");
        if !cdir.is_dir() {
            continue;
        }
        let p = cdir.join(name);
        if p.exists() {
            if let Ok(canon) = fs::canonicalize(&p) {
                return Some(canon);
            }
            return Some(p);
        }
    }

    // Follow Inherits in index.theme
    for base in bases {
        let idx = base.join(theme).join("index.theme");
        if !idx.is_file() {
            continue;
        }
        if let Ok(file) = File::open(&idx) {
            let reader = BufReader::new(file);
            for line_res in reader.lines().flatten() {
                let s = line_res.trim();
                if let Some(rest) = s.strip_prefix("Inherits=") {
                    for parent in rest.split(',') {
                        let parent_trimmed = parent.trim();
                        if !parent_trimmed.is_empty() {
                            if let Some(found) = find_cursor_file(parent_trimmed, name, bases, visited) {
                                return Some(found);
                            }
                        }
                    }
                }
            }
        }
    }

    None
}

fn parse_xcursor(path: &Path) -> Option<(u32, u32, Vec<u8>)> {
    let mut file = File::open(path).ok()?;
    let mut data = Vec::new();
    file.read_to_end(&mut data).ok()?;

    if data.len() < 16 || &data[0..4] != MAGIC {
        return None;
    }

    let header_size = u32::from_le_bytes(data[4..8].try_into().ok()?) as usize;
    let ntoc = u32::from_le_bytes(data[12..16].try_into().ok()?) as usize;
    if ntoc > 10_000 {
        return None;
    }
    let toc_start = header_size;

    let mut images = Vec::new();
    for i in 0..ntoc {
        let offset = toc_start.checked_add(i.checked_mul(12)?)?;
        let end = offset.checked_add(12)?;
        if end > data.len() {
            break;
        }
        let type_ = u32::from_le_bytes(data[offset..offset + 4].try_into().ok()?);
        let subtype = u32::from_le_bytes(data[offset + 4..offset + 8].try_into().ok()?);
        let pos = u32::from_le_bytes(data[offset + 8..offset + 12].try_into().ok()?) as usize;

        if type_ == IMAGE_TYPE {
            images.push((subtype, pos));
        }
    }

    if images.is_empty() {
        return None;
    }

    // Largest subtype = highest resolution frame
    images.sort_by(|a, b| b.0.cmp(&a.0));
    let (_, pos) = images[0];

    if pos.checked_add(36)? > data.len() {
        return None;
    }

    let chunk_hdr_size = u32::from_le_bytes(data[pos..pos + 4].try_into().ok()?) as usize;
    let width = u32::from_le_bytes(data[pos + 16..pos + 20].try_into().ok()?);
    let height = u32::from_le_bytes(data[pos + 20..pos + 24].try_into().ok()?);
    if width == 0 || width > 4096 || height == 0 || height > 4096 {
        return None;
    }

    let pixel_offset = pos.checked_add(chunk_hdr_size)?;
    let expected = (width as usize)
        .checked_mul(height as usize)?
        .checked_mul(4)?;
    if pixel_offset.checked_add(expected)? > data.len() {
        return None;
    }

    let raw = &data[pixel_offset..pixel_offset + expected];
    let mut rgba = vec![0u8; expected];

    // Convert ARGB little-endian (B, G, R, A) to RGBA (R, G, B, A)
    for i in (0..expected).step_by(4) {
        rgba[i] = raw[i + 2];     // R
        rgba[i + 1] = raw[i + 1]; // G
        rgba[i + 2] = raw[i];     // B
        rgba[i + 3] = raw[i + 3]; // A
    }

    Some((width, height, rgba))
}

fn crc32(data: &[u8]) -> u32 {
    let mut crc = 0xFFFFFFFFu32;
    for &byte in data {
        crc ^= byte as u32;
        for _ in 0..8 {
            let mask = (crc & 1).wrapping_neg();
            crc = (crc >> 1) ^ (0xEDB88320 & mask);
        }
    }
    !crc
}

fn make_png_chunk(name: &[u8; 4], data: &[u8]) -> Vec<u8> {
    let mut chunk = Vec::with_capacity(12 + data.len());
    chunk.extend_from_slice(&(data.len() as u32).to_be_bytes());
    chunk.extend_from_slice(name);
    chunk.extend_from_slice(data);

    let mut crc_payload = Vec::with_capacity(4 + data.len());
    crc_payload.extend_from_slice(name);
    crc_payload.extend_from_slice(data);
    let crc = crc32(&crc_payload);
    chunk.extend_from_slice(&crc.to_be_bytes());
    chunk
}

fn write_png(path: &Path, width: u32, height: u32, rgba: &[u8]) -> Result<(), std::io::Error> {
    let mut ihdr = Vec::with_capacity(13);
    ihdr.extend_from_slice(&width.to_be_bytes());
    ihdr.extend_from_slice(&height.to_be_bytes());
    ihdr.push(8); // bit depth
    ihdr.push(6); // color type RGBA
    ihdr.push(0); // compression
    ihdr.push(0); // filter
    ihdr.push(0); // interlace

    let row_size = (width as usize) * 4;
    let mut raw_rows = Vec::with_capacity((height as usize) * (row_size + 1));
    for y in 0..(height as usize) {
        raw_rows.push(0); // filter type None
        let start = y * row_size;
        let end = start + row_size;
        raw_rows.extend_from_slice(&rgba[start..end]);
    }

    let compressed = miniz_oxide::deflate::compress_to_vec_zlib(&raw_rows, 6);

    let mut tmp_os = path.as_os_str().to_os_string();
    tmp_os.push(format!(".tmp.{}", std::process::id()));
    let tmp_path = PathBuf::from(tmp_os);
    {
        let mut out = File::create(&tmp_path)?;
        if let Err(e) = out
            .write_all(b"\x89PNG\r\n\x1a\n")
            .and_then(|_| out.write_all(&make_png_chunk(b"IHDR", &ihdr)))
            .and_then(|_| out.write_all(&make_png_chunk(b"IDAT", &compressed)))
            .and_then(|_| out.write_all(&make_png_chunk(b"IEND", b"")))
            .and_then(|_| out.flush())
        {
            let _ = fs::remove_file(&tmp_path);
            return Err(e);
        }
    }
    if let Err(e) = fs::rename(&tmp_path, path) {
        let _ = fs::remove_file(&tmp_path);
        return Err(e);
    }
    Ok(())
}

pub fn run(args: &[String]) {
    if args.len() < 2 {
        return;
    }

    let theme = &args[0];
    let names = &args[1..];

    let cache_base = crate::utils::xdg_cache_home()
        .unwrap_or_else(env::temp_dir)
        .join("qs-cursor-preview");

    let out_dir = cache_base.join(theme);
    let _ = fs::create_dir_all(&out_dir);

    let bases = get_cursor_bases();

    for name in names {
        let out_path = out_dir.join(format!("{}.png", name));

        let mut visited = Vec::new();
        let cursor_file = match find_cursor_file(theme, name, &bases, &mut visited) {
            Some(p) => p,
            None => {
                println!("{}|", name);
                continue;
            }
        };

        // Cache valid if PNG exists and is newer than source cursor
        if out_path.exists() {
            if let (Ok(out_meta), Ok(src_meta)) = (fs::metadata(&out_path), fs::metadata(&cursor_file)) {
                if let (Ok(out_mtime), Ok(src_mtime)) = (out_meta.modified(), src_meta.modified()) {
                    if out_mtime >= src_mtime {
                        println!("{}|{}", name, out_path.to_string_lossy());
                        continue;
                    }
                }
            }
        }

        let (w, h, rgba) = match parse_xcursor(&cursor_file) {
            Some(res) => res,
            None => {
                println!("{}|", name);
                continue;
            }
        };

        if write_png(&out_path, w, h, &rgba).is_ok() {
            println!("{}|{}", name, out_path.to_string_lossy());
        } else {
            println!("{}|", name);
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn temp_cursor_file(name: &str, bytes: &[u8]) -> PathBuf {
        let dir = env::temp_dir().join(format!("qs_helper_cursors_{}_{}", name, std::process::id()));
        let _ = fs::remove_dir_all(&dir);
        fs::create_dir_all(&dir).unwrap();
        let p = dir.join("cursor");
        fs::write(&p, bytes).unwrap();
        p
    }

    #[test]
    fn test_parse_xcursor_rejects_bad_magic_and_truncated() {
        let p1 = temp_cursor_file("bad_magic", b"NOTX\x10\x00\x00\x00\x00\x00\x00\x00\x01\x00\x00\x00");
        assert!(parse_xcursor(&p1).is_none());
        let _ = fs::remove_dir_all(p1.parent().unwrap());

        let p2 = temp_cursor_file("short", b"Xcur\x10\x00");
        assert!(parse_xcursor(&p2).is_none());
        let _ = fs::remove_dir_all(p2.parent().unwrap());
    }

    #[test]
    fn test_parse_xcursor_rejects_excessive_ntoc_and_overflow_offsets() {
        // ntoc = 10_001 -> rejected
        let mut data = Vec::new();
        data.extend_from_slice(b"Xcur");
        data.extend_from_slice(&16u32.to_le_bytes()); // header_size
        data.extend_from_slice(&0x0001_0000u32.to_le_bytes()); // version
        data.extend_from_slice(&10_001u32.to_le_bytes()); // ntoc
        let p1 = temp_cursor_file("ntoc_huge", &data);
        assert!(parse_xcursor(&p1).is_none());
        let _ = fs::remove_dir_all(p1.parent().unwrap());

        // header_size = u32::MAX -> checked_add overflow in toc_start
        let mut data2 = Vec::new();
        data2.extend_from_slice(b"Xcur");
        data2.extend_from_slice(&u32::MAX.to_le_bytes());
        data2.extend_from_slice(&0x0001_0000u32.to_le_bytes());
        data2.extend_from_slice(&1u32.to_le_bytes());
        let p2 = temp_cursor_file("hdr_overflow", &data2);
        assert!(parse_xcursor(&p2).is_none());
        let _ = fs::remove_dir_all(p2.parent().unwrap());
    }

    #[test]
    fn test_parse_xcursor_rejects_invalid_dimensions_and_pixel_overflow() {
        let mut data = Vec::new();
        data.extend_from_slice(b"Xcur");
        data.extend_from_slice(&16u32.to_le_bytes());
        data.extend_from_slice(&0x0001_0000u32.to_le_bytes());
        data.extend_from_slice(&1u32.to_le_bytes()); // ntoc = 1
        // TOC entry at offset 16: type, subtype, pos = 28
        data.extend_from_slice(&IMAGE_TYPE.to_le_bytes());
        data.extend_from_slice(&24u32.to_le_bytes());
        data.extend_from_slice(&28u32.to_le_bytes());
        // Image chunk header at offset 28 (36 bytes):
        data.extend_from_slice(&36u32.to_le_bytes()); // chunk_hdr_size
        data.extend_from_slice(&IMAGE_TYPE.to_le_bytes());
        data.extend_from_slice(&24u32.to_le_bytes());
        data.extend_from_slice(&1u32.to_le_bytes()); // version
        data.extend_from_slice(&5000u32.to_le_bytes()); // width > 4096 -> invalid
        data.extend_from_slice(&1u32.to_le_bytes()); // height
        data.extend_from_slice(&0u32.to_le_bytes()); // xhot
        data.extend_from_slice(&0u32.to_le_bytes()); // yhot
        data.extend_from_slice(&0u32.to_le_bytes()); // delay
        let p = temp_cursor_file("bad_dim", &data);
        assert!(parse_xcursor(&p).is_none());
        let _ = fs::remove_dir_all(p.parent().unwrap());
    }

    #[test]
    fn test_parse_xcursor_valid_1x1_bgra_to_rgba() {
        let mut data = Vec::new();
        data.extend_from_slice(b"Xcur");
        data.extend_from_slice(&16u32.to_le_bytes());
        data.extend_from_slice(&0x0001_0000u32.to_le_bytes());
        data.extend_from_slice(&1u32.to_le_bytes());
        // TOC
        data.extend_from_slice(&IMAGE_TYPE.to_le_bytes());
        data.extend_from_slice(&1u32.to_le_bytes());
        data.extend_from_slice(&28u32.to_le_bytes());
        // Chunk header (36 bytes)
        data.extend_from_slice(&36u32.to_le_bytes());
        data.extend_from_slice(&IMAGE_TYPE.to_le_bytes());
        data.extend_from_slice(&1u32.to_le_bytes());
        data.extend_from_slice(&1u32.to_le_bytes());
        data.extend_from_slice(&1u32.to_le_bytes()); // width = 1
        data.extend_from_slice(&1u32.to_le_bytes()); // height = 1
        data.extend_from_slice(&0u32.to_le_bytes());
        data.extend_from_slice(&0u32.to_le_bytes());
        data.extend_from_slice(&0u32.to_le_bytes());
        // Pixel: B=0x11, G=0x22, R=0x33, A=0x44
        data.extend_from_slice(&[0x11, 0x22, 0x33, 0x44]);

        let p = temp_cursor_file("valid_1x1", &data);
        let (w, h, rgba) = parse_xcursor(&p).expect("valid 1x1 cursor");
        assert_eq!((w, h), (1, 1));
        assert_eq!(rgba, vec![0x33, 0x22, 0x11, 0x44]);
        let _ = fs::remove_dir_all(p.parent().unwrap());
    }
}
