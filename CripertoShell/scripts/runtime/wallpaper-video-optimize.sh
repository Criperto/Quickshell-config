#!/bin/bash
# wallpaper-video-optimize.sh — Transcodificación opcional en caché a H.264 (yuv420p, sin audio)
# compatible con decodificación por hardware VA-API.
# Uso: wallpaper-video-optimize.sh <ruta_video> [--max-height <0|720|1080|1440|2160>] [--max-fps <0|24|30|60>] [--force]

set -u

VIDEO_PATH=""
MAX_H=0
MAX_FPS=0
FORCE=0

while [[ $# -gt 0 ]]; do
    case "$1" in
        --max-height) MAX_H="${2:-0}"; shift 2 ;;
        --max-fps) MAX_FPS="${2:-0}"; shift 2 ;;
        --force) FORCE=1; shift ;;
        -h|--help)
            echo "uso: $0 <ruta_video> [--max-height <0|720|1080|1440|2160>] [--max-fps <0|24|30|60>] [--force]"
            exit 0
            ;;
        *)
            if [[ -z "$VIDEO_PATH" ]]; then
                VIDEO_PATH="$1"
            fi
            shift
            ;;
    esac
done

if [[ -z "$VIDEO_PATH" || ! -f "$VIDEO_PATH" ]]; then
    echo "[wallpaper-video-optimize] Archivo no encontrado: ${VIDEO_PATH:-<vacío>}" >&2
    exit 1
fi

if ! command -v ffmpeg >/dev/null 2>&1 || ! command -v ffprobe >/dev/null 2>&1 || ! command -v jq >/dev/null 2>&1; then
    echo "[wallpaper-video-optimize] Requiere ffmpeg, ffprobe y jq" >&2
    exit 1
fi

if ! [[ "$MAX_H" =~ ^[0-9]+$ ]]; then MAX_H=0; fi
if ! [[ "$MAX_FPS" =~ ^[0-9]+$ ]]; then MAX_FPS=0; fi

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
QS_HELPER="$SCRIPT_DIR/../../bin/qs-helper"
[[ -x "$QS_HELPER" ]] || QS_HELPER="$(command -v qs-helper 2>/dev/null || echo "")"

USER_TAG="${USER:-$(id -un 2>/dev/null || echo user)}"
if [[ -n "${XDG_RUNTIME_DIR:-}" && -d "${XDG_RUNTIME_DIR:-}" ]]; then
    LOCK_FILE="$XDG_RUNTIME_DIR/qs_wallpaper_opt.lock"
    PID_FILE="$XDG_RUNTIME_DIR/qs_wallpaper_opt.pid"
else
    LOCK_FILE="/dev/shm/qs_wallpaper_opt_${USER_TAG}.lock"
    PID_FILE="/dev/shm/qs_wallpaper_opt_${USER_TAG}.pid"
fi

USE_FLOCK=0
if command -v flock >/dev/null 2>&1; then
    USE_FLOCK=1
    exec 9>"$LOCK_FILE"
    if ! flock -n 9; then
        echo "[wallpaper-video-optimize] Omitido: ya hay una optimización en curso" >&2
        exit 2
    fi
else
    if [[ -f "$PID_FILE" ]]; then
        OLD_PID="$(cat "$PID_FILE" 2>/dev/null || echo "")"
        if [[ -n "$OLD_PID" && "$OLD_PID" != "$$" && -r "/proc/$OLD_PID/cmdline" ]]; then
            if tr '\0' ' ' < "/proc/$OLD_PID/cmdline" 2>/dev/null | grep -q "wallpaper-video-optimize"; then
                pkill -P "$OLD_PID" 2>/dev/null || true
                kill -TERM "$OLD_PID" 2>/dev/null || true
            fi
        fi
    fi
    echo "$$" > "$PID_FILE"
fi

