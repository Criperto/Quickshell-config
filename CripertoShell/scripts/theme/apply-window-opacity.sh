#!/bin/bash
# apply-window-opacity.sh — Sincroniza dinámicamente la opacidad de fondo de ventanas en GTK y Qt (Kvantum)
# Uso: ./apply-window-opacity.sh [porcentaje_0_a_100]

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
OPACITY="${1:-}"

# 1. Leer opacidad de general.conf si no se especificó como argumento
if [[ -z "$OPACITY" ]]; then
    CONF="${XDG_CONFIG_HOME:-$HOME/.config}/cripertoshell/general.conf"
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

# Menús y popups sincronizados con ALPHA_POPOVER de GTK (OPACITY + 8%, acotado 20%..90%)
TARGET_MENU_OP=$(( OPACITY + 8 ))
if [[ "$TARGET_MENU_OP" -gt 90 ]]; then TARGET_MENU_OP=90; fi
if [[ "$TARGET_MENU_OP" -lt 20 ]]; then TARGET_MENU_OP=20; fi
REDUCE_MENU=$(( 100 - TARGET_MENU_OP ))

# A) Asegurar plantillas mutables en ~/.config/wal/templates/ (sin tocar los templates inmutables del repo)
WAL_TMPL_DIR="${XDG_CONFIG_HOME:-$HOME/.config}/wal/templates"
mkdir -p "$WAL_TMPL_DIR"

REPO_KVCONFIG="$SCRIPT_DIR/qt/pywal.kvconfig"
if [[ ! -f "$REPO_KVCONFIG" && -f "${REPO_KVCONFIG}.bak" ]]; then
    REPO_KVCONFIG="${REPO_KVCONFIG}.bak"
fi
TEMPLATE_KVCONFIG="$WAL_TMPL_DIR/pywal.kvconfig"
if [[ -L "$TEMPLATE_KVCONFIG" || ! -f "$TEMPLATE_KVCONFIG" ]]; then
    [[ -f "$REPO_KVCONFIG" ]] && { rm -f "$TEMPLATE_KVCONFIG"; cp -f "$REPO_KVCONFIG" "$TEMPLATE_KVCONFIG"; }
fi

ACTIVE_KVCONFIG="$HOME/.cache/wal/pywal.kvconfig"
WAL_COLORS="$HOME/.cache/wal/colors.json"

# Si el kvconfig activo no existe o contiene placeholders sin compilar ({color),
# regenerarlo desde la plantilla evaluando los colores reales de Pywal
if [[ ! -f "$ACTIVE_KVCONFIG" ]] || grep -q '\{color' "$ACTIVE_KVCONFIG" 2>/dev/null; then
    if [[ -f "$WAL_COLORS" && -f "$TEMPLATE_KVCONFIG" ]]; then
        python3 -B -c '
import pywal, json, os, sys
colors_file = sys.argv[1]
template_file = sys.argv[2]
output_file = sys.argv[3]
if os.path.isfile(colors_file) and os.path.isfile(template_file):
    with open(colors_file) as f:
        colors = json.load(f)
    flat = pywal.export.flatten_colors(colors)
    pywal.export.template(flat, template_file, output_file)
' "$WAL_COLORS" "$TEMPLATE_KVCONFIG" "$ACTIVE_KVCONFIG" 2>/dev/null || true
    fi
fi

if [[ -f "$ACTIVE_KVCONFIG" ]]; then
    sed -i -E \
        -e "s/^[[:space:]]*reduce_window_opacity=.*/reduce_window_opacity=$REDUCE_WIN/" \
        -e "s/^[[:space:]]*reduce_menu_opacity=.*/reduce_menu_opacity=$REDUCE_MENU/" \
        -e "s/^[[:space:]]*translucent_windows=.*/translucent_windows=true/" \
        -e "s/^[[:space:]]*blur_translucent=.*/blur_translucent=true/" \
        "$ACTIVE_KVCONFIG"
fi

# B) Modificar plantilla mutable de wal en ~/.config/wal/templates/
if [[ -f "$TEMPLATE_KVCONFIG" ]]; then
    sed -i -E \
        -e "s/^[[:space:]]*reduce_window_opacity=.*/reduce_window_opacity=$REDUCE_WIN/" \
        -e "s/^[[:space:]]*reduce_menu_opacity=.*/reduce_menu_opacity=$REDUCE_MENU/" \
        -e "s/^[[:space:]]*translucent_windows=.*/translucent_windows=true/" \
        -e "s/^[[:space:]]*blur_translucent=.*/blur_translucent=true/" \
        "$TEMPLATE_KVCONFIG"
fi

