#!/usr/bin/env -S python3 -B
import sys
sys.dont_write_bytecode = True

import os
import re
import json
import sys
import glob

HOME = os.getenv("HOME")
HYPR_DIR = os.path.join(HOME, ".config/hypr")

# Mapeo de acciones integradas de Hyprland/Scripts a descripciones por defecto en español
BUILTIN_DESCRIPTIONS = {
    "hl.dsp.window.close()": "Cerrar ventana activa",
    "hl.dsp.window.kill()": "Forzar cierre de ventana (Kill)",
    "hl.dsp.window.float({ action = \"toggle\" })": "Alternar modo flotante",
    "hl.dsp.layout(\"togglesplit\")": "Alternar división de ventanas (split)",
    "hl.dsp.window.pseudo()": "Alternar modo pseudo-tiled",
    "hl.dsp.focus({ direction = \"down\" })": "Mover foco hacia abajo",
    "hl.dsp.focus({ direction = \"up\" })": "Mover foco hacia arriba",
    "hl.dsp.focus({ direction = \"left\" })": "Mover foco hacia la izquierda",
    "hl.dsp.focus({ direction = \"right\" })": "Mover foco hacia la derecha",
    "hl.dsp.focus({ workspace = \"e+1\" })": "Siguiente Workspace",
    "hl.dsp.focus({ workspace = \"e-1\" })": "Workspace anterior",
    "qs ipc call tabcycle next": "Siguiente ventana (Alt+Tab)",
    "qs ipc call tabcycle prev": "Ventana anterior (Alt+Tab)",
    "audio-step.sh down": "Bajar volumen de audio",
    "audio-step.sh up": "Subir volumen de audio",
    "wpctl set-mute @DEFAULT_AUDIO_SINK@ toggle": "Alternar silencio (Mute)",
    "playerctl next": "Siguiente canción / pista",
    "playerctl play-pause": "Reproducir / Pausar",
    "playerctl previous": "Canción / pista anterior",
    "playerctl stop": "Detener reproducción multimedia",
    "razer-dpi-cycle.py": "Ciclo de DPI del mouse Razer",
    "razer-scroll-toggle.py": "Alternar modo de scroll Razer"
}

# Normalización estandarizada de los nombres de las teclas
KEY_TRANSLATIONS = {
    "super": "WIN",
    "mainmod": "WIN",
    "shift": "SHIFT",
    "ctrl": "CTRL",
    "control": "CTRL",
    "alt": "ALT",
    "space": "ESPACIO",
    "return": "ENTER",
    "period": ".",
    "comma": ",",
    "slash": "/",
    "escape": "ESC",
    "print": "PRINT",
    "mouse:272": "CLICK L",
    "mouse:273": "CLICK R",
    "mouse_down": "SCROLL 🠗",
    "mouse_up": "SCROLL 🠕"
}

def find_desktop_name(cmd, lang="es_ar"):
    # Limpiamos el comando para obtener solo el ejecutable
    # Ej: 'zen-browser "mail.proton.me/u/0/inbox"' -> 'zen-browser'
    # Ej: 'pcmanfm-qt ~/' -> 'pcmanfm-qt'
    cmd_parts = cmd.strip().split()
    if not cmd_parts:
        return None
    binary = os.path.basename(cmd_parts[0]).replace('"', '').replace("'", "")
    
    # Directorios donde buscar .desktop
    dirs = [
        os.path.expanduser("~/.local/share/applications"),
        "/usr/share/applications",
        "/usr/local/share/applications"
    ]
    
    desktop_files = []
    
    # 1. Intentar buscar directamente binary.desktop
    for d in dirs:
        path = os.path.join(d, f"{binary}.desktop")
        if os.path.exists(path):
            desktop_files.append(path)
            break
            
    # 2. Si no se encontró, buscar en todos los archivos que coincidan en Exec
    if not desktop_files:
        for d in dirs:
            if not os.path.exists(d):
                continue
            for f in glob.glob(os.path.join(d, "*.desktop")):
                try:
                    with open(f, "r", encoding="utf-8", errors="ignore") as file:
                        content = file.read()
                        # Ver si la línea Exec contiene el binario
                        exec_match = re.search(r"^Exec\s*=\s*(?:/usr/bin/|/bin/)?(" + re.escape(binary) + r")(?:\s|$)", content, re.MULTILINE)
                        if exec_match:
                            desktop_files.append(f)
                            break
                except Exception:
                    pass
            if desktop_files:
                break

    # 3. Si sigue sin encontrarse, probar coincidencia por nombre de archivo difuso (Ej: zen-browser -> zen.desktop)
    if not desktop_files:
        for d in dirs:
            if not os.path.exists(d):
                continue
            for f in glob.glob(os.path.join(d, "*.desktop")):
                base = os.path.splitext(os.path.basename(f))[0].lower()
                if base and (base in binary.lower() or binary.lower() in base):
                    desktop_files.append(f)
                    break
            if desktop_files:
                break
                
    if not desktop_files:
        # Fallback: retornar el nombre del binario formateado con la primera letra en mayúscula
        return binary.capitalize()
        
    desktop_path = desktop_files[0]
    
    # Leer el nombre del .desktop
    try:
        with open(desktop_path, "r", encoding="utf-8", errors="ignore") as file:
            lines = file.readlines()
            
        name_lang = None
        name_default = None
        
        # Buscamos Name[lang]= y Name= bajo la sección [Desktop Entry]
        in_desktop_entry = False
        for line in lines:
            line = line.strip()
            if line == "[Desktop Entry]":
                in_desktop_entry = True
                continue
            elif line.startswith("[") and line.endswith("]"):
                in_desktop_entry = False
                continue
                
            if in_desktop_entry:
                if line.startswith(f"Name[{lang}]="):
                    name_lang = line.split("=", 1)[1].strip()
                elif lang.startswith("es") and not name_lang and (line.startswith("Name[es]=") or line.startswith("Name[es_ES]=") or line.startswith("Name[es_AR]=")):
                    name_lang = line.split("=", 1)[1].strip()
                elif line.startswith("Name="):
                    name_default = line.split("=", 1)[1].strip()
                    
        name = name_lang or name_default or binary.capitalize()
        if name and name.islower():
            name = name.capitalize()
        return name
    except Exception:
        name = binary.capitalize()
        return name

