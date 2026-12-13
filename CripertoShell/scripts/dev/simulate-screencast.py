#!/usr/bin/env -S python3 -B
# -*- coding: utf-8 -*-
"""
simulate-screencast.py — Simulador estándar de ScreenCast vía XDG Desktop Portal.

Reproduce exactamente el flujo D-Bus que ejecuta un navegador (Chrome/Meet/Firefox)
o OBS contra org.freedesktop.portal.Desktop -> org.freedesktop.portal.ScreenCast,
sin invocar directamente qs-share-picker ni qs-helper.
"""

import sys

sys.dont_write_bytecode = True

import argparse
import time
import uuid

import gi

gi.require_version("Gio", "2.0")
from gi.repository import Gio, GLib

PORTAL_BUS = "org.freedesktop.portal.Desktop"
PORTAL_PATH = "/org/freedesktop/portal/desktop"
SCREENCAST_IFACE = "org.freedesktop.portal.ScreenCast"
REQUEST_IFACE = "org.freedesktop.portal.Request"
SESSION_IFACE = "org.freedesktop.portal.Session"


def _token(prefix: str) -> str:
    return f"{prefix}_{uuid.uuid4().hex[:10]}"


class PortalScreenCastClient:
    def __init__(self, timeout_sec: int = 120) -> None:
        self.bus = Gio.bus_get_sync(Gio.BusType.SESSION, None)
        self.loop = GLib.MainLoop()
        self.timeout_sec = timeout_sec
        self.sender_id = self.bus.get_unique_name().lstrip(":").replace(".", "_")

    def _call_request(self, method: str, variant: GLib.Variant, token: str):
        expected_prefix = f"/org/freedesktop/portal/desktop/request/{self.sender_id}/{token}"
        result = {}
        sub_id = [None]

        def on_response(conn, sender, obj_path, iface, sig, params, _user_data=None):
            if obj_path != expected_prefix and not obj_path.endswith("/" + token):
                return
            if sub_id[0] is not None:
                self.bus.signal_unsubscribe(sub_id[0])
                sub_id[0] = None
            code, body = params.unpack()
            result["code"] = code
            result["body"] = body
            if self.loop.is_running():
                self.loop.quit()

        sub_id[0] = self.bus.signal_subscribe(
            PORTAL_BUS,
            REQUEST_IFACE,
            "Response",
            None,
            None,
            Gio.DBusSignalFlags.NONE,
            on_response,
            None,
        )

        timed_out = [False]

        def on_timeout():
            timed_out[0] = True
            if sub_id[0] is not None:
                self.bus.signal_unsubscribe(sub_id[0])
                sub_id[0] = None
            if self.loop.is_running():
                self.loop.quit()
            return False

        timer_id = GLib.timeout_add_seconds(self.timeout_sec, on_timeout)

        req_path_var = self.bus.call_sync(
            PORTAL_BUS,
            PORTAL_PATH,
            SCREENCAST_IFACE,
            method,
            variant,
            GLib.VariantType("(o)"),
            Gio.DBusCallFlags.NONE,
            -1,
            None,
        )
        expected_prefix = req_path_var.unpack()[0]

        if "code" not in result and not timed_out[0]:
            self.loop.run()
        GLib.source_remove(timer_id)

        if timed_out[0]:
            raise TimeoutError(f"Timeout ({self.timeout_sec}s) esperando respuesta de {method}")
        return result.get("code", 1), result.get("body", {})

    def close_session(self, session_path: str) -> None:
        if not session_path:
            return
        try:
            self.bus.call_sync(
                PORTAL_BUS,
                session_path,
                SESSION_IFACE,
                "Close",
                None,
                None,
                Gio.DBusCallFlags.NONE,
                -1,
                None,
            )
        except Exception:
            pass


