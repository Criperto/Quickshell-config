#!/usr/bin/env python3
import os
import re
import sys
import json

HOME = os.getenv("HOME")
HYPR_DIR = os.path.join(HOME, ".config/hypr")
SYSTEM_LUA = os.path.join(HYPR_DIR, "system.lua")
KEYBIND_LUA = os.path.join(HYPR_DIR, "keybind.lua")
PROGRAMS_LUA = os.path.join(HYPR_DIR, "programs.lua")

# Mapeo de teclas de Hyprland a nombres estandarizados para el frontend
KEY_MAP_TO_STD = {
    "super": "WIN",
    "mainmod": "WIN",
    "shift": "SHIFT",
    "ctrl": "CTRL",
    "control": "CTRL",
    "alt": "ALT",
    "space": "SPACE",
    "return": "RETURN",
    "enter": "RETURN",
    "escape": "ESCAPE",
    "tab": "TAB",
    "backspace": "BACKSPACE",
    "delete": "DELETE",
    "insert": "INSERT",
    "home": "HOME",
    "end": "END",
    "prior": "PAGE_UP",
    "next": "PAGE_DOWN",
    "up": "UP",
    "down": "DOWN",
    "left": "LEFT",
    "right": "RIGHT",
    "period": "PERIOD",
    "comma": "COMMA",
    "slash": "SLASH",
    "print": "PRINT",
}

# Mapeo inverso de nombres estandarizados a teclas nativas de Hyprland
KEY_MAP_TO_LUA = {
    "WIN": "mainMod",
    "SUPER": "mainMod",
    "SHIFT": "SHIFT",
    "CTRL": "CTRL",
    "ALT": "ALT",
    "SPACE": "space",
    "RETURN": "RETURN",
    "ENTER": "RETURN",
    "ESCAPE": "Escape",
    "TAB": "Tab",
    "BACKSPACE": "BackSpace",
    "DELETE": "Delete",
    "INSERT": "Insert",
    "HOME": "Home",
    "END": "End",
    "PAGE_UP": "Prior",
    "PAGE_DOWN": "Next",
    "UP": "Up",
    "DOWN": "Down",
    "LEFT": "Left",
    "RIGHT": "Right",
    "PERIOD": "period",
    "COMMA": "comma",
    "SLASH": "slash",
    "PRINT": "Print",
}

def clean_key_for_std(k):
    k = k.strip().lower()
    return KEY_MAP_TO_STD.get(k, k.upper())

def key_to_lua_term(k):
    k_upper = k.strip().upper()
    return KEY_MAP_TO_LUA.get(k_upper, k)

def keys_to_lua_expr(keys_list):
    """Convierte ['WIN', 'SHIFT', 'K'] a la expresión Lua, usando mainMod si tiene WIN/SUPER."""
    has_super = False
    other_keys = []
    for k in keys_list:
        k_upper = k.strip().upper()
        if k_upper in ("WIN", "SUPER"):
            has_super = True
        else:
            other_keys.append(key_to_lua_term(k))
            
    # Formatear el resto de teclas
    other_str = " + ".join(other_keys)
    
    if has_super:
        if other_str:
            return f'mainMod .. " + {other_str}"'
        else:
            return 'mainMod'
    else:
        return f'"{other_str}"'

def replace_bind_keys(line, new_keys_lua):
    """Reemplaza las teclas en la llamada hl.bind(keys, ...) preservando el resto de la línea."""
    idx = line.find("hl.bind(")
    if idx == -1:
        return line
    start = idx + 8
    
    paren_count = 1
    in_quotes = False
    quote_char = None
    escape = False
    comma_idx = -1
    
    for i in range(start, len(line)):
        char = line[i]
        if escape:
            escape = False
            continue
        if char == '\\':
            escape = True
            continue
        if char in ('"', "'"):
            if not in_quotes:
                in_quotes = True
                quote_char = char
            elif char == quote_char:
                in_quotes = False
            continue
        if not in_quotes:
            if char == '(':
                paren_count += 1
            elif char == ')':
                paren_count -= 1
                if paren_count <= 0:
                    break
            elif char == ',' and paren_count == 1:
                comma_idx = i
                break
                
    if comma_idx != -1:
        # Reemplazar la sección de teclas
        return line[:start] + new_keys_lua + line[comma_idx:]
    return line

