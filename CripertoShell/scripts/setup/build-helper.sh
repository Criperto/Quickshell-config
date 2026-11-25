#!/bin/bash
set -e

# build-helper.sh — Compila qs-helper en release y crea enlaces simbólicos con ln -sf
PROJECT_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"

if ! command -v cargo >/dev/null 2>&1; then
    echo "ERROR: 'cargo' (rust) no está instalado. Instalalo con: sudo pacman -S rust" >&2
    exit 1
fi

echo "==> Compilando qs-helper en release..."
cd "$PROJECT_ROOT/tools/qs-helper"
cargo build --release

TARGET_BIN="$PROJECT_ROOT/tools/qs-helper/target/release/qs-helper"
REL_TARGET_BIN="../tools/qs-helper/target/release/qs-helper"
mkdir -p "$PROJECT_ROOT/bin"

echo "==> Creando symlink en bin/qs-helper..."
ln -sf "$REL_TARGET_BIN" "$PROJECT_ROOT/bin/qs-helper"

if [[ -d "$HOME/.local/bin" ]]; then
    echo "==> Creando symlink en ~/.local/bin/qs-helper..."
    ln -sf "$TARGET_BIN" "$HOME/.local/bin/qs-helper"
fi

echo "==> Listo! qs-helper instalado y vinculado correctamente."
"$PROJECT_ROOT/bin/qs-helper" help
