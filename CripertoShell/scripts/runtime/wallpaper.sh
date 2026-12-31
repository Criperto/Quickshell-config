#!/bin/bash
# uso: ./wallpaper.sh [-m <monitor>|--all|--theme-only] [--mode dark|light] [--scheme <scheme>] [-q] /ruta/archivo

MODE=""
SCHEME="smart"
SCHEME_SET=0
QUIET=0
TARGET_MON=""
TARGET_ALL=0
THEME_ONLY=0
SYNC_MASK=0
ARGS=()
while [[ $# -gt 0 ]]; do
    case "$1" in
        -b|--backend) shift 2 ;; # legado pywal, ignorado (matugen nativo)
        --cols16) shift 2 ;;     # legado pywal, ignorado
        --mode) MODE="$2"; shift 2 ;;
        --scheme) SCHEME="$2"; SCHEME_SET=1; shift 2 ;;
        -m|--monitor) TARGET_MON="$2"; shift 2 ;;
        --all) TARGET_ALL=1; shift ;;
        --theme-only|--colors-only) THEME_ONLY=1; shift ;;
        --sync-mask) SYNC_MASK=1; shift ;;
        -q|--quiet) QUIET=1; shift ;;
        -h|--help)
            echo "uso: $0 [-m <monitor>|--all|--theme-only] [--mode dark|light] [--scheme <scheme>] [-q] /ruta/archivo"
            echo "  -m, --monitor <mon>         Aplica el wallpaper solo al monitor especificado (ej. HDMI-A-1)"
            echo "  --all                       Aplica el wallpaper a todas las pantallas conectadas"
            echo "  --theme-only, --colors-only Solo genera la paleta con matugen, sin cambiar el fondo en pantalla"
            echo "  --mode <dark|light>         Fuerza modo oscuro o claro (si se omite, lee lightMode de theme.conf)"
            echo "  --scheme <scheme>           Esquema Material You (default: smart)"
            echo "  --sync-mask                 Espera a que rembg genere la máscara antes de salir (bloqueante)"
            echo "  -q                          Silencioso"
            exit 0
            ;;
        *) ARGS+=("$1"); shift ;;
    esac
done
set -- "${ARGS[@]}"

if [ -z "${1:-}" ]; then
    echo "Ingrese una ruta valida a un archivo."
    exit 1
fi

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SHELL_ROOT="$(cd "$SCRIPT_DIR/../.." && pwd)"
QS_HELPER="$SHELL_ROOT/bin/qs-helper"
_MONITORS_JSON=""
_get_monitors_json() {
    if [[ -z "$_MONITORS_JSON" ]] && command -v hyprctl >/dev/null 2>&1; then
        _MONITORS_JSON=$(hyprctl monitors -j 2>/dev/null || echo "[]")
    fi
    printf '%s' "${_MONITORS_JSON:-[]}"
}
[[ -x "$QS_HELPER" ]] || QS_HELPER="$(command -v qs-helper 2>/dev/null || echo "")"
if [[ -z "$QS_HELPER" || ! -x "$QS_HELPER" ]]; then
    echo "[wallpaper.sh] Error: qs-helper no encontrado/ejecutable" >&2
    exit 1
fi

# Cancelar ejecuciones previas de wallpaper.sh y rembg_runner.py
USER_TAG="${USER:-$(id -un 2>/dev/null || echo user)}"
if [[ -n "${XDG_RUNTIME_DIR:-}" && -d "${XDG_RUNTIME_DIR:-}" ]]; then
    PID_FILE="$XDG_RUNTIME_DIR/qs_wallpaper.pid"
    REMBG_PID_FILE="$XDG_RUNTIME_DIR/qs_rembg.pid"
    WAL_FRAME_TMP="$XDG_RUNTIME_DIR/qs_wal_frame.png"
else
    PID_FILE="/dev/shm/qs_wallpaper_${USER_TAG}.pid"
    REMBG_PID_FILE="/dev/shm/qs_rembg_${USER_TAG}.pid"
    WAL_FRAME_TMP="/dev/shm/qs_wal_frame_${USER_TAG}.png"
fi
if [[ -f "$PID_FILE" ]]; then
    OLD_PID=$(cat "$PID_FILE" 2>/dev/null)
    if [[ -n "$OLD_PID" && "$OLD_PID" != "$$" && -e "/proc/$OLD_PID" ]]; then
        pkill -P "$OLD_PID" 2>/dev/null || true
        kill -TERM "$OLD_PID" 2>/dev/null || true
    fi
