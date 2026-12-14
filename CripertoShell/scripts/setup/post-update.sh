#!/usr/bin/env bash
set -euo pipefail

# post-update.sh — Hook unificado post-instalación y post-actualización de CripertoShell.
# Uso: post-update.sh [--refresh-themes] [--skip-helper-build] [QS_DIR] [CFG_DIR]

XDG_CFG="${XDG_CONFIG_HOME:-$HOME/.config}"
XDG_DATA="${XDG_DATA_HOME:-$HOME/.local/share}"
XDG_CACHE="${XDG_CACHE_HOME:-$HOME/.cache}"
XDG_STATE="${XDG_STATE_HOME:-$HOME/.local/state}"

REFRESH_THEMES=0
SKIP_HELPER_BUILD=0
POSITIONAL=()
for arg in "$@"; do
    case "$arg" in
        --refresh-themes) REFRESH_THEMES=1 ;;
        --skip-helper-build) SKIP_HELPER_BUILD=1 ;;
        *) POSITIONAL+=("$arg") ;;
    esac
done
set -- "${POSITIONAL[@]}"

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
DEFAULT_QS_DIR="$(cd "$SCRIPT_DIR/../.." && pwd)"
QS_DIR="${1:-$DEFAULT_QS_DIR}"
CFG_DIR="${2:-$XDG_CFG/cripertoshell}"
LOCAL_BIN="$HOME/.local/bin"
THEME_STATE_DIR="$XDG_STATE/criperto-os"
THEME_CLEANUP_QUEUE="$THEME_STATE_DIR/pending-theme-cleanup"

mkdir -p "$CFG_DIR"

_link_rel() {
    local target="$1"
    local link_path="$2"
    local link_dir rel_target
    link_dir="$(dirname "$link_path")"
    mkdir -p "$link_dir"
    rel_target="$(realpath -m --relative-to="$link_dir" "$target")"
    rm -rf "$link_path" 2>/dev/null || true
    ln -sfn "$rel_target" "$link_path"
}

_hash_paths() {
    local -a existing=()
    local p
    for p in "$@"; do
        [[ -e "$p" ]] && existing+=("$p")
    done
    [[ "${#existing[@]}" -gt 0 ]] || return 0
    find "${existing[@]}" -type f -print0 2>/dev/null \
        | LC_ALL=C sort -z \
        | xargs -0 -r sha256sum 2>/dev/null \
        | sha256sum \
        | awk '{print $1}'
}

_remove_dir_resilient() {
    local target="$1"
    [[ -e "$target" || -L "$target" ]] || return 0

    if [[ -L "$target" ]]; then
        rm -f "$target" 2>/dev/null && return 0
    fi

    chmod -R u+rwX "$target" 2>/dev/null || true
    if rm -rf "$target" 2>/dev/null && [[ ! -e "$target" && ! -L "$target" ]]; then
        return 0
    fi

    # Si adentro hay archivos con otro dueño (ej. invitado/root heredados), mover fuera de ruta sin fallar
    local parent base trash
    parent="$(dirname "$target")"
    base="$(basename "$target")"
    trash="$parent/.${base}.trash.$$"
    if mv "$target" "$trash" 2>/dev/null; then
        chmod -R u+rwX "$trash" 2>/dev/null || true
        rm -rf "$trash" 2>/dev/null || true
        if [[ -e "$trash" ]]; then
            if command -v sudo >/dev/null 2>&1 && sudo -n true 2>/dev/null; then
                sudo -n rm -rf "$trash" 2>/dev/null || true
            fi
        fi
        if [[ -e "$trash" ]]; then
            mkdir -p "$THEME_STATE_DIR"
            printf '%s\n' "$trash" >> "$THEME_CLEANUP_QUEUE"
        fi
        return 0
    fi

    return 1
}

_sync_mutable_template_if_needed() {
    local src="$1"
    local dst="$2"
    local force="${3:-0}"
    [[ -f "$src" ]] || return 1
    mkdir -p "$(dirname "$dst")"
    if [[ -L "$dst" || ! -f "$dst" || "$force" -eq 1 ]]; then
        rm -f "$dst" 2>/dev/null || true
        cp -f --no-preserve=ownership "$src" "$dst"
        return 0
    fi
    return 1
}

