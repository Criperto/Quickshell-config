#!/usr/bin/env -S python3 -B
from __future__ import annotations

import sys
sys.dont_write_bytecode = True

"""portal-filepicker.py — abre el FileChooser de xdg-desktop-portal y devuelve
por stdout el/los path(s) absoluto(s) del archivo elegido (o vacío si se canceló).

Se subscribe a la señal Response del Request handle ANTES de invocar OpenFile
en la misma conexión DBus — necesario porque Response es directed signal y un
monitor externo no la recibe.

═══════════════════════════════════════════════════════════════════════════════
USO
═══════════════════════════════════════════════════════════════════════════════

  portal-filepicker.py [OPCIONES]

OPCIONES
  --title TITLE           Título del diálogo  (default: "Seleccionar archivo")
  --accept-label LABEL    Texto del botón OK   (default: "Elegir")
  --filter SPEC           Filtro de tipo. Formato: "Nombre:*.ext1:*.ext2"
                          Se puede repetir para múltiples filtros.
                          Si se omite, acepta cualquier archivo.
  --multiple              Permite selección múltiple (stdout: una ruta por línea)
  --directory             Modo selección de carpeta (OpenFolder en vez de OpenFile)
  --save                  Modo guardar archivo (SaveFile en vez de OpenFile)
  --current-name NAME     Nombre sugerido en modo --save

SALIDA
  exit 0 + stdout vacío  → cancelado
  exit 0 + stdout path   → un path por línea
  exit != 0              → error de portal/DBus

EJEMPLOS desde QML
  # Solo imágenes (retrocompatible con la llamada anterior):
  ["python3", script, "--title", "Seleccionar imagen",
   "--filter", "Imágenes:*.png:*.jpg:*.jpeg:*.webp:*.bmp"]

  # Cualquier archivo, selección múltiple:
  ["python3", script, "--title", "Elegir archivos", "--multiple"]

  # Documentos + PDFs:
  ["python3", script,
   "--filter", "Documentos:*.pdf:*.odt:*.docx",
   "--filter", "Texto:*.txt:*.md"]

  # Guardar un archivo:
  ["python3", script, "--save", "--title", "Guardar como",
   "--current-name", "archivo.png"]

  # Elegir carpeta:
  ["python3", script, "--directory", "--title", "Elegir carpeta"]

Debug: tail -f /tmp/qs-portal-debug.log
"""

import argparse
import os
import sys
import time
import urllib.parse
from datetime import datetime

try:
    from gi.repository import Gio, GLib
except ImportError as e:
    sys.stderr.write(f"ERROR: python-gobject no instalado: {e}\n")
    sys.exit(1)

LOG = "/tmp/qs-portal-debug.log"
TIMEOUT_SECONDS = 300


# ── logging ──────────────────────────────────────────────────────────────────

def log(msg: str) -> None:
    ts = datetime.now().strftime("%H:%M:%S.%f")[:-3]
    try:
        with open(LOG, "a", encoding="utf-8") as f:
            f.write(f"[{ts}] {msg}\n")
    except OSError:
        pass


# ── parse filters ─────────────────────────────────────────────────────────────

def parse_filters(specs: list[str]) -> GLib.Variant | None:
    """Convierte ["Label:*.png:*.jpg", "Videos:*.mp4"] al Variant del portal.

    Formato de cada spec: "Label:*.ext1:*.ext2:..."
    El tipo portalario es a(sa(us)):
      - 0 = glob pattern
      - 1 = mimetype pattern
    """
    if not specs:
        return None

    filters = []
    for spec in specs:
        parts = spec.split(":")
        label = parts[0]
        patterns = parts[1:] if len(parts) > 1 else ["*"]
        # (0, glob) → glob pattern
        filter_rules = [(0, p) for p in patterns if p]
        if filter_rules:
            filters.append((label, filter_rules))

    if not filters:
        return None

    return GLib.Variant("a(sa(us))", filters)


# ── core pick ────────────────────────────────────────────────────────────────

