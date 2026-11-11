#!/usr/bin/env -S python3 -B
"""
Descarga y simplifica los polígonos de zonas horarias desde timezone-boundary-builder.
Salida: ~/.config/quickshell/assets/tz-boundaries.json
"""
import sys
sys.dont_write_bytecode = True

import json, math, os, sys, urllib.request, zipfile, io

def perp_dist(p, a, b):
    dx, dy = b[0]-a[0], b[1]-a[1]
    if dx == 0 and dy == 0:
        return math.hypot(p[0]-a[0], p[1]-a[1])
    t = max(0.0, min(1.0, ((p[0]-a[0])*dx + (p[1]-a[1])*dy) / (dx*dx+dy*dy)))
    return math.hypot(p[0]-(a[0]+t*dx), p[1]-(a[1]+t*dy))

def dp(pts, eps):
    if len(pts) <= 2:
        return pts
    idx, md = 0, 0.0
    for i in range(1, len(pts)-1):
        d = perp_dist(pts[i], pts[0], pts[-1])
        if d > md:
            md, idx = d, i
    if md > eps:
        return dp(pts[:idx+1], eps)[:-1] + dp(pts[idx:], eps)
    return [pts[0], pts[-1]]

def simplify_ring(ring, eps):
    s = dp(ring, eps)
    if s and s[0] != s[-1]:
        s.append(s[0])
    return s if len(s) >= 4 else None

def simplify_geom(geom, eps):
    t, c = geom['type'], geom['coordinates']
    if t == 'Polygon':
        rings = [r for r in (simplify_ring(rr, eps) for rr in c) if r]
        return {'type': t, 'coordinates': rings} if rings else None
    if t == 'MultiPolygon':
        polys = []
        for poly in c:
            rings = [r for r in (simplify_ring(rr, eps) for rr in poly) if r]
            if rings:
                polys.append(rings)
        return {'type': t, 'coordinates': polys} if polys else None
    return None

def download(url):
    print(f"  GET {url}")
    req = urllib.request.Request(url, headers={'User-Agent': 'QuickshellTzGen/1.0'})
    with urllib.request.urlopen(req, timeout=120) as r:
        total = int(r.headers.get('Content-Length', 0))
        data, chunk = bytearray(), 65536
        while True:
            buf = r.read(chunk)
            if not buf:
                break
            data.extend(buf)
            if total:
                print(f"\r  {len(data)//1024}KB / {total//1024}KB", end='', flush=True)
        print()
    return bytes(data)

def main():
    out_dir  = os.path.expanduser('~/.config/quickshell/assets')
    out_file = os.path.join(out_dir, 'tz-boundaries.json')
    os.makedirs(out_dir, exist_ok=True)

    # Obtener URL de la última release
    print("Obteniendo última versión de timezone-boundary-builder...")
    api = "https://api.github.com/repos/evansiroky/timezone-boundary-builder/releases/latest"
    info = json.loads(download(api))
    tag = info['tag_name']
    print(f"  Versión: {tag}")

    # Preferir timezones.geojson.zip (sin océanos, más pequeño)
    url = None
    for asset in info.get('assets', []):
        if asset['name'] == 'timezones.geojson.zip':
            url = asset['browser_download_url']
            break
    if not url:
        # fallback: combined sin océanos
        for asset in info.get('assets', []):
            n = asset['name']
            if 'combined' in n and not 'ocean' in n and n.endswith('.zip'):
                url = asset['browser_download_url']
                print(f"  Usando fallback: {n}")
                break
    if not url:
        sys.exit("No se encontró el asset de descarga.")

    print("Descargando fronteras...")
    raw = download(url)
    print(f"  Descomprimiendo ({len(raw)//1024}KB)...")
    with zipfile.ZipFile(io.BytesIO(raw)) as zf:
        name = next((n for n in zf.namelist() if n.endswith('.json')), None)
        if not name:
            sys.exit("No se encontró JSON dentro del zip.")
        print(f"  Leyendo {name}...")
        fc = json.loads(zf.read(name))

    features = fc.get('features', [])
    print(f"Simplificando {len(features)} zonas (ε=0.4°)...")
    eps = 0.4
    out = []
    for i, feat in enumerate(features):
        tzid = feat['properties'].get('tzid', '')
        sg = simplify_geom(feat['geometry'], eps)
        if sg:
            out.append({'id': tzid, 'type': sg['type'], 'coords': sg['coordinates']})
        if (i+1) % 50 == 0:
            print(f"  {i+1}/{len(features)}")

    print(f"Guardando {len(out)} zonas en {out_file}...")
    with open(out_file, 'w') as f:
        json.dump(out, f, separators=(',', ':'))
    size = os.path.getsize(out_file)
    print(f"¡Listo! Tamaño: {size//1024}KB")

if __name__ == '__main__':
    main()
