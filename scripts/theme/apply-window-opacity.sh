#!/bin/bash
# apply-window-opacity.sh — Sincroniza dinámicamente la opacidad de fondo de ventanas en GTK y Qt (Kvantum)
# Uso: ./apply-window-opacity.sh [porcentaje_0_a_100]

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
OPACITY="${1:-}"

# 1. Leer opacidad de general.conf si no se especificó como argumento
if [[ -z "$OPACITY" ]]; then
    CONF="$HOME/.config/quickshell/config/general.conf"
    if [[ -f "$CONF" ]]; then
        OPACITY=$(grep -E '^[[:space:]]*panelOpacity[[:space:]]*=' "$CONF" 2>/dev/null | cut -d= -f2 | tr -d '[:space:]')
    fi
fi

OPACITY="${OPACITY:-80}"

# Validar rango (entre 10% y 100%)
if ! [[ "$OPACITY" =~ ^[0-9]+$ ]]; then
    OPACITY=80
fi
if [[ "$OPACITY" -gt 100 ]]; then OPACITY=100; fi
if [[ "$OPACITY" -lt 10 ]]; then OPACITY=10; fi

# ── 2. Actualizar Kvantum (Qt) ──────────────────────────────────────────────
# En Kvantum, la opacidad se maneja con 'reduce_window_opacity' (0 = 100% opaco, 90 = máx transparencia)
REDUCE_WIN=$(( 100 - OPACITY ))
if [[ "$REDUCE_WIN" -gt 90 ]]; then REDUCE_WIN=90; fi
if [[ "$REDUCE_WIN" -lt 0 ]]; then REDUCE_WIN=0; fi

# Menús y popups con mayor solidez para garantizar legibilidad
REDUCE_MENU=$(( REDUCE_WIN > 20 ? REDUCE_WIN - 20 : 0 ))

# A) Modificar caché activa de Kvantum
ACTIVE_KVCONFIG="$HOME/.cache/wal/pywal.kvconfig"
if [[ -f "$ACTIVE_KVCONFIG" ]]; then
    sed -i -E \
        -e "s/^[[:space:]]*reduce_window_opacity=.*/reduce_window_opacity=$REDUCE_WIN/" \
        -e "s/^[[:space:]]*reduce_menu_opacity=.*/reduce_menu_opacity=$REDUCE_MENU/" \
        -e "s/^[[:space:]]*translucent_windows=.*/translucent_windows=true/" \
        -e "s/^[[:space:]]*blur_translucent=.*/blur_translucent=true/" \
        "$ACTIVE_KVCONFIG"
fi

# B) Modificar plantilla de Qt rastreada en el repo
TEMPLATE_KVCONFIG="$SCRIPT_DIR/qt/pywal.kvconfig"
if [[ -f "$TEMPLATE_KVCONFIG" ]]; then
    sed -i -E \
        -e "s/^[[:space:]]*reduce_window_opacity=.*/reduce_window_opacity=$REDUCE_WIN/" \
        -e "s/^[[:space:]]*reduce_menu_opacity=.*/reduce_menu_opacity=$REDUCE_MENU/" \
        -e "s/^[[:space:]]*translucent_windows=.*/translucent_windows=true/" \
        -e "s/^[[:space:]]*blur_translucent=.*/blur_translucent=true/" \
        "$TEMPLATE_KVCONFIG"
fi

# Notificar a Kvantum
if command -v kvantummanager >/dev/null 2>&1; then
    kvantummanager --set pywal >/dev/null 2>&1 || true
fi

# ── 3. Actualizar GTK (CripertoGTK - GTK3 y GTK4) ──────────────────────────
GTK_PYWAL_SCRIPT="$SCRIPT_DIR/gtk/gtk-pywal.sh"
if [[ -f "$GTK_PYWAL_SCRIPT" && -x "$GTK_PYWAL_SCRIPT" ]]; then
    # Pasar el porcentaje y '0' para no reiniciar portal en cada ajuste de opacidad
    "$GTK_PYWAL_SCRIPT" "$OPACITY" 0
fi

echo "OK: opacidad de ventanas sincronizada → $OPACITY% (Kvantum reduce: $REDUCE_WIN%, GTK alpha: $(awk -v op="$OPACITY" 'BEGIN { printf "%.2f", op / 100 }'))"
