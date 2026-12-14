use serde::Serialize;
use std::collections::{HashMap, HashSet};
use std::env;
use std::fs::{self, File};
use std::io::{BufRead, BufReader};
use std::path::{Path, PathBuf};
use std::process::Command;

#[derive(Serialize)]
#[serde(rename_all = "camelCase")]
pub struct PkgCatalogEntry {
    pub pkg: String,
    pub installed: bool,
    pub repo_type: String,
    pub name: String,
    pub description: String,
    pub desktop_id: String,
    pub icon_url: String,
}

struct AppStreamEntry {
    name: String,
    summary: String,
    desktop_id: String,
    icon_name: String,
    icon_path: String,
}

struct RepoEntry {
    description: String,
    repo_type: String,
}

struct DesktopMeta {
    desktop_id: String,
    name: String,
    comment: String,
    icon: String,
    has_dir_mime: bool,
}

fn strip_gzip_header(data: &[u8]) -> Option<&[u8]> {
    if data.len() < 18 || data[0] != 0x1f || data[1] != 0x8b || data[2] != 0x08 {
        return None;
    }
    let flg = data[3];
    let mut pos = 10usize;
    if flg & 0x04 != 0 {
        if pos + 2 > data.len() {
            return None;
        }
        let xlen = u16::from_le_bytes([data[pos], data[pos + 1]]) as usize;
        pos += 2 + xlen;
    }
    if flg & 0x08 != 0 {
        while pos < data.len() && data[pos] != 0 {
            pos += 1;
        }
        pos += 1;
    }
    if flg & 0x10 != 0 {
        while pos < data.len() && data[pos] != 0 {
            pos += 1;
        }
        pos += 1;
    }
    if flg & 0x02 != 0 {
        pos += 2;
    }
    if pos + 8 > data.len() {
        return None;
    }
    Some(&data[pos..data.len() - 8])
}

fn xml_unescape(s: &str) -> String {
    s.replace("&amp;", "&")
        .replace("&lt;", "<")
        .replace("&gt;", ">")
        .replace("&quot;", "\"")
        .replace("&apos;", "'")
}

fn extract_tag_text(block: &str, tag: &str, lang_prefs: &[String]) -> String {
    let open_prefix = format!("<{}", tag);
    let close_tag = format!("</{}>", tag);
    let mut default_val = String::new();
    let mut best_lang_val = String::new();
    let mut best_lang_rank = usize::MAX;

    let mut search_from = 0usize;
    while let Some(rel_start) = block[search_from..].find(&open_prefix) {
        let start = search_from + rel_start;
        let after_prefix = start + open_prefix.len();
        if after_prefix >= block.len() {
            break;
        }
        let next_ch = block.as_bytes()[after_prefix];
        if next_ch != b'>' && next_ch != b' ' && next_ch != b'\t' {
            search_from = after_prefix;
            continue;
        }
        let gt_rel = match block[start..].find('>') {
            Some(g) => g,
            None => break,
        };
        let header = &block[start..start + gt_rel];
        let content_start = start + gt_rel + 1;
        let end_rel = match block[content_start..].find(&close_tag) {
            Some(e) => e,
            None => break,
        };
        let raw_val = block[content_start..content_start + end_rel].trim();
        let val = xml_unescape(raw_val);

        if let Some(lang_idx) = header.find("xml:lang=\"") {
            let l_start = lang_idx + "xml:lang=\"".len();
            if let Some(l_end) = header[l_start..].find('"') {
                let tag_lang = &header[l_start..l_start + l_end];
                for (rank, pref) in lang_prefs.iter().enumerate() {
                    if tag_lang.eq_ignore_ascii_case(pref) && rank < best_lang_rank && !val.is_empty() {
                        best_lang_rank = rank;
                        best_lang_val = val.clone();
                    }
                }
            }
        } else if default_val.is_empty() && !val.is_empty() {
            default_val = val;
        }
        search_from = content_start + end_rel + close_tag.len();
    }

    if !best_lang_val.is_empty() {
        best_lang_val
    } else {
        default_val
    }
}