# 1) Asegurar permisos de ejecución en scripts, CLI wrappers y polkit asksudo
if [[ -d "$QS_DIR/scripts" ]]; then
    find "$QS_DIR/scripts" -type f -name '*.sh' -exec chmod +x {} + 2>/dev/null || true
    if [[ -d "$QS_DIR/scripts/cli" ]]; then
        find "$QS_DIR/scripts/cli" -maxdepth 1 -type f -exec chmod +x {} + 2>/dev/null || true
    fi
fi
if [[ -f "$QS_DIR/modules/polkit/asksudo" ]]; then
    chmod +x "$QS_DIR/modules/polkit/asksudo" 2>/dev/null || true
fi

# 2) Enlazar TODOS los wrappers ejecutables de scripts/cli/* en ~/.local/bin/
mkdir -p "$LOCAL_BIN"
if [[ -d "$QS_DIR/scripts/cli" ]]; then
    for cli_file in "$QS_DIR/scripts/cli/"*; do
        [[ -f "$cli_file" && -x "$cli_file" ]] || continue
        ln -sfn "$cli_file" "$LOCAL_BIN/$(basename "$cli_file")"
    done
fi

# 3) Asegurar qs-helper válido en $QS_DIR/bin/qs-helper y ~/.local/bin/qs-helper
_resolve_valid_helper() {
    local cand=""
    for cand in \
        "$QS_DIR/bin/qs-helper" \
        "$XDG_CACHE/cripertoshell/cargo-target/release/qs-helper" \
        "$QS_DIR/tools/qs-helper/target/release/qs-helper" \
        "$LOCAL_BIN/qs-helper" \
        "/usr/local/bin/qs-helper"
    do
        if [[ -x "$cand" ]]; then
            local resolved
            resolved="$(realpath -m "$cand" 2>/dev/null || printf '%s' "$cand")"
            if [[ -x "$resolved" ]]; then
                printf '%s\n' "$resolved"
                return 0
            fi
        fi
    done
    return 1
}

helper_bin="$(_resolve_valid_helper || true)"
CARGO_CACHE_DIR="$XDG_CACHE/cripertoshell/cargo-target"
NEED_HELPER_REBUILD=0
if [[ -z "$helper_bin" ]]; then
    NEED_HELPER_REBUILD=1
elif [[ -d "$QS_DIR/tools/qs-helper/src" ]]; then
    CUR_HELPER_HASH="$(find "$QS_DIR/tools/qs-helper/src" "$QS_DIR/tools/qs-helper/Cargo.toml" "$QS_DIR/tools/qs-helper/Cargo.lock" -type f -print0 2>/dev/null | LC_ALL=C sort -z | xargs -0 -r sha256sum | sha256sum | awk '{print $1}')"
    SAVED_HELPER_HASH="$(cat "$CARGO_CACHE_DIR/.qs-helper-src.sha256" 2>/dev/null || true)"
    if [[ -n "$CUR_HELPER_HASH" && "$CUR_HELPER_HASH" != "$SAVED_HELPER_HASH" ]]; then
        NEED_HELPER_REBUILD=1
    fi
fi

if [[ "$SKIP_HELPER_BUILD" -eq 0 && "$NEED_HELPER_REBUILD" -eq 1 ]] && command -v cargo >/dev/null 2>&1 && [[ -x "$QS_DIR/scripts/setup/build-helper.sh" ]]; then
    "$QS_DIR/scripts/setup/build-helper.sh"
    helper_bin="$(_resolve_valid_helper || true)"
fi

if [[ -n "$helper_bin" ]]; then
    mkdir -p "$QS_DIR/bin"
    if [[ ! -x "$QS_DIR/bin/qs-helper" ]] || [[ "$(realpath -m "$QS_DIR/bin/qs-helper" 2>/dev/null || true)" != "$helper_bin" ]]; then
        ln -sfn "$helper_bin" "$QS_DIR/bin/qs-helper"
    fi
    ln -sfn "$helper_bin" "$LOCAL_BIN/qs-helper"
fi

# 4) Sincronizar enlaces GTK/Qt + detectar cambios en temas/plantillas GTK y Qt por hash
mkdir -p "$CARGO_CACHE_DIR" "$XDG_DATA/themes"

if [[ -f "$QS_DIR/scripts/theme/gtk/gtk-pywal.sh" ]]; then
    _link_rel "$QS_DIR/scripts/theme/gtk/gtk-pywal.sh" "$XDG_CFG/matugen/postrun/gtk-pywal.sh"
