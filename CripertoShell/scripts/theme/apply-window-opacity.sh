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
        OPACITY=$(grep -E '^[[:space:]]*panelOpacity[[:space:]]*=' "$CONF" 2>/dev/null | cut -d= -f2 | tr -d '[:space:]' || true)
    fi
fi

OPACITY="${OPACITY:-80}"

# Validar rango (entre 10% y 100%)
if ! [[ "$OPACITY" =~ ^[0-9]+$ ]]; then
    OPACITY=80
fi
if [[ "$OPACITY" -gt 100 ]]; then OPACITY=100; fi
if [[ "$OPACITY" -lt 10 ]]; then OPACITY=10; fi

# 2. Actualizar Kvantum (Qt)
# En Kvantum, la opacidad se maneja con 'reduce_window_opacity' (0 = 100% opaco, 90 = máx transparencia)
REDUCE_WIN=$(( 100 - OPACITY ))
if [[ "$REDUCE_WIN" -gt 90 ]]; then REDUCE_WIN=90; fi
if [[ "$REDUCE_WIN" -lt 0 ]]; then REDUCE_WIN=0; fi

# Menús y popups sincronizados con ALPHA_POPOVER de GTK (OPACITY + 8%, acotado 20%..90%)
TARGET_MENU_OP=$(( OPACITY + 8 ))
if [[ "$TARGET_MENU_OP" -gt 90 ]]; then TARGET_MENU_OP=90; fi
if [[ "$TARGET_MENU_OP" -lt 20 ]]; then TARGET_MENU_OP=20; fi
REDUCE_MENU=$(( 100 - TARGET_MENU_OP ))

# A) Asegurar plantillas mutables en ~/.config/matugen/templates/ (sin tocar los templates inmutables del repo)
MATUGEN_CONF_DIR="${XDG_CONFIG_HOME:-$HOME/.config}/matugen"
MATUGEN_TMPL_DIR="$MATUGEN_CONF_DIR/templates"
MATUGEN_CFG="$MATUGEN_CONF_DIR/config.toml"
mkdir -p "$MATUGEN_TMPL_DIR"

REPO_KVCONFIG="$SCRIPT_DIR/qt/pywal.kvconfig"
TEMPLATE_KVCONFIG="$MATUGEN_TMPL_DIR/pywal.kvconfig"
if [[ -L "$TEMPLATE_KVCONFIG" || ! -f "$TEMPLATE_KVCONFIG" ]]; then
    [[ -f "$REPO_KVCONFIG" ]] && { rm -f "$TEMPLATE_KVCONFIG"; cp -f "$REPO_KVCONFIG" "$TEMPLATE_KVCONFIG"; }
fi

ACTIVE_KVCONFIG="${XDG_CACHE_HOME:-$HOME/.cache}/wal/pywal.kvconfig"
MATUGEN_COLORS="${XDG_CACHE_HOME:-$HOME/.cache}/wal/matugen_colors.json"

# Si el kvconfig activo no existe o contiene placeholders sin compilar ({{colors.),
# regenerarlo con matugen json
if [[ ! -f "$ACTIVE_KVCONFIG" ]] || grep -q '\{\{colors\.' "$ACTIVE_KVCONFIG" 2>/dev/null; then
    if [[ -f "$MATUGEN_COLORS" && -f "$MATUGEN_CFG" ]] && command -v matugen >/dev/null 2>&1; then
        matugen json "$MATUGEN_COLORS" -c "$MATUGEN_CFG" -q 2>/dev/null || true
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

# B) Modificar plantilla mutable de matugen en ~/.config/matugen/templates/
if [[ -f "$TEMPLATE_KVCONFIG" ]]; then
    sed -i -E \
        -e "s/^[[:space:]]*reduce_window_opacity=.*/reduce_window_opacity=$REDUCE_WIN/" \
        -e "s/^[[:space:]]*reduce_menu_opacity=.*/reduce_menu_opacity=$REDUCE_MENU/" \
        -e "s/^[[:space:]]*translucent_windows=.*/translucent_windows=true/" \
        -e "s/^[[:space:]]*blur_translucent=.*/blur_translucent=true/" \
        "$TEMPLATE_KVCONFIG"
fi

# C) Actualizar opacidad dinámica de subfondos de botones (píldoras de toolbar en Dolphin) y lineedits
PILL_ALPHA=$(LC_ALL=C awk -v op="$OPACITY" 'BEGIN { a = (op / 100) * 0.40 + 0.05; printf "%.2f", (a > 0.60 ? 0.60 : (a < 0.12 ? 0.12 : a)) }')
ACTIVE_SVG="${XDG_CACHE_HOME:-$HOME/.cache}/wal/pywal.svg"
REPO_SVG="$SCRIPT_DIR/qt/pywal.svg"
TEMPLATE_SVG="$MATUGEN_TMPL_DIR/pywal.svg"
if [[ -L "$TEMPLATE_SVG" || ! -f "$TEMPLATE_SVG" ]]; then
    [[ -f "$REPO_SVG" ]] && { rm -f "$TEMPLATE_SVG"; cp -f "$REPO_SVG" "$TEMPLATE_SVG"; }
