#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
notes_backend.py — Backend de almacenamiento y gestión de notas Markdown para Quickshell.

Maneja:
  1. Escaneo e indexación reactiva de archivos planos .md y notas con carpetas de adjuntos.
  2. Parseo y serialización de YAML frontmatter (título, subtítulo, fechas, tipo, pinned).
  3. Conversión transparente de nota simple (.md) a carpeta de nota (<slug>/<slug>.md + ./assets/).
  4. Extracción de imágenes del portapapeles (wl-paste) a la subcarpeta de assets.
  5. Eliminación segura a papelera (gio trash) o borrado directo.
"""

import os
import sys
import json
import re
import datetime
import subprocess
import shutil

def parse_frontmatter(content):
    """Extrae YAML frontmatter si existe, o busca títulos en el Markdown."""
    meta = {
        "title": "",
        "subtitle": "",
        "created": "",
        "modified": "",
        "type": "text",
        "pinned": False
    }
    body = content

    fm_match = re.match(r"^---\s*\n(.*?)\n---\s*\n(.*)$", content, re.DOTALL)
    if fm_match:
        fm_text, body = fm_match.groups()
        for line in fm_text.splitlines():
            if ":" in line:
                k, v = line.split(":", 1)
                k = k.strip().lower()
                v = v.strip().strip('"').strip("'")
                if k == "title":
                    meta["title"] = v
                elif k == "subtitle":
                    meta["subtitle"] = v
                elif k == "created":
                    meta["created"] = v
                elif k == "modified":
                    meta["modified"] = v
                elif k == "type":
                    meta["type"] = v.lower()
                elif k == "pinned":
                    meta["pinned"] = (v.lower() in ("true", "1", "yes"))
    else:
        # Fallback sin frontmatter: extraer de cabeceras Markdown
        lines = [l.strip() for l in content.splitlines() if l.strip()]
        for l in lines:
            if l.startswith("# ") and not meta["title"]:
                meta["title"] = l[2:].strip()
            elif (l.startswith("## ") or not l.startswith("#")) and meta["title"] and not meta["subtitle"]:
                meta["subtitle"] = l.lstrip("#").strip()
                break

    return meta, body

def build_frontmatter(meta, body):
    """Construye el documento Markdown con YAML frontmatter estructurado."""
    created = meta.get("created") or datetime.datetime.now().strftime("%Y-%m-%d %H:%M:%S")
    modified = datetime.datetime.now().strftime("%Y-%m-%d %H:%M:%S")
    title = meta.get("title", "Sin título").replace("\n", " ").strip()
    subtitle = meta.get("subtitle", "").replace("\n", " ").strip()
    note_type = meta.get("type", "text")
    pinned = "true" if meta.get("pinned") else "false"

    fm = [
        "---",
        f'title: "{title}"',
        f'subtitle: "{subtitle}"',
        f'created: "{created}"',
        f'modified: "{modified}"',
        f'type: "{note_type}"',
        f'pinned: {pinned}',
        "---",
        body.strip()
    ]
    return "\n".join(fm) + "\n"

def slugify(text):
    """Genera un nombre de archivo limpio a partir de un título."""
    if not text:
        return "nota"
    s = text.lower().strip()
    s = re.sub(r"[^\w\s-]", "", s)
    s = re.sub(r"[\s_-]+", "_", s)
    return s[:40] or "nota"

def scan_notes(notes_dir):
    """Escanea el directorio de notas y retorna lista de metadatos estructurados."""
    notes_dir = os.path.expanduser(os.path.expandvars(notes_dir))
    if not os.path.exists(notes_dir):
        try:
            os.makedirs(notes_dir, exist_ok=True)
            create_sample_notes(notes_dir)
        except Exception:
            return []

    notes = []

    try:
        entries = sorted(os.listdir(notes_dir))
    except Exception:
        return []

    for entry in entries:
        full_path = os.path.join(notes_dir, entry)

        # 1. Nota archivo plano .md
        if os.path.isfile(full_path) and entry.endswith(".md"):
            try:
                stat = os.stat(full_path)
                with open(full_path, "r", encoding="utf-8", errors="replace") as f:
                    content = f.read()

                meta, body = parse_frontmatter(content)
                slug = os.path.splitext(entry)[0]

                if not meta["title"]:
                    meta["title"] = slug.replace("_", " ").title()
                if not meta["created"]:
                    meta["created"] = datetime.datetime.fromtimestamp(stat.st_ctime).strftime("%Y-%m-%d %H:%M:%S")
                if not meta["modified"]:
                    meta["modified"] = datetime.datetime.fromtimestamp(stat.st_mtime).strftime("%Y-%m-%d %H:%M:%S")

                notes.append({
                    "id": slug,
                    "slug": slug,
                    "fileName": entry,
                    "filePath": full_path,
                    "baseFolder": notes_dir,
                    "isFolderNote": False,
                    "title": meta["title"],
                    "subtitle": meta["subtitle"],
                    "created": meta["created"],
                    "modified": meta["modified"],
                    "type": meta["type"],
                    "pinned": meta["pinned"],
                    "content": content,
                    "preview": body[:350].strip(),
                    "hasImages": bool(re.search(r"!\[.*?\]\(.*?\)", content)),
                    "assets": []
                })
            except Exception as e:
                continue

        # 2. Nota en subcarpeta (con adjuntos / assets)
        elif os.path.isdir(full_path):
            slug = entry
            # Buscar el archivo principal .md (mismo nombre que carpeta, o index.md)
            candidate_md = os.path.join(full_path, f"{slug}.md")
            if not os.path.exists(candidate_md):
                candidate_md = os.path.join(full_path, "index.md")
                if not os.path.exists(candidate_md):
                    md_files = [f for f in os.listdir(full_path) if f.endswith(".md")]
                    if md_files:
                        candidate_md = os.path.join(full_path, md_files[0])
                    else:
                        continue

            try:
                stat = os.stat(candidate_md)
                with open(candidate_md, "r", encoding="utf-8", errors="replace") as f:
                    content = f.read()

                meta, body = parse_frontmatter(content)
                if not meta["title"]:
                    meta["title"] = slug.replace("_", " ").title()
                if not meta["created"]:
                    meta["created"] = datetime.datetime.fromtimestamp(stat.st_ctime).strftime("%Y-%m-%d %H:%M:%S")
                if not meta["modified"]:
                    meta["modified"] = datetime.datetime.fromtimestamp(stat.st_mtime).strftime("%Y-%m-%d %H:%M:%S")

                # Escaneo de assets
                assets_dir = os.path.join(full_path, "assets")
                assets = []
                if os.path.exists(assets_dir) and os.path.isdir(assets_dir):
                    assets = [a for a in os.listdir(assets_dir) if os.path.isfile(os.path.join(assets_dir, a))]

                notes.append({
                    "id": slug,
                    "slug": slug,
                    "fileName": os.path.basename(candidate_md),
                    "filePath": candidate_md,
                    "baseFolder": full_path,
                    "isFolderNote": True,
                    "title": meta["title"],
                    "subtitle": meta["subtitle"],
                    "created": meta["created"],
                    "modified": meta["modified"],
                    "type": meta["type"],
                    "pinned": meta["pinned"],
                    "content": content,
                    "preview": body[:350].strip(),
                    "hasImages": bool(re.search(r"!\[.*?\]\(.*?\)", content)) or (len(assets) > 0),
                    "assets": assets
                })
            except Exception:
                continue

    # Ordenar: fijadas primero, luego por fecha de modificación descendente
    notes.sort(key=lambda n: (not n["pinned"], n.get("modified", "")), reverse=False)
    # Re-ordenar por fecha dentro de los grupos
    pinned = [n for n in notes if n["pinned"]]
    unpinned = [n for n in notes if not n["pinned"]]
    pinned.sort(key=lambda n: n.get("modified", ""), reverse=True)
    unpinned.sort(key=lambda n: n.get("modified", ""), reverse=True)

    return pinned + unpinned

def save_note(notes_dir, data):
    """Guarda o actualiza una nota. Convierte a carpeta si contiene adjuntos."""
    notes_dir = os.path.expanduser(os.path.expandvars(notes_dir))
    os.makedirs(notes_dir, exist_ok=True)

    title = data.get("title", "Sin título").strip()
    slug = data.get("slug") or slugify(title)
    is_folder = data.get("isFolderNote", False)
    content = data.get("content", "")
    body = data.get("body", content)
    has_images = bool(re.search(r"!\[.*?\]\(.*?\)", content)) or is_folder

    meta = {
        "title": title,
        "subtitle": data.get("subtitle", "").strip(),
        "created": data.get("created"),
        "modified": datetime.datetime.now().strftime("%Y-%m-%d %H:%M:%S"),
        "type": data.get("type", "text"),
        "pinned": bool(data.get("pinned", False))
    }

    # Si contiene imágenes o ya era carpeta, guardamos como subcarpeta
    if has_images or is_folder:
        folder_path = os.path.join(notes_dir, slug)
        assets_dir = os.path.join(folder_path, "assets")
        os.makedirs(assets_dir, exist_ok=True)

        target_file = os.path.join(folder_path, f"{slug}.md")

        # Si antes era un archivo plano fuera de la carpeta, migrarlo o eliminarlo
        standalone_file = os.path.join(notes_dir, f"{slug}.md")
        if os.path.exists(standalone_file) and standalone_file != target_file:
            try:
                os.remove(standalone_file)
            except Exception:
                pass
    else:
        target_file = os.path.join(notes_dir, f"{slug}.md")

    full_document = build_frontmatter(meta, body)
    temp_file = target_file + ".tmp"
    with open(temp_file, "w", encoding="utf-8") as f:
        f.write(full_document)
    os.replace(temp_file, target_file)

    return {"ok": True, "slug": slug, "filePath": target_file}

def paste_clipboard_image(notes_dir, slug):
    """Extrae imagen de wl-paste y la guarda en <slug>/assets/."""
    notes_dir = os.path.expanduser(os.path.expandvars(notes_dir))
    folder_path = os.path.join(notes_dir, slug)
    assets_dir = os.path.join(folder_path, "assets")
    os.makedirs(assets_dir, exist_ok=True)

    # Si la nota era un archivo suelto, moverlo adentro
    standalone_file = os.path.join(notes_dir, f"{slug}.md")
    dest_file = os.path.join(folder_path, f"{slug}.md")
    if os.path.exists(standalone_file) and not os.path.exists(dest_file):
        shutil.move(standalone_file, dest_file)

    timestamp = datetime.datetime.now().strftime("%Y%m%d_%H%M%S")
    img_name = f"img_{timestamp}.png"
    img_path = os.path.join(assets_dir, img_name)

    res = subprocess.run(["wl-paste", "--type", "image/png"], stdout=subprocess.PIPE, stderr=subprocess.PIPE)
    if res.returncode == 0 and len(res.stdout) > 0:
        with open(img_path, "wb") as f:
            f.write(res.stdout)
        rel_path = f"assets/{img_name}"
        return {
            "ok": True,
            "imageName": img_name,
            "relativePath": rel_path,
            "markdownTag": f"![imagen]({rel_path})"
        }
    else:
        return {"ok": False, "error": "No hay imagen válida en el portapapeles"}

def delete_note(notes_dir, slug):
    """Elimina una nota o su carpeta asociada."""
    notes_dir = os.path.expanduser(os.path.expandvars(notes_dir))
    folder_path = os.path.join(notes_dir, slug)
    standalone_file = os.path.join(notes_dir, f"{slug}.md")

    target = folder_path if os.path.exists(folder_path) else standalone_file
    if not os.path.exists(target):
        return {"ok": False, "error": "Nota no encontrada"}

    # Intentar gio trash para reciclaje seguro, fallback a shutil/remove
    res = subprocess.run(["gio", "trash", target], capture_output=True)
    if res.returncode != 0:
        if os.path.isdir(target):
            shutil.rmtree(target)
        else:
            os.remove(target)

    return {"ok": True}

def create_sample_notes(notes_dir):
    """Crea notas iniciales de demostración siguiendo la maqueta de Figma."""
    n1 = {
        "title": "Bienvenida a Notas",
        "subtitle": "Vista previa de la maqueta de la aplicación de notas",
        "type": "text",
        "pinned": True,
        "content": (
            "Se está mostrando una preview de una nota en formato `.md` dentro de la maqueta "
            "de la aplicación de notas. Soporta texto enriquecido, formato rápido y visualización limpia.\n\n"
            "Podés escribir párrafos completos, listas y notas rápidas con diseño integrado al escritorio."
        )
    }
    save_note(notes_dir, {**n1, "body": n1["content"], "slug": "bienvenida_a_notas"})

    n2 = {
        "title": "Lista de tareas pendientes",
        "subtitle": "Checklist interactivo y seguimiento",
        "type": "list",
        "pinned": True,
        "content": (
            "- [x] Diseñar maqueta en Figma\n"
            "- [x] Crear ventana flotante XDG con desenfoque\n"
            "- [x] Integrar con el lanzador y dock de Quickshell\n"
            "- [ ] Disfrutar de la nueva app de notas :smile:"
        )
    }
    save_note(notes_dir, {**n2, "body": n2["content"], "slug": "tareas_pendientes"})

def main():
    if len(sys.argv) < 3:
        print(json.dumps({"error": "Uso: notes_backend.py <action> <notes_dir> [payload]"}))
        sys.exit(1)

    action = sys.argv[1]
    notes_dir = sys.argv[2]

    if action == "scan":
        result = scan_notes(notes_dir)
        print(json.dumps(result, ensure_ascii=False))

    elif action == "save":
        payload = json.loads(sys.argv[3]) if len(sys.argv) > 3 else {}
        result = save_note(notes_dir, payload)
        print(json.dumps(result, ensure_ascii=False))

    elif action == "paste_image":
        slug = sys.argv[3] if len(sys.argv) > 3 else "nota"
        result = paste_clipboard_image(notes_dir, slug)
        print(json.dumps(result, ensure_ascii=False))

    elif action == "delete":
        slug = sys.argv[3] if len(sys.argv) > 3 else ""
        result = delete_note(notes_dir, slug)
        print(json.dumps(result, ensure_ascii=False))

    else:
        print(json.dumps({"error": f"Acción desconocida: {action}"}))
        sys.exit(1)

if __name__ == "__main__":
    main()
