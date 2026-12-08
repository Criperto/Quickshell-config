#!/usr/bin/env bash
set -euo pipefail

# post-update.sh — Hook unificado post-instalación y post-actualización de CripertoShell.
# Uso: post-update.sh [--refresh-themes] [QS_DIR] [CFG_DIR]

XDG_CFG="${XDG_CONFIG_HOME:-$HOME/.config}"
XDG_DATA="${XDG_DATA_HOME:-$HOME/.local/share}"
XDG_CACHE="${XDG_CACHE_HOME:-$HOME/.cache}"

REFRESH_THEMES=0
POSITIONAL=()
for arg in "$@"; do
    case "$arg" in
        --refresh-themes) REFRESH_THEMES=1 ;;
        *) POSITIONAL+=("$arg") ;;
    esac
done
set -- "${POSITIONAL[@]}"

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
DEFAULT_QS_DIR="$(cd "$SCRIPT_DIR/../.." && pwd)"
QS_DIR="${1:-$DEFAULT_QS_DIR}"
CFG_DIR="${2:-$XDG_CFG/cripertoshell}"
LOCAL_BIN="$HOME/.local/bin"

mkdir -p "$CFG_DIR"

_link_rel() {
    local target="$1"
    local link_path="$2"
    local link_dir rel_target
    link_dir="$(dirname "$link_path")"
    mkdir -p "$link_dir"
    rel_target="$(realpath -m --relative-to="$link_dir" "$target")"
    rm -rf "$link_path"
    ln -sfn "$rel_target" "$link_path"
}

# 1) Asegurar permisos de ejecución en scripts, CLI wrappers y polkit asksudo
if [[ -d "$QS_DIR/scripts" ]]; then
    find "$QS_DIR/scripts" -type f -name '*.sh' -exec chmod +x {} +
    if [[ -d "$QS_DIR/scripts/cli" ]]; then
        find "$QS_DIR/scripts/cli" -maxdepth 1 -type f -exec chmod +x {} +
    fi
fi
if [[ -f "$QS_DIR/modules/polkit/asksudo" ]]; then
    chmod +x "$QS_DIR/modules/polkit/asksudo"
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
    CUR_HELPER_HASH="$(find "$QS_DIR/tools/qs-helper/src" "$QS_DIR/tools/qs-helper/Cargo.toml" "$QS_DIR/tools/qs-helper/Cargo.lock" -type f 2>/dev/null | LC_ALL=C sort | xargs -r sha256sum | sha256sum | awk '{print $1}')"
    SAVED_HELPER_HASH="$(cat "$CARGO_CACHE_DIR/.qs-helper-src.sha256" 2>/dev/null || true)"
    if [[ -n "$CUR_HELPER_HASH" && "$CUR_HELPER_HASH" != "$SAVED_HELPER_HASH" ]]; then
        NEED_HELPER_REBUILD=1
    fi
fi

if [[ "$NEED_HELPER_REBUILD" -eq 1 ]] && command -v cargo >/dev/null 2>&1 && [[ -x "$QS_DIR/scripts/setup/build-helper.sh" ]]; then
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

# 4) Refrescar symlinks GTK/Qt y copiar temas base si faltan en $XDG_DATA_HOME/themes/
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

mkdir -p "$XDG_DATA/themes"
for theme_name in CripertoGTK CripertoBridge; do
    src_theme="$QS_DIR/scripts/theme/gtk/$theme_name"
    dst_theme="$XDG_DATA/themes/$theme_name"
    if [[ -d "$src_theme" ]]; then
        if [[ "$REFRESH_THEMES" -eq 1 || -L "$dst_theme" || ! -d "$dst_theme" ]]; then
            rm -rf "$dst_theme"
            cp -a "$src_theme" "$dst_theme"
            find "$dst_theme" -name 'assets' -type d -exec sh -c 'rm -f "$1/assets"' _ {} \; 2>/dev/null || true
        fi
    fi
done

if [[ "$REFRESH_THEMES" -eq 1 && -s "$XDG_CACHE/wal/colors.json" ]]; then
    [[ -x "$XDG_CFG/matugen/postrun/gtk-pywal.sh" ]] && "$XDG_CFG/matugen/postrun/gtk-pywal.sh" >/dev/null 2>&1 || true
    [[ -x "$XDG_CFG/matugen/postrun/qt6ct-helium-pywal.sh" ]] && "$XDG_CFG/matugen/postrun/qt6ct-helium-pywal.sh" >/dev/null 2>&1 || true
fi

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