# C) Actualizar opacidad dinámica de subfondos de botones (píldoras de toolbar en Dolphin) y lineedits
PILL_ALPHA=$(awk -v op="$OPACITY" 'BEGIN { a = (op / 100) * 0.40 + 0.05; printf "%.2f", (a > 0.60 ? 0.60 : (a < 0.12 ? 0.12 : a)) }')
ACTIVE_SVG="$HOME/.cache/wal/pywal.svg"
REPO_SVG="$SCRIPT_DIR/qt/pywal.svg"
TEMPLATE_SVG="$WAL_TMPL_DIR/pywal.svg"
if [[ -L "$TEMPLATE_SVG" || ! -f "$TEMPLATE_SVG" ]]; then
    [[ -f "$REPO_SVG" ]] && { rm -f "$TEMPLATE_SVG"; cp -f "$REPO_SVG" "$TEMPLATE_SVG"; }
fi

if [[ ! -f "$ACTIVE_SVG" ]] || grep -q '\{color' "$ACTIVE_SVG" 2>/dev/null; then
    if [[ -f "$WAL_COLORS" && -f "$TEMPLATE_SVG" ]]; then
        python3 -B -c '
import pywal, json, os, sys
colors_file = sys.argv[1]
template_file = sys.argv[2]
output_file = sys.argv[3]
if os.path.isfile(colors_file) and os.path.isfile(template_file):
    with open(colors_file) as f:
        colors = json.load(f)
    flat = pywal.export.flatten_colors(colors)
    pywal.export.template(flat, template_file, output_file)
' "$WAL_COLORS" "$TEMPLATE_SVG" "$ACTIVE_SVG" 2>/dev/null || true
    fi
fi

python3 -B -c '
import sys, re, os

active_svg = sys.argv[1]
template_svg = sys.argv[2]
alpha = sys.argv[3]

targets = ["rect1629", "rect1626", "rect1595", "path1592", "rect1607", "path1604", "rect43255", "rect43257", "rect43253", "rect43263"]
target_re = re.compile(r"(<(?:rect|path)\b[^>]*\bid=[\x22\x27](?:" + "|".join(targets) + r")[\x22\x27][^>]*>)")

def patch_tag(tag, alpha_val):
    if "fill-opacity:" in tag:
        return re.sub(r"fill-opacity:\s*[0-9.]+", f"fill-opacity:{alpha_val}", tag)
    elif "style=\"" in tag:
        return tag.replace("style=\"", f"style=\"fill-opacity:{alpha_val};")
    return tag

for path in [active_svg, template_svg]:
    if not os.path.isfile(path): continue
    try:
        with open(path, "r", encoding="utf-8") as f:
            content = f.read()
        new_content = target_re.sub(lambda m: patch_tag(m.group(1), alpha), content)
        if new_content != content:
            with open(path, "w", encoding="utf-8") as f:
                f.write(new_content)
    except Exception:
        pass
' "$ACTIVE_SVG" "$TEMPLATE_SVG" "$PILL_ALPHA" 2>/dev/null || true

# Notificar a Kvantum
if command -v kvantummanager >/dev/null 2>&1; then
    kvantummanager --set pywal >/dev/null 2>&1 || true
fi

# ── 3. Actualizar GTK (CripertoGTK - GTK3 y GTK4) ──────────────────────────
GTK_PYWAL_SCRIPT="$SCRIPT_DIR/gtk/gtk-pywal.sh"
if [[ -f "$GTK_PYWAL_SCRIPT" && -x "$GTK_PYWAL_SCRIPT" ]]; then
    # Pasar el porcentaje y activar hot-reload de estilos GTK
    "$GTK_PYWAL_SCRIPT" "$OPACITY" 1
fi

# ── 4. Actualizar Kitty Terminal ───────────────────────────────────────────
KITTY_CONF="$HOME/.config/kitty/kitty.conf"
KITTY_OPACITY=$(awk -v op="$OPACITY" 'BEGIN { printf "%.2f", op / 100 }')
if [[ -f "$KITTY_CONF" ]]; then
    if grep -E -q '^[[:space:]]*background_opacity[[:space:]]+' "$KITTY_CONF"; then
        sed -i -E "s/^[[:space:]]*background_opacity[[:space:]]+[0-9.]+/background_opacity $KITTY_OPACITY/" "$KITTY_CONF"
    else
        printf '\nbackground_opacity %s\n' "$KITTY_OPACITY" >> "$KITTY_CONF"
    fi
    # Notificar a todas las instancias en ejecución para que recarguen en caliente
    killall -USR1 kitty 2>/dev/null || true
    pkill -x -USR1 -u "$USER" kitty 2>/dev/null || true
fi

echo "OK: opacidad de ventanas sincronizada → $OPACITY% (Kvantum reduce: $REDUCE_WIN%, GTK/Kitty alpha: $KITTY_OPACITY)"
