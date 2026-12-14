use regex::Regex;
use serde::{Deserialize, Serialize};
use std::collections::HashMap;
use std::fs;
use std::path::PathBuf;
use std::sync::OnceLock;

fn get_hypr_dir() -> Option<PathBuf> {
    crate::utils::xdg_config_home().map(|c| c.join("hypr"))
}

fn clean_key_for_std(k: &str) -> String {
    let k_lower = k.trim().to_lowercase();
    match k_lower.as_str() {
        "super" | "mainmod" => "WIN".to_string(),
        "shift" => "SHIFT".to_string(),
        "ctrl" | "control" => "CTRL".to_string(),
        "alt" => "ALT".to_string(),
        "space" => "SPACE".to_string(),
        "return" | "enter" => "RETURN".to_string(),
        "escape" => "ESCAPE".to_string(),
        "tab" => "TAB".to_string(),
        "backspace" => "BACKSPACE".to_string(),
        "delete" => "DELETE".to_string(),
        "insert" => "INSERT".to_string(),
        "home" => "HOME".to_string(),
        "end" => "END".to_string(),
        "prior" => "PAGE_UP".to_string(),
        "next" => "PAGE_DOWN".to_string(),
        "up" => "UP".to_string(),
        "down" => "DOWN".to_string(),
        "left" => "LEFT".to_string(),
        "right" => "RIGHT".to_string(),
        "period" => "PERIOD".to_string(),
        "comma" => "COMMA".to_string(),
        "slash" => "SLASH".to_string(),
        "print" => "PRINT".to_string(),
        _ => k_lower.to_uppercase(),
    }
}

fn key_to_lua_term(k: &str) -> String {
    let k_upper = k.trim().to_uppercase();
    match k_upper.as_str() {
        "WIN" | "SUPER" => "mainMod".to_string(),
        "SHIFT" => "SHIFT".to_string(),
        "CTRL" => "CTRL".to_string(),
        "ALT" => "ALT".to_string(),
        "SPACE" => "space".to_string(),
        "RETURN" | "ENTER" => "RETURN".to_string(),
        "ESCAPE" => "Escape".to_string(),
        "TAB" => "Tab".to_string(),
        "BACKSPACE" => "BackSpace".to_string(),
        "DELETE" => "Delete".to_string(),
        "INSERT" => "Insert".to_string(),
        "HOME" => "Home".to_string(),
        "END" => "End".to_string(),
        "PAGE_UP" => "Prior".to_string(),
        "PAGE_DOWN" => "Next".to_string(),
        "UP" => "Up".to_string(),
        "DOWN" => "Down".to_string(),
        "LEFT" => "Left".to_string(),
        "RIGHT" => "Right".to_string(),
        "PERIOD" => "period".to_string(),
        "COMMA" => "comma".to_string(),
        "SLASH" => "slash".to_string(),
        "PRINT" => "Print".to_string(),
        _ => k.to_string(),
    }
}

fn keys_to_lua_expr(keys_list: &[String]) -> String {
    let mut has_super = false;
    let mut other_keys = Vec::new();

    for k in keys_list {
        let k_upper = k.trim().to_uppercase();
        if k_upper == "WIN" || k_upper == "SUPER" {
            has_super = true;
        } else {
            other_keys.push(key_to_lua_term(k));
        }
    }

    let other_str = other_keys.join(" + ");
    if has_super {
        if !other_str.is_empty() {
            format!("mainMod .. \" + {}\"", other_str)
        } else {
            "mainMod".to_string()
        }
    } else {
        format!("\"{}\"", other_str)
    }
}

fn extract_keys_from_expr(expr: &str) -> Vec<String> {
    let expr_clean = expr
        .replace("mainMod", "SUPER")
        .replace("..", "+")
        .replace('"', "")
        .replace('\'', "");
    expr_clean
        .split('+')
        .map(|k| k.trim())
        .filter(|k| !k.is_empty())
        .map(clean_key_for_std)
        .collect()
}

