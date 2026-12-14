#!/usr/bin/env bash
set -euo pipefail

# 002_compact_hypr_local.sh — Compacta de forma idempotente los overrides legacy
# full-copy en ~/.config/hypr/local/*.local.lua contra defaults/*.lua.

XDG_CFG="${XDG_CONFIG_HOME:-$HOME/.config}"
XDG_STATE="${XDG_STATE_HOME:-$HOME/.local/state}"
QS_DIR="${1:-$XDG_CFG/quickshell/CripertoShell}"

STAMP_DIR="$XDG_STATE/cripertoshell/migrations"
STAMP_FILE="$STAMP_DIR/002_compact_hypr_local.done"

if [[ -f "$STAMP_FILE" ]]; then
    exit 0
fi

HELPER=""
if [[ -x "$QS_DIR/bin/qs-helper" ]]; then
    HELPER="$QS_DIR/bin/qs-helper"
elif command -v qs-helper >/dev/null 2>&1; then
    HELPER="$(command -v qs-helper)"
fi

if [[ -z "$HELPER" ]]; then
    echo "002_compact_hypr_local: qs-helper no encontrado, se omite hasta el próximo build." >&2
    exit 0
fi

if "$HELPER" hypr-config compact >/dev/null; then
    mkdir -p "$STAMP_DIR"
    date -Iseconds > "$STAMP_FILE"
fi