TMP_OUT=""
TMP_MAP=""
TMP_SRC=""
cleanup() {
    if [[ -n "$TMP_OUT" ]]; then
        rm -f "$TMP_OUT" 2>/dev/null || true
    fi
    if [[ -n "$TMP_MAP" ]]; then
        rm -f "$TMP_MAP" 2>/dev/null || true
    fi
    if [[ -n "$TMP_SRC" ]]; then
        rm -f "$TMP_SRC" 2>/dev/null || true
    fi
    if [[ "$USE_FLOCK" -eq 0 && -f "$PID_FILE" && "$(cat "$PID_FILE" 2>/dev/null)" == "$$" ]]; then
        rm -f "$PID_FILE" 2>/dev/null || true
    fi
}
trap cleanup EXIT

ABS_PATH="$(realpath "$VIDEO_PATH" 2>/dev/null || printf '%s' "$VIDEO_PATH")"
HASH="$(printf '%s' "$ABS_PATH" | md5sum | awk '{print $1}')"
CACHE_ROOT="${XDG_CACHE_HOME:-$HOME/.cache}/qs-wallpaper"
OPT_DIR="${CACHE_ROOT}/video_optimized"
MAP_DIR="${CACHE_ROOT}/video_optimized_map"
mkdir -p "$OPT_DIR" "$MAP_DIR"

MAP_FILE="${MAP_DIR}/${HASH}"
MAP_SRC_FILE="${MAP_FILE}.src"
MAX_OPT_BYTES=1073741824 # 1 GiB
MAX_CACHE_BYTES=4294967296 # 4 GiB

_write_map_atomic() {
    local out_target="$1"
    TMP_SRC="${MAP_SRC_FILE}.tmp.$$"
    printf '%s\n' "$ABS_PATH" > "$TMP_SRC" && mv -f "$TMP_SRC" "$MAP_SRC_FILE"
    TMP_SRC=""
    TMP_MAP="${MAP_FILE}.tmp.$$"
    printf '%s\n' "$out_target" > "$TMP_MAP" && mv -f "$TMP_MAP" "$MAP_FILE"
    TMP_MAP=""
}

SRC_BYTES="$(stat -c '%s' "$ABS_PATH" 2>/dev/null || echo 0)"
if [[ "$SRC_BYTES" =~ ^[0-9]+$ && "$SRC_BYTES" -gt "$MAX_OPT_BYTES" ]]; then
    rm -f "$MAP_FILE" "$MAP_SRC_FILE" 2>/dev/null || true
    echo "[wallpaper-video-optimize] Omitido: el video supera el máximo de 1 GiB (${SRC_BYTES} bytes)" >&2
    exit 2
fi

META_JSON="$(ffprobe -v error -select_streams v:0 \
    -show_entries stream=codec_name,pix_fmt,height,r_frame_rate \
    -of json "$ABS_PATH" 2>/dev/null || echo "{}")"
CODEC="$(printf '%s' "$META_JSON" | jq -r '.streams[0].codec_name // ""' 2>/dev/null || echo "")"
PIX_FMT="$(printf '%s' "$META_JSON" | jq -r '.streams[0].pix_fmt // ""' 2>/dev/null || echo "")"
HEIGHT="$(printf '%s' "$META_JSON" | jq -r '.streams[0].height // 0' 2>/dev/null || echo "0")"
RAW_FPS="$(printf '%s' "$META_JSON" | jq -r '.streams[0].r_frame_rate // "0/1"' 2>/dev/null || echo "0/1")"
FPS="$(awk -v r="$RAW_FPS" 'BEGIN { split(r, a, "/"); n=a[1]+0; d=(a[2]+0); if (d>0) printf "%.2f", n/d; else printf "%.2f", n }')"

NEEDS_OPT=0
SCALE_FILTER=""
FPS_FILTER=""

if [[ "$FORCE" -eq 1 ]]; then
    NEEDS_OPT=1
fi
if [[ "$CODEC" != "h264" && "$CODEC" != "hevc" ]]; then
    NEEDS_OPT=1
fi
if [[ "$PIX_FMT" != "yuv420p" && "$PIX_FMT" != "nv12" ]]; then
    NEEDS_OPT=1
