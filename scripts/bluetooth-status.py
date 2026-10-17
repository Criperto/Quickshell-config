#!/usr/bin/env -S python3 -B
# ─────────────────────────────────────────────────────────────────────────────
# bluetooth-status.py — Extractor y controlador de estado Bluetooth para Quickshell
# ─────────────────────────────────────────────────────────────────────────────
import sys
sys.dont_write_bytecode = True

import sys
import subprocess
import json
import re

def run_cmd(args, timeout=3):
    try:
        res = subprocess.run(args, capture_output=True, text=True, timeout=timeout)
        return res.stdout.strip()
    except Exception:
        return ""

def get_state():
    show_out = run_cmd(["bluetoothctl", "show"])
    available = bool(show_out)
    powered = False
    name = ""
    discovering = False
    pairable = False

    for line in show_out.splitlines():
        line = line.strip()
        if line.startswith("Powered:"):
            powered = (line.split(":", 1)[1].strip() == "yes")
        elif line.startswith("Alias:"):
            name = line.split(":", 1)[1].strip()
        elif line.startswith("Discovering:"):
            discovering = (line.split(":", 1)[1].strip() == "yes")
        elif line.startswith("Pairable:"):
            pairable = (line.split(":", 1)[1].strip() == "yes")

    # Si bluetoothctl show no arrojó nada, comprobar si rfkill reporta bluetooth
    if not available:
        rfkill_out = run_cmd(["rfkill", "list", "bluetooth"])
        if rfkill_out:
            available = True
            powered = ("Soft blocked: no" in rfkill_out and "Hard blocked: no" in rfkill_out)

    paired_out = run_cmd(["bluetoothctl", "devices", "Paired"]) if powered else ""
    paired_list = []
    for line in paired_out.splitlines():
        parts = line.strip().split(" ", 2)
        if len(parts) >= 3 and parts[0] == "Device":
            paired_list.append({"address": parts[1].upper(), "name": parts[2]})

    conn_out = run_cmd(["bluetoothctl", "devices", "Connected"]) if powered else ""
    connected_macs = set()
    for line in conn_out.splitlines():
        parts = line.strip().split(" ", 2)
        if len(parts) >= 2 and parts[0] == "Device":
            connected_macs.add(parts[1].upper())

    devices = []
    for dev in paired_list:
        mac = dev["address"]
        is_conn = (mac in connected_macs)
        icon = ""
        battery = -1

        if is_conn:
            info_out = run_cmd(["bluetoothctl", "info", mac], timeout=1.5)
            for iline in info_out.splitlines():
                iline = iline.strip()
                if iline.startswith("Icon:"):
                    icon = iline.split(":", 1)[1].strip()
                elif iline.startswith("Battery Percentage:"):
                    m = re.search(r"\((\d+)\)", iline)
                    if m:
                        try:
                            battery = int(m.group(1))
                        except ValueError:
                            pass

        devices.append({
            "address": mac,
            "name": dev["name"],
            "icon": icon,
            "connected": is_conn,
            "paired": True,
            "battery": battery
        })

    # Ordenar: primero conectados, luego alfabéticamente
    devices.sort(key=lambda d: (not d["connected"], d["name"].lower()))

    return {
        "available": available,
        "enabled": powered,
        "discovering": discovering,
        "pairable": pairable,
        "adapterName": name,
        "devices": devices
    }

def main():
    args = sys.argv[1:]

    if not args or args[0] == "--status":
        print(json.dumps(get_state()))
        return

    if args[0] == "--toggle":
        cur = get_state()
        new_state = "off" if cur["enabled"] else "on"
        run_cmd(["bluetoothctl", "power", new_state], timeout=3)
        # Retornar el nuevo estado estimado
        print(json.dumps(get_state()))
        return

    if args[0] == "--power":
        if len(args) > 1 and args[1] in ("on", "off"):
            run_cmd(["bluetoothctl", "power", args[1]], timeout=3)
        print(json.dumps(get_state()))
        return

    if args[0] == "--connect":
        if len(args) > 1:
            run_cmd(["bluetoothctl", "connect", args[1]], timeout=8)
        print(json.dumps(get_state()))
        return

    if args[0] == "--disconnect":
        if len(args) > 1:
            run_cmd(["bluetoothctl", "disconnect", args[1]], timeout=5)
        print(json.dumps(get_state()))
        return

    print(json.dumps(get_state()))

if __name__ == "__main__":
    main()
