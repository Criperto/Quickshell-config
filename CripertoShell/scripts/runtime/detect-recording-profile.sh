#!/bin/bash
# detect-recording-profile.sh — Autodetección del hardware/software de grabación.
#
# Imprime líneas clave=valor (consumidas por RecordingState.qml y record-screen.sh):
#   isVm, hasWf, hasGsr, gsrUsable, vaapiDevice, wfCodecs, gsrCodecs,
#   recorderNormal, videoCodecNormal, codecNormal,
#   recorderHd, videoCodecHd, codecHd
#
# Uso: detect-recording-profile.sh [--refresh]
# Cachea el resultado en ~/.cache/quickshell/recording_profile.txt; la cache se
# invalida sola si cambia el GPU/driver, los binarios o el kernel.

CACHE_DIR="${XDG_CACHE_HOME:-$HOME/.cache}/quickshell"
CACHE_FILE="$CACHE_DIR/recording_profile.txt"
[ "$1" = "--refresh" ] && rm -f "$CACHE_FILE"

_fingerprint() {
    {
        uname -r
        for d in /sys/class/drm/card*/device/driver; do
            [ -e "$d" ] && readlink "$d"
        done
        for b in ffmpeg wf-recorder gpu-screen-recorder; do
            p=$(command -v "$b" 2>/dev/null) && stat -c '%n:%Y' "$p" 2>/dev/null
        done
    } | cksum
}

FP=$(_fingerprint)
if [ -s "$CACHE_FILE" ] && [ "$(head -n1 "$CACHE_FILE")" = "fp=$FP" ]; then
    tail -n +2 "$CACHE_FILE"
    exit 0
fi

_has() { command -v "$1" >/dev/null 2>&1; }

IS_VM=0
if _has systemd-detect-virt && systemd-detect-virt -q 2>/dev/null; then
    IS_VM=1
elif grep -qiE 'virtio|vmware|vbox|qxl|bochs|cirrus' /sys/class/drm/card*/device/driver/module/drivers/* 2>/dev/null; then
    IS_VM=1
fi
for d in /sys/class/drm/card*/device/driver; do
    case "$(readlink "$d" 2>/dev/null)" in
        *virtio*|*vmwgfx*|*qxl*|*bochs*|*cirrus*|*vboxvideo*) IS_VM=1 ;;
    esac
done

HAS_WF=0;  _has wf-recorder && HAS_WF=1
HAS_GSR=0; _has gpu-screen-recorder && HAS_GSR=1
HAS_FFMPEG=0; _has ffmpeg && HAS_FFMPEG=1

# Render node VAAPI (el primero que responda)
VAAPI_DEV=""
for d in /dev/dri/renderD*; do
    [ -e "$d" ] || continue
    if _has vainfo; then
        vainfo --display drm --device "$d" >/dev/null 2>&1 || continue
    fi
    VAAPI_DEV="$d"
    break
done

_check_codec() {
    [ "$HAS_FFMPEG" -eq 1 ] || return 1
    local codec="$1"
    case "$codec" in
        *_vaapi)
            [ -n "$VAAPI_DEV" ] || return 1
            ffmpeg -nostdin -y -f lavfi -i color=c=black:s=256x256 -frames:v 1 \
                -init_hw_device vaapi=va:"$VAAPI_DEV" -filter_hw_device va \
                -vf format=nv12,hwupload -c:v "$codec" -f null - >/dev/null 2>&1 ;;
        *_nvenc)
            ffmpeg -nostdin -y -f lavfi -i color=c=black:s=256x256 -frames:v 1 \
                -c:v "$codec" -f null - >/dev/null 2>&1 ;;
        *)
            ffmpeg -nostdin -y -f lavfi -i color=c=black:s=256x256 -frames:v 1 \
                -c:v "$codec" -f null - >/dev/null 2>&1 ;;
    esac
}

# Códecs válidos para wf-recorder
WF_LIST=()
if [ "$HAS_WF" -eq 1 ]; then
    for c in h264_vaapi hevc_vaapi av1_vaapi libx264 libx265; do
        _check_codec "$c" && WF_LIST+=("$c")
    done
fi
_in_wf() { local x; for x in "${WF_LIST[@]}"; do [ "$x" = "$1" ] && return 0; done; return 1; }