fn find_bind_comma(line: &str) -> Option<(usize, usize)> {
    let idx = line.find("hl.bind(")?;
    let start = idx + 8;
    let bytes = line.as_bytes();

    let mut paren_count = 1;
    let mut in_quotes = false;
    let mut quote_char = 0u8;
    let mut escape = false;

    for i in start..bytes.len() {
        let b = bytes[i];
        if escape {
            escape = false;
            continue;
        }
        if b == b'\\' {
            escape = true;
            continue;
        }
        if b == b'"' || b == b'\'' {
            if !in_quotes {
                in_quotes = true;
                quote_char = b;
            } else if b == quote_char {
                in_quotes = false;
            }
            continue;
        }
        if !in_quotes {
            if b == b'(' {
                paren_count += 1;
            } else if b == b')' {
                paren_count -= 1;
                if paren_count <= 0 {
                    break;
                }
            } else if b == b',' && paren_count == 1 {
                return Some((start, i));
            }
        }
    }
    None
}

fn parse_bind_line(line: &str) -> Option<(String, String)> {
    let (start, c_idx) = find_bind_comma(line)?;
    let key_expr = line[start..c_idx].trim().to_string();

    let bytes = line.as_bytes();
    let mut end_idx = line.len();
    for i in (c_idx + 1..bytes.len()).rev() {
        if bytes[i] == b')' {
            end_idx = i;
            break;
        }
    }
    let action_expr = line[c_idx + 1..end_idx].trim().to_string();

    Some((key_expr, action_expr))
}

fn replace_bind_keys(line: &str, new_keys_lua: &str) -> String {
    if let Some((start, c)) = find_bind_comma(line) {
        format!("{}{}{}", &line[..start], new_keys_lua, &line[c..])
    } else {
        line.to_string()
    }
}

fn sys_prog_table_re() -> &'static Regex {
    static RE: OnceLock<Regex> = OnceLock::new();
    RE.get_or_init(|| Regex::new(r"local\s+sys_prog\s*=\s*\{([\s\S]*?)\}").unwrap())
}

fn sys_prog_line_re() -> &'static Regex {
    static RE: OnceLock<Regex> = OnceLock::new();
    RE.get_or_init(|| {
        Regex::new(r#"^\s*(\w+)\s*=\s*(?:"([^"]*)"|'([^']*)'|\[\[([\s\S]*?)\]\])"#).unwrap()
    })
}

fn title_re() -> &'static Regex {
    static RE: OnceLock<Regex> = OnceLock::new();
    RE.get_or_init(|| Regex::new(r"(?i)^--\s*Title:\s*([\w\.\-]+)").unwrap())
}

fn name_re() -> &'static Regex {
    static RE: OnceLock<Regex> = OnceLock::new();
    RE.get_or_init(|| {
        Regex::new(r#"(?i)--\s*Name:\s*"([^"]*)"(?:\s*--\s*CustomName:\s*"([^"]*)")?"#).unwrap()
    })
}

fn cmd_re() -> &'static Regex {
    static RE: OnceLock<Regex> = OnceLock::new();
    RE.get_or_init(|| {
        Regex::new(r#"hl\.dsp\.exec_cmd\(\s*(?:"((?:[^"\\]|\\.)*)"|'((?:[^'\\]|\\.)*)'|\[\[([\s\S]*?)\]\])\s*\)"#).unwrap()
    })
}

fn nonword_re() -> &'static Regex {
    static RE: OnceLock<Regex> = OnceLock::new();
    RE.get_or_init(|| Regex::new(r"\W+").unwrap())
}

fn parse_system_programs(filepath: &PathBuf) -> HashMap<String, String> {
    let mut programs = HashMap::new();
    let content = match fs::read_to_string(filepath) {
        Ok(c) => c,
        Err(_) => return programs,
    };

    let match_table = match sys_prog_table_re().captures(&content) {
        Some(c) => c.get(1).unwrap().as_str(),
        None => return programs,
    };

    let line_re = sys_prog_line_re();
    for line in match_table.lines() {
        let line_strip = line.trim().trim_end_matches(',');
        if let Some(caps) = line_re.captures(line_strip) {
            let varname = caps[1].to_string();
            let val = caps
                .get(2)
                .or_else(|| caps.get(3))
                .or_else(|| caps.get(4))
                .map(|m| m.as_str().trim())
                .unwrap_or("");
            programs.insert(varname, val.to_string());
        }
    }
    programs
}

#[derive(Serialize, Deserialize, Clone)]
struct ShortcutItem {
    id: String,
    custom_name: Option<String>,
    category: String,
    keys: Vec<String>,
    action_expr: String,
    is_system: bool,
    is_assigned: bool,
    app_variable: Option<String>,
    app_command: Option<String>,
    // Extra fields to satisfy shortcuts-viewer.qml natively
    action: String,
    command: String,
}