def clean_key(k):
    k = k.strip().lower()
    return KEY_TRANSLATIONS.get(k, k.upper())

def extract_name(line):
    match = re.search(r"--\s*Name:\s*(?:\"([^\"]*)\"|'([^']*)'|([^\s\-\+\#]+))", line, re.IGNORECASE)
    if match:
        return match.group(1) or match.group(2) or match.group(3)
    return None

def extract_custom_name(line):
    match = re.search(r"--\s*Name:\s*\"([^\"]*)\"\s*--\s*CustomName:\s*\"([^\"]*)\"", line, re.IGNORECASE)
    if match:
        return match.group(2)
    return None

def resolve_lua_concat(expr):
    """
    Resuelve concatenaciones de strings en Lua (..) y variables de entorno como os.getenv("HOME").
    Ej: os.getenv("HOME") .. "/.config/hypr" -> /home/tomas/.config/hypr
    """
    expr = expr.replace('os.getenv("HOME")', HOME).replace("os.getenv('HOME')", HOME)
    parts = expr.split("..")
    resolved_parts = []
    for part in parts:
        part = part.strip()
        if (part.startswith('"') and part.endswith('"')) or (part.startswith("'") and part.endswith("'")):
            resolved_parts.append(part[1:-1])
        else:
            resolved_parts.append(part)
    return "".join(resolved_parts)

def extract_bind_args(line):
    """
    Parsea de forma segura hl.bind(keys, action, options) contando paréntesis balanceados.
    Retorna una lista de argumentos en formato string.
    """
    idx = line.find("hl.bind(")
    if idx == -1:
        return None
    start = idx + 8
    paren_count = 1
    end = start
    while end < len(line) and paren_count > 0:
        if line[end] == '(':
            paren_count += 1
        elif line[end] == ')':
            paren_count -= 1
        end += 1
    if paren_count > 0:
        return None
    args_str = line[start:end-1]
    
    # Separación por comas respetando comillas y paréntesis
    args = []
    current = []
    p_count = 0
    in_quotes = False
    quote_char = None
    escape = False
    for char in args_str:
        if escape:
            current.append(char)
            escape = False
            continue
        if char == '\\':
            current.append(char)
            escape = True
            continue
        if char in ('"', "'"):
            if not in_quotes:
                in_quotes = True
                quote_char = char
            elif char == quote_char:
                in_quotes = False
            current.append(char)
            continue
        if not in_quotes:
            if char == '(':
                p_count += 1
            elif char == ')':
                p_count -= 1
            elif char == ',' and p_count == 0:
                args.append("".join(current).strip())
                current = []
                continue
        current.append(char)
    if current:
        args.append("".join(current).strip())
    
    return args