fi

if [[ ! -f "$ACTIVE_SVG" ]] || grep -q '\{\{colors\.' "$ACTIVE_SVG" 2>/dev/null; then
    if [[ -f "$MATUGEN_COLORS" && -f "$MATUGEN_CFG" ]] && command -v matugen >/dev/null 2>&1; then
        matugen json "$MATUGEN_COLORS" -c "$MATUGEN_CFG" -q 2>/dev/null || true
    fi
fi

_patch_svg_pill_alpha() {
    local svg_path="$1"
    local alpha_val="$2"
    [[ -f "$svg_path" ]] || return 0
    local tmp
    tmp=$(mktemp)
    LC_ALL=C awk -v alpha="$alpha_val" '
        /id="(rect1629|rect1626|rect1595|path1592|rect1607|path1604|rect43255|rect43257|rect43253|rect43263)"/ {
            if ($0 ~ /fill-opacity:[[:space:]]*[0-9.]+/) {
                gsub(/fill-opacity:[[:space:]]*[0-9.]+/, "fill-opacity:" alpha)
            } else if ($0 ~ /style="/) {
                sub(/style="/, "style=\"fill-opacity:" alpha ";")
            }
        }
        { print }
    ' "$svg_path" > "$tmp" && mv -f "$tmp" "$svg_path" || rm -f "$tmp"
}

_patch_svg_pill_alpha "$ACTIVE_SVG" "$PILL_ALPHA"
_patch_svg_pill_alpha "$TEMPLATE_SVG" "$PILL_ALPHA"