fn local_keybind_path(hypr_dir: &PathBuf) -> PathBuf {
    hypr_dir.join("local").join("keybinduser.local.lua")
}

fn default_hypr_lua_path(hypr_dir: &PathBuf, filename: &str) -> PathBuf {
    let in_defaults = hypr_dir.join("defaults").join(filename);
    if in_defaults.exists() {
        in_defaults
    } else {
        hypr_dir.join(filename)
    }
}

fn ensure_local_user_shortcut_file(hypr_dir: &PathBuf) -> Option<PathBuf> {
    let local_dir = hypr_dir.join("local");
    if fs::create_dir_all(&local_dir).is_err() {
        return None;
    }
    let local_file = local_keybind_path(hypr_dir);
    if !local_file.exists() {
        let base_file = default_hypr_lua_path(hypr_dir, "keybinduser.lua");
        let base_content = fs::read_to_string(&base_file).unwrap_or_else(|_| {
            "local mainMod = \"SUPER\"\n\n--Title: common.categories.apps\n".to_string()
        });
        if crate::utils::atomic_write(&local_file, &base_content).is_err() {
            return None;
        }
    }
    Some(local_file)
}

fn resolve_user_shortcut_file(shortcut_id: &str) -> Option<PathBuf> {
    let hypr_dir = get_hypr_dir()?;
    let local_file = ensure_local_user_shortcut_file(&hypr_dir)?;
    let needle = format!("--Name: \"{}\"", shortcut_id);
    if let Ok(local_content) = fs::read_to_string(&local_file) {
        if local_content.contains(&needle) {
            return Some(local_file);
        }
        // Si local_file existía de forma parcial (sin esa entrada base), copiarla desde keybinduser.lua
        // para que toda modificación recaiga exclusivamente en hypr/local/keybinduser.local.lua.
        let base_file = default_hypr_lua_path(&hypr_dir, "keybinduser.lua");
        if let Ok(base_content) = fs::read_to_string(&base_file) {
            let lines: Vec<&str> = base_content.lines().collect();
            for (idx, line) in lines.iter().enumerate() {
                if line.contains(&needle) {
                    if let Some(bind_line) = lines.get(idx + 1).filter(|l| l.contains("hl.bind(")) {
                        let mut updated = local_content.clone();
                        if !updated.ends_with('\n') && !updated.is_empty() {
                            updated.push('\n');
                        }
                        updated.push_str(line);
                        updated.push('\n');
                        updated.push_str(bind_line);
                        updated.push('\n');
                        if crate::utils::atomic_write(&local_file, &updated).is_err() {
                            return None;
                        }
                    }
                    break;
                }
            }
        }
    }
    Some(local_file)
}

fn sanitize_comment_field(s: &str) -> String {
    s.replace(['\r', '\n', '"'], " ").trim().to_string()
}

fn sanitize_cmd_field(s: &str) -> String {
    s.replace(['\r', '\n'], " ")
        .replace('\\', "\\\\")
        .replace('"', "\\\"")
}

fn sanitize_lang(s: &str) -> String {
    let clean: String = s
        .chars()
        .filter(|c| c.is_ascii_alphanumeric() || *c == '_' || *c == '-')
        .collect();
    if clean.is_empty() {
        "en".to_string()
    } else {
        clean.to_lowercase()
    }
}

fn contains_sys_prog_var(action_expr: &str, varname: &str) -> bool {
    let needle = format!("sys_prog.{}", varname);
    let bytes = action_expr.as_bytes();
    let mut start = 0;
    while let Some(pos) = action_expr[start..].find(&needle) {
        let abs_start = start + pos;
        let abs_end = abs_start + needle.len();
        let prev_ok = abs_start == 0
            || !(bytes[abs_start - 1].is_ascii_alphanumeric() || bytes[abs_start - 1] == b'_');
        let next_ok = abs_end == bytes.len()
            || !(bytes[abs_end].is_ascii_alphanumeric() || bytes[abs_end] == b'_');
        if prev_ok && next_ok {
            return true;
        }
        start = abs_start + 1;
    }
    false
}

fn write_lines_atomic(path: &PathBuf, lines: &[&str]) -> bool {
    let mut out = lines.join("\n");
    out.push('\n');
    crate::utils::atomic_write(path, &out).is_ok()
}

fn norm_keys_sig(keys: &[String]) -> String {
    keys.iter()
        .map(|k| k.trim().to_uppercase())
        .collect::<Vec<_>>()
        .join("+")
}

