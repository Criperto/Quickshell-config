#!/usr/bin/env -S python3 -B
"""
spell-dict.py — Gestor de diccionarios Hunspell para Quickshell
Permite listar, instalar, importar y eliminar diccionarios ortográficos locales y del sistema.
"""

import sys
sys.dont_write_bytecode = True

import os
import json
import urllib.request
import tempfile
import zipfile
import shutil

BASE_DIR = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
DICTS_DIR = os.path.join(BASE_DIR, "languages", "spellcheck", "dicts")
CATALOG_PATH = os.path.join(BASE_DIR, "languages", "spellcheck", "catalog.json")
STAMP_PATH = os.path.join(BASE_DIR, "languages", "spellcheck", ".dicts_stamp")

def notify_change():
    """Actualiza la estampa de tiempo para que todos los procesos de Quickshell (Settings, Notas, etc.) sincronicen en vivo."""
    try:
        os.makedirs(os.path.dirname(STAMP_PATH), exist_ok=True)
        with open(STAMP_PATH, "w", encoding="utf-8") as f:
            f.write(str(int(os.path.getmtime(DICTS_DIR) if os.path.exists(DICTS_DIR) else 0) or 1))
    except Exception:
        pass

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
                if os.path.exists(aff_file) and os.path.getsize(dic_file) > 0:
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

def _download_stream(url, dest_path, start_pct, end_pct, stage, code):
    headers = {"User-Agent": "Mozilla/5.0 (X11; Linux x86_64) Quickshell/1.0"}
    req = urllib.request.Request(url, headers=headers)
    with urllib.request.urlopen(req, timeout=20) as resp:
        content_length = resp.headers.get("Content-Length")
        total_size = int(content_length) if content_length and content_length.isdigit() else 0
        
        with tempfile.NamedTemporaryFile("wb", dir=DICTS_DIR, delete=False) as tmp_file:
            tmp_name = tmp_file.name
            downloaded = 0
            chunk_size = 16384
            last_reported = -1
            
            while True:
                chunk = resp.read(chunk_size)
                if not chunk:
                    break
                tmp_file.write(chunk)
                downloaded += len(chunk)
                
                if total_size > 0:
                    fraction = min(1.0, downloaded / total_size)
                else:
                    fraction = min(0.95, downloaded / (downloaded + 50000))
                
                pct = int(start_pct + fraction * (end_pct - start_pct))
                if pct != last_reported and pct <= end_pct:
                    last_reported = pct
                    msg = {"status": "progress", "code": code, "progress": pct, "stage": stage}
                    print(json.dumps(msg), flush=True)
                    
        os.replace(tmp_name, dest_path)

def cmd_install(code):
    ensure_dicts_dir()
    catalog = load_catalog()
    target_item = None
    for item in catalog.get("languages", []):
        if item.get("code") == code:
            target_item = item
            break

    if not target_item:
        err = {"status": "error", "code": code, "message": f"Código '{code}' no encontrado en el catálogo."}
        print(json.dumps(err), flush=True)
        sys.exit(1)

    url_aff = target_item.get("url_aff")
    url_dic = target_item.get("url_dic")

    dest_aff = os.path.join(DICTS_DIR, f"{code}.aff")
    dest_dic = os.path.join(DICTS_DIR, f"{code}.dic")

    try:
        print(json.dumps({"status": "progress", "code": code, "progress": 5, "stage": "start"}), flush=True)
        # Descarga .aff (0 -> 20%)
        _download_stream(url_aff, dest_aff, 5, 25, "aff", code)
        # Descarga .dic (25 -> 95%)
        _download_stream(url_dic, dest_dic, 25, 95, "dic", code)

        if os.path.exists(dest_aff) and os.path.exists(dest_dic) and os.path.getsize(dest_dic) > 0:
            notify_change()
            done_msg = {
                "status": "installed",
                "code": code,
                "progress": 100,
                "path": os.path.join(DICTS_DIR, code)
            }
            print(json.dumps(done_msg), flush=True)
        else:
            raise RuntimeError("Archivos descargados vacíos o incompletos")
    except Exception as e:
        err = {"status": "error", "code": code, "message": str(e)}
        print(json.dumps(err), flush=True)
        sys.stderr.write(f"Error descargando diccionario '{code}': {e}\n")
        # Limpieza si quedaron archivos corruptos
        if os.path.exists(dest_aff):
            try: os.remove(dest_aff)
            except: pass
        if os.path.exists(dest_dic):
            try: os.remove(dest_dic)
            except: pass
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

    if not removed:
        installed = get_installed_dicts()
        if code in installed and installed[code].get("source") == "system":
            print(json.dumps({
                "success": False,
                "code": code,
                "reason": "system_dict",
                "message": "Es un diccionario del sistema (/usr/share/hunspell); solo se puede desactivar."
            }))
            return

    if removed:
        notify_change()

    print(json.dumps({"success": removed, "code": code}))

