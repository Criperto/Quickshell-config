#!/usr/bin/env bash
set -euo pipefail

# build-helper.sh — Compila qs-helper en release usando CARGO_TARGET_DIR externo
# y crea enlaces simbólicos con ln -sf en bin/ y ~/.local/bin/.

PROJECT_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
export CARGO_TARGET_DIR="${XDG_CACHE_HOME:-$HOME/.cache}/cripertoshell/cargo-target"

if ! command -v cargo >/dev/null 2>&1; then
    echo "ERROR: 'cargo' (rust) no está instalado. Instalalo con: sudo pacman -S rust" >&2
    exit 1
fi

echo "==> Compilando qs-helper en release (target: $CARGO_TARGET_DIR)..."
cd "$PROJECT_ROOT/tools/qs-helper"
cargo build --release

TARGET_BIN="$CARGO_TARGET_DIR/release/qs-helper"
if [[ ! -x "$TARGET_BIN" ]]; then
    echo "ERROR: No se encontró el binario compilado en $TARGET_BIN" >&2
    exit 1
fi

# Limpiar target legacy dentro del árbol del shell para mantenerlo libre de artefactos
if [[ -e "$PROJECT_ROOT/tools/qs-helper/target" ]]; then
    rm -rf "$PROJECT_ROOT/tools/qs-helper/target"
fi

mkdir -p "$PROJECT_ROOT/bin" "$HOME/.local/bin"

echo "==> Creando symlink en bin/qs-helper..."
ln -sf "$TARGET_BIN" "$PROJECT_ROOT/bin/qs-helper"

echo "==> Creando symlink en ~/.local/bin/qs-helper..."
ln -sf "$TARGET_BIN" "$HOME/.local/bin/qs-helper"

# Registrar hash de fuentes Rust para detectar cambios en post-update.sh
SRC_HASH="$(find "$PROJECT_ROOT/tools/qs-helper/src" "$PROJECT_ROOT/tools/qs-helper/Cargo.toml" "$PROJECT_ROOT/tools/qs-helper/Cargo.lock" -type f -print0 2>/dev/null | LC_ALL=C sort -z | xargs -0 -r sha256sum | sha256sum | awk '{print $1}')"
if [[ -n "$SRC_HASH" ]]; then
    printf '%s\n' "$SRC_HASH" > "$CARGO_TARGET_DIR/.qs-helper-src.sha256"
fi

echo "==> Listo! qs-helper instalado y vinculado correctamente."
"$PROJECT_ROOT/bin/qs-helper" help
