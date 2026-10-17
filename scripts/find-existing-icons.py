#!/usr/bin/env -S python3 -B
"""
find-existing-icons.py — indexa iconos existentes en disco para IconResolver.

Recorre la cadena de temas (activo + Inherits= recursivo) y todas las
categorías que cada tema declara en su index.theme (Directorios= /
ScaledDirectories=). Soporta AMBAS estructuras:

  Antigua (hicolor):           <theme>/<size>/<category>/
  Moderna (KDE / user's):      <theme>/<category>/<size>/

Detectar la estructura mirando la lista Directories= del index.theme es
mucho más robusto que asumir una de las dos: cada tema (sea hicolor,
Win11-black, Tela-red, breeze…) publica exactamente sus subdirs reales.

Categorías escaneadas: apps, actions, mimes, places, devices, categories,
status, emblems, preferences, animations, emotes. (apps es la más común
para .desktop; las demás cubren íconos que algunos .desktop referencian
sin prefijo de categoría.)
"""

import sys
sys.dont_write_bytecode = True

import os
import sys
import json
import time

# TTL del caché en segundos. 24h es suficiente para que cubra una sesión
# larga de Quickshell; cambios de theme o instalación de apps fuerzan
# invalidación explícita (--no-cache) por IconResolver.qml.
# Categorías que nos interesan para .desktop, system tray y notificaciones.
# Excluye mimes (20k+ files), actions (30k+ files) y emotes para ahorrar ~100MB de RAM en el motor JS.
RELEVANT_CATEGORIES = (
    "apps", "categories", "preferences", "devices", "places", "status", "emblems",
)

ICON_EXTS = (".png", ".svg", ".xpm", ".svgz")


def get_bases():
    home = os.environ.get("HOME")
    bases = []
    if home:
        bases.append(os.path.join(home, ".local/share/icons"))
        bases.append(os.path.join(home, ".icons"))
        bases.append(os.path.join(home, ".local/share/flatpak/exports/share/icons"))
    bases.append("/var/lib/flatpak/exports/share/icons")
    bases.append("/usr/local/share/icons")
    bases.append("/usr/share/icons")
    return bases


def get_theme_inherits(theme_name, bases, visited=None):
    """Devuelve [theme_name, padre1, padre2, ...] resolviendo Inherits= recursivo."""
    if visited is None:
        visited = set()
    if not theme_name or theme_name in visited:
        return []
    visited.add(theme_name)

    inherits = []
    for base in bases:
        index_path = os.path.join(base, theme_name, "index.theme")
        if not os.path.isfile(index_path):
            continue
        try:
            with open(index_path, "r", encoding="utf-8", errors="ignore") as f:
                for line in f:
                    if line.startswith("Inherits="):
                        for p in line.split("=", 1)[1].strip().split(","):
                            p = p.strip()
                            if p:
                                inherits.append(p)
                        break
        except Exception:
            pass
        break  # usar solo el primer index.theme encontrado

    all_themes = [theme_name]
    for p in inherits:
        all_themes.extend(get_theme_inherits(p, bases, visited))
    return all_themes


def parse_theme_directories(theme_dir):
    """
    Lee index.theme y devuelve el set de subdirectorios declarados.
    Cada entrada es tipo 'apps/22', 'apps/scalable', 'apps/symbolic',
    'actions/symbolic', etc.

    Soporta la sintaxis KDE: ScaledDirectories=apps/22@2x,apps/32@2x,...
    donde el sufijo @Nx representa factor de escalado (se ignora para
    nuestros efectos: solo importa el path base apps/22, etc.).
    """
    declared = set()
    index_path = os.path.join(theme_dir, "index.theme")
    if not os.path.isfile(index_path):
        return declared
    try:
        with open(index_path, "r", encoding="utf-8", errors="ignore") as f:
            in_section = False
            for line in f:
                s = line.strip()
                if s.startswith("["):
                    in_section = (s == "[Icon Theme]")
                    continue
                if not in_section:
                    continue
                if s.startswith("Directories="):
                    for d in s.split("=", 1)[1].strip().split(","):
                        d = d.strip()
                        # Quitar sufijo @Nx (ScaledDirectories ya se parsea
                        # en la misma línea en algunos themes viejos).
                        d = d.split("@", 1)[0]
                        if d:
                            declared.add(d)
                elif s.startswith("ScaledDirectories="):
                    for d in s.split("=", 1)[1].strip().split(","):
                        d = d.strip().split("@", 1)[0]
                        if d:
                            declared.add(d)
    except Exception:
        pass
    return declared


def scan_subdir(subdir_path):
    """
    Walk de un subdir (e.g. <theme>/apps/scalable) y devuelve:
      urls_set  : {'file:///abs/path/...', ...}
      names_set : {'org.gnome.nautilus', 'firefox', ...}  (lowercase, sin ext)
    """
    urls = set()
    names = set()
    if not os.path.isdir(subdir_path):
        return urls, names
    try:
        for root_dir, _dirs, files in os.walk(subdir_path):
            for f in files:
                ext = os.path.splitext(f)[1].lower()
                if ext not in ICON_EXTS:
                    continue
                full_path = os.path.join(root_dir, f)
                urls.add("file://" + full_path)
                name = os.path.splitext(f)[0].lower()
                # Strip -symbolic suffix para que hasIcon("foo") matchee
                # tanto foo.svg como foo-symbolic.svg.
                if name.endswith("-symbolic"):
                    name = name[: -len("-symbolic")]
                names.add(name)
    except Exception:
        pass
    return urls, names