fi
if [[ -f "$QS_DIR/scripts/theme/qt/qt6ct-helium-pywal.sh" ]]; then
    _link_rel "$QS_DIR/scripts/theme/qt/qt6ct-helium-pywal.sh" "$XDG_CFG/matugen/postrun/qt6ct-helium-pywal.sh"
fi
if [[ -f "$QS_DIR/scripts/theme/qt/criperto-overrides.qss" ]]; then
    _link_rel "$QS_DIR/scripts/theme/qt/criperto-overrides.qss" "$XDG_CFG/qt5ct/qss/criperto-overrides.qss"
    _link_rel "$QS_DIR/scripts/theme/qt/criperto-overrides.qss" "$XDG_CFG/qt6ct/qss/criperto-overrides.qss"
fi
_link_rel "$XDG_CACHE/wal/pywal.kvconfig" "$XDG_CFG/Kvantum/pywal/pywal.kvconfig"
_link_rel "$XDG_CACHE/wal/pywal.svg"      "$XDG_CFG/Kvantum/pywal/pywal.svg"

CUR_GTK_HASH="$(_hash_paths "$QS_DIR/scripts/theme/gtk" "$QS_DIR/scripts/theme/icons")"
SAVED_GTK_HASH="$(cat "$CARGO_CACHE_DIR/.theme-gtk.sha256" 2>/dev/null || true)"
CUR_QT_HASH="$(_hash_paths "$QS_DIR/scripts/theme/qt" "$QS_DIR/scripts/theme/apply-window-opacity.sh")"
SAVED_QT_HASH="$(cat "$CARGO_CACHE_DIR/.theme-qt.sha256" 2>/dev/null || true)"

GTK_SRC_CHANGED=0
QT_SRC_CHANGED=0
[[ -n "$CUR_GTK_HASH" && "$CUR_GTK_HASH" != "$SAVED_GTK_HASH" ]] && GTK_SRC_CHANGED=1
[[ -n "$CUR_QT_HASH"  && "$CUR_QT_HASH"  != "$SAVED_QT_HASH"  ]] && QT_SRC_CHANGED=1

NEED_GTK_APPLY="$REFRESH_THEMES"
NEED_QT_APPLY="$REFRESH_THEMES"
NEED_MATUGEN_REGEN=0
CUR_USER="$(id -un 2>/dev/null || true)"

for theme_name in CripertoGTK CripertoBridge; do
    src_theme="$QS_DIR/scripts/theme/gtk/$theme_name"
    dst_theme="$XDG_DATA/themes/$theme_name"
    [[ -d "$src_theme" ]] || continue

    need_copy=0
    if [[ "$REFRESH_THEMES" -eq 1 || "$GTK_SRC_CHANGED" -eq 1 || -L "$dst_theme" || ! -d "$dst_theme" ]]; then
        need_copy=1
    elif [[ -n "$CUR_USER" && -n "$(find "$dst_theme" -maxdepth 4 ! -user "$CUR_USER" -print -quit 2>/dev/null)" ]]; then
        # Auto-repara subdirectorios heredados con permisos/dueño incorrectos (ej. invitado/root)
        need_copy=1
    fi

    if [[ "$need_copy" -eq 1 ]]; then
        if _remove_dir_resilient "$dst_theme"; then
            cp -a --no-preserve=ownership "$src_theme" "$dst_theme"
            chmod -R u+rwX "$dst_theme" 2>/dev/null || true
            find "$dst_theme" -name 'assets' -type d -exec sh -c 'rm -f "$1/assets"' _ {} \; 2>/dev/null || true
            [[ "$theme_name" == "CripertoGTK" ]] && NEED_GTK_APPLY=1
        fi
    fi
done

MATUGEN_TMPL_DIR="$XDG_CFG/matugen/templates"
if _sync_mutable_template_if_needed "$QS_DIR/scripts/theme/gtk/gtk-wal-colors.css" "$MATUGEN_TMPL_DIR/gtk-wal-colors.css" "$((REFRESH_THEMES | GTK_SRC_CHANGED))"; then
    NEED_GTK_APPLY=1
    NEED_MATUGEN_REGEN=1
fi
if _sync_mutable_template_if_needed "$QS_DIR/scripts/theme/qt/pywal.kvconfig" "$MATUGEN_TMPL_DIR/pywal.kvconfig" "$((REFRESH_THEMES | QT_SRC_CHANGED))"; then
    NEED_QT_APPLY=1
    NEED_MATUGEN_REGEN=1