def parse_programs():
    programs = {}
    if not os.path.exists(PROGRAMS_LUA):
        return programs
    with open(PROGRAMS_LUA, "r", encoding="utf-8") as f:
        content = f.read()
    
    # Buscar patrones M.varname = "cmd" o M.varname = [[cmd]]
    lines = content.splitlines()
    for line in lines:
        m = re.match(r"^\s*M\.(\w+)\s*=\s*(?:([\"'])(.*?)\2|\[\[([\s\S]*?)\]\])", line.strip())
        if m:
            varname = m.group(1)
            val = m.group(3) or m.group(4)
            programs[varname] = val.strip()
    return programs

def extract_keys_from_expr(expr):
    """Toma una expresión de teclas de Lua (ej: mainMod .. ' + SHIFT + E') y devuelve ['WIN', 'SHIFT', 'E']"""
    expr_clean = expr.replace("mainMod", "SUPER").replace("..", "+").replace('"', '').replace("'", "")
    expr_clean = re.sub(r"\s*\+\s*", "+", expr_clean)
    return [clean_key_for_std(k) for k in expr_clean.split("+") if k.strip() != ""]

def parse_bind_line(line):
    """Parsea una línea de hl.bind para extraer la expresión de la tecla y la acción."""
    idx = line.find("hl.bind(")
    if idx == -1:
        return None, None
    start = idx + 8
    
    paren_count = 1
    in_quotes = False
    quote_char = None
    escape = False
    comma_idx = -1
    
    for i in range(start, len(line)):
        char = line[i]
        if escape:
            escape = False
            continue
        if char == '\\':
            escape = True
            continue
        if char in ('"', "'"):
            if not in_quotes:
                in_quotes = True
                quote_char = char
            elif char == quote_char:
                in_quotes = False
            continue
        if not in_quotes:
            if char == '(':
                paren_count += 1
            elif char == ')':
                paren_count -= 1
                if paren_count <= 0:
                    break
            elif char == ',' and paren_count == 1:
                comma_idx = i
                break
                
    if comma_idx != -1:
        keys_expr = line[start:comma_idx].strip()
        # Encontrar el final del hl.bind
        # Para simplificar, devolvemos el resto de la línea
        action_expr = line[comma_idx+1:].strip()
        if action_expr.endswith(")"):
            action_expr = action_expr[:-1].strip()
        return keys_expr, action_expr
    return None, None

def load_all_shortcuts():
    programs = parse_programs()
    shortcuts = []
    
    def process_file(filepath, is_system):
        if not os.path.exists(filepath):
            return
            
        with open(filepath, "r", encoding="utf-8") as f:
            lines = f.readlines()
            
        current_category = "common.categories.system" if is_system else "common.categories.apps"
        last_name_comment = None
        
        for idx, line in enumerate(lines):
            line_strip = line.strip()
            
            # Detectar categoría
            match_title = re.match(r"^--\s*Title:\s*([\w\.\-]+)", line_strip, re.IGNORECASE)
            if match_title:
                current_category = match_title.group(1)
                last_name_comment = None
                continue
                
            # Detectar Name
            if line_strip.startswith("--"):
                match_name = re.search(r"--\s*Name:\s*\"([^\"]*)\"", line_strip, re.IGNORECASE)
                if match_name:
                    last_name_comment = match_name.group(1)
                continue
                
            # Detectar binding
            if "hl.bind" in line_strip:
                if "hl.dsp.submap" in line_strip or "disabled_binds" in line_strip:
                    continue
                is_assigned = not line_strip.startswith("--")
                clean_line = line_strip.lstrip("- ").strip()
                
                keys_expr, action_expr = parse_bind_line(clean_line)
                if not keys_expr:
                    continue
                    
                keys_list = extract_keys_from_expr(keys_expr)
                
                # Identificar si apunta a un programa de prog.*
                app_var = None
                app_cmd = None
                for varname, cmd in programs.items():
                    if f"prog.{varname}" in action_expr:
                        app_var = varname
                        app_cmd = cmd
                        break
                        
                shortcuts.append({
                    "id": last_name_comment or f"custom_shortcut_{len(shortcuts)}",
                    "category": current_category,
                    "keys": keys_list if is_assigned else [],
                    "action_expr": action_expr,
                    "is_system": is_system,
                    "is_assigned": is_assigned,
                    "app_variable": app_var,
                    "app_command": app_cmd
                })
                last_name_comment = None
                
    process_file(SYSTEM_LUA, is_system=True)
    process_file(KEYBIND_LUA, is_system=False)
    
    return shortcuts