fn extract_launchable_desktop(block: &str) -> String {
    let needle = "<launchable type=\"desktop-id\">";
    if let Some(s) = block.find(needle) {
        let cs = s + needle.len();
        if let Some(e) = block[cs..].find("</launchable>") {
            return xml_unescape(block[cs..cs + e].trim());
        }
    }
    String::new()
}

fn extract_cached_icon(block: &str) -> String {
    let mut search_from = 0usize;
    while let Some(rel) = block[search_from..].find("<icon ") {
        let start = search_from + rel;
        let gt_rel = match block[start..].find('>') {
            Some(g) => g,
            None => break,
        };
        let header = &block[start..start + gt_rel];
        let cs = start + gt_rel + 1;
        let end_rel = match block[cs..].find("</icon>") {
            Some(e) => e,
            None => break,
        };
        if header.contains("type=\"cached\"") {
            let icon_file = xml_unescape(block[cs..cs + end_rel].trim());
            if !icon_file.is_empty() {
                return icon_file;
            }
        }
        search_from = cs + end_rel + "</icon>".len();
    }
    String::new()
}

fn resolve_swcatalog_icon(icon_file: &str, catalog_stem: &str) -> String {
    if icon_file.is_empty() {
        return String::new();
    }
    let dirs = match catalog_stem {
        "core" => vec!["archlinux-arch-core", "archlinux-arch-extra"],
        "multilib" => vec!["archlinux-arch-multilib", "archlinux-arch-extra"],
        _ => vec!["archlinux-arch-extra", "archlinux-arch-core", "archlinux-arch-multilib"],
    };
    let sizes = ["128x128", "64x64", "48x48"];
    let base = Path::new("/usr/share/swcatalog/icons");
    for d in dirs {
        for sz in sizes {
            let p = base.join(d).join(sz).join(icon_file);
            if p.is_file() {
                return format!("file://{}", p.to_string_lossy());
            }
        }
    }
    String::new()
}

fn appstream_rank(pkgname: &str, desktop_id: &str) -> u8 {
    let expected = format!("{}.desktop", pkgname);
    if desktop_id.eq_ignore_ascii_case(&expected) {
        0
    } else if desktop_id.contains("server") || desktop_id.contains("client") {
        2
    } else {
        1
    }
}

fn load_appstream_entries(
    target_pkgs: &HashSet<String>,
    lang_prefs: &[String],
) -> HashMap<String, AppStreamEntry> {
    let mut out: HashMap<String, AppStreamEntry> = HashMap::new();
    let xml_dir = Path::new("/usr/share/swcatalog/xml");
    let rd = match fs::read_dir(xml_dir) {
        Ok(r) => r,
        Err(_) => return out,
    };

    for entry in rd.flatten() {
        let path = entry.path();
        let fname = match path.file_name().and_then(|n| n.to_str()) {
            Some(s) => s.to_string(),
            None => continue,
        };
        if !fname.ends_with(".xml.gz") {
            continue;
        }
        let stem = fname.trim_end_matches(".xml.gz");
        let raw = match fs::read(&path) {
            Ok(b) => b,
            Err(_) => continue,
        };
        let deflate_slice = match strip_gzip_header(&raw) {
            Some(s) => s,
            None => continue,
        };
        let decompressed = match miniz_oxide::inflate::decompress_to_vec_with_limit(
            deflate_slice,
            32 * 1024 * 1024,
        ) {
            Ok(d) => d,
            Err(_) => continue,
        };
        let xml = String::from_utf8_lossy(&decompressed);

        let mut pos = 0usize;
        while let Some(rel_comp) = xml[pos..].find("<component") {
            let comp_start = pos + rel_comp;
            let comp_end_rel = match xml[comp_start..].find("</component>") {
                Some(e) => e,
                None => break,
            };
            let comp_block = &xml[comp_start..comp_start + comp_end_rel + "</component>".len()];
            pos = comp_start + comp_end_rel + "</component>".len();

            let pkgname = extract_tag_text(comp_block, "pkgname", lang_prefs);
            if pkgname.is_empty() || !target_pkgs.contains(&pkgname) {
                continue;
            }
            let desktop_id = extract_launchable_desktop(comp_block);
            if let Some(existing) = out.get(&pkgname) {
                if appstream_rank(&pkgname, &existing.desktop_id) <= appstream_rank(&pkgname, &desktop_id) {
                    continue;
                }
            }

            let name = extract_tag_text(comp_block, "name", lang_prefs);
            let summary = extract_tag_text(comp_block, "summary", lang_prefs);
            let icon_file = extract_cached_icon(comp_block);
            let icon_path = resolve_swcatalog_icon(&icon_file, stem);
            let icon_name = icon_file
                .rsplit('/')
                .next()
                .unwrap_or("")
                .split('.')
                .next()
                .unwrap_or("")
                .to_string();

            out.insert(
                pkgname,
                AppStreamEntry {
                    name,
                    summary,
                    desktop_id,
                    icon_name,
                    icon_path,
                },
            );
        }
    }

    out
}