fi
if [[ -f "$REMBG_PID_FILE" ]]; then
    OLD_REMBG=$(cat "$REMBG_PID_FILE" 2>/dev/null)
    if [[ -n "$OLD_REMBG" && -e "/proc/$OLD_REMBG" ]]; then
        pkill -P "$OLD_REMBG" 2>/dev/null || true
        kill -TERM "$OLD_REMBG" 2>/dev/null || true
        rm -f "$REMBG_PID_FILE" 2>/dev/null || true
    fi
fi
echo "$$" > "$PID_FILE"
cleanup_pid() {
    if [[ -f "$PID_FILE" ]] && [[ "$(cat "$PID_FILE" 2>/dev/null)" == "$$" ]]; then
        rm -f "$PID_FILE" 2>/dev/null || true
    fi
}
trap cleanup_pid EXIT

# Si no se especificó monitor ni --all, intentar detectar el monitor enfocado en Hyprland
if [[ -z "$TARGET_MON" && "$TARGET_ALL" -eq 0 ]] && command -v hyprctl >/dev/null 2>&1; then
    FOCUSED_MON=$(_get_monitors_json | jq -r '.[] | select(.focused == true) | .name' 2>/dev/null || echo "")
    if [[ -n "$FOCUSED_MON" ]]; then
        TARGET_MON="$FOCUSED_MON"
    fi
fi

# Progreso
C_RST=$'\033[0m'
C_DIM=$'\033[2m'
C_BLU=$'\033[1;34m'
C_GRN=$'\033[1;32m'

step() {
    [[ "$QUIET" -eq 1 ]] && return
    local pct="$1"; shift
    printf "${C_BLU}[%3d%%]${C_RST} %s\n" "$pct" "$*"
}
info() {
    [[ "$QUIET" -eq 1 ]] && return
    printf "       ${C_DIM}%s${C_RST}\n" "$*"
}
done_msg() {
    [[ "$QUIET" -eq 1 ]] && return
    printf "${C_GRN}[100%%]${C_RST} %s\n" "$*"
}

# Setup
step 5 "Validando entrada"
if [[ -z "${1:-}" || ! -f "$1" ]]; then
    echo "ERROR: Archivo no encontrado: ${1:-<vacío>}" >&2
    exit 1
fi
ABS_WALL_PATH=$(realpath "$1" 2>/dev/null || echo "$1")
CACHE_DIR="${XDG_CACHE_HOME:-$HOME/.cache}/qs-wallpaper"
mkdir -p "$CACHE_DIR/thumbs" "$CACHE_DIR/video_posters"
info "archivo: $ABS_WALL_PATH"

# Leer ajustes de video antes de extraer poster / decidir máscara
VIDEO_POSTER_PCT=15
VIDEO_OPT_MODE="off"
VIDEO_MAX_H=0
VIDEO_MAX_FPS=0
WALL_CONF="${XDG_CONFIG_HOME:-$HOME/.config}/cripertoshell/wallpaper.conf"
if [[ -f "$WALL_CONF" ]]; then
    while IFS=$'\t' read -r _k _v; do
        case "$_k" in
            videoPosterPercent) [[ "$_v" =~ ^[0-9]+$ ]] && VIDEO_POSTER_PCT="$_v" ;;
            videoOptimizeMode)  [[ -n "$_v" ]] && VIDEO_OPT_MODE="$_v" ;;
            videoMaxHeight)     [[ "$_v" =~ ^[0-9]+$ ]] && VIDEO_MAX_H="$_v" ;;
            videoMaxFps)        [[ "$_v" =~ ^[0-9]+$ ]] && VIDEO_MAX_FPS="$_v" ;;
        esac
    done < <("$QS_HELPER" conf-read --file "$WALL_CONF" --keys videoPosterPercent,videoOptimizeMode,videoMaxHeight,videoMaxFps 2>/dev/null || true)
fi

step 10 "Detectando tipo MIME"
MIME=$(file --mime-type -b "$ABS_WALL_PATH")
EXT_LOWER=$(echo "${ABS_WALL_PATH##*.}" | tr '[:upper:]' '[:lower:]')
IS_VIDEO=0
POSTER_PATH=""
case "$EXT_LOWER" in
    mp4|webm|mkv|mov|m4v|avi) IS_VIDEO=1 ;;