def main() -> int:
    parser = argparse.ArgumentParser(
        description="Simula una solicitud estándar de ScreenCast vía org.freedesktop.portal.ScreenCast"
    )
    parser.add_argument(
        "--types",
        type=int,
        default=7,
        help="Bitmask de fuentes: 1=Monitor, 2=Ventana, 4=Virtual/Workspace/Región (default: 7)",
    )
    parser.add_argument(
        "--persist-mode",
        type=int,
        choices=[0, 1, 2],
        default=2,
        help="0=Sin persistencia, 1=Transitorio, 2=Persistente (restore_token) (default: 2)",
    )
    parser.add_argument(
        "--cursor-mode",
        type=int,
        choices=[1, 2, 4],
        default=2,
        help="1=Oculto, 2=Embebido, 4=Metadata (default: 2)",
    )
    parser.add_argument(
        "--multiple",
        action="store_true",
        help="Permitir múltiples fuentes (multiple=true)",
    )
    parser.add_argument(
        "--restore-token",
        default="",
        help="Token previo para probar restauración automática sin picker",
    )
    parser.add_argument(
        "--hold",
        type=float,
        default=2.0,
        help="Segundos que mantiene abierta la sesión PipeWire tras aceptar (default: 2.0)",
    )
    parser.add_argument(
        "--timeout",
        type=int,
        default=120,
        help="Timeout máximo esperando interacción del usuario en segundos (default: 120)",
    )
    args = parser.parse_args()

    client = PortalScreenCastClient(timeout_sec=args.timeout)
    session_path = ""

    try:
        print("[1/3] CreateSession...")
        t1 = _token("req")
        s_tok = _token("sess")
        code, res = client._call_request(
            "CreateSession",
            GLib.Variant(
                "(a{sv})",
                (
                    {
                        "handle_token": GLib.Variant("s", t1),
                        "session_handle_token": GLib.Variant("s", s_tok),
                    },
                ),
            ),
            t1,
        )
        if code != 0:
            print(f"CreateSession falló (code={code}): {res}", file=sys.stderr)
            return 1
        session_path = res["session_handle"]
        print(f"      session_handle = {session_path}")

        print("[2/3] SelectSources (dispara el Share Picker de XDPH si no hay restore_token)...")
        t2 = _token("req")
        sel_opts = {
            "handle_token": GLib.Variant("s", t2),
            "types": GLib.Variant("u", args.types),
            "multiple": GLib.Variant("b", args.multiple),
            "cursor_mode": GLib.Variant("u", args.cursor_mode),
            "persist_mode": GLib.Variant("u", args.persist_mode),
        }
        if args.restore_token:
            sel_opts["restore_token"] = GLib.Variant("s", args.restore_token)

        code, res = client._call_request(
            "SelectSources",
            GLib.Variant("(oa{sv})", (session_path, sel_opts)),
            t2,
        )
        if code != 0:
            print(f"Selección cancelada o fallida (code={code}).")
            return 1

        print("[3/3] Start...")
        t3 = _token("req")
        code, res = client._call_request(
            "Start",
            GLib.Variant(
                "(osa{sv})",
                (session_path, "", {"handle_token": GLib.Variant("s", t3)}),
            ),
            t3,
        )
        if code != 0:
            print(f"Start cancelado o fallido (code={code}): {res}")
            return 1

        streams = res.get("streams", [])
        restore_token = res.get("restore_token", "")
        print("\n=== ScreenCast Activo ===")
        for node_id, props in streams:
            print(
                f"  • PipeWire node={node_id}  source_type={props.get('source_type')}  "
                f"size={props.get('size')}  pos={props.get('position')}  "
                f"mapping_id={props.get('mapping_id', '')}"
            )
        if restore_token:
            print(f"  • restore_token = {restore_token}")

        if args.hold > 0:
            print(f"\nManteniendo sesión abierta {args.hold:.1f}s (simulando transmisión)...")
            time.sleep(args.hold)

        return 0
    finally:
        client.close_session(session_path)
        print("Sesión cerrada.")


if __name__ == "__main__":
    raise SystemExit(main())