fn query_installed_pkgs(pkgs: &[String]) -> HashSet<String> {
    let mut installed = HashSet::new();
    if let Ok(output) = Command::new("pacman")
        .arg("-Q")
        .args(pkgs)
        .env("LC_ALL", "C")
        .output()
    {
        let stdout = String::from_utf8_lossy(&output.stdout);
        for line in stdout.lines() {
            if let Some(pkg) = line.split_whitespace().next() {
                installed.insert(pkg.to_string());
            }
        }
    }
    installed
}

fn parse_si_output(stdout: &str, default_repo_type: &str, map: &mut HashMap<String, RepoEntry>) {
    let mut cur_name = String::new();
    let mut cur_desc = String::new();
    let mut cur_repo = String::new();

    let flush = |name: &str, desc: &str, repo: &str, map: &mut HashMap<String, RepoEntry>| {
        if !name.is_empty() && !map.contains_key(name) {
            let rtype = if repo.eq_ignore_ascii_case("aur") {
                "aur".to_string()
            } else {
                default_repo_type.to_string()
            };
            map.insert(
                name.to_string(),
                RepoEntry {
                    description: desc.to_string(),
                    repo_type: rtype,
                },
            );
        }
    };

    for line in stdout.lines() {
        if line.trim().is_empty() {
            flush(&cur_name, &cur_desc, &cur_repo, map);
            cur_name.clear();
            cur_desc.clear();
            cur_repo.clear();
            continue;
        }
        if let Some((k, v)) = line.split_once(':') {
            let key = k.trim();
            let val = v.trim();
            if key == "Repository" {
                cur_repo = val.to_string();
            } else if key == "Name" {
                cur_name = val.to_string();
            } else if key == "Description" {
                cur_desc = val.to_string();
            }
        }
    }
    flush(&cur_name, &cur_desc, &cur_repo, map);
}

fn query_repo_metadata(pkgs: &[String]) -> HashMap<String, RepoEntry> {
    let mut map = HashMap::new();
    if let Ok(output) = Command::new("pacman")
        .arg("-Si")
        .args(pkgs)
        .env("LC_ALL", "C")
        .output()
    {
        let stdout = String::from_utf8_lossy(&output.stdout);
        parse_si_output(&stdout, "pacman", &mut map);
    }

    let missing: Vec<String> = pkgs
        .iter()
        .filter(|p| !map.contains_key(*p))
        .cloned()
        .collect();
    if !missing.is_empty() {
        for helper in ["paru", "yay"] {
            if let Ok(output) = Command::new(helper)
                .arg("-Si")
                .args(&missing)
                .env("LC_ALL", "C")
                .output()
            {
                let stdout = String::from_utf8_lossy(&output.stdout);
                parse_si_output(&stdout, "aur", &mut map);
                break;
            }
        }
    }

    map
}

