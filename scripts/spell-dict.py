#!/usr/bin/env python3
"""
spell-dict.py — Gestor de diccionarios Hunspell para Quickshell
Permite listar, instalar y eliminar diccionarios ortográficos locales y del sistema.
"""

import sys
import os
import json
import urllib.request
import tempfile

BASE_DIR = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
DICTS_DIR = os.path.join(BASE_DIR, "languages", "spellcheck", "dicts")
CATALOG_PATH = os.path.join(BASE_DIR, "languages", "spellcheck", "catalog.json")

SYSTEM_DICT_DIRS = [
    "/usr/share/hunspell",
    "/usr/share/myspell",
    "/usr/share/myspell/dicts",
    os.path.expanduser("~/.local/share/hunspell")
]

def ensure_dicts_dir():
    os.makedirs(DICTS_DIR, exist_ok=True)

def load_catalog():
    if not os.path.exists(CATALOG_PATH):
        return {"languages": []}
    try:
        with open(CATALOG_PATH, "r", encoding="utf-8") as f:
            return json.load(f)
    except Exception as e:
        sys.stderr.write(f"Error cargando catálogo: {e}\n")
        return {"languages": []}

def get_installed_dicts():
    ensure_dicts_dir()
    installed = {}

    # 1. Buscar en carpeta local de Quickshell
    if os.path.exists(DICTS_DIR):
        for fname in os.listdir(DICTS_DIR):
            if fname.endswith(".dic"):
                code = fname[:-4]
                aff_file = os.path.join(DICTS_DIR, code + ".aff")
                dic_file = os.path.join(DICTS_DIR, fname)
                if os.path.exists(aff_file):
                    installed[code] = {
                        "code": code,
                        "path": os.path.join(DICTS_DIR, code),
                        "source": "local"
                    }

    # 2. Buscar en directorios del sistema
    for sdir in SYSTEM_DICT_DIRS:
        if os.path.exists(sdir):
            for fname in os.listdir(sdir):
                if fname.endswith(".dic"):
                    code = fname[:-4]
                    if code not in installed:
                        aff_file = os.path.join(sdir, code + ".aff")
                        if os.path.exists(aff_file):
                            installed[code] = {
                                "code": code,
                                "path": os.path.join(sdir, code),
                                "source": "system"
                            }
    return installed

def cmd_list():
    catalog = load_catalog()
    installed = get_installed_dicts()
    
    result = []
    seen = set()

    for item in catalog.get("languages", []):
        code = item.get("code")
        seen.add(code)
        is_inst = code in installed
        result.append({
            "code": code,
            "name": item.get("name", code),
            "installed": is_inst,
            "path": installed[code]["path"] if is_inst else "",
            "source": installed[code]["source"] if is_inst else "catalog"
        })

    for code, info in installed.items():
        if code not in seen:
            result.append({
                "code": code,
                "name": code,
                "installed": True,
                "path": info["path"],
                "source": info["source"]
            })

    print(json.dumps(result, ensure_ascii=False, indent=2))

def cmd_install(code):
    ensure_dicts_dir()
    catalog = load_catalog()
    target_item = None
    for item in catalog.get("languages", []):
        if item.get("code") == code:
            target_item = item
            break

    if not target_item:
        sys.stderr.write(f"Código '{code}' no encontrado en el catálogo.\n")
        sys.exit(1)

    url_aff = target_item.get("url_aff")
    url_dic = target_item.get("url_dic")

    dest_aff = os.path.join(DICTS_DIR, f"{code}.aff")
    dest_dic = os.path.join(DICTS_DIR, f"{code}.dic")

    try:
        # Descarga atómica para .aff
        with tempfile.NamedTemporaryFile("wb", dir=DICTS_DIR, delete=False) as tmp_aff:
            tmp_aff_name = tmp_aff.name
            with urllib.request.urlopen(url_aff, timeout=15) as resp:
                tmp_aff.write(resp.read())
        os.replace(tmp_aff_name, dest_aff)

        # Descarga atómica para .dic
        with tempfile.NamedTemporaryFile("wb", dir=DICTS_DIR, delete=False) as tmp_dic:
            tmp_dic_name = tmp_dic.name
            with urllib.request.urlopen(url_dic, timeout=15) as resp:
                tmp_dic.write(resp.read())
        os.replace(tmp_dic_name, dest_dic)

        print(json.dumps({"success": True, "code": code, "path": os.path.join(DICTS_DIR, code)}))
    except Exception as e:
        sys.stderr.write(f"Error descargando diccionario '{code}': {e}\n")
        sys.exit(1)

def cmd_remove(code):
    dest_aff = os.path.join(DICTS_DIR, f"{code}.aff")
    dest_dic = os.path.join(DICTS_DIR, f"{code}.dic")

    removed = False
    if os.path.exists(dest_aff):
        os.remove(dest_aff)
        removed = True
    if os.path.exists(dest_dic):
        os.remove(dest_dic)
        removed = True

    print(json.dumps({"success": removed, "code": code}))

def cmd_resolve(codes_comma):
    installed = get_installed_dicts()
    codes = [c.strip() for c in codes_comma.split(",") if c.strip()]
    paths = []
    for c in codes:
        if c in installed:
            paths.append(installed[c]["path"])
        else:
            # Fallback local
            loc = os.path.join(DICTS_DIR, c)
            if os.path.exists(loc + ".dic"):
                paths.append(loc)
    print(",".join(paths))

def main():
    if len(sys.argv) < 2:
        cmd_list()
        return

    cmd = sys.argv[1]
    if cmd == "list":
        cmd_list()
    elif cmd == "install" and len(sys.argv) > 2:
        cmd_install(sys.argv[2])
    elif cmd == "remove" and len(sys.argv) > 2:
        cmd_remove(sys.argv[2])
    elif cmd == "resolve" and len(sys.argv) > 2:
        cmd_resolve(sys.argv[2])
    else:
        sys.stderr.write("Uso: spell-dict.py [list | install <code> | remove <code> | resolve <code1,code2>]\n")
        sys.exit(1)

if __name__ == "__main__":
    main()
