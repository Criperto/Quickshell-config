#!/bin/bash
# Aplica configuración de fuentes para GTK 2/3/4, qt5ct, qt6ct, GSettings y Kitty.
# Uso: apply-system-font.sh <Family> <Size> <MonoFamily> <MonoSize>
set -eu

FAMILY="${1:?family required}"
SIZE="${2:?size required}"
MONO_FAMILY="${3:?monospace family required}"
MONO_SIZE="${4:?monospace size required}"

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=lib/ini-helper.sh
source "$SCRIPT_DIR/lib/ini-helper.sh"

XDG_CFG="${XDG_CONFIG_HOME:-$HOME/.config}"
FONT_VAL="$FAMILY $SIZE"

# GTK 3 y GTK 4
_set_ini_key "$XDG_CFG/gtk-3.0/settings.ini" "Settings" "gtk-font-name" "$FONT_VAL"
_set_ini_key "$XDG_CFG/gtk-4.0/settings.ini" "Settings" "gtk-font-name" "$FONT_VAL"

# GTK 2
_set_flat_kv "$HOME/.gtkrc-2.0" "gtk-font-name" "\"$FONT_VAL\""

# qt5ct
_set_ini_key "$XDG_CFG/qt5ct/qt5ct.conf" "Fonts" "general" "\"$FAMILY,$SIZE,-1,5,50,0,0,0,0,0,Regular\""
_set_ini_key "$XDG_CFG/qt5ct/qt5ct.conf" "Fonts" "fixed" "\"$MONO_FAMILY,$MONO_SIZE,-1,5,50,0,0,0,0,0,Regular\""

# qt6ct
_set_ini_key "$XDG_CFG/qt6ct/qt6ct.conf" "Fonts" "general" "\"$FAMILY,$SIZE,-1,5,400,0,0,0,0,0,0,0,0,0,0,1,Regular,0,0\""
_set_ini_key "$XDG_CFG/qt6ct/qt6ct.conf" "Fonts" "fixed" "\"$MONO_FAMILY,$MONO_SIZE,-1,5,400,0,0,0,0,0,0,0,0,0,0,1,Regular,0,0\""

# GSettings
if command -v gsettings >/dev/null 2>&1; then
    gsettings set org.gnome.desktop.interface font-name "$FONT_VAL" 2>/dev/null || true
    gsettings set org.gnome.desktop.interface document-font-name "$FONT_VAL" 2>/dev/null || true
    gsettings set org.gnome.desktop.interface monospace-font-name "$MONO_FAMILY $MONO_SIZE" 2>/dev/null || true
fi

# Kitty Terminal
KITTY_CONF="$XDG_CFG/kitty/kitty.conf"
if [ -f "$KITTY_CONF" ]; then
    ESC_MONO=$(_esc_sed "$MONO_FAMILY")
    ESC_MSIZE=$(_esc_sed "$MONO_SIZE")
    if grep -q '^font_family' "$KITTY_CONF"; then
        sed -i "s|^font_family.*|font_family      $ESC_MONO|" "$KITTY_CONF"
    else
        printf '\nfont_family      %s\n' "$MONO_FAMILY" >> "$KITTY_CONF"
    fi
    if grep -q '^font_size' "$KITTY_CONF"; then
        sed -i "s|^font_size.*|font_size        ${ESC_MSIZE}.0|" "$KITTY_CONF"
    else
        printf 'font_size        %s.0\n' "$MONO_SIZE" >> "$KITTY_CONF"
    fi
    sed -i "s|^bold_font.*|bold_font        auto|" "$KITTY_CONF" 2>/dev/null || true
    sed -i "s|^italic_font.*|italic_font        auto|" "$KITTY_CONF" 2>/dev/null || true
    sed -i "s|^bold_italic_font.*|bold_italic_font auto|" "$KITTY_CONF" 2>/dev/null || true

    pkill -x -USR1 -u "${USER:-$(id -un)}" kitty 2>/dev/null || true
fi

echo "OK: fuentes del sistema aplicadas"