fn parse_desktop_file(path: &Path, lang_prefs: &[String]) -> Option<DesktopMeta> {
    let file = File::open(path).ok()?;
    let reader = BufReader::new(file);
    let mut in_entry = false;
    let mut name = String::new();
    let mut loc_name = String::new();
    let mut loc_name_rank = usize::MAX;
    let mut comment = String::new();
    let mut loc_comment = String::new();
    let mut loc_comment_rank = usize::MAX;
    let mut icon = String::new();
    let mut no_display = false;
    let mut hidden = false;
    let mut has_dir_mime = false;

    for line_res in reader.lines() {
        let line = match line_res {
            Ok(l) => l,
            Err(_) => continue,
        };
        let s = line.trim();
        if s.is_empty() || s.starts_with('#') {
            continue;
        }
        if s.starts_with('[') {
            in_entry = s == "[Desktop Entry]";
            continue;
        }
        if !in_entry {
            continue;
        }
        if let Some((k, v)) = s.split_once('=') {
            let key = k.trim();
            let val = v.trim();
            if key == "NoDisplay" && val.eq_ignore_ascii_case("true") {
                no_display = true;
            } else if key == "Hidden" && val.eq_ignore_ascii_case("true") {
                hidden = true;
            } else if key == "MimeType" && val.contains("inode/directory") {
                has_dir_mime = true;
            } else if key == "Name" {
                name = val.to_string();
            } else if key.starts_with("Name[") && key.ends_with(']') {
                let l = &key[5..key.len() - 1];
                for (rank, pref) in lang_prefs.iter().enumerate() {
                    if l.eq_ignore_ascii_case(pref) && rank < loc_name_rank {
                        loc_name_rank = rank;
                        loc_name = val.to_string();
                    }
                }
            } else if key == "Comment" {
                comment = val.to_string();
            } else if key.starts_with("Comment[") && key.ends_with(']') {
                let l = &key[8..key.len() - 1];
                for (rank, pref) in lang_prefs.iter().enumerate() {
                    if l.eq_ignore_ascii_case(pref) && rank < loc_comment_rank {
                        loc_comment_rank = rank;
                        loc_comment = val.to_string();
                    }
                }
            } else if key == "Icon" {
                icon = val.to_string();
            }
        }
    }

    if no_display || hidden || name.is_empty() {
        return None;
    }

    let desktop_id = path
        .file_name()
        .and_then(|n| n.to_str())
        .unwrap_or("")
        .to_string();
    Some(DesktopMeta {
        desktop_id,
        name: if !loc_name.is_empty() { loc_name } else { name },
        comment: if !loc_comment.is_empty() { loc_comment } else { comment },
        icon,
        has_dir_mime,
    })
}

fn query_installed_desktops(
    installed: &HashSet<String>,
    appstream: &HashMap<String, AppStreamEntry>,
    lang_prefs: &[String],
) -> HashMap<String, DesktopMeta> {
    let mut result = HashMap::new();
    if installed.is_empty() {
        return result;
    }

    let mut pkg_args: Vec<&str> = installed.iter().map(|s| s.as_str()).collect();
    pkg_args.sort_unstable();

    let output = match Command::new("pacman")
        .arg("-Ql")
        .args(&pkg_args)
        .env("LC_ALL", "C")
        .output()
    {
        Ok(o) => o,
        Err(_) => return result,
    };

    let mut best_by_pkg: HashMap<String, DesktopMeta> = HashMap::new();
    let stdout = String::from_utf8_lossy(&output.stdout);
    for line in stdout.lines() {
        let Some((pkg_name, file_path)) = line.split_once(' ') else {
            continue;
        };
        let pkg_name = pkg_name.trim();
        let p_str = file_path.trim();
        if !p_str.ends_with(".desktop") || !p_str.contains("/applications/") {
            continue;
        }
        let p = Path::new(p_str);
        let Some(meta) = parse_desktop_file(p, lang_prefs) else {
            continue;
        };
        let preferred_id = appstream
            .get(pkg_name)
            .map(|a| a.desktop_id.as_str())
            .unwrap_or("");
        if let Some(existing) = best_by_pkg.get(pkg_name) {
            if !preferred_id.is_empty() && existing.desktop_id == preferred_id {
                continue;
            }
            if (!preferred_id.is_empty() && meta.desktop_id == preferred_id)
                || (meta.has_dir_mime && !existing.has_dir_mime)
            {
                best_by_pkg.insert(pkg_name.to_string(), meta);
            }
        } else {
            best_by_pkg.insert(pkg_name.to_string(), meta);
        }
    }

    result.extend(best_by_pkg);
    result
}