esac
if [[ "$MIME" == video/* ]]; then
    IS_VIDEO=1
fi
info "mime: $MIME (is_video=$IS_VIDEO)"

# Frame extraction (GIF o Video)
if [[ "$IS_VIDEO" -eq 1 ]]; then
    step 20 "Extrayendo frame de portada del video (${VIDEO_POSTER_PCT}%)"
    THUMB_SCRIPT="$SCRIPT_DIR/wallpaper-video-thumb.sh"
    THUMB_ARGS=("$ABS_WALL_PATH" --pct "$VIDEO_POSTER_PCT")
    [[ "${FORCE_REGEN_POSTER:-}" == "true" ]] && THUMB_ARGS+=(--force)
    if [[ -x "$THUMB_SCRIPT" ]]; then
        POSTER_PATH=$("$THUMB_SCRIPT" "${THUMB_ARGS[@]}" 2>/dev/null || echo "")
    elif command -v ffmpeg >/dev/null 2>&1; then
        ffmpeg -y -nostdin -i "$ABS_WALL_PATH" -frames:v 1 -q:v 3 "$WAL_FRAME_TMP" -loglevel quiet
        POSTER_PATH="$WAL_FRAME_TMP"
    fi
    if [[ -n "$POSTER_PATH" && -f "$POSTER_PATH" ]]; then
        WAL_SRC="$POSTER_PATH"
    else
        echo "[wallpaper.sh] Advertencia: no se pudo extraer poster de video" >&2
        WAL_SRC="$ABS_WALL_PATH"
    fi
elif [[ "$MIME" == "image/gif" ]]; then
    if command -v ffmpeg >/dev/null 2>&1; then
        step 20 "Extrayendo frame de GIF"
        ffmpeg -y -i "$ABS_WALL_PATH" -vframes 1 "$WAL_FRAME_TMP" -loglevel quiet
        WAL_SRC="$WAL_FRAME_TMP"
    else
        echo "WARN: ffmpeg no instalado, usando GIF directamente" >&2
        WAL_SRC="$ABS_WALL_PATH"
    fi
else
    WAL_SRC="$ABS_WALL_PATH"
fi

# Check Theme Config
USE_WALLPAPER_COLOR="true"
THEME_SRC="primary"
THEME_LIGHT="false"
THEME_CONF="${XDG_CONFIG_HOME:-$HOME/.config}/cripertoshell/theme.conf"
if [[ -f "$THEME_CONF" ]]; then
    while IFS=$'\t' read -r _k _v; do
        case "$_k" in
            useWallpaperColor)    [[ "$_v" == "false" ]] && USE_WALLPAPER_COLOR="false" ;;
            wallpaperColorSource) [[ -n "$_v" ]] && THEME_SRC="$_v" ;;
            lightMode)            [[ "$_v" == "true" ]] && THEME_LIGHT="true" ;;
            matugenScheme)        [[ "$SCHEME_SET" -eq 0 && -n "$_v" ]] && SCHEME="$_v" ;;
        esac
    done < <("$QS_HELPER" conf-read --file "$THEME_CONF" --keys useWallpaperColor,wallpaperColorSource,lightMode,matugenScheme 2>/dev/null || true)
fi

if [[ -z "$MODE" ]]; then
    if [[ "$THEME_LIGHT" == "true" ]]; then
        MODE="light"
    else
        MODE="dark"
    fi
fi

# Si ThemeConfig forzó la regeneración (ej. al alternar useWallpaperColor=true
# antes de que termine el debounce de escritura de theme.conf), respetar el override.
if [ "${FORCE_WALLPAPER_COLOR:-}" = "true" ]; then
    USE_WALLPAPER_COLOR="true"
fi

# Decidir si este monitor debe generar la paleta
SHOULD_GENERATE_PALETTE=1
if [ "${FORCE_WALLPAPER_COLOR:-}" != "true" ] && [ -n "$TARGET_MON" ]; then
    if [ "$THEME_SRC" = "primary" ]; then
        PRIMARY_MON=$(_get_monitors_json | jq -r '.[0].name' 2>/dev/null || echo "")
        if [[ -n "$PRIMARY_MON" && "$TARGET_MON" != "$PRIMARY_MON" ]]; then
            SHOULD_GENERATE_PALETTE=0
            info "Monitor $TARGET_MON no es la fuente de color ($THEME_SRC); omitiendo matugen"
        fi
    elif [ "$THEME_SRC" = "focused" ]; then
        FOCUSED_MON=$(_get_monitors_json | jq -r '.[] | select(.focused == true) | .name' 2>/dev/null || echo "")
        if [[ -n "$FOCUSED_MON" && "$TARGET_MON" != "$FOCUSED_MON" ]]; then
            SHOULD_GENERATE_PALETTE=0
            info "Monitor $TARGET_MON no es el enfocado; omitiendo matugen"
        fi
    else
        if [ "$TARGET_MON" != "$THEME_SRC" ]; then
            SHOULD_GENERATE_PALETTE=0
            info "Monitor $TARGET_MON no coincide con la fuente configurada ($THEME_SRC); omitiendo matugen"
        fi
    fi
fi

# Matugen palette + templates
PALETTE_UPDATED=0
if [ "$USE_WALLPAPER_COLOR" = "true" ] && [ "$SHOULD_GENERATE_PALETTE" = "1" ]; then
    step 45 "Generando paleta con matugen (mode=$MODE, scheme=$SCHEME)"
    if "$QS_HELPER" theme image "$WAL_SRC" --mode "$MODE" --scheme "$SCHEME" >/dev/null; then
        PALETTE_UPDATED=1
    else
        echo "[wallpaper.sh] Advertencia: qs-helper theme image falló" >&2
    fi
    info "color1: $(sed -n '2p' "${XDG_CACHE_HOME:-$HOME/.cache}/wal/colors" 2>/dev/null || echo "")"
else
    step 45 "Omitiendo generación de paleta (tema fijo o monitor no seleccionado como fuente)"
fi

if [[ "$THEME_ONLY" -eq 0 ]]; then
    # Persist state
    step 55 "Guardando estado en cache"

    # Detección de transparencia / canal alfa nativa en Rust (cero magick; omitir en video)
    HAS_ALPHA=0
    if [[ "$IS_VIDEO" -eq 0 ]]; then
        MIME_LOWER=$(echo "$MIME" | tr '[:upper:]' '[:lower:]')
        if [[ "$MIME_LOWER" == *"png"* || "$MIME_LOWER" == *"webp"* || "$MIME_LOWER" == *"gif"* ]]; then
            HAS_ALPHA=$("$QS_HELPER" has-alpha "$WAL_SRC" 2>/dev/null || echo "0")
        fi
    fi

    _write_cache_atomic() {
        local target="$1" val="$2"
        local tmp="${target}.tmp.$$"
        printf '%s\n' "$val" > "$tmp" && mv -f "$tmp" "$target"
    }

    MON_LIST=""
    if [[ -n "$TARGET_MON" ]]; then
        info "Guardando wallpaper para monitor: $TARGET_MON"
        _write_cache_atomic "$CACHE_DIR/current_$TARGET_MON" "$ABS_WALL_PATH"
        _write_cache_atomic "$CACHE_DIR/has_alpha_$TARGET_MON" "$HAS_ALPHA"
        FOCUSED_MON=$(_get_monitors_json | jq -r '.[] | select(.focused) | .name' 2>/dev/null || echo "")
        if [[ "$TARGET_MON" == "$FOCUSED_MON" || ! -f "$CACHE_DIR/current" || -z "$FOCUSED_MON" ]]; then
            _write_cache_atomic "$CACHE_DIR/current" "$ABS_WALL_PATH"
            _write_cache_atomic "$CACHE_DIR/has_alpha" "$HAS_ALPHA"
        fi
    else
        info "Guardando wallpaper global para todos los monitores"
        _write_cache_atomic "$CACHE_DIR/current" "$ABS_WALL_PATH"
        _write_cache_atomic "$CACHE_DIR/has_alpha" "$HAS_ALPHA"
        if command -v hyprctl >/dev/null 2>&1; then
            MON_LIST=$(_get_monitors_json | jq -r '.[].name' 2>/dev/null || echo "")
            for m in $MON_LIST; do
                [[ -n "$m" ]] && _write_cache_atomic "$CACHE_DIR/current_$m" "$ABS_WALL_PATH"
                [[ -n "$m" ]] && _write_cache_atomic "$CACHE_DIR/has_alpha_$m" "$HAS_ALPHA"
            done
        fi
    fi

    # Respaldo persistente deduplicado en ~/.local/share/cripertoshell/wallpapers/ (máx 1 GiB total).
    # Para videos guarda únicamente un frame PNG de fallback (nunca el video completo).
    VAULT_DIR="${XDG_DATA_HOME:-$HOME/.local/share}/cripertoshell/wallpapers"
    VAULT_SRC="$ABS_WALL_PATH"
    VAULT_TMP_PNG=""
    VAULT_ARGS=(wallpaper-vault save --vault-dir "$VAULT_DIR" --original "$ABS_WALL_PATH" --max-bytes 1073741824)
    if [[ "$IS_VIDEO" -eq 1 ]]; then
        VAULT_TMP_PNG="${WAL_FRAME_TMP%.png}_vault_$$.png"
        if command -v ffmpeg >/dev/null 2>&1; then
            if [[ -n "$POSTER_PATH" && -f "$POSTER_PATH" ]]; then
                ffmpeg -y -nostdin -loglevel error -i "$POSTER_PATH" -frames:v 1 "$VAULT_TMP_PNG" 2>/dev/null || true
            else
                ffmpeg -y -nostdin -loglevel error -ss 0 -i "$ABS_WALL_PATH" -frames:v 1 "$VAULT_TMP_PNG" 2>/dev/null || true
            fi
        fi
        if [[ -s "$VAULT_TMP_PNG" ]]; then
            VAULT_SRC="$VAULT_TMP_PNG"
            VAULT_ARGS+=(--is-video)
        else
            VAULT_SRC=""
        fi
    fi
    if [[ -n "$VAULT_SRC" && -f "$VAULT_SRC" ]]; then
        VAULT_ARGS+=(--file "$VAULT_SRC")
        if [[ -n "$TARGET_MON" ]]; then
            VAULT_ARGS+=(--monitor "$TARGET_MON")
            [[ "$TARGET_MON" == "${FOCUSED_MON:-}" ]] && VAULT_ARGS+=(--set-global)
        else
            VAULT_ARGS+=(--set-global)
            if [[ -n "$MON_LIST" ]]; then
                VAULT_MONS_CSV="$(printf '%s' "$MON_LIST" | tr ' \n' ',')"
                VAULT_ARGS+=(--monitors "$VAULT_MONS_CSV")
            fi
        fi
        "$QS_HELPER" "${VAULT_ARGS[@]}" >/dev/null 2>&1 || true
    fi
    [[ -n "$VAULT_TMP_PNG" ]] && rm -f "$VAULT_TMP_PNG" 2>/dev/null || true

    # Optimización opcional en segundo plano para videos (H.264 VA-API friendly, sin audio)
    if [[ "$IS_VIDEO" -eq 1 && "$VIDEO_OPT_MODE" == "auto_hw" ]]; then
        OPT_SCRIPT="$SCRIPT_DIR/wallpaper-video-optimize.sh"
        if [[ -x "$OPT_SCRIPT" ]]; then
            info "Verificando/optimizando video en segundo plano (maxH=$VIDEO_MAX_H, maxFps=$VIDEO_MAX_FPS)..."
            "$OPT_SCRIPT" "$ABS_WALL_PATH" --max-height "$VIDEO_MAX_H" --max-fps "$VIDEO_MAX_FPS" >/dev/null 2>&1 &
        fi
    fi

    # Generar y asociar máscara de recorte de fondo por monitor
    step 60 "Generando / verificando máscara de recorte de profundidad (rembg)"
    REMBG_SCRIPT="$SHELL_ROOT/scripts/rembg/rembg_runner.py"
    ABS_MASK_PATH=""
    REMBG_SRC="$ABS_WALL_PATH"
    SKIP_REMBG=0
    if [[ "$IS_VIDEO" -eq 1 ]]; then
        SKIP_REMBG=1
        info "Wallpaper de video: omitiendo rembg y limpiando máscara solo del monitor afectado"
        if [[ -n "$TARGET_MON" ]]; then
            _write_cache_atomic "$CACHE_DIR/current_mask_$TARGET_MON" ""
            FOCUSED_MON=$(_get_monitors_json | jq -r '.[] | select(.focused) | .name' 2>/dev/null || echo "")
            if [[ "$TARGET_MON" == "$FOCUSED_MON" ]]; then
                _write_cache_atomic "$CACHE_DIR/current_mask" ""
            fi
        else
            _write_cache_atomic "$CACHE_DIR/current_mask" ""
            if [[ -n "$MON_LIST" ]]; then
                for m in $MON_LIST; do
                    [[ -n "$m" ]] && _write_cache_atomic "$CACHE_DIR/current_mask_$m" ""
                done
            fi
        fi
    fi
    if [[ "$SKIP_REMBG" -eq 0 && -f "$REMBG_SCRIPT" && ! -f "$CACHE_DIR/rembg.disabled" ]]; then
        REMBG_MODEL=""
        REMBG_CHOKE="1.5"
        ACTIVE_PRESET="${XDG_CONFIG_HOME:-$HOME/.config}/cripertoshell/presets/lockscreens/active.json"
        [[ -f "$ACTIVE_PRESET" ]] || ACTIVE_PRESET="$SHELL_ROOT/modules/lockscreen/presets/default.json"
        MASK_INDEX="$CACHE_DIR/masks/index.json"

        if [[ -f "$MASK_INDEX" ]] && command -v jq >/dev/null 2>&1; then
            _wm=$(jq -r --arg wp "$REMBG_SRC" '(.wallpaperModels // {})[$wp] // empty' "$MASK_INDEX" 2>/dev/null || echo "")
            if [[ -n "$_wm" ]]; then
                REMBG_MODEL="$_wm"
            else
                _cm=$(jq -r --arg wp "$REMBG_SRC" '(.cache // {}) | keys[] | select(startswith($wp + ":")) | split(":")[1]' "$MASK_INDEX" 2>/dev/null | head -n1 || echo "")
                [[ -n "$_cm" ]] && REMBG_MODEL="$_cm"
            fi
        fi

        if [[ -z "$REMBG_MODEL" ]]; then
            _lower_path=$(echo "$REMBG_SRC" | tr '[:upper:]' '[:lower:]')
            if [[ "$_lower_path" =~ (anime|konachan|yande\.re|danbooru|pixiv|manga|draw|illustration) ]]; then
                REMBG_MODEL="isnet-anime"
            fi
        fi

        if [[ -f "$ACTIVE_PRESET" ]] && command -v jq >/dev/null 2>&1; then
            _pm=$(jq -r '[.objects[] | select(.type == "wallpaper_mask") | .maskModelName // empty] | last // empty' "$ACTIVE_PRESET" 2>/dev/null || echo "")
            _pc=$(jq -r '[.objects[] | select(.type == "wallpaper_mask") | .maskChoke // empty] | last // empty' "$ACTIVE_PRESET" 2>/dev/null || echo "")
            [[ -z "$REMBG_MODEL" && -n "$_pm" ]] && REMBG_MODEL="$_pm"
            [[ -n "$_pc" ]] && REMBG_CHOKE="$_pc"
        fi

        [[ -z "$REMBG_MODEL" ]] && REMBG_MODEL="birefnet-general"
        info "Usando modelo rembg: $REMBG_MODEL, choke: $REMBG_CHOKE"

        apply_mask_to_caches() {
            local m_file="$1"
            [[ -z "$m_file" || ! -f "$m_file" ]] && return
            info "Máscara lista: $(basename "$m_file")"
            if [[ -n "$TARGET_MON" ]]; then
                _write_cache_atomic "$CACHE_DIR/current_mask_$TARGET_MON" "$m_file"
            fi
            FOCUSED_MON=$(_get_monitors_json | jq -r '.[] | select(.focused) | .name' 2>/dev/null || echo "")
            if [[ "$TARGET_MON" == "$FOCUSED_MON" || ! -f "$CACHE_DIR/current_mask" || -z "$TARGET_MON" ]]; then
                _write_cache_atomic "$CACHE_DIR/current_mask" "$m_file"
            fi
            if [[ -z "$TARGET_MON" && -n "$MON_LIST" ]]; then
                for m in $MON_LIST; do
                    [[ -n "$m" ]] && _write_cache_atomic "$CACHE_DIR/current_mask_$m" "$m_file"
                done
            fi
        }

        CACHE_KEY="${REMBG_SRC}:${REMBG_MODEL}:0:${REMBG_CHOKE}"
        if [[ -f "$MASK_INDEX" ]] && command -v jq >/dev/null 2>&1; then
            _cached_file=$(jq -r --arg k "$CACHE_KEY" '(.cache // {})[$k] // empty' "$MASK_INDEX" 2>/dev/null || echo "")
            if [[ -n "$_cached_file" && -f "$_cached_file" ]]; then
                ABS_MASK_PATH="$_cached_file"
                info "Máscara encontrada en caché (0ms): $(basename "$ABS_MASK_PATH")"
            fi
        fi

        if [[ -n "$ABS_MASK_PATH" ]]; then
            apply_mask_to_caches "$ABS_MASK_PATH"
        else
            info "Máscara no está en caché: ejecutando rembg en segundo plano (nice 19)..."
            run_bg_rembg() {
                local out_json
                local mon_opt=()
                local rembg_py="${XDG_DATA_HOME:-$HOME/.local/share}/quickshell/rembg_venv/bin/python3"
                [[ -x "$rembg_py" ]] || rembg_py="python3"
                [[ -n "$TARGET_MON" ]] && mon_opt=("--monitor" "$TARGET_MON")
                out_json=$(nice -n 19 "$rembg_py" -B "$REMBG_SCRIPT" --image "$REMBG_SRC" --model "$REMBG_MODEL" --choke "$REMBG_CHOKE" "${mon_opt[@]}" 2>>"$CACHE_DIR/rembg.log" || echo "{}")
                local bg_mask
                bg_mask=$(echo "$out_json" | jq -r '.mask_path // empty' 2>/dev/null || echo "")
                if [[ -n "$bg_mask" && -f "$bg_mask" ]]; then
                    apply_mask_to_caches "$bg_mask"
                    local w_conf="${XDG_CONFIG_HOME:-$HOME/.config}/cripertoshell/wallpaper.conf"
                    if [[ -f "$w_conf" ]]; then
                        local conf_args=(--conf "$w_conf" --mask "$bg_mask" --mask-only)
                        if [[ -n "$TARGET_MON" ]]; then
                            conf_args+=(--monitor "$TARGET_MON")
                        elif [[ "$TARGET_ALL" -eq 1 ]]; then
                            conf_args+=(--all)
                            [[ -n "$MON_LIST" ]] && conf_args+=(--monitors "$MON_LIST")
                        fi
                        "$QS_HELPER" wallpaper-conf "${conf_args[@]}" 2>/dev/null || true
                    fi
                fi
                rm -f "$REMBG_PID_FILE" 2>/dev/null || true
            }

            if [[ "$SYNC_MASK" -eq 1 ]]; then
                run_bg_rembg
            else
                run_bg_rembg &
                echo $! > "$REMBG_PID_FILE"
            fi
        fi
    fi

    # Update wallpaper.conf recents y monitor config (Rust nativo)
    step 65 "Actualizando recientes y configuración en wallpaper.conf"
    if [[ -f "$WALL_CONF" ]]; then
        CONF_ARGS=(--conf "$WALL_CONF" --wallpaper "$ABS_WALL_PATH" --max-recents 15)
        [[ -n "$ABS_MASK_PATH" ]] && CONF_ARGS+=(--mask "$ABS_MASK_PATH")
        if [[ -n "$TARGET_MON" ]]; then
            CONF_ARGS+=(--monitor "$TARGET_MON")
        elif [[ "$TARGET_ALL" -eq 1 ]]; then
            CONF_ARGS+=(--all)
            [[ -n "$MON_LIST" ]] && CONF_ARGS+=(--monitors "$MON_LIST")
        fi
        "$QS_HELPER" wallpaper-conf "${CONF_ARGS[@]}" || true
    fi
else
    info "Modo theme-only activo: omitiendo persistencia de wallpaper"
fi

# Recarga en vivo de Terminales y scripts Postrun
if [[ "$PALETTE_UPDATED" -eq 1 ]]; then
    pkill -x -USR1 -u "${USER:-$(id -un)}" kitty 2>/dev/null || true
    pkill -x -USR2 -u "${USER:-$(id -un)}" ghostty 2>/dev/null || true
fi

POSTRUN_DIR="${XDG_CONFIG_HOME:-$HOME/.config}/matugen/postrun"
[[ -d "$POSTRUN_DIR" ]] || POSTRUN_DIR="$HOME/.config/wal/postrun"
if [[ -d "$POSTRUN_DIR" ]]; then
    step 75 "Ejecutando scripts postrun dinámicos"
    for script in "$POSTRUN_DIR"/*; do
        if [[ -f "$script" && -x "$script" ]]; then
            info "ejecutando $(basename "$script")"
            "$script" 2>&1 | sed 's/^/       /'
        fi
    done
fi

done_msg "Listo"

hyprctl reload || true