fn load_all_shortcuts() -> Vec<ShortcutItem> {
    let hypr_dir = match get_hypr_dir() {
        Some(d) => d,
        None => return Vec::new(),
    };
    let sys_file = default_hypr_lua_path(&hypr_dir, "keybindsys.lua");
    let user_file = default_hypr_lua_path(&hypr_dir, "keybinduser.lua");
    let local_file = local_keybind_path(&hypr_dir);

    let system_programs = parse_system_programs(&sys_file);
    let mut shortcuts: Vec<ShortcutItem> = Vec::new();

    let title_re = title_re();
    let name_re = name_re();
    let cmd_re = cmd_re();

    let parse_file = |filepath: &PathBuf, is_system: bool| -> Vec<ShortcutItem> {
        let mut parsed = Vec::new();
        let content = match fs::read_to_string(filepath) {
            Ok(c) => c,
            Err(_) => return parsed,
        };

        let mut current_category = if is_system {
            "common.categories.system"
        } else {
            "common.categories.apps"
        }.to_string();
        let mut last_name_comment: Option<String> = None;
        let mut last_custom_name: Option<String> = None;

        for line in content.lines() {
            let line_strip = line.trim();

            if let Some(caps) = title_re.captures(line_strip) {
                current_category = caps[1].to_string();
                last_name_comment = None;
                last_custom_name = None;
                continue;
            }

            if line_strip.starts_with("--") && !line_strip.contains("hl.bind(") {
                if let Some(caps) = name_re.captures(line_strip) {
                    last_name_comment = Some(caps[1].to_string());
                    last_custom_name = caps.get(2).map(|m| m.as_str().to_string());
                }
                continue;
            }

            if line_strip.contains("hl.bind(") {
                if line_strip.contains("hl.dsp.submap") || line_strip.contains("disabled_binds") {
                    continue;
                }
                let is_assigned = !line_strip.starts_with("--");
                let clean_line = line_strip.trim_start_matches('-').trim();

                let (keys_expr, action_expr) = match parse_bind_line(clean_line) {
                    Some(res) => res,
                    None => continue,
                };

                let keys_list = extract_keys_from_expr(&keys_expr);

                let mut app_cmd: Option<String> = None;
                let mut app_var: Option<String> = None;

                if is_system {
                    for (varname, cmd) in &system_programs {
                        if contains_sys_prog_var(&action_expr, varname) {
                            app_cmd = Some(cmd.clone());
                            app_var = Some(varname.clone());
                            break;
                        }
                    }
                } else if let Some(caps) = cmd_re.captures(&action_expr) {
                    let c = if let Some(m) = caps.get(1) {
                        Some(m.as_str().replace("\\\"", "\"").replace("\\\\", "\\"))
                    } else if let Some(m) = caps.get(2) {
                        Some(m.as_str().replace("\\'", "'").replace("\\\\", "\\"))
                    } else {
                        caps.get(3).map(|m| m.as_str().to_string())
                    };
                    app_cmd = c;
                }

                let id = last_name_comment.take().unwrap_or_else(|| {
                    format!("custom_shortcut_{}", parsed.len())
                });
                let custom_name = last_custom_name.take();

                let cmd_clean = app_cmd.clone().unwrap_or_else(|| action_expr.clone());
                let action_desc = custom_name.clone().unwrap_or_else(|| id.clone());

                parsed.push(ShortcutItem {
                    id,
                    custom_name,
                    category: current_category.clone(),
                    keys: if is_assigned { keys_list } else { Vec::new() },
                    action_expr: action_expr.clone(),
                    is_system,
                    is_assigned,
                    app_variable: app_var,
                    app_command: app_cmd,
                    action: action_desc,
                    command: cmd_clean,
                });
            }
        }
        parsed
    };

    shortcuts.extend(parse_file(&sys_file, true));
    let base_start_idx = shortcuts.len();
    shortcuts.extend(parse_file(&user_file, false));

    // Aplicar keybinduser.local.lua con prioridad sobre keybinduser.lua
    for mut local_item in parse_file(&local_file, false) {
        let local_sig = norm_keys_sig(&local_item.keys);
        let mut matched_idx: Option<usize> = None;

        for (idx, existing) in shortcuts.iter().enumerate().skip(base_start_idx) {
            let same_named_id = !local_item.id.starts_with("custom_shortcut_")
                && existing.id == local_item.id;
            let same_keys = !local_sig.is_empty()
                && existing.is_assigned
                && norm_keys_sig(&existing.keys) == local_sig;
            if same_named_id || same_keys {
                matched_idx = Some(idx);
                break;
            }
        }

        if let Some(idx) = matched_idx {
            if local_item.custom_name.is_none() {
                local_item.custom_name = shortcuts[idx].custom_name.clone();
                if let Some(ref cn) = local_item.custom_name {
                    local_item.action = cn.clone();
                }
            }
            shortcuts[idx] = local_item;
        } else {
            if local_item.id.starts_with("custom_shortcut_") {
                local_item.id = format!("custom_shortcut_{}", shortcuts.len());
            }
            shortcuts.push(local_item);
        }
    }

    shortcuts
}