fn detect_active_icon_theme() -> String {
    if let Some(cfg) = crate::utils::xdg_config_home() {
        for rel in ["qt6ct/qt6ct.conf", "qt5ct/qt5ct.conf", "gtk-3.0/settings.ini"] {
            let p = cfg.join(rel);
            if let Ok(text) = fs::read_to_string(&p) {
                for line in text.lines() {
                    let s = line.trim();
                    if let Some((k, v)) = s.split_once('=') {
                        let key = k.trim();
                        if key == "icon_theme" || key == "gtk-icon-theme-name" {
                            let val = v.trim().trim_matches('"');
                            if !val.is_empty() {
                                return val.to_string();
                            }
                        }
                    }
                }
            }
        }
    }
    "hicolor".to_string()
}

fn collect_icon_roots(active_theme: &str) -> Vec<PathBuf> {
    let mut dirs = Vec::new();
    let mut bases = Vec::new();
    if let Some(data_home) = crate::utils::xdg_data_home() {
        bases.push(data_home.join("icons"));
        bases.push(data_home.join("flatpak/exports/share/icons"));
    }
    if let Some(home) = crate::utils::home_dir() {
        bases.push(home.join(".icons"));
    }
    bases.push(PathBuf::from("/var/lib/flatpak/exports/share/icons"));
    let xdg_data_dirs = env::var("XDG_DATA_DIRS")
        .unwrap_or_else(|_| "/usr/local/share:/usr/share".to_string());
    for d in xdg_data_dirs.split(':') {
        let trimmed = d.trim();
        if !trimmed.is_empty() {
            let p = Path::new(trimmed).join("icons");
            if !bases.contains(&p) {
                bases.push(p);
            }
        }
    }

    let mut themes = Vec::new();
    if !active_theme.is_empty() && active_theme != "hicolor" {
        themes.push(active_theme.to_string());
    }
    for extra in ["WhiteSur", "Papirus", "Reversal-black", "Tela-red", "hicolor"] {
        if !themes.iter().any(|t| t.eq_ignore_ascii_case(extra)) {
            themes.push(extra.to_string());
        }
    }

    for theme in themes {
        for base in &bases {
            let tdir = base.join(&theme);
            if tdir.is_dir() {
                dirs.push(tdir);
            }
        }
    }
    dirs.push(PathBuf::from("/usr/share/pixmaps"));
    dirs
}

fn register_icon_file(p: &Path, index: &mut HashMap<String, String>) {
    if !p.is_file() {
        return;
    }
    let Some(fname) = p.file_name().and_then(|s| s.to_str()) else {
        return;
    };
    let stem_opt = fname
        .strip_suffix(".svg")
        .or_else(|| fname.strip_suffix(".png"))
        .or_else(|| fname.strip_suffix(".xpm"));
    if let Some(stem) = stem_opt {
        let key = stem.to_lowercase();
        index
            .entry(key)
            .or_insert_with(|| format!("file://{}", p.to_string_lossy()));
    }
}

fn register_icon_dir(dir: &Path, index: &mut HashMap<String, String>) {
    let Ok(rd) = fs::read_dir(dir) else {
        return;
    };
    for entry in rd.flatten() {
        register_icon_file(&entry.path(), index);
    }
}

fn build_icon_index(roots: &[PathBuf]) -> HashMap<String, String> {
    let mut index: HashMap<String, String> = HashMap::new();
    let size_prefs = [
        "scalable/apps",
        "apps/scalable",
        "256x256/apps",
        "128x128/apps",
        "64x64/apps",
        "48x48/apps",
        "apps/64",
        "apps/48",
    ];

    for root in roots {
        for sub in &size_prefs {
            let sub_dir = root.join(sub);
            if sub_dir.is_dir() {
                register_icon_dir(&sub_dir, &mut index);
            }
        }
        register_icon_dir(root, &mut index);
        for entry in walkdir::WalkDir::new(root)
            .max_depth(4)
            .follow_links(true)
            .into_iter()
            .flatten()
        {
            register_icon_file(entry.path(), &mut index);
        }
    }
    index
}