fi
if [[ "$MAX_H" -gt 0 && "$HEIGHT" -gt "$MAX_H" ]]; then
    NEEDS_OPT=1
    SCALE_FILTER="scale=-2:${MAX_H}"
fi
if [[ "$MAX_FPS" -gt 0 ]]; then
    OVER_FPS="$(awk -v f="$FPS" -v m="$MAX_FPS" 'BEGIN { print ((f+0) > (m+0.5)) ? 1 : 0 }')"
    if [[ "$OVER_FPS" -eq 1 ]]; then
        NEEDS_OPT=1
        FPS_FILTER="fps=${MAX_FPS}"
    fi
fi

if [[ "$NEEDS_OPT" -eq 0 ]]; then
    rm -f "$MAP_FILE" "$MAP_SRC_FILE" 2>/dev/null || true
    printf '%s\n' "$ABS_PATH"
    exit 0
fi

OUT_PATH="${OPT_DIR}/${HASH}_h${MAX_H}_f${MAX_FPS}.mp4"
if [[ "$FORCE" -eq 0 && -s "$OUT_PATH" && "$OUT_PATH" -nt "$ABS_PATH" ]]; then
    _write_map_atomic "$OUT_PATH"
    printf '%s\n' "$OUT_PATH"
    exit 0
fi

VF_CHAIN=""
if [[ -n "$SCALE_FILTER" && -n "$FPS_FILTER" ]]; then
    VF_CHAIN="${SCALE_FILTER},${FPS_FILTER}"
elif [[ -n "$SCALE_FILTER" ]]; then
    VF_CHAIN="$SCALE_FILTER"
elif [[ -n "$FPS_FILTER" ]]; then
    VF_CHAIN="$FPS_FILTER"
fi

VF_ARGS=()
if [[ -n "$VF_CHAIN" ]]; then
    VF_ARGS=(-vf "$VF_CHAIN")
fi

AVAIL_BYTES="$(df -PB1 "$OPT_DIR" 2>/dev/null | awk 'NR==2 {print $4}')"
MIN_FREE_BYTES=$((SRC_BYTES + 268435456))
if [[ "$AVAIL_BYTES" =~ ^[0-9]+$ && "$AVAIL_BYTES" -lt "$MIN_FREE_BYTES" ]]; then
    echo "[wallpaper-video-optimize] Omitido: espacio insuficiente en caché (${AVAIL_BYTES} bytes libres)" >&2
    exit 2
fi

TMP_OUT="${OUT_PATH}.tmp.$$.mp4"
nice -n 19 ffmpeg -y -nostdin -loglevel error \
    -i "$ABS_PATH" \
    -an \
    -c:v libx264 -preset veryfast -crf 20 \
    -pix_fmt yuv420p \
    -movflags +faststart \
    "${VF_ARGS[@]}" \
    "$TMP_OUT" 9>&-

if [[ -s "$TMP_OUT" ]]; then
    OUT_BYTES="$(stat -c '%s' "$TMP_OUT" 2>/dev/null || echo 0)"
    if [[ "$OUT_BYTES" =~ ^[0-9]+$ && "$OUT_BYTES" -gt "$MAX_OPT_BYTES" ]]; then
        rm -f "$TMP_OUT" 2>/dev/null || true
        TMP_OUT=""
        echo "[wallpaper-video-optimize] Omitido: la salida optimizada superó 1 GiB (${OUT_BYTES} bytes)" >&2
        exit 2
    fi
    mv -f "$TMP_OUT" "$OUT_PATH"
    TMP_OUT=""
    _write_map_atomic "$OUT_PATH"
    if [[ -n "$QS_HELPER" && -x "$QS_HELPER" ]]; then
        "$QS_HELPER" video-prune --cache-dir "$CACHE_ROOT" --max-bytes "$MAX_CACHE_BYTES" 9>&- >/dev/null 2>&1 || true
    fi
    printf '%s\n' "$OUT_PATH"
    exit 0
fi

echo "[wallpaper-video-optimize] Falló la transcodificación de $ABS_PATH" >&2
exit 1