fn update_shortcut(shortcut_id: &str, keys_list: &[String]) -> bool {
    let user_file = match resolve_user_shortcut_file(shortcut_id) {
        Some(f) if f.exists() => f,
        _ => return false,
    };

    let content = match fs::read_to_string(&user_file) {
        Ok(c) => c,
        Err(_) => return false,
    };

    let mut lines: Vec<String> = content.lines().map(|s| s.to_string()).collect();
    let mut modified = false;
    let mut target_idx = None;

    let target_needle = format!("--Name: \"{}\"", shortcut_id);

    for (idx, line) in lines.iter().enumerate() {
        if line.contains(&target_needle) {
            target_idx = Some(idx);
            continue;
        }

        if target_idx.is_some() && line.contains("hl.bind(") {
            let is_commented = line.trim().starts_with("--");
            let clean_line = line.trim_start_matches('-').trim();
            let new_keys_lua = keys_to_lua_expr(keys_list);
            let updated = replace_bind_keys(clean_line, &new_keys_lua);

            let indent = line.chars().take_while(|c| c.is_whitespace()).collect::<String>();
            let prefix = if !keys_list.is_empty() && is_commented {
                ""
            } else if is_commented {
                "-- "
            } else {
                ""
            };

            lines[idx] = format!("{}{}{}", indent, prefix, updated);
            modified = true;
            break;
        }
    }

    if modified {
        let refs: Vec<&str> = lines.iter().map(|s| s.as_str()).collect();
        return write_lines_atomic(&user_file, &refs);
    }
    false
}

fn unassign_shortcut(shortcut_id: &str) -> bool {
    let user_file = match resolve_user_shortcut_file(shortcut_id) {
        Some(f) if f.exists() => f,
        _ => return false,
    };

    let content = match fs::read_to_string(&user_file) {
        Ok(c) => c,
        Err(_) => return false,
    };

    let mut lines: Vec<String> = content.lines().map(|s| s.to_string()).collect();
    let mut modified = false;
    let mut target_idx = None;
    let target_needle = format!("--Name: \"{}\"", shortcut_id);

    for (idx, line) in lines.iter().enumerate() {
        if line.contains(&target_needle) {
            target_idx = Some(idx);
            continue;
        }
        if target_idx.is_some() && line.contains("hl.bind(") && !line.trim().starts_with("--") {
            lines[idx] = format!("-- {}", line);
            modified = true;
            break;
        }
    }

    if modified {
        let refs: Vec<&str> = lines.iter().map(|s| s.as_str()).collect();
        return write_lines_atomic(&user_file, &refs);
    }
    false
}

fn add_custom_app(app_name: &str, cmd_str: &str, keys_list: &[String]) -> serde_json::Value {
    let clean_name = sanitize_comment_field(app_name);
    let mut varname = nonword_re().replace_all(&clean_name, "").to_lowercase();
    if varname.is_empty() {
        varname = format!("customapp{}", std::process::id());
    }

    let shortcut_id = format!("config.shortcuts.{}", varname);
    let mut ok = false;
    if let Some(hypr_dir) = get_hypr_dir() {
        if let Some(user_file) = ensure_local_user_shortcut_file(&hypr_dir) {
            let keys_lua = if !keys_list.is_empty() {
                keys_to_lua_expr(keys_list)
            } else {
                "\"\"".to_string()
            };
            let comment_prefix = if keys_list.is_empty() { "-- " } else { "" };
            let cmd_escaped = sanitize_cmd_field(cmd_str);

            if let Ok(mut content) = fs::read_to_string(&user_file) {
                if !content.is_empty() && !content.ends_with('\n') {
                    content.push('\n');
                }
                content.push_str(&format!(
                    "\n--Name: \"{}\" --CustomName: \"{}\"\n{}hl.bind({}, hl.dsp.exec_cmd(\"{}\"))\n",
                    shortcut_id, clean_name, comment_prefix, keys_lua, cmd_escaped
                ));
                ok = crate::utils::atomic_write(&user_file, &content).is_ok();
            }
        }
    }

    serde_json::json!({
        "success": ok,
        "id": shortcut_id,
        "variable": null
    })
}