def cmd_import(filepath):
    ensure_dicts_dir()
    if not os.path.exists(filepath):
        err = {"status": "error", "message": f"El archivo '{filepath}' no existe."}
        print(json.dumps(err), flush=True)
        sys.exit(1)

    imported_codes = []
    base_name = os.path.basename(filepath)
    ext = os.path.splitext(base_name)[1].lower()

    try:
        if ext in [".oxt", ".zip"]:
            with zipfile.ZipFile(filepath, "r") as zf:
                namelist = zf.namelist()
                dics = [n for n in namelist if n.lower().endswith(".dic")]
                for d in dics:
                    base = os.path.splitext(os.path.basename(d))[0]
                    # Buscar .aff coincidente
                    affs = [n for n in namelist if os.path.basename(n).lower() == f"{base.lower()}.aff"]
                    if affs:
                        target_aff = os.path.join(DICTS_DIR, f"{base}.aff")
                        target_dic = os.path.join(DICTS_DIR, f"{base}.dic")
                        with zf.open(affs[0]) as sf, open(target_aff, "wb") as df:
                            shutil.copyfileobj(sf, df)
                        with zf.open(d) as sf, open(target_dic, "wb") as df:
                            shutil.copyfileobj(sf, df)
                        imported_codes.append(base)
        elif ext in [".dic", ".aff"]:
            stem = os.path.splitext(base_name)[0]
            dir_name = os.path.dirname(os.path.abspath(filepath))
            src_aff = os.path.join(dir_name, f"{stem}.aff")
            src_dic = os.path.join(dir_name, f"{stem}.dic")
            if os.path.exists(src_aff) and os.path.exists(src_dic):
                shutil.copyfile(src_aff, os.path.join(DICTS_DIR, f"{stem}.aff"))
                shutil.copyfile(src_dic, os.path.join(DICTS_DIR, f"{stem}.dic"))
                imported_codes.append(stem)
            else:
                raise ValueError(f"Se requieren ambos archivos '{stem}.aff' y '{stem}.dic' en la misma carpeta.")
        else:
            raise ValueError(f"Extensión no soportada: '{ext}'. Use .dic, .aff, .oxt o .zip.")

        if imported_codes:
            notify_change()
            print(json.dumps({"status": "imported", "codes": imported_codes}), flush=True)
        else:
            raise ValueError("No se encontraron pares .dic/.aff válidos dentro del archivo.")
    except Exception as e:
        err = {"status": "error", "message": str(e)}
        print(json.dumps(err), flush=True)
        sys.stderr.write(f"Error importando diccionario: {e}\n")
        sys.exit(1)

def cmd_resolve(codes_comma):
    installed = get_installed_dicts()
    codes = [c.strip() for c in codes_comma.split(",") if c.strip()]
    paths = []
    for c in codes:
        if c in installed:
            paths.append(installed[c]["path"])
        else:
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
    elif cmd == "import" and len(sys.argv) > 2:
        cmd_import(sys.argv[2])
    elif cmd == "resolve" and len(sys.argv) > 2:
        cmd_resolve(sys.argv[2])
    else:
        sys.stderr.write("Uso: spell-dict.py [list | install <code> | remove <code> | import <file> | resolve <code1,code2>]\n")
        sys.exit(1)

if __name__ == "__main__":
    main()