def parse_programs(filepath):
    """
    Parsea programs.lua y extrae un diccionario de M.variable -> {cmd, desc}
    """
    programs = {}
    if not os.path.exists(filepath):
        return programs

    with open(filepath, "r", encoding="utf-8") as f:
        content = f.read()

    # Primero buscamos comentarios previos a M.variable
    lines = content.splitlines()
    last_comment = ""
    
    for line in lines:
        line_strip = line.strip()
        if line_strip.startswith("--"):
            if not line_strip.lower().startswith("--title"):
                name_val = extract_name(line_strip)
                if name_val:
                    last_comment = name_val
                else:
                    comment_text = re.sub(r"^--\s*", "", line_strip)
                    last_comment = comment_text if not last_comment else last_comment + " " + comment_text
            continue

        match_simple = re.match(r"^M\.(\w+)\s*=\s*([\"'])(.*?)\2", line_strip)
        match_block = re.match(r"^M\.(\w+)\s*=\s*\[\[([\s\S]*?)\]\]", line_strip)
        
        if match_simple:
            name, _, val = match_simple.groups()
            programs[name] = {"cmd": val.strip(), "desc": last_comment.strip()}
            last_comment = ""
        elif match_block:
            name, val = match_block.groups()
            programs[name] = {"cmd": val.strip(), "desc": last_comment.strip()}
            last_comment = ""
        elif line_strip == "":
            pass
        else:
            last_comment = ""
            
    return programs

def parse_system_programs(filepath):
    """
    Parsea el bloque local sys_prog en system.lua
    """
    programs = {}
    if not os.path.exists(filepath):
        return programs

    with open(filepath, "r", encoding="utf-8") as f:
        content = f.read()

    # Buscamos el bloque local sys_prog = { ... }
    match_table = re.search(r"local\s+sys_prog\s*=\s*\{([\s\S]*?)\}", content)
    if not match_table:
        return programs

    table_content = match_table.group(1)
    lines = table_content.splitlines()
    last_comment = ""

    for line in lines:
        line_strip = line.strip()
        if line_strip.startswith("--"):
            name_val = extract_name(line_strip)
            if name_val:
                last_comment = name_val
            else:
                comment_text = re.sub(r"^--\s*", "", line_strip)
                last_comment = comment_text if not last_comment else last_comment + " " + comment_text
            continue

        match_simple = re.match(r"^(\w+)\s*=\s*([\"'])(.*?)\2,?", line_strip)
        match_block = re.match(r"^(\w+)\s*=\s*\[\[([\s\S]*?)\]\],?", line_strip)

        if match_simple:
            name, _, val = match_simple.groups()
            programs[name] = {"cmd": val.strip(), "desc": last_comment.strip()}
            last_comment = ""
        elif match_block:
            name, val = match_block.groups()
            programs[name] = {"cmd": val.strip(), "desc": last_comment.strip()}
            last_comment = ""
        elif line_strip == "":
            pass
        else:
            last_comment = ""

    return programs

