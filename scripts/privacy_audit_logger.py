#!/usr/bin/env python3
"""
privacy_audit_logger.py
Registrador de auditoría de privacidad.
Guarda información sobre qué app usó qué dispositivo, a qué hora,
por cuánto tiempo y hasta qué hora, manteniendo un máximo de 3 días.
"""

import os
import sys
import re
import argparse
import datetime

DEFAULT_PATH = os.path.expanduser("~/.local/state/quickshell/privacy_audit.txt")

def format_duration(seconds):
    seconds = max(0, int(seconds))
    if seconds < 60:
        return f"{seconds}s"
    m, s = divmod(seconds, 60)
    if m < 60:
        return f"{m}m {s:02d}s"
    h, m = divmod(m, 60)
    return f"{h}h {m:02d}m {s:02d}s"

def log_session(app, device, start_epoch, end_epoch, filepath=DEFAULT_PATH):
    # Asegurar directorio padre
    parent_dir = os.path.dirname(filepath)
    if parent_dir and not os.path.exists(parent_dir):
        os.makedirs(parent_dir, exist_ok=True)

    start_dt = datetime.datetime.fromtimestamp(start_epoch)
    end_dt = datetime.datetime.fromtimestamp(end_epoch)
    duration_str = format_duration(end_epoch - start_epoch)

    start_time_str = start_dt.strftime("%H:%M:%S")
    end_time_str = end_dt.strftime("%H:%M:%S")
    day_key = start_dt.strftime("%Y-%m-%d")
    first_record_ts = start_dt.strftime("%Y-%m-%d %H:%M:%S")

    entry_line = f"- App: {app} | Dispositivo: {device} | Inicio: {start_time_str} | Fin: {end_time_str} | Duración: {duration_str}\n"

    # Leer contenido previo si existe
    content = ""
    if os.path.exists(filepath):
        try:
            with open(filepath, "r", encoding="utf-8", errors="ignore") as f:
                content = f.read()
        except Exception:
            content = ""

    # Parsear en bloques por día
    # Encabezado: [YYYY-MM-DD HH:MM:SS]
    day_header_regex = re.compile(r"^\s*\[(\d{4}-\d{2}-\d{2})\s+(\d{2}:\d{2}:\d{2})\]")
    blocks = [] # Lista de tuplas: (header_line, day_date_str, [lines])

    current_header = None
    current_day = None
    current_lines = []

    for line in content.splitlines(keepends=True):
        m = day_header_regex.match(line)
        if m:
            if current_header is not None:
                blocks.append((current_header, current_day, current_lines))
            current_header = line.strip()
            current_day = m.group(1)
            current_lines = []
        else:
            if line.strip():
                current_lines.append(line)

    if current_header is not None:
        blocks.append((current_header, current_day, current_lines))

    # Comprobar si el último bloque corresponde al mismo día
    if blocks and blocks[-1][1] == day_key:
        blocks[-1][2].append(entry_line)
    else:
        # Nuevo bloque de día con fecha y hora del primer registro del día
        new_header = f"[{first_record_ts}]"
        blocks.append((new_header, day_key, [entry_line]))

    # Mantener un máximo de 3 días
    if len(blocks) > 3:
        blocks = blocks[-3:]

    # Reconstruir contenido
    output_parts = []
    for i, (hdr, _, blk_lines) in enumerate(blocks):
        prefix = "\n" if i > 0 else ""
        output_parts.append(f"{prefix}{hdr}\n" + "".join(blk_lines))

    # Guardado atómico
    tmp_path = filepath + ".tmp"
    with open(tmp_path, "w", encoding="utf-8") as f:
        f.write("".join(output_parts))
    os.replace(tmp_path, filepath)

def main():
    parser = argparse.ArgumentParser(description="Privacy Audit Logger")
    parser.add_argument("--app", required=True, help="Nombre de la aplicación")
    parser.add_argument("--device", required=True, help="Dispositivo utilizado (Cámara, Micrófono, etc.)")
    parser.add_argument("--start", type=float, required=True, help="Timestamp Unix de inicio")
    parser.add_argument("--end", type=float, required=True, help="Timestamp Unix de fin")
    parser.add_argument("--file", default=DEFAULT_PATH, help="Ruta al archivo de log")

    args = parser.parse_args()
    log_session(args.app, args.device, args.start, args.end, args.file)

if __name__ == "__main__":
    main()
