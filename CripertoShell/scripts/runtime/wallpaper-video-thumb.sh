#!/bin/bash
# wallpaper-video-thumb.sh — Genera y cachea un frame JPEG (poster) para wallpapers de video
# y opcionalmente imprime metadatos JSON vía ffprobe.
# Uso: wallpaper-video-thumb.sh <ruta_video> [--pct <0-90>] [--out <ruta_jpg>] [--width <max_w>] [--force] [--print-meta]

set -u

VIDEO_PATH=""
PCT=15
OUT_PATH=""
MAX_W=0
FORCE=0
PRINT_META=0

while [[ $# -gt 0 ]]; do
    case "$1" in
        --pct) PCT="${2:-15}"; shift 2 ;;
        --out) OUT_PATH="${2:-}"; shift 2 ;;
        --width) MAX_W="${2:-0}"; shift 2 ;;
        --force) FORCE=1; shift ;;
        --print-meta) PRINT_META=1; shift ;;
        -h|--help)
            echo "uso: $0 <ruta_video> [--pct <0-90>] [--out <ruta_jpg>] [--width <max_w>] [--force] [--print-meta]"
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
    echo "[wallpaper-video-thumb] Archivo no encontrado: ${VIDEO_PATH:-<vacío>}" >&2
    exit 1
fi

if ! command -v ffmpeg >/dev/null 2>&1; then
    echo "[wallpaper-video-thumb] ffmpeg no está instalado" >&2
    exit 1
fi

# Sanitizar rangos numéricos
if ! [[ "$PCT" =~ ^[0-9]+$ ]]; then PCT=15; fi
(( PCT < 0 )) && PCT=0
(( PCT > 90 )) && PCT=90
if ! [[ "$MAX_W" =~ ^[0-9]+$ ]]; then MAX_W=0; fi

ABS_PATH="$(realpath "$VIDEO_PATH" 2>/dev/null || printf '%s' "$VIDEO_PATH")"
CACHE_DIR="${XDG_CACHE_HOME:-$HOME/.cache}/qs-wallpaper/video_posters"
mkdir -p "$CACHE_DIR"

if [[ -z "$OUT_PATH" ]]; then
    HASH="$(printf '%s' "$ABS_PATH" | md5sum | awk '{print $1}')"
    OUT_PATH="${CACHE_DIR}/${HASH}.jpg"
fi
mkdir -p "$(dirname "$OUT_PATH")"

# Fast path: poster cacheado válido y no se pidió --force ni --print-meta
if [[ "$FORCE" -eq 0 && "$PRINT_META" -eq 0 && -s "$OUT_PATH" && "$OUT_PATH" -nt "$ABS_PATH" ]]; then
    printf '%s\n' "$OUT_PATH"
    exit 0
fi

CODEC=""
PIX_FMT=""
WIDTH=0
HEIGHT=0
FPS="0"
DURATION="0"

if command -v ffprobe >/dev/null 2>&1 && command -v jq >/dev/null 2>&1; then
    META_JSON="$(ffprobe -v error -select_streams v:0 \
        -show_entries stream=codec_name,pix_fmt,width,height,r_frame_rate \
        -show_entries format=duration \
        -of json "$ABS_PATH" 2>/dev/null || echo "{}")"
    CODEC="$(printf '%s' "$META_JSON" | jq -r '.streams[0].codec_name // ""' 2>/dev/null || echo "")"
    PIX_FMT="$(printf '%s' "$META_JSON" | jq -r '.streams[0].pix_fmt // ""' 2>/dev/null || echo "")"
    WIDTH="$(printf '%s' "$META_JSON" | jq -r '.streams[0].width // 0' 2>/dev/null || echo "0")"
    HEIGHT="$(printf '%s' "$META_JSON" | jq -r '.streams[0].height // 0' 2>/dev/null || echo "0")"
    RAW_FPS="$(printf '%s' "$META_JSON" | jq -r '.streams[0].r_frame_rate // "0/1"' 2>/dev/null || echo "0/1")"
    DURATION="$(printf '%s' "$META_JSON" | jq -r '.format.duration // "0"' 2>/dev/null || echo "0")"
    FPS="$(awk -v r="$RAW_FPS" 'BEGIN { split(r, a, "/"); n=a[1]+0; d=(a[2]+0); if (d>0) printf "%.2f", n/d; else printf "%.2f", n }')"
fi

if [[ "$FORCE" -eq 1 || ! -s "$OUT_PATH" || "$ABS_PATH" -nt "$OUT_PATH" ]]; then
    SEEK="$(awk -v d="$DURATION" -v p="$PCT" 'BEGIN { dv=d+0; pv=p+0; if (dv > 0.5 && pv > 0) printf "%.3f", dv * pv / 100.0; else printf "0" }')"
    TMP_OUT="${OUT_PATH}.tmp.$$"
    cleanup() { rm -f "$TMP_OUT" 2>/dev/null || true; }
    trap cleanup EXIT

    VF_ARGS=()
    if [[ "$MAX_W" -gt 0 ]]; then
        VF_ARGS=(-vf "scale='min(iw,${MAX_W})':-2")
    fi

    if ! ffmpeg -y -nostdin -loglevel error -ss "$SEEK" -i "$ABS_PATH" -frames:v 1 -q:v 3 "${VF_ARGS[@]}" -f image2 "$TMP_OUT" 2>/dev/null || [[ ! -s "$TMP_OUT" ]]; then
        ffmpeg -y -nostdin -loglevel error -ss 0 -i "$ABS_PATH" -frames:v 1 -q:v 3 "${VF_ARGS[@]}" -f image2 "$TMP_OUT" 2>/dev/null || true
    fi

    if [[ -s "$TMP_OUT" ]]; then
        mv -f "$TMP_OUT" "$OUT_PATH"
    else
        echo "[wallpaper-video-thumb] No se pudo extraer poster de: $ABS_PATH" >&2
        exit 1
    fi
fi

if [[ "$PRINT_META" -eq 1 ]]; then
    if command -v jq >/dev/null 2>&1; then
        jq -cn \
            --arg codec "$CODEC" \
            --arg pix_fmt "$PIX_FMT" \
            --argjson width "${WIDTH:-0}" \
            --argjson height "${HEIGHT:-0}" \
            --argjson fps "${FPS:-0}" \
            --argjson duration "${DURATION:-0}" \
            --arg poster "$OUT_PATH" \
            --arg path "$ABS_PATH" \
            '{path:$path, codec:$codec, pix_fmt:$pix_fmt, width:$width, height:$height, fps:$fps, duration:$duration, poster:$poster}'
    else
        _esc_path="${ABS_PATH//\\/\\\\}"
        _esc_path="${_esc_path//\"/\\\"}"
        _esc_poster="${OUT_PATH//\\/\\\\}"
        _esc_poster="${_esc_poster//\"/\\\"}"
        printf '{"path":"%s","poster":"%s"}\n' "$_esc_path" "$_esc_poster"
    fi
else
    printf '%s\n' "$OUT_PATH"
fi
