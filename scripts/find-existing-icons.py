#!/usr/bin/env python3
import os
import sys
import json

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
    if visited is None:
        visited = set()
    if not theme_name or theme_name in visited:
        return []
    visited.add(theme_name)
    
    inherits = []
    # Search index.theme in bases
    for base in bases:
        theme_path = os.path.join(base, theme_name)
        if not os.path.isdir(theme_path):
            continue
        index_path = os.path.join(theme_path, "index.theme")
        if os.path.isfile(index_path):
            try:
                with open(index_path, "r", encoding="utf-8", errors="ignore") as f:
                    for line in f:
                        if line.startswith("Inherits="):
                            parents = line.split("=", 1)[1].strip().split(",")
                            for p in parents:
                                p = p.strip()
                                if p:
                                    inherits.append(p)
                            break
            except Exception:
                pass
            break
            
    # Recursively get parents' inherits
    all_themes = [theme_name]
    for p in inherits:
        all_themes.extend(get_theme_inherits(p, bases, visited))
    return all_themes

def main():
    if len(sys.argv) < 2:
        theme = "hicolor"
    else:
        theme = sys.argv[1]
        
    bases = get_bases()
    themes = get_theme_inherits(theme, bases)
    if "hicolor" not in themes:
        themes.append("hicolor")
        
    existing_urls = {}
    existing_names = {}
    
    # 1. Scan themes (only 'apps' subdirectories to avoid huge CPU and memory usage)
    for t in themes:
        for base in bases:
            theme_dir = os.path.join(base, t)
            if not os.path.isdir(theme_dir):
                continue
            try:
                for size_dir in os.listdir(theme_dir):
                    apps_dir = os.path.join(theme_dir, size_dir, "apps")
                    if os.path.isdir(apps_dir):
                        for root_dir, dirs, files in os.walk(apps_dir):
                            for f in files:
                                ext = os.path.splitext(f)[1].lower()
                                if ext in (".png", ".svg", ".xpm", ".svgz"):
                                    full_path = os.path.join(root_dir, f)
                                    url = "file://" + full_path
                                    existing_urls[url] = True
                                    
                                    name = os.path.splitext(f)[0].lower()
                                    existing_names[name] = True
            except Exception:
                pass
                        
    # 2. Scan pixmaps
    pixmaps_dir = "/usr/share/pixmaps"
    if os.path.isdir(pixmaps_dir):
        for root_dir, dirs, files in os.walk(pixmaps_dir):
            for f in files:
                ext = os.path.splitext(f)[1].lower()
                if ext in (".png", ".svg", ".xpm", ".svgz"):
                    full_path = os.path.join(root_dir, f)
                    url = "file://" + full_path
                    existing_urls[url] = True
                    
                    name = os.path.splitext(f)[0].lower()
                    existing_names[name] = True

    print(json.dumps({"urls": existing_urls, "names": existing_names}))

if __name__ == "__main__":
    main()