fi
if _sync_mutable_template_if_needed "$QS_DIR/scripts/theme/qt/pywal.svg" "$MATUGEN_TMPL_DIR/pywal.svg" "$((REFRESH_THEMES | QT_SRC_CHANGED))"; then
    NEED_QT_APPLY=1
    NEED_MATUGEN_REGEN=1
fi
[[ "$GTK_SRC_CHANGED" -eq 1 ]] && NEED_GTK_APPLY=1
[[ "$QT_SRC_CHANGED"  -eq 1 ]] && NEED_QT_APPLY=1

if [[ "$NEED_MATUGEN_REGEN" -eq 1 ]] \
    && [[ -s "$XDG_CACHE/wal/matugen_colors.json" && -f "$XDG_CFG/matugen/config.toml" ]] \
    && command -v matugen >/dev/null 2>&1; then
    matugen json "$XDG_CACHE/wal/matugen_colors.json" -c "$XDG_CFG/matugen/config.toml" -q >/dev/null 2>&1 || true
fi

if [[ "$NEED_GTK_APPLY" -eq 1 && -s "$XDG_CACHE/wal/colors.json" && -f "$XDG_CFG/matugen/postrun/gtk-pywal.sh" ]]; then
    bash "$XDG_CFG/matugen/postrun/gtk-pywal.sh" >/dev/null 2>&1 || true
fi

if [[ "$NEED_QT_APPLY" -eq 1 && -s "$XDG_CACHE/wal/colors.json" && -f "$XDG_CFG/matugen/postrun/qt6ct-helium-pywal.sh" ]]; then
    bash "$XDG_CFG/matugen/postrun/qt6ct-helium-pywal.sh" >/dev/null 2>&1 || true
fi

if [[ ( "$NEED_GTK_APPLY" -eq 1 || "$NEED_QT_APPLY" -eq 1 ) && -f "$QS_DIR/scripts/theme/apply-window-opacity.sh" ]]; then
    bash "$QS_DIR/scripts/theme/apply-window-opacity.sh" >/dev/null 2>&1 || true
fi

# Re-sincronizar tema de iconos persistido si GSettings o la caché se desalinearon
if [[ -f "$CFG_DIR/icontheme.conf" && -f "$QS_DIR/scripts/settings/apply-icon-theme.sh" ]]; then
    _pu_icon="$(awk -F'=' '/^[[:space:]]*appTheme[[:space:]]*=/{print substr($0,index($0,"=")+1);exit}' "$CFG_DIR/icontheme.conf" 2>/dev/null | xargs || true)"
    _pu_cache="$(head -n1 "$XDG_CACHE/quickshell/qs-icon-theme.txt" 2>/dev/null | tr -d '[:space:]' || true)"
    _pu_gs="$(gsettings get org.gnome.desktop.interface icon-theme 2>/dev/null | tr -d "'[:space:]" || true)"
    if [[ -n "$_pu_icon" && ( "$_pu_cache" != "$_pu_icon" || ( -n "$_pu_gs" && "$_pu_gs" != "$_pu_icon" ) ) ]]; then
        bash "$QS_DIR/scripts/settings/apply-icon-theme.sh" "$_pu_icon" >/dev/null 2>&1 || true
    fi
fi

[[ -n "$CUR_GTK_HASH" ]] && printf '%s\n' "$CUR_GTK_HASH" > "$CARGO_CACHE_DIR/.theme-gtk.sha256"
[[ -n "$CUR_QT_HASH"  ]] && printf '%s\n' "$CUR_QT_HASH"  > "$CARGO_CACHE_DIR/.theme-qt.sha256"

# 5) Ejecutar migraciones ejecutables en scripts/migrations/*.sh
if [[ -d "$QS_DIR/scripts/migrations" ]]; then
    for mig in "$QS_DIR/scripts/migrations/"*.sh; do
        [[ -f "$mig" && -x "$mig" ]] || continue
        "$mig" "$QS_DIR" "$CFG_DIR"
    done
fi

# 6) Sembrar presets editables de lockscreen si aún no existen
if [[ -x "$QS_DIR/scripts/settings/seed-lockscreen-presets.sh" ]]; then
    "$QS_DIR/scripts/settings/seed-lockscreen-presets.sh" "$QS_DIR" "$CFG_DIR" >/dev/null || true
fi