fn find_icon_in_index(candidates: &[String], index: &HashMap<String, String>) -> String {
    if candidates.is_empty() {
        return String::new();
    }
    for c in candidates {
        if c.starts_with('/') && Path::new(c).is_file() {
            return format!("file://{}", c);
        }
    }

    for raw in candidates {
        let key = raw
            .trim()
            .trim_end_matches(".svg")
            .trim_end_matches(".png")
            .trim_end_matches(".xpm")
            .to_lowercase();
        if !key.is_empty() {
            if let Some(url) = index.get(&key) {
                return url.clone();
            }
        }
    }
    String::new()
}

fn friendly_name_from_pkg(pkg: &str) -> String {
    match pkg {
        "firefox" => "Firefox".to_string(),
        "zen-browser-bin" => "Zen Browser".to_string(),
        "brave-bin" => "Brave".to_string(),
        "librewolf" => "LibreWolf".to_string(),
        "chromium" => "Chromium".to_string(),
        "vivaldi" => "Vivaldi".to_string(),
        "helium-browser-bin" => "Helium".to_string(),
        "floorp-bin" => "Floorp".to_string(),
        "falkon" => "Falkon".to_string(),
        "firefox-pure" => "Firefox Pure".to_string(),
        "nautilus" => "Nautilus".to_string(),
        "dolphin" => "Dolphin".to_string(),
        "thunar" => "Thunar".to_string(),
        "pcmanfm" => "PCManFM".to_string(),
        "pcmanfm-qt" => "PCManFM-Qt".to_string(),
        "nemo" => "Nemo".to_string(),
        "yazi" => "Yazi".to_string(),
        "lf" => "lf".to_string(),
        "ranger" => "Ranger".to_string(),
        "kitty" => "Kitty".to_string(),
        "foot" => "Foot".to_string(),
        "wezterm" => "WezTerm".to_string(),
        "alacritty" => "Alacritty".to_string(),
        "ghostty" => "Ghostty".to_string(),
        _ => {
            let clean = pkg.trim_end_matches("-bin");
            let mut words = Vec::new();
            for w in clean.split('-') {
                let mut chs = w.chars();
                if let Some(first) = chs.next() {
                    words.push(format!("{}{}", first.to_uppercase(), chs.as_str()));
                }
            }
            words.join(" ")
        }
    }
}

fn icon_candidates_for_pkg(
    pkg: &str,
    desktop_opt: Option<&DesktopMeta>,
    appstream_opt: Option<&AppStreamEntry>,
) -> Vec<String> {
    let mut cands = Vec::new();
    if let Some(d) = desktop_opt {
        if !d.icon.is_empty() {
            cands.push(d.icon.clone());
        }
    }
    if let Some(a) = appstream_opt {
        if !a.icon_name.is_empty() {
            cands.push(a.icon_name.clone());
        }
        if !a.desktop_id.is_empty() {
            cands.push(a.desktop_id.trim_end_matches(".desktop").to_string());
        }
    }

    let extra: &[&str] = match pkg {
        "zen-browser-bin" => &["zen-browser", "zen", "app.zen_browser.zen"],
        "brave-bin" => &["brave-browser", "brave", "brave-desktop"],
        "librewolf" => &["librewolf", "io.gitlab.librewolf"],
        "helium-browser-bin" => &["helium-browser", "helium"],
        "floorp-bin" => &["floorp", "one.ablaze.floorp"],
        "falkon" => &["falkon", "org.kde.falkon"],
        "firefox-pure" => &["firefox", "firefox-pure"],
        "vivaldi" => &["vivaldi", "vivaldi-stable"],
        "nautilus" => &["org.gnome.nautilus", "nautilus", "system-file-manager"],
        "dolphin" => &["org.kde.dolphin", "dolphin", "system-file-manager"],
        "thunar" => &["org.xfce.thunar", "thunar", "system-file-manager"],
        "pcmanfm" => &["pcmanfm", "system-file-manager"],
        "pcmanfm-qt" => &["pcmanfm-qt", "system-file-manager"],
        "nemo" => &["nemo", "system-file-manager"],
        "yazi" => &["yazi", "utilities-terminal", "system-file-manager"],
        "lf" => &["lf", "system-file-manager", "utilities-terminal"],
        "ranger" => &["ranger", "system-file-manager", "utilities-terminal"],
        "kitty" => &["kitty", "utilities-terminal"],
        "foot" => &["foot", "utilities-terminal"],
        "wezterm" => &["org.wezfurlong.wezterm", "wezterm", "utilities-terminal"],
        "alacritty" => &["Alacritty", "alacritty", "utilities-terminal"],
        "ghostty" => &["com.mitchellh.ghostty", "ghostty", "utilities-terminal"],
        _ => &[],
    };
    for e in extra {
        cands.push((*e).to_string());
    }
    cands.push(pkg.to_string());
    cands.push(pkg.trim_end_matches("-bin").to_string());
    cands
}

