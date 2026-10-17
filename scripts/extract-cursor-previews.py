#!/usr/bin/env -S python3 -B
"""extract-cursor-previews.py THEME NAME1 NAME2 ...

Extrae imágenes de cursores X11 (formato Xcursor) a /tmp/qs-cursor-preview/THEME/.
Salida: name|/tmp/path.png  (o name| si no se encontró)
Sin dependencias externas — pura stdlib Python3.
"""
import sys
sys.dont_write_bytecode = True

import struct, zlib, os, sys

MAGIC = b'Xcur'
IMAGE_TYPE = 0xFFFD0002

HOME = os.environ.get('HOME', '')
CACHE_BASE = os.path.join(os.environ.get('XDG_CACHE_HOME', os.path.join(HOME, '.cache')), 'qs-cursor-preview')
CURSOR_BASES = [d for d in [
    os.path.join(HOME, '.local', 'share', 'icons'),
    '/usr/share/icons',
    os.path.join(HOME, '.icons'),
] if os.path.isdir(d)]


def find_cursor_file(theme, name, visited=None):
    if visited is None:
        visited = set()
    if theme in visited:
        return None
    visited.add(theme)

    for base in CURSOR_BASES:
        cdir = os.path.join(base, theme, 'cursors')
        if not os.path.isdir(cdir):
            continue
        path = os.path.join(cdir, name)
        if os.path.exists(path):
            return os.path.realpath(path)

    # Seguir cadena Inherits de index.theme
    for base in CURSOR_BASES:
        idx = os.path.join(base, theme, 'index.theme')
        if not os.path.exists(idx):
            continue
        try:
            with open(idx) as f:
                for line in f:
                    if line.startswith('Inherits='):
                        parents = line[9:].strip().split(',')
                        for parent in parents:
                            parent = parent.strip()
                            if not parent:
                                continue
                            r = find_cursor_file(parent, name, visited)
                            if r:
                                return r
        except Exception:
            pass

    return None


def parse_xcursor(path):
    """Devuelve (width, height, rgba_bytes) del frame más grande, o None."""
    try:
        with open(path, 'rb') as f:
            data = f.read()
    except Exception:
        return None

    if len(data) < 16 or data[:4] != MAGIC:
        return None

    header_size, _version, ntoc = struct.unpack_from('<III', data, 4)
    toc_start = header_size  # normalmente 16

    images = []
    for i in range(ntoc):
        offset = toc_start + i * 12
        if offset + 12 > len(data):
            break
        type_, subtype, pos = struct.unpack_from('<III', data, offset)
        if type_ == IMAGE_TYPE:
            images.append((subtype, pos))  # subtype = tamaño nominal

    if not images:
        return None

    # El mayor subtype = frame de mayor resolución.
    images.sort(key=lambda x: x[0], reverse=True)
    _, pos = images[0]

    if pos + 36 > len(data):
        return None

    # Cabecera del chunk: header_size, type, subtype, version, width, height, xhot, yhot, delay
    vals = struct.unpack_from('<IIIIIIIII', data, pos)
    chunk_hdr_size = vals[0]
    width, height = vals[4], vals[5]

    pixel_offset = pos + chunk_hdr_size
    expected = width * height * 4
    if pixel_offset + expected > len(data):
        return None

    raw = data[pixel_offset:pixel_offset + expected]

    # Xcursor almacena ARGB en little-endian → en memoria: bytes B, G, R, A.
    # PNG espera RGBA.
    rgba = bytearray(expected)
    for i in range(0, expected, 4):
        rgba[i]     = raw[i + 2]  # R ← byte[2]
        rgba[i + 1] = raw[i + 1]  # G ← byte[1]
        rgba[i + 2] = raw[i]      # B ← byte[0]
        rgba[i + 3] = raw[i + 3]  # A ← byte[3]

    return (width, height, bytes(rgba))


def write_png(path, width, height, rgba):
    def chunk(name, data):
        c = name + data
        return struct.pack('>I', len(data)) + c + struct.pack('>I', zlib.crc32(c) & 0xFFFFFFFF)

    # IHDR: width, height, bit_depth=8, color_type=6 (RGBA), compression=0, filter=0, interlace=0
    ihdr = struct.pack('>II', width, height) + bytes([8, 6, 0, 0, 0])

    row_size = width * 4
    raw_rows = bytearray()
    for y in range(height):
        raw_rows += b'\x00'  # filtro None por fila
        raw_rows += rgba[y * row_size:(y + 1) * row_size]

    compressed = zlib.compress(bytes(raw_rows), 6)

    with open(path, 'wb') as f:
        f.write(b'\x89PNG\r\n\x1a\n')
        f.write(chunk(b'IHDR', ihdr))
        f.write(chunk(b'IDAT', compressed))
        f.write(chunk(b'IEND', b''))


def main():
    if len(sys.argv) < 3:
        sys.exit(1)

    theme = sys.argv[1]
    names = sys.argv[2:]

    out_dir = os.path.join(CACHE_BASE, theme)
    os.makedirs(out_dir, exist_ok=True)

    for name in names:
        out_path = os.path.join(out_dir, name + '.png')

        cursor_file = find_cursor_file(theme, name)
        if cursor_file is None:
            print(f'{name}|')
            continue

        # Caché válida si PNG existe y es más nuevo que el source.
        if os.path.exists(out_path) and os.path.getmtime(out_path) >= os.path.getmtime(cursor_file):
            print(f'{name}|{out_path}')
            continue

        result = parse_xcursor(cursor_file)
        if result is None:
            print(f'{name}|')
            continue

        w, h, rgba = result
        try:
            write_png(out_path, w, h, rgba)
            print(f'{name}|{out_path}')
        except Exception:
            print(f'{name}|')


if __name__ == '__main__':
    main()