def parse_keybinds(filepath, programs, system_programs, default_category="common.categories.system", lang="es"):
    """
    Parsea las vinculaciones hl.bind de un archivo Lua
    """
    binds = []
    if not os.path.exists(filepath):
        return binds

    with open(filepath, "r", encoding="utf-8") as f:
        lines = f.readlines()

    current_category = default_category
    mainMod = "SUPER"
    in_workspace_loop = False
    last_name_comment = None
    last_custom_name = None

    for line in lines:
        line_strip = line.strip()

        # Detección de títulos de categoría internacionales
        match_title = re.match(r"^--\s*Title:\s*([\w\.\-]+)", line_strip, re.IGNORECASE)
        if match_title:
            current_category = match_title.group(1)
            last_name_comment = None
            last_custom_name = None
            continue

        if line_strip.startswith("--"):
            name_val = extract_name(line_strip)
            custom_val = extract_custom_name(line_strip)
            if name_val:
                last_name_comment = name_val
                last_custom_name = custom_val
            continue

        if "for i = 1, 10 do" in line_strip:
            in_workspace_loop = True
            last_name_comment = None
            last_custom_name = None
            continue
        if in_workspace_loop and line_strip == "end":
            in_workspace_loop = False
            last_name_comment = None
            last_custom_name = None
            continue

        if in_workspace_loop:
            if "hl.dsp.focus" in line_strip and "workspace = i" in line_strip:
                for idx in range(1, 11):
                    key = str(idx % 10)
                    binds.append({
                        "keys": ["WIN", key],
                        "action": f"Cambiar al Workspace {idx}",
                        "command": f"hl.dsp.focus({{ workspace = {idx} }})",
                        "category": current_category
                    })
            elif "hl.dsp.window.move" in line_strip and "workspace = i" in line_strip:
                for idx in range(1, 11):
                    key = str(idx % 10)
                    binds.append({
                        "keys": ["WIN", "SHIFT", key],
                        "action": f"Mover ventana activa al Workspace {idx}",
                        "command": f"hl.dsp.window.move({{ workspace = {idx} }})",
                        "category": current_category
                    })
            continue

        if "hl.bind" in line_strip:
            args = extract_bind_args(line_strip)
            if not args or len(args) < 2:
                last_name_comment = None
                last_custom_name = None
                continue

            key_expr = args[0]
            action_expr = args[1]

            # Detección de --Name: inline
            inline_name = None
            if "--" in line_strip:
                inline_name = extract_name(line_strip.split("--", 1)[1])

            # Extraer comentario de la misma línea (excluyendo Title y Name)
            inline_desc = ""
            if "--" in line_strip:
                inline_desc = line_strip.split("--", 1)[1].strip()
                if inline_desc.lower().startswith("title") or inline_desc.lower().startswith("name"):
                    inline_desc = ""

            # Resolver la cadena de teclas
            key_expr_resolved = key_expr.replace("mainMod", '"SUPER"').replace("..", "+").replace('"', '').replace("'", "")
            key_expr_clean = re.sub(r"\s*\+\s*", "+", key_expr_resolved)
            keys = [clean_key(k) for k in key_expr_clean.split("+") if k.strip() != ""]

            # Resolver descripción
            description = ""
            command_str = action_expr

            # Reemplazar variables prog.variable y sys_prog.variable por sus comandos reales de programs.lua / system.lua
            for var_name, prog_info in programs.items():
                pattern = r"(?<!sys_)prog\." + var_name
                if re.search(pattern, command_str):
                    command_str = re.sub(pattern, prog_info.get("cmd", ""), command_str)
                    if not description:
                        description = prog_info.get("desc", "")

            for var_name, prog_info in system_programs.items():
                pattern = r"sys_prog\." + var_name
                if re.search(pattern, command_str):
                    command_str = re.sub(pattern, prog_info.get("cmd", ""), command_str)
                    if not description:
                        description = prog_info.get("desc", "")

            # Prioridad 1: --Name: comentario
            if inline_name:
                description = inline_name
            elif last_custom_name:
                description = last_custom_name
            elif last_name_comment:
                description = last_name_comment

            # Si no hay --Name: ni descripción de variable, proceder con el resto
            if not description:
                # 3. Buscar en el mapeo de built-ins
                for builtin_key, desc in BUILTIN_DESCRIPTIONS.items():
                    if builtin_key in action_expr:
                        description = desc
                        break
                
                if not description:
                    resolved_action = resolve_lua_concat(action_expr)
                    for key_builtin, desc in BUILTIN_DESCRIPTIONS.items():
                        if key_builtin in resolved_action:
                            description = desc
                            break

                # 4. Comentario de la misma línea
                if inline_desc:
                    description = inline_desc

            # 5. Fallback final si queda vacío
            if not description:
                description = f"Ejecutar comando: {command_str}"

            # Limpiar envolturas de comandos de Hyprland
            command_clean = command_str.replace('hl.dsp.exec_cmd(', '').rstrip(')')
            
            # Resolver concatenación de strings en el comando
            command_clean = resolve_lua_concat(command_clean)
            
            # Limpiar comillas iniciales y finales residuales si las hay
            command_clean = re.sub(r'^["\'](.*)["\']$', r'\1', command_clean)

            # Si es la categoría de aplicaciones, generamos la descripción dinámicamente usando el .desktop
            if current_category == "common.categories.apps" and not last_custom_name:
                app_name = find_desktop_name(command_clean, lang)
                if app_name:
                    prefix = "Abrir " if lang.startswith("es") else "Open "
                    description = f"{prefix}{app_name}."

            binds.append({
                "keys": keys,
                "action": description,
                "command": command_clean,
                "category": current_category
            })

            last_name_comment = None
            last_custom_name = None

    return binds

def main():
    lang = "es_ar"
    if len(sys.argv) > 1:
        lang = sys.argv[1].lower()

    keybinduser_file = os.path.join(HYPR_DIR, "keybinduser.lua")
    keybindsys_file = os.path.join(HYPR_DIR, "keybindsys.lua")

    # 1. Parsear diccionarios de programas (ya no hay programs.lua)
    programs = {}
    system_programs = parse_system_programs(keybindsys_file)

    # 2. Parsear keybinds
    all_binds = []
    
    # Atajos del sistema (primero para mantener orden arriba)
    system_binds = parse_keybinds(keybindsys_file, programs, system_programs, default_category="common.categories.system", lang=lang)
    all_binds.extend(system_binds)

    # Atajos de usuario
    generic_binds = parse_keybinds(keybinduser_file, programs, system_programs, default_category="common.categories.apps", lang=lang)
    all_binds.extend(generic_binds)

    # Output JSON estructurado
    json_output = json.dumps(all_binds, ensure_ascii=False, indent=2)
    
    # Guardar en archivo de caché para lecturas instantáneas en QML (0ms cold boot)
    try:
        cache_dir = os.path.join(HOME, ".cache")
        os.makedirs(cache_dir, exist_ok=True)
        cache_file = os.path.join(cache_dir, f"qs_shortcuts_{lang}.json")
        with open(cache_file, "w", encoding="utf-8") as f:
            f.write(json_output)
    except Exception as e:
        pass

    print(json_output)

if __name__ == "__main__":
    main()
