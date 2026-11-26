#!/usr/bin/env bash
set -euo pipefail

# 001_migrate_userdata.sh — Migra datos editables del usuario fuera de CripertoShell/
# hacia $XDG_CONFIG_HOME/cripertoshell/ de forma idempotente.

XDG_CFG="${XDG_CONFIG_HOME:-$HOME/.config}"
QS_DIR="${1:-$XDG_CFG/quickshell/CripertoShell}"
CFG_DIR="${2:-$XDG_CFG/cripertoshell}"

SRC_LOCK_DIR="$QS_DIR/presets/lockscreens"
DST_LOCK_DIR="$CFG_DIR/presets/lockscreens"

if [[ -d "$SRC_LOCK_DIR" ]]; then
    shopt -s nullglob
    for f in "$SRC_LOCK_DIR"/*.json; do
        base="$(basename "$f")"
        [[ "$base" == test* || "$base" == "active.json" ]] && continue
        if [[ ! -e "$DST_LOCK_DIR/$base" && ! -L "$DST_LOCK_DIR/$base" ]]; then
            mkdir -p "$DST_LOCK_DIR"
            cp -a "$f" "$DST_LOCK_DIR/$base"
        fi
    done
    shopt -u nullglob

    src_active="$SRC_LOCK_DIR/active.json"
    dst_active="$DST_LOCK_DIR/active.json"
    if [[ ( -e "$src_active" || -L "$src_active" ) && ! -e "$dst_active" && ! -L "$dst_active" ]]; then
        mkdir -p "$DST_LOCK_DIR"
        if [[ -L "$src_active" ]]; then
            link_target="$(readlink "$src_active")"
            if [[ "$link_target" == "$SRC_LOCK_DIR/"* ]]; then
                link_target="$(basename "$link_target")"
            fi
            ln -sfn "$link_target" "$dst_active"
        else
            cp -a "$src_active" "$dst_active"
        fi
    fi
fi

SRC_GAME_CONF="$QS_DIR/modules/game_overlay/side.conf"
DST_GAME_CONF="$CFG_DIR/game_overlay.conf"
if [[ -f "$SRC_GAME_CONF" && ! -e "$DST_GAME_CONF" && ! -L "$DST_GAME_CONF" ]]; then
    mkdir -p "$CFG_DIR"
    cp -a "$SRC_GAME_CONF" "$DST_GAME_CONF"
fi