fn build_lang_prefs() -> Vec<String> {
    let mut prefs = Vec::new();
    let lang = env::var("LANG").unwrap_or_default();
    if !lang.is_empty() {
        let full = lang.split('.').next().unwrap_or("");
        let base = full.split('_').next().unwrap_or("");
        if !full.is_empty() {
            prefs.push(full.to_string());
        }
        if !base.is_empty() && base != full {
            prefs.push(base.to_string());
        }
    }
    prefs
}

pub fn run(args: &[String]) {
    let pkgs: Vec<String> = args
        .iter()
        .map(|s| s.trim().to_string())
        .filter(|s| !s.is_empty())
        .collect();

    if pkgs.is_empty() {
        println!("[]");
        return;
    }

    let target_set: HashSet<String> = pkgs.iter().cloned().collect();
    let lang_prefs = build_lang_prefs();

    let installed_set = query_installed_pkgs(&pkgs);
    let repo_map = query_repo_metadata(&pkgs);
    let appstream_map = load_appstream_entries(&target_set, &lang_prefs);
    let desktop_map = query_installed_desktops(&installed_set, &appstream_map, &lang_prefs);

    let active_theme = detect_active_icon_theme();
    let icon_roots = collect_icon_roots(&active_theme);
    let icon_index = build_icon_index(&icon_roots);

    let mut out = Vec::with_capacity(pkgs.len());
    for pkg in &pkgs {
        let installed = installed_set.contains(pkg);
        let d_meta = desktop_map.get(pkg);
        let a_meta = appstream_map.get(pkg);
        let r_meta = repo_map.get(pkg);

        let name = d_meta
            .map(|d| d.name.clone())
            .filter(|s| !s.is_empty())
            .or_else(|| a_meta.map(|a| a.name.clone()).filter(|s| !s.is_empty()))
            .unwrap_or_else(|| friendly_name_from_pkg(pkg));

        let description = d_meta
            .map(|d| d.comment.clone())
            .filter(|s| !s.is_empty())
            .or_else(|| a_meta.map(|a| a.summary.clone()).filter(|s| !s.is_empty()))
            .or_else(|| r_meta.map(|r| r.description.clone()).filter(|s| !s.is_empty()))
            .unwrap_or_default();

        let desktop_id = d_meta
            .map(|d| d.desktop_id.clone())
            .filter(|s| !s.is_empty())
            .or_else(|| a_meta.map(|a| a.desktop_id.clone()).filter(|s| !s.is_empty()))
            .unwrap_or_default();

        let repo_type = r_meta
            .map(|r| r.repo_type.clone())
            .unwrap_or_else(|| "aur".to_string());

        let mut icon_url = String::new();
        if let Some(d) = d_meta {
            if !d.icon.is_empty() {
                icon_url = find_icon_in_index(&[d.icon.clone()], &icon_index);
            }
        }
        if icon_url.is_empty() {
            if let Some(a) = a_meta {
                if !a.icon_path.is_empty() {
                    icon_url = a.icon_path.clone();
                }
            }
        }
        if icon_url.is_empty() {
            let cands = icon_candidates_for_pkg(pkg, d_meta, a_meta);
            icon_url = find_icon_in_index(&cands, &icon_index);
        }

        out.push(PkgCatalogEntry {
            pkg: pkg.clone(),
            installed,
            repo_type,
            name,
            description,
            desktop_id,
            icon_url,
        });
    }

    println!("{}", serde_json::to_string(&out).unwrap_or_else(|_| "[]".to_string()));
}