def pick(
    title: str,
    accept_label: str,
    filter_specs: list[str],
    multiple: bool,
    directory: bool,
    save: bool,
    current_name: str | None,
) -> list[str]:
    """Abre el portal y devuelve la lista de paths elegidos (puede ser vacía)."""

    log(f"=== portal-filepicker start (pid={os.getpid()}) ===")
    log(f"  title={title!r} accept={accept_label!r} multiple={multiple} "
        f"directory={directory} save={save} filters={filter_specs}")

    try:
        bus = Gio.bus_get_sync(Gio.BusType.SESSION, None)
    except GLib.Error as exc:
        log(f"ERROR bus_get_sync: {exc}")
        return []

    sender = bus.get_unique_name()
    token = f"qspicker_{os.getpid()}_{int(time.time() * 1e9)}"
    sender_norm = sender[1:].replace(".", "_")
    request_path = f"/org/freedesktop/portal/desktop/request/{sender_norm}/{token}"
    log(f"sender={sender} token={token}")
    log(f"expected request_path={request_path}")

    result: dict[str, list[str]] = {"paths": []}
    loop = GLib.MainLoop()

    def on_response(_conn, _sender, _path, _iface, _signal, params):
        log(f"Response params={params}")
        status, results = params.unpack()
        log(f"status={status} results_keys={list(results.keys())}")
        if status == 0:
            uris = results.get("uris") or []
            for uri in uris:
                log(f"  uri={uri}")
                if uri.startswith("file://"):
                    decoded = urllib.parse.unquote(uri[len("file://"):])
                    result["paths"].append(decoded)
                    log(f"  decoded={decoded}")
        loop.quit()

    sub_id = bus.signal_subscribe(
        "org.freedesktop.portal.Desktop",
        "org.freedesktop.portal.Request",
        "Response",
        request_path,
        None,
        Gio.DBusSignalFlags.NONE,
        on_response,
    )
    log(f"subscribed sub_id={sub_id}")

    # ── Construir opts ───────────────────────────────────────────────────────
    opts_dict: dict[str, GLib.Variant] = {
        "handle_token": GLib.Variant("s", token),
        "accept_label": GLib.Variant("s", accept_label),
    }

    if multiple and not (save or directory):
        opts_dict["multiple"] = GLib.Variant("b", True)

    filters_v = parse_filters(filter_specs)
    if filters_v is not None and not (save or directory):
        opts_dict["filters"] = filters_v

    if save and current_name:
        opts_dict["current_name"] = GLib.Variant("s", current_name)

    # ── Elegir método del portal ─────────────────────────────────────────────
    if directory:
        method = "OpenFile"
        opts_dict["directory"] = GLib.Variant("b", True)
        args_v = GLib.Variant.new_tuple(
            GLib.Variant.new_string(""),
            GLib.Variant.new_string(title),
            GLib.Variant("a{sv}", opts_dict),
        )
    elif save:
        method = "SaveFile"
        args_v = GLib.Variant.new_tuple(
            GLib.Variant.new_string(""),
            GLib.Variant.new_string(title),
            GLib.Variant("a{sv}", opts_dict),
        )
    else:
        method = "OpenFile"
        args_v = GLib.Variant.new_tuple(
            GLib.Variant.new_string(""),
            GLib.Variant.new_string(title),
            GLib.Variant("a{sv}", opts_dict),
        )

    log(f"invocando {method}...")
    try:
        reply = bus.call_sync(
            "org.freedesktop.portal.Desktop",
            "/org/freedesktop/portal/desktop",
            "org.freedesktop.portal.FileChooser",
            method,
            args_v,
            GLib.VariantType("(o)"),
            Gio.DBusCallFlags.NONE,
            10_000,
            None,
        )
        actual_path = reply.unpack()[0]
        log(f"{method} returned request_path={actual_path}")
        if actual_path != request_path:
            log("path mismatch — re-subscribing to actual path")
            bus.signal_unsubscribe(sub_id)
            sub_id = bus.signal_subscribe(
                "org.freedesktop.portal.Desktop",
                "org.freedesktop.portal.Request",
                "Response",
                actual_path,
                None,
                Gio.DBusSignalFlags.NONE,
                on_response,
            )
    except GLib.Error as exc:
        log(f"ERROR {method} call: {exc}")
        bus.signal_unsubscribe(sub_id)
        return []

    # ── Timeout duro ─────────────────────────────────────────────────────────
    timed_out = {"v": False}

    def _timeout():
        timed_out["v"] = True
        log("ERROR: timeout esperando Response")
        loop.quit()
        return False

    timeout_id = GLib.timeout_add_seconds(TIMEOUT_SECONDS, _timeout)

    log("entering main loop...")
    loop.run()
    log("main loop exited")

    if not timed_out["v"]:
        try:
            GLib.source_remove(timeout_id)
        except Exception:
            pass
    bus.signal_unsubscribe(sub_id)

    return result["paths"]


# ── CLI ───────────────────────────────────────────────────────────────────────

def build_parser() -> argparse.ArgumentParser:
    p = argparse.ArgumentParser(
        description="Abre el FileChooser de xdg-desktop-portal.",
        formatter_class=argparse.RawDescriptionHelpFormatter,
    )
    p.add_argument("legacy_title", nargs="?", default=None,
                   help="[LEGACY] Título posicional (compatible con llamada antigua)")
    p.add_argument("--title", default=None,
                   help='Título del diálogo (default: "Seleccionar archivo")')
    p.add_argument("--accept-label", default="Elegir", dest="accept_label",
                   help='Texto del botón confirmar (default: "Elegir")')
    p.add_argument("--filter", action="append", default=[], dest="filters",
                   metavar="SPEC",
                   help='Filtro: "Nombre:*.ext1:*.ext2". Repetible.')
    p.add_argument("--multiple", action="store_true",
                   help="Permitir selección múltiple")
    p.add_argument("--directory", action="store_true",
                   help="Seleccionar carpeta en lugar de archivo")
    p.add_argument("--save", action="store_true",
                   help="Modo guardar archivo")
    p.add_argument("--current-name", default=None, dest="current_name",
                   help="Nombre de archivo sugerido en modo --save")
    return p


def main() -> int:
    parser = build_parser()
    args = parser.parse_args()

    # Soporte legacy: primer arg posicional era el título
    title = args.title or args.legacy_title or "Seleccionar archivo"

    # Filtro de imágenes por defecto solo si no hay filtros explícitos
    # Y no estamos en modo directorio/guardar
    filters = args.filters
    if not filters and not args.directory and not args.save:
        filters = ["Imágenes:*.png:*.jpg:*.jpeg:*.webp:*.bmp:*.gif:*.tiff:*.avif"]

    paths = pick(
        title=title,
        accept_label=args.accept_label,
        filter_specs=filters,
        multiple=args.multiple,
        directory=args.directory,
        save=args.save,
        current_name=args.current_name,
    )

    for p in paths:
        print(p)
        log(f"stdout: {p}")

    if not paths:
        log("stdout: (vacío — cancelado o sin selección)")

    log("=== end ===")
    return 0


if __name__ == "__main__":
    sys.exit(main())