fn delete_custom_app_from_content(content: &str, clean_id: &str) -> Option<String> {
    let lines: Vec<&str> = content.lines().collect();
    let mut new_lines: Vec<&str> = Vec::with_capacity(lines.len());
    let mut deleting_entry = false;
    let mut removed = false;
    let target_needle = format!("--Name: \"{}\"", clean_id);

    for line in lines {
        if deleting_entry {
            if line.contains("hl.bind(") {
                deleting_entry = false;
                removed = true;
                continue;
            }
            if line.trim().is_empty() || line.trim_start().starts_with("--") {
                continue;
            }
            deleting_entry = false;
        }
        if line.contains(&target_needle) {
            while new_lines.last().map_or(false, |l| l.trim().is_empty()) {
                new_lines.pop();
            }
            deleting_entry = true;
            removed = true;
            continue;
        }
        new_lines.push(line);
    }

    if !removed {
        return None;
    }
    let mut out = new_lines.join("\n");
    out.push('\n');
    Some(out)
}

fn delete_custom_app(shortcut_id: &str) -> bool {
    let clean_id = sanitize_comment_field(shortcut_id);
    if clean_id.is_empty() {
        return false;
    }
    let user_file = match resolve_user_shortcut_file(&clean_id) {
        Some(f) if f.exists() => f,
        _ => return false,
    };

    let content = match fs::read_to_string(&user_file) {
        Ok(c) => c,
        Err(_) => return false,
    };

    let Some(updated) = delete_custom_app_from_content(&content, &clean_id) else {
        return false;
    };
    crate::utils::atomic_write(&user_file, &updated).is_ok()
}

fn edit_app_shortcut(shortcut_id: &str, new_name: &str, new_cmd: &str, new_keys: &[String]) -> bool {
    let clean_id = sanitize_comment_field(shortcut_id);
    let clean_name = sanitize_comment_field(new_name);
    let user_file = match resolve_user_shortcut_file(&clean_id) {
        Some(f) if f.exists() => f,
        _ => return false,
    };

    let content = match fs::read_to_string(&user_file) {
        Ok(c) => c,
        Err(_) => return false,
    };

    let mut lines: Vec<String> = content.lines().map(|s| s.to_string()).collect();
    let mut target_idx = None;
    let mut bind_idx = None;
    let target_needle = format!("--Name: \"{}\"", clean_id);

    for (idx, line) in lines.iter().enumerate() {
        if line.contains(&target_needle) {
            target_idx = Some(idx);
            continue;
        }
        if target_idx.is_some() && line.contains("hl.bind(") {
            bind_idx = Some(idx);
            break;
        }
    }

    let (t_idx, b_idx) = match (target_idx, bind_idx) {
        (Some(t), Some(b)) => (t, b),
        _ => return false,
    };

    lines[t_idx] = format!("--Name: \"{}\" --CustomName: \"{}\"", clean_id, clean_name);

    let new_keys_lua = if !new_keys.is_empty() {
        keys_to_lua_expr(new_keys)
    } else {
        "\"\"".to_string()
    };
    let comment_prefix = if new_keys.is_empty() { "-- " } else { "" };
    let cmd_escaped = sanitize_cmd_field(new_cmd);
    lines[b_idx] = format!("{}hl.bind({}, hl.dsp.exec_cmd(\"{}\"))", comment_prefix, new_keys_lua, cmd_escaped);

    let refs: Vec<&str> = lines.iter().map(|s| s.as_str()).collect();
    write_lines_atomic(&user_file, &refs)
}