# Activa tema Kvantum de forma headless/segura sin abrir GUI si falta caché aún
_activate_kvantum_theme() {
    local theme="${1:-pywal}"
    local kv_dir="${XDG_CONFIG_HOME:-$HOME/.config}/Kvantum"
    local kv_conf="$kv_dir/kvantum.kvconfig"
    local kv_theme_cfg="$kv_dir/$theme/$theme.kvconfig"
    local kv_theme_svg="$kv_dir/$theme/$theme.svg"

    # Solo invocar kvantummanager (headless) si el tema resuelto existe y es legible;
    # en caso de archivo faltante o symlink roto, kvantummanager abre su GUI y bloquea.
    if [[ -s "$kv_theme_cfg" && -s "$kv_theme_svg" ]] && command -v kvantummanager >/dev/null 2>&1; then
        QT_QPA_PLATFORM=offscreen timeout 3 kvantummanager --set "$theme" </dev/null >/dev/null 2>&1 && return 0 || true
    fi

    mkdir -p "$kv_dir"
    local tmp
    tmp=$(mktemp)
    if [[ -f "$kv_conf" ]]; then
        LC_ALL=C awk -v th="$theme" '
            /^\[/ {
                if (in_gen && !done_th) { print "theme=" th; done_th = 1 }
                sec = $0
                gsub(/[[:space:]]/, "", sec)
                in_gen = (sec == "[General]")
                if (in_gen) seen_gen = 1
            }
            in_gen && /^[[:space:]]*theme[[:space:]]*=/ {
                print "theme=" th
                done_th = 1
                next
            }
            { print }
            END {
                if (in_gen && !done_th) print "theme=" th
                else if (!seen_gen) { print "[General]\ntheme=" th }
            }
        ' "$kv_conf" > "$tmp" && mv -f "$tmp" "$kv_conf" || rm -f "$tmp"
    else
        printf '[General]\ntheme=%s\n' "$theme" > "$tmp" && mv -f "$tmp" "$kv_conf" || rm -f "$tmp"
    fi
}

# Notificar a Kvantum
_activate_kvantum_theme "pywal"

# 3. Actualizar GTK (CripertoGTK - GTK3 y GTK4)
GTK_PYWAL_SCRIPT="$SCRIPT_DIR/gtk/gtk-pywal.sh"
if [[ -f "$GTK_PYWAL_SCRIPT" && -x "$GTK_PYWAL_SCRIPT" ]]; then
    # Pasar el porcentaje y activar hot-reload de estilos GTK
    "$GTK_PYWAL_SCRIPT" "$OPACITY" 1
fi

# 4. Actualizar Terminales (Kitty, Ghostty, Alacritty, Foot, WezTerm)
XDG_CFG="${XDG_CONFIG_HOME:-$HOME/.config}"
USR_NAME="${USER:-$(id -un)}"
TERM_OPACITY=$(LC_ALL=C awk -v op="$OPACITY" 'BEGIN { printf "%.2f", op / 100 }')

KITTY_CONF="$XDG_CFG/kitty/kitty.conf"
if [[ -f "$KITTY_CONF" ]]; then
    if grep -E -q '^[[:space:]]*background_opacity[[:space:]]+' "$KITTY_CONF"; then
        sed -i -E "s/^[[:space:]]*background_opacity[[:space:]]+[0-9.]+/background_opacity $TERM_OPACITY/" "$KITTY_CONF"
    else
        printf '\nbackground_opacity %s\n' "$TERM_OPACITY" >> "$KITTY_CONF"
    fi
    # Notificar a todas las instancias en ejecución para que recarguen en caliente
    pkill -x -USR1 -u "$USR_NAME" kitty 2>/dev/null || true
fi

GHOSTTY_CONF="$XDG_CFG/ghostty/config"
if [[ -f "$GHOSTTY_CONF" ]]; then
    if grep -E -q '^[[:space:]]*background-opacity[[:space:]]*=' "$GHOSTTY_CONF"; then
        sed -i -E "s|^[[:space:]]*background-opacity[[:space:]]*=.*|background-opacity = $TERM_OPACITY|" "$GHOSTTY_CONF"
    else
        printf '\nbackground-opacity = %s\n' "$TERM_OPACITY" >> "$GHOSTTY_CONF"
    fi
    pkill -x -USR2 -u "$USR_NAME" ghostty 2>/dev/null || true
fi

ALACRITTY_CONF="$XDG_CFG/alacritty/alacritty.toml"
if [[ -f "$ALACRITTY_CONF" ]]; then
    tmp_ala=$(mktemp)
    LC_ALL=C awk -v op="$TERM_OPACITY" '
        /^\[/ {
            if (sec == "[window]" && !done_op) { print "opacity = " op; done_op = 1 }
            sec = $0
            sub(/[[:space:]]*#.*/, "", sec)
            gsub(/[[:space:]]+/, "", sec)
        }
        sec == "[window]" && /^[[:space:]]*opacity[[:space:]]*=/ {
            print "opacity = " op
            done_op = 1
            next
        }
        { print }
        END {
            if (sec == "[window]" && !done_op) print "opacity = " op
            else if (!done_op) { print "\n[window]\nopacity = " op }
        }
    ' "$ALACRITTY_CONF" > "$tmp_ala" && mv -f "$tmp_ala" "$ALACRITTY_CONF" || rm -f "$tmp_ala"
fi

FOOT_CONF="$XDG_CFG/foot/foot.ini"
if [[ -f "$FOOT_CONF" ]]; then
    tmp_foot=$(mktemp)
    LC_ALL=C awk -v op="$TERM_OPACITY" '
        function flush_pending() {
            if (sec == "[colors-dark]" && !done_dark) { print "alpha=" op; done_dark = 1 }
            if (sec == "[colors-light]" && !done_light) { print "alpha=" op; done_light = 1 }
        }
        /^\[/ {
            flush_pending()
            sec = $0
            sub(/[[:space:]]*#.*/, "", sec)
            gsub(/[[:space:]]+/, "", sec)
            if (sec == "[colors]") {
                sec = "[colors-dark]"
                $0 = "[colors-dark]"
            }
            if (sec == "[colors-dark]") seen_dark = 1
            if (sec == "[colors-light]") seen_light = 1
        }
        sec == "[colors-dark]" && /^[[:space:]]*alpha[[:space:]]*=/ {
            print "alpha=" op
            done_dark = 1
            next
        }
        sec == "[colors-light]" && /^[[:space:]]*alpha[[:space:]]*=/ {
            print "alpha=" op
            done_light = 1
            next
        }
        { print }
        END {
            flush_pending()
            if (!seen_dark) { print "\n[colors-dark]\nalpha=" op }
            if (!seen_light) { print "\n[colors-light]\nalpha=" op }
        }
    ' "$FOOT_CONF" > "$tmp_foot" && mv -f "$tmp_foot" "$FOOT_CONF" || rm -f "$tmp_foot"
fi

WEZTERM_CONF="$XDG_CFG/wezterm/wezterm.lua"
if [[ -f "$WEZTERM_CONF" ]]; then
    sed -i -E "s|^[[:space:]]*config\.window_background_opacity[[:space:]]*=.*|config.window_background_opacity = $TERM_OPACITY|" "$WEZTERM_CONF"
fi

echo "OK: opacidad de ventanas sincronizada → $OPACITY% (Kvantum reduce: $REDUCE_WIN%, GTK/Terminales alpha: $TERM_OPACITY)"
