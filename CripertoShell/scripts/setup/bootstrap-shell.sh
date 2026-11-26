#!/usr/bin/env bash
set -euo pipefail

# bootstrap-shell.sh — Prepara CripertoShell para ejecutarse de forma autosuficiente
# Compila qs-helper, vincula comandos en ~/.local/bin, instala temas GTK locales si faltan
# y genera una paleta matugen inicial usando assets/default-wallpaper.jpg.

SETUP_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SHELL_ROOT="$(cd "$SETUP_DIR/../.." && pwd)"
SCRIPTS_DIR="$SHELL_ROOT/scripts"
DEFAULT_WP="$SHELL_ROOT/assets/default-wallpaper.jpg"
LOCAL_BIN="${HOME}/.local/bin"
THEMES_DIR="${XDG_DATA_HOME:-$HOME/.local/share}/themes"
WAL_CACHE="${XDG_CACHE_HOME:-$HOME/.cache}/wal"

missing=()
for cmd in qs cargo matugen jq; do
    if ! command -v "$cmd" >/dev/null 2>&1; then
        missing+=("$cmd")
    fi
done

if (( ${#missing[@]} > 0 )); then
    echo "ERROR: Faltan dependencias requeridas: ${missing[*]}" >&2
    exit 1
fi

echo "==> Asegurando permisos de ejecución en scripts..."
find "$SCRIPTS_DIR" -type f -name '*.sh' -exec chmod +x {} +
chmod +x "$SCRIPTS_DIR/cli/qs-lock" "$SCRIPTS_DIR/cli/qs-reload" "$SCRIPTS_DIR/cli/qs-slurp" "$SCRIPTS_DIR/cli/qs-custom-launcher" "$SCRIPTS_DIR/cli/qs-wlogout"

mkdir -p "$LOCAL_BIN" "$THEMES_DIR" "$WAL_CACHE"

echo "==> Compilando y vinculando qs-helper..."
"$SCRIPTS_DIR/setup/build-helper.sh"

echo "==> Vinculando comandos en $LOCAL_BIN..."
ln -sf "$SCRIPTS_DIR/cli/qs-reload" "$LOCAL_BIN/qs-reload"
ln -sf "$SCRIPTS_DIR/cli/qs-slurp" "$LOCAL_BIN/qs-slurp"
ln -sf "$SCRIPTS_DIR/cli/qs-custom-launcher" "$LOCAL_BIN/qs-custom-launcher"
ln -sf "$SCRIPTS_DIR/cli/qs-wlogout" "$LOCAL_BIN/qs-wlogout"

for theme_name in CripertoGTK CripertoBridge; do
    src_theme="$SCRIPTS_DIR/theme/gtk/$theme_name"
    dst_theme="$THEMES_DIR/$theme_name"
    if [[ -d "$src_theme" ]]; then
        if [[ -L "$dst_theme" || ! -d "$dst_theme" ]]; then
            rm -rf "$dst_theme"
            cp -a "$src_theme" "$dst_theme"
            echo "==> Tema instalado: $dst_theme"
        fi
    fi
done

if [[ ! -s "$WAL_CACHE/colors.json" ]] && [[ -f "$DEFAULT_WP" ]]; then
    echo "==> Generando paleta inicial matugen con default-wallpaper.jpg..."
    "$SCRIPTS_DIR/runtime/wallpaper.sh" --theme-only -q "$DEFAULT_WP" || true
    if [[ ! -s "$WAL_CACHE/colors.json" ]] && [[ -x "$LOCAL_BIN/qs-helper" ]]; then
        "$LOCAL_BIN/qs-helper" theme image "$DEFAULT_WP" --out-dir "$WAL_CACHE" >/dev/null || true
    fi
fi

echo "==> CripertoShell listo. Ejecutá: quickshell -c CripertoShell"