# gpu-screen-recorder: usar --info (códecs reales de hardware, sin *_software)
GSR_LIST=()
GSR_HW=0
if [ "$HAS_GSR" -eq 1 ]; then
    gsr_codecs=$(timeout 8 gpu-screen-recorder --info 2>/dev/null | awk '
        /^section=/ { sec=substr($0,9); next }
        sec=="video_codecs" && $0 !~ /_software$/ && NF { print }')
    if [ -n "$gsr_codecs" ]; then
        GSR_HW=1
        GSR_LIST=(auto)
        while IFS= read -r c; do GSR_LIST+=("$c"); done <<<"$gsr_codecs"
        case " ${GSR_LIST[*]} " in *" hevc "*) GSR_LIST+=(hevc_hdr hevc_10bit) ;; esac
        case " ${GSR_LIST[*]} " in *" av1 "*) GSR_LIST+=(av1_hdr av1_10bit) ;; esac
    fi
fi
_in_gsr() { local x; for x in "${GSR_LIST[@]}"; do [ "$x" = "$1" ] && return 0; done; return 1; }

# gpu-screen-recorder solo es usable con GPU real (no VM) y codec de hardware
GSR_USABLE=0
[ "$HAS_GSR" -eq 1 ] && [ "$GSR_HW" -eq 1 ] && [ "$IS_VM" -eq 0 ] && GSR_USABLE=1

# Mejor códec wf-recorder
WF_BEST_NORMAL="libx264"
_in_wf h264_vaapi && WF_BEST_NORMAL="h264_vaapi"
WF_BEST_HD="$WF_BEST_NORMAL"
_in_wf hevc_vaapi && WF_BEST_HD="hevc_vaapi"
if [ "${#WF_LIST[@]}" -eq 0 ]; then WF_BEST_NORMAL="libx264"; WF_BEST_HD="libx264"; fi

# Mejor códec GSR
GSR_BEST="auto"
if [ "$GSR_USABLE" -eq 1 ]; then
    if   _in_gsr hevc; then GSR_BEST="hevc"
    elif _in_gsr h264; then GSR_BEST="h264"
    fi
fi

# Recorders
if [ "$HAS_WF" -eq 1 ]; then REC_NORMAL="wf-recorder"; elif [ "$GSR_USABLE" -eq 1 ]; then REC_NORMAL="gpu-screen-recorder"; else REC_NORMAL="wf-recorder"; fi
if [ "$GSR_USABLE" -eq 1 ]; then REC_HD="gpu-screen-recorder"; else REC_HD="wf-recorder"; fi
[ "$HAS_WF" -eq 0 ] && [ "$GSR_USABLE" -eq 0 ] && { REC_NORMAL="wf-recorder"; REC_HD="wf-recorder"; }

VC_NORMAL="$WF_BEST_NORMAL"
[ "$REC_NORMAL" = "gpu-screen-recorder" ] && VC_NORMAL="$GSR_BEST"
if [ "$REC_HD" = "gpu-screen-recorder" ]; then VC_HD="$GSR_BEST"; else VC_HD="$WF_BEST_HD"; fi

# Audio
AC_NORMAL="aac"; AC_HD="libopus"
if [ "$HAS_FFMPEG" -eq 1 ]; then
    enc=$(ffmpeg -hide_banner -encoders 2>/dev/null)
    grep -qE '[[:space:]]aac[[:space:]]' <<<"$enc" || AC_NORMAL="libopus"
    grep -qE '[[:space:]]libopus[[:space:]]' <<<"$enc" || AC_HD="aac"
fi

join() { local IFS=,; echo "$*"; }

OUT=$(cat <<EOF
isVm=$IS_VM
hasWf=$HAS_WF
hasGsr=$HAS_GSR
gsrUsable=$GSR_USABLE
vaapiDevice=$VAAPI_DEV
wfCodecs=$(join "${WF_LIST[@]}")
gsrCodecs=$(join "${GSR_LIST[@]}")
recorderNormal=$REC_NORMAL
videoCodecNormal=$VC_NORMAL
codecNormal=$AC_NORMAL
recorderHd=$REC_HD
videoCodecHd=$VC_HD
codecHd=$AC_HD
EOF
)

mkdir -p "$CACHE_DIR" 2>/dev/null
{ echo "fp=$FP"; echo "$OUT"; } > "$CACHE_FILE.tmp" 2>/dev/null && mv -f "$CACHE_FILE.tmp" "$CACHE_FILE"
echo "$OUT"