pub fn run(args: &[String]) {
    let cmd = args.first().map(|s| s.as_str()).unwrap_or("list");

    match cmd {
        "list" => {
            let list = load_all_shortcuts();
            if let Ok(json_str) = serde_json::to_string_pretty(&list) {
                let lang = sanitize_lang(args.get(1).map(|s| s.as_str()).unwrap_or("es_ar"));
                if let Some(cache_dir) = crate::utils::xdg_cache_home() {
                    let cache_file = cache_dir.join(format!("qs_shortcuts_{}.json", lang));
                    let _ = crate::utils::atomic_write(&cache_file, &json_str);
                }
                println!("{}", json_str);
            }
        }
        "set" => {
            let shortcut_id = args.get(1).map(|s| s.as_str()).unwrap_or("");
            let keys_str = args.get(2).map(|s| s.as_str()).unwrap_or("");
            let keys: Vec<String> = if !keys_str.is_empty() {
                keys_str.split('+').map(|s| s.trim().to_string()).filter(|s| !s.is_empty()).collect()
            } else {
                Vec::new()
            };
            let success = update_shortcut(shortcut_id, &keys);
            println!("{}", serde_json::json!({ "success": success }));
        }
        "unassign" => {
            let shortcut_id = args.get(1).map(|s| s.as_str()).unwrap_or("");
            let success = unassign_shortcut(shortcut_id);
            println!("{}", serde_json::json!({ "success": success }));
        }
        "add" => {
            let app_name = args.get(1).map(|s| s.as_str()).unwrap_or("");
            let cmd_str = args.get(2).map(|s| s.as_str()).unwrap_or("");
            let keys_str = args.get(3).map(|s| s.as_str()).unwrap_or("");
            let keys: Vec<String> = if !keys_str.is_empty() {
                keys_str.split('+').map(|s| s.trim().to_string()).filter(|s| !s.is_empty()).collect()
            } else {
                Vec::new()
            };
            let res = add_custom_app(app_name, cmd_str, &keys);
            println!("{}", res);
        }
        "delete" => {
            let shortcut_id = args.get(1).map(|s| s.as_str()).unwrap_or("");
            let success = delete_custom_app(shortcut_id);
            println!("{}", serde_json::json!({ "success": success }));
        }
        "edit_app" => {
            let shortcut_id = args.get(1).map(|s| s.as_str()).unwrap_or("");
            let new_name = args.get(2).map(|s| s.as_str()).unwrap_or("");
            let new_cmd = args.get(3).map(|s| s.as_str()).unwrap_or("");
            let keys_str = args.get(4).map(|s| s.as_str()).unwrap_or("");
            let keys: Vec<String> = if !keys_str.is_empty() {
                keys_str.split('+').map(|s| s.trim().to_string()).filter(|s| !s.is_empty()).collect()
            } else {
                Vec::new()
            };
            let success = edit_app_shortcut(shortcut_id, new_name, new_cmd, &keys);
            println!("{}", serde_json::json!({ "success": success }));
        }
        _ => {
            eprintln!("Unknown shortcuts command: {}", cmd);
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn test_lua_escaping_sanitize_cmd_and_comment() {
        assert_eq!(
            sanitize_cmd_field("sh -c \"echo \\hi\"\nnext\r"),
            "sh -c \\\"echo \\\\hi\\\" next "
        );
        assert_eq!(sanitize_comment_field("  My \"App\"\n "), "My  App");
    }

    #[test]
    fn test_contains_sys_prog_var_word_boundaries() {
        assert!(contains_sys_prog_var("hl.dsp.exec_cmd(sys_prog.term)", "term"));
        assert!(contains_sys_prog_var("sys_prog.term", "term"));
        assert!(!contains_sys_prog_var("hl.dsp.exec_cmd(sys_prog.terminal)", "term"));
        assert!(!contains_sys_prog_var("my_sys_prog.term", "term"));
        assert!(!contains_sys_prog_var("sys_prog.term_alt", "term"));
    }

    #[test]
    fn test_delete_custom_app_removes_only_target_entry() {
        let src = r#"--@Title: "Custom"

--Name: "custom_1"
--@Name: "App One"
hl.bind(mainMod .. " + A", hl.dsp.exec_cmd("app1"))

--Name: "custom_2"
--@Name: "App Two"
hl.bind(mainMod .. " + B", hl.dsp.exec_cmd("app2"))
"#;
        let updated = delete_custom_app_from_content(src, "custom_1").expect("should delete");
        assert!(!updated.contains("custom_1"));
        assert!(!updated.contains("app1"));
        assert!(updated.contains("custom_2"));
        assert!(updated.contains("app2"));

        assert!(delete_custom_app_from_content(src, "nonexistent").is_none());
    }
}
