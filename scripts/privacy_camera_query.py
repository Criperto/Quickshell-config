#!/usr/bin/env python3
"""
privacy_camera_query.py
Consulta de aplicaciones que están utilizando la cámara en tiempo real.
Cubre tanto acceso directo V4L2 (/dev/video*) como streams de PipeWire.
"""

import os
import glob
import json
import subprocess
import sys

FRIENDLY_NAMES = {
    "google-chrome": "Google Chrome",
    "chrome": "Google Chrome",
    "chromium": "Chromium",
    "firefox": "Firefox",
    "discord": "Discord",
    "vesktop": "Discord (Vesktop)",
    "webcord": "Discord (WebCord)",
    "obs": "OBS Studio",
    "obs64": "OBS Studio",
    "telegram-desktop": "Telegram",
    "telegram": "Telegram",
    "zoom": "Zoom",
    "slack": "Slack",
    "teams": "Microsoft Teams",
    "ms-teams": "Microsoft Teams",
    "snapshot": "Snapshot",
    "cheese": "Cheese",
    "kamoso": "Kamoso",
    "vlc": "VLC",
    "mpv": "mpv",
    "ffmpeg": "ffmpeg",
    "gstreamer": "GStreamer"
}

IGNORE_COMMS = {
    "wireplumber",
    "pipewire",
    "pipewire-pulse",
    "systemd-udevd",
    "udevd",
    "v4l_id"
}

def clean_app_name(raw_name):
    if not raw_name:
        return ""
    name_lower = raw_name.lower().strip()
    if name_lower in FRIENDLY_NAMES:
        return FRIENDLY_NAMES[name_lower]
    # Check if ends with .desktop or flatpak reverse DNS
    if "." in raw_name and len(raw_name.split(".")) > 2:
        parts = raw_name.split(".")
        last = parts[-1]
        if last.lower() in FRIENDLY_NAMES:
            return FRIENDLY_NAMES[last.lower()]
        return last
    return raw_name

def get_direct_v4l2_apps():
    apps = set()
    devices = glob.glob("/dev/video*")
    if not devices:
        return apps

    for dev in devices:
        try:
            res = subprocess.run(["fuser", dev], capture_output=True, text=True, timeout=1.0)
            pids = [p for p in res.stdout.split() if p.isdigit()]
            for pid in pids:
                try:
                    comm_path = f"/proc/{pid}/comm"
                    if not os.path.exists(comm_path):
                        continue
                    with open(comm_path, "r", encoding="utf-8", errors="ignore") as f:
                        comm = f.read().strip()
                    if comm in IGNORE_COMMS:
                        continue

                    # Verificar si es Flatpak
                    resolved_name = comm
                    try:
                        environ_path = f"/proc/{pid}/environ"
                        if os.path.exists(environ_path):
                            with open(environ_path, "rb") as ef:
                                for env_var in ef.read().split(b"\x00"):
                                    if env_var.startswith(b"FLATPAK_ID="):
                                        flat_id = env_var.decode("utf-8", errors="ignore").split("=", 1)[1]
                                        if flat_id:
                                            resolved_name = flat_id
                                        break
                    except Exception:
                        pass

                    app_str = clean_app_name(resolved_name)
                    if app_str:
                        apps.add(app_str)
                except Exception:
                    continue
        except Exception:
            continue
    return apps

def get_pipewire_camera_apps():
    apps = set()
    try:
        pw = subprocess.run(["pw-dump"], capture_output=True, text=True, timeout=1.5)
        if not pw.stdout:
            return apps
        data = json.loads(pw.stdout)

        # 1. Nodos origen de cámara
        cam_srcs = set()
        for n in data:
            if n.get("type") == "PipeWire:Interface:Node":
                props = n.get("info", {}).get("props", {})
                media_class = props.get("media.class", "")
                if media_class == "Video/Source":
                    cam_srcs.add(n.get("id"))

        if not cam_srcs:
            return apps

        # 2. Enlaces desde las cámaras hacia streams clientes
        stream_ids = set()
        for item in data:
            if item.get("type") == "PipeWire:Interface:Link":
                info = item.get("info", {})
                out_id = info.get("output-node-id")
                in_id = info.get("input-node-id")
                if out_id in cam_srcs:
                    stream_ids.add(in_id)

        # 3. Nombres de las apps en esos streams
        for n in data:
            if n.get("type") == "PipeWire:Interface:Node" and n.get("id") in stream_ids:
                props = n.get("info", {}).get("props", {})
                app = props.get("application.name") or props.get("node.name")
                if app:
                    app_clean = clean_app_name(app)
                    if app_clean:
                        apps.add(app_clean)
    except Exception:
        pass
    return apps

def main():
    v4l2_apps = get_direct_v4l2_apps()
    pw_apps = get_pipewire_camera_apps()
    all_apps = sorted(list(v4l2_apps | pw_apps))
    for app in all_apps:
        print(app)

if __name__ == "__main__":
    main()
