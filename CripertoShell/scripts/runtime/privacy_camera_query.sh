#!/usr/bin/env bash
# privacy_camera_query.sh — Consulta reactiva de aplicaciones V4L2 en cámara
#
# Detecta procesos activos sobre /dev/video* (V4L2).
# Los streams PipeWire (Video/Source) se consultan junto al resto de nodos en PrivacyState (pwQueryProc).

set -euo pipefail

(
    # Aplicaciones directas vía V4L2 (/dev/video*)
    for dev in /dev/video*; do
        [ -e "$dev" ] || continue
        if command -v fuser >/dev/null 2>&1; then
            pids=$(fuser "$dev" 2>/dev/null) || true
        else
            pids=""
            for fd in /proc/[0-9]*/fd/*; do
                [ -L "$fd" ] || continue
                target=$(readlink "$fd" 2>/dev/null) || continue
                if [ "$target" = "$dev" ]; then
                    p="${fd#/proc/}"
                    p="${p%%/*}"
                    pids="$pids $p"
                fi
            done
        fi
        for p in $pids; do
            [ -d "/proc/$p" ] || continue
            comm=$(cat "/proc/$p/comm" 2>/dev/null) || continue
            case "$comm" in
                wireplumber|pipewire|pipewire-pulse|systemd-udevd|udevd|v4l_id)
                    continue
                    ;;
            esac

            # Resolver nombre real si corre bajo Flatpak
            flat_id=$(tr '\0' '\n' < "/proc/$p/environ" 2>/dev/null | grep -m1 '^FLATPAK_ID=' | cut -d= -f2 || true)
            app_raw="${flat_id:-$comm}"

            case "$app_raw" in
                google-chrome|chrome)        echo "Google Chrome" ;;
                chromium)                    echo "Chromium" ;;
                firefox)                     echo "Firefox" ;;
                discord)                     echo "Discord" ;;
                vesktop)                     echo "Discord (Vesktop)" ;;
                webcord)                     echo "Discord (WebCord)" ;;
                obs|obs64)                   echo "OBS Studio" ;;
                telegram-desktop|telegram)   echo "Telegram" ;;
                zoom)                        echo "Zoom" ;;
                slack)                       echo "Slack" ;;
                teams|ms-teams)              echo "Microsoft Teams" ;;
                snapshot)                    echo "Snapshot" ;;
                cheese)                      echo "Cheese" ;;
                kamoso)                      echo "Kamoso" ;;
                vlc)                         echo "VLC" ;;
                mpv)                         echo "mpv" ;;
                ffmpeg)                      echo "ffmpeg" ;;
                *)                           echo "$app_raw" ;;
            esac
        done
    done
) | sort -u