def update_shortcut(shortcut_id, new_keys):
    new_lua = keys_to_lua_expr(new_keys)
    
    for filepath in (SYSTEM_LUA, KEYBIND_LUA):
        if not os.path.exists(filepath):
            continue
        with open(filepath, "r", encoding="utf-8") as f:
            lines = f.readlines()
            
        modified = False
        target_idx = -1
        for idx, line in enumerate(lines):
            if f'--Name: "{shortcut_id}"' in line:
                target_idx = idx
                continue
            if target_idx != -1 and "hl.bind" in line:
                # Modificar y también descomentar si estaba comentada
                clean_line = line.strip().lstrip("- ").strip()
                lines[idx] = replace_bind_keys(clean_line, new_lua) + "\n"
                modified = True
                break
                
        if modified:
            with open(filepath, "w", encoding="utf-8") as f:
                f.writelines(lines)
            return True
    return False

def unassign_shortcut(shortcut_id):
    if not os.path.exists(KEYBIND_LUA):
        return False
    with open(KEYBIND_LUA, "r", encoding="utf-8") as f:
        lines = f.readlines()
        
    modified = False
    target_idx = -1
    for idx, line in enumerate(lines):
        if f'--Name: "{shortcut_id}"' in line:
            target_idx = idx
            continue
        if target_idx != -1 and "hl.bind" in line and not line.strip().startswith("--"):
            lines[idx] = "-- " + line
            modified = True
            break
            
    if modified:
        with open(KEYBIND_LUA, "w", encoding="utf-8") as f:
            f.writelines(lines)
        return True
    return False

def add_custom_app(app_name, cmd_str, keys_list):
    varname = re.sub(r"\W+", "", app_name).lower()
    if not varname:
        varname = f"customapp{int(os.getpid())}"
        
    shortcut_id = f"config.shortcuts.{varname}"
    
    # 1. Agregar a programs.lua
    if os.path.exists(PROGRAMS_LUA):
        with open(PROGRAMS_LUA, "r", encoding="utf-8") as f:
            lines = f.readlines()
            
        insert_idx = -1
        for idx, line in enumerate(lines):
            if "return M" in line:
                insert_idx = idx
                break
                
        if insert_idx != -1:
            lines.insert(insert_idx, f'M.{varname} = "{cmd_str}"\n')
            with open(PROGRAMS_LUA, "w", encoding="utf-8") as f:
                f.writelines(lines)
                
    # 2. Agregar a keybind.lua
    if os.path.exists(KEYBIND_LUA):
        keys_lua = keys_to_lua_expr(keys_list) if keys_list else '""'
        # Si no hay keys_list, crearlo como comentado
        comment_prefix = "" if keys_list else "-- "
        with open(KEYBIND_LUA, "a", encoding="utf-8") as f:
            f.write(f'\n--Name: "{shortcut_id}"\n')
            f.write(f'{comment_prefix}hl.bind({keys_lua}, hl.dsp.exec_cmd(prog.{varname}))\n')
            
    return {"id": shortcut_id, "variable": varname}

def delete_custom_app(shortcut_id, varname):
    # 1. Eliminar de programs.lua
    if os.path.exists(PROGRAMS_LUA):
        with open(PROGRAMS_LUA, "r", encoding="utf-8") as f:
            lines = [line for line in f if not line.strip().startswith(f"M.{varname} ")]
        with open(PROGRAMS_LUA, "w", encoding="utf-8") as f:
            f.writelines(lines)
            
    # 2. Eliminar de keybind.lua
    if os.path.exists(KEYBIND_LUA):
        with open(KEYBIND_LUA, "r", encoding="utf-8") as f:
            lines = f.readlines()
            
        new_lines = []
        skip = 0
        for line in lines:
            if skip > 0:
                skip -= 1
                continue
            if f'--Name: "{shortcut_id}"' in line:
                skip = 1  # Saltar esta línea y la siguiente (hl.bind)
                continue
            new_lines.append(line)
            
        with open(KEYBIND_LUA, "w", encoding="utf-8") as f:
            f.writelines(new_lines)
            
    return True

