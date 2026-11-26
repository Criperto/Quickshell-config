#!/usr/bin/env bash
set -euo pipefail

# bootstrap-shell.sh — Prepara CripertoShell para ejecutarse de forma autosuficiente
# Compila qs-helper, delega permisos/symlinks/temas/migraciones a post-update.sh
# y genera una paleta matugen inicial usando assets/default-wallpaper.jpg.

SETUP_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SHELL_ROOT="$(cd "$SETUP_DIR/../.." && pwd)"
SCRIPTS_DIR="$SHELL_ROOT/scripts"
DEFAULT_WP="$SHELL_ROOT/assets/default-wallpaper.jpg"
LOCAL_BIN="${HOME}/.local/bin"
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

mkdir -p "$WAL_CACHE"

echo "==> Compilando y vinculando qs-helper..."
"$SCRIPTS_DIR/setup/build-helper.sh"

echo "==> Ejecutando post-update.sh (permisos, symlinks CLI, temas y migraciones)..."
chmod +x "$SCRIPTS_DIR/setup/post-update.sh"
"$SCRIPTS_DIR/setup/post-update.sh" "$SHELL_ROOT"

if [[ ! -s "$WAL_CACHE/colors.json" ]] && [[ -f "$DEFAULT_WP" ]]; then
    echo "==> Generando paleta inicial matugen con default-wallpaper.jpg..."
    "$SCRIPTS_DIR/runtime/wallpaper.sh" --theme-only -q "$DEFAULT_WP" || true
    if [[ ! -s "$WAL_CACHE/colors.json" ]] && [[ -x "$LOCAL_BIN/qs-helper" ]]; then
        "$LOCAL_BIN/qs-helper" theme image "$DEFAULT_WP" --out-dir "$WAL_CACHE" >/dev/null || true
    fi
fi

echo "==> CripertoShell listo. Ejecutá: quickshell -c CripertoShell"