def scan_theme(theme_name, bases):
    """
    Para un tema, parsea Directories= y escanea cada subdir declarado
    en todas las bases donde el theme exista. Acepta ambas estructuras:
    - Antigua: <theme>/<size>/<category>/    (hicolor: scalable/apps/)
    - Moderna: <theme>/<category>/<size>/    (KDE: apps/scalable/)

    Además, auto-descubre subdirectorios reales en disco para cubrir
    directorios de íconos locales (ej. ~/.local/share/icons/hicolor)
    que no contienen su propio index.theme pero tienen subdirectorios
    de tamaños (256x256/apps, 128x128/apps, etc.).
    """
    urls = set()
    names = set()

    # Recopilar directorios declarados en index.theme de cualquier base
    declared = set()
    for base in bases:
        t_dir = os.path.join(base, theme_name)
        if os.path.isdir(t_dir):
            declared.update(parse_theme_directories(t_dir))

    if not declared:
        # Sin index.theme en ninguna base: fallback a hicolor-style de tamaños comunes
        sizes = ("scalable", "symbolic", "512x512", "256x256", "128x128", "64x64", "48x48", "32x32", "24x24", "22x22", "16x16", "512", "256", "128", "64", "48", "32", "24", "22", "16")
        for size in sizes:
            for cat in RELEVANT_CATEGORIES:
                declared.add(f"{size}/{cat}")

    for base in bases:
        theme_dir = os.path.join(base, theme_name)
        if not os.path.isdir(theme_dir):
            continue

        effective_declared = set(declared)
        # Auto-descubrir subdirectorios locales si existen físicamente en disco
        try:
            for entry in os.listdir(theme_dir):
                full_entry = os.path.join(theme_dir, entry)
                if os.path.isdir(full_entry):
                    for sub in os.listdir(full_entry):
                        if os.path.isdir(os.path.join(full_entry, sub)):
                            effective_declared.add(f"{entry}/{sub}")
        except Exception:
            pass

        for sub in effective_declared:
            parts = sub.split("/")
            if len(parts) < 2:
                continue
            a, b = parts[0], parts[1]
            if not (a in RELEVANT_CATEGORIES or b in RELEVANT_CATEGORIES):
                continue
            for path in (
                os.path.join(theme_dir, a, b),  # literal (hicolor: scalable/apps)
                os.path.join(theme_dir, b, a),  # invertido (KDE: apps/scalable)
            ):
                if os.path.isdir(path):
                    u, n = scan_subdir(path)
                    urls.update(u)
                    names.update(n)
                    break
    return urls, names


def main():
    args = sys.argv[1:]

    theme = "hicolor"
    cache_path = os.path.expanduser("~/.cache/quickshell/icon-index.json")
    no_cache = False

    # CLI: python3 find-existing-icons.py <theme> [--cache-path <path>] [--no-cache]
    i = 0
    while i < len(args):
        a = args[i]
        if a == "--cache-path" and i + 1 < len(args):
            cache_path = args[i + 1]
            i += 2
        elif a == "--no-cache":
            no_cache = True
            i += 1
        elif a.startswith("--"):
            i += 1  # flag desconocido, ignorar
        else:
            theme = a
            i += 1

    # ── Intentar caché primero ─────────────────────────────────────────────
    # Hit = mismo theme + TTL no expirado. La clave es el NOMBRE del tema:
    # cuando el usuario cambia el tema (vía Config App), la próxima llamada
    # ya tiene theme distinto → miss natural → re-escaneo.
    if not no_cache and cache_path and os.path.isfile(cache_path):
        try:
            with open(cache_path, "r", encoding="utf-8") as f:
                cache = json.load(f)
            if (cache.get("theme") == theme
                    and (time.time() - cache.get("timestamp", 0)) < CACHE_TTL):
                # Cache hit: emitir el JSON que IconResolver espera y salir
                print(json.dumps({
                    "urls":  cache.get("urls",  {}),
                    "names": cache.get("names", {}),
                }))
                return
        except Exception:
            pass  # caché corrupto o ilegible → ignorar y re-escanear

    # ── Cache miss o --no-cache: escaneo completo ──────────────────────────
    bases = get_bases()
    themes = get_theme_inherits(theme, bases)
    if "hicolor" not in themes:
        themes.append("hicolor")

    existing_urls = {}
    existing_names = {}

    # 1. Temas de la cadena (activo + Inherits recursivo)
    for t in themes:
        u, n = scan_theme(t, bases)
        for url in u:
            existing_urls[url] = True
        for name in n:
            existing_names[name] = True

    # 2. Pixmaps del sistema (legacy, no parte de ningún theme)
    pixmaps_dir = "/usr/share/pixmaps"
    if os.path.isdir(pixmaps_dir):
        u, n = scan_subdir(pixmaps_dir)
        for url in u:
            existing_urls[url] = True
        for name in n:
            existing_names[name] = True

    # ── Guardar caché (escritura atómica vía .tmp + rename) ───────────────
    # Best-effort: si falla (FS read-only, permisos, etc.) seguimos emitiendo
    # el resultado por stdout igual. La próxima invocación re-escanea.
    if not no_cache and cache_path:
        try:
            os.makedirs(os.path.dirname(cache_path), exist_ok=True)
            payload = {
                "theme":     theme,
                "timestamp": int(time.time()),
                "urls":      existing_urls,
                "names":     existing_names,
            }
            tmp_path = cache_path + ".tmp"
            with open(tmp_path, "w", encoding="utf-8") as f:
                json.dump(payload, f)
            os.replace(tmp_path, cache_path)
        except Exception:
            try:
                if os.path.exists(cache_path + ".tmp"):
                    os.remove(cache_path + ".tmp")
            except Exception:
                pass

    print(json.dumps({"urls": existing_urls, "names": existing_names}))


if __name__ == "__main__":
    main()