def edit_app_shortcut(shortcut_id, new_name, new_command, new_keys):
    if not os.path.exists(KEYBIND_LUA):
        return False
        
    with open(KEYBIND_LUA, "r", encoding="utf-8") as f:
        lines = f.readlines()
        
    target_idx = -1
    bind_idx = -1
    for idx, line in enumerate(lines):
        if f'--Name: "{shortcut_id}"' in line:
            target_idx = idx
            continue
        if target_idx != -1 and "hl.bind" in line:
            bind_idx = idx
            break
            
    if target_idx == -1 or bind_idx == -1:
        return False
        
    # Obtener el varname del programa
    bind_line = lines[bind_idx].strip()
    m = re.search(r"prog\.(\w+)", bind_line)
    if not m:
        return False
    varname = m.group(1)
    
    # 2. Actualizar el comando en programs.lua
    if os.path.exists(PROGRAMS_LUA):
        with open(PROGRAMS_LUA, "r", encoding="utf-8") as f:
            prog_content = f.read()
            
        pattern = rf'(M\.{varname}\s*=\s*)(?:(["\'])(.*?)\2|\[\[([\s\S]*?)\]\])'
        if re.search(pattern, prog_content):
            new_prog_content = re.sub(pattern, rf'\1"{new_command}"', prog_content)
        else:
            lines_prog = prog_content.splitlines()
            insert_idx = -1
            for idx, pl in enumerate(lines_prog):
                if "return M" in pl:
                    insert_idx = idx
                    break
            if insert_idx != -1:
                lines_prog.insert(insert_idx, f'M.{varname} = "{new_command}"')
                new_prog_content = "\n".join(lines_prog) + "\n"
            else:
                new_prog_content = prog_content
                
        with open(PROGRAMS_LUA, "w", encoding="utf-8") as f:
            f.write(new_prog_content)
            
    # 3. Actualizar keybind.lua (nombre y teclas)
    lines[target_idx] = f'--Name: "{new_name}"\n'
    
    new_keys_lua = keys_to_lua_expr(new_keys) if new_keys else '""'
    clean_line = lines[bind_idx].strip().lstrip("- ").strip()
    comment_prefix = "" if new_keys else "-- "
    
    new_bind_line = replace_bind_keys(clean_line, new_keys_lua)
    lines[bind_idx] = f'{comment_prefix}{new_bind_line}\n'
    
    with open(KEYBIND_LUA, "w", encoding="utf-8") as f:
        f.writelines(lines)
        
    return True

def main():
    if len(sys.argv) < 2:
        print(json.dumps(load_all_shortcuts(), indent=2))
        return
        
    cmd = sys.argv[1]
    if cmd == "list":
        print(json.dumps(load_all_shortcuts(), indent=2))
    elif cmd == "set":
        # set shortcut_id KEY1+KEY2+...
        shortcut_id = sys.argv[2]
        keys = sys.argv[3].split("+") if len(sys.argv) > 3 and sys.argv[3] else []
        success = update_shortcut(shortcut_id, keys)
        print(json.dumps({"success": success}))
    elif cmd == "unassign":
        shortcut_id = sys.argv[2]
        success = unassign_shortcut(shortcut_id)
        print(json.dumps({"success": success}))
    elif cmd == "add":
        # add "My App" "kitty run" [KEYS]
        app_name = sys.argv[2]
        cmd_str = sys.argv[3]
        keys = sys.argv[4].split("+") if len(sys.argv) > 4 and sys.argv[4] else []
        res = add_custom_app(app_name, cmd_str, keys)
        print(json.dumps(res))
    elif cmd == "delete":
        shortcut_id = sys.argv[2]
        varname = sys.argv[3]
        success = delete_custom_app(shortcut_id, varname)
        print(json.dumps({"success": success}))
    elif cmd == "edit_app":
        # edit_app <shortcut_id> <new_name> <new_command> <new_keys>
        shortcut_id = sys.argv[2]
        new_name = sys.argv[3]
        new_command = sys.argv[4]
        new_keys = sys.argv[5].split("+") if len(sys.argv) > 5 and sys.argv[5] else []
        success = edit_app_shortcut(shortcut_id, new_name, new_command, new_keys)
        print(json.dumps({"success": success}))
    else:
        print(json.dumps({"error": f"Unknown command: {cmd}"}))

if __name__ == "__main__":
    main()
