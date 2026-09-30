#!/usr/bin/env bash
# ─────────────────────────────────────────────────────────────────────────────
# privacy_camera_query.sh — Consulta reactiva de aplicaciones en cámara
#
# Detecta procesos activos sobre /dev/video* (V4L2) y streams de PipeWire.
# ─────────────────────────────────────────────────────────────────────────────

set -euo pipefail

(
    # 1. Aplicaciones directas vía V4L2 (/dev/video*)
    for dev in /dev/video*; do
        [ -e "$dev" ] || continue
        pids=$(fuser "$dev" 2>/dev/null) || true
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

    # 2. Streams de cámara en PipeWire (Video/Source -> Stream/Input/Video)
    pw-dump 2>/dev/null | jq -r '
      . as $data |
      ($data | map(select((.type // "" | contains("Node")) and (.info.props["media.class"]? == "Video/Source"))) | map(.id)) as $cam_srcs |
      if ($cam_srcs | length) > 0 then
        ($data | map(select((.type // "" | contains("Link")) and (.info["output-node-id"]? as $out | $cam_srcs | contains([$out]))) | .info["input-node-id"]?)) as $cam_links |
        ($data | map(select((.type // "" | contains("Node")) and (.id as $id | $cam_links | contains([$id]))) | (.info.props["application.name"]? // .info.props["node.name"]?)) | unique)[]?
      else
        empty
      end
    ' 2>/dev/null
) | sort -u
