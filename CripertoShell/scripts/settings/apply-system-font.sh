#!/bin/bash
# Aplica configuración de fuentes para GTK 2/3/4, qt5ct, qt6ct, GSettings y terminales (Kitty, Ghostty, Alacritty, Foot, WezTerm).
# Uso: apply-system-font.sh <Family> <Size> <MonoFamily> <MonoSize>
set -eu

FAMILY="${1:?family required}"
SIZE="${2:?size required}"
MONO_FAMILY="${3:?monospace family required}"
MONO_SIZE="${4:?monospace size required}"

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=../lib/ini-helper.sh
source "$SCRIPT_DIR/../lib/ini-helper.sh"

XDG_CFG="${XDG_CONFIG_HOME:-$HOME/.config}"
FONT_VAL="$FAMILY $SIZE"
USR_NAME="${USER:-$(id -un)}"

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

ESC_MONO=$(_esc_sed "$MONO_FAMILY")
ESC_MSIZE=$(_esc_sed "$MONO_SIZE")
MONO_SIZE_DEC="$MONO_SIZE"
[[ "$MONO_SIZE_DEC" != *.* ]] && MONO_SIZE_DEC="${MONO_SIZE_DEC}.0"
ESC_MSIZE_DEC=$(_esc_sed "$MONO_SIZE_DEC")
QM_MONO="${MONO_FAMILY//\\/\\\\}"
QM_MONO="${QM_MONO//\"/\\\"}"

# Kitty Terminal
KITTY_CONF="$XDG_CFG/kitty/kitty.conf"
if [ -f "$KITTY_CONF" ]; then
    if grep -q '^font_family' "$KITTY_CONF"; then
        sed -i "s|^font_family.*|font_family      $ESC_MONO|" "$KITTY_CONF"
    else
        printf '\nfont_family      %s\n' "$MONO_FAMILY" >> "$KITTY_CONF"
    fi
    if grep -q '^font_size' "$KITTY_CONF"; then
        sed -i "s|^font_size.*|font_size        ${ESC_MSIZE_DEC}|" "$KITTY_CONF"
    else
        printf 'font_size        %s\n' "$MONO_SIZE_DEC" >> "$KITTY_CONF"
    fi
    sed -i "s|^bold_font.*|bold_font        auto|" "$KITTY_CONF" 2>/dev/null || true
    sed -i "s|^italic_font.*|italic_font        auto|" "$KITTY_CONF" 2>/dev/null || true
    sed -i "s|^bold_italic_font.*|bold_italic_font auto|" "$KITTY_CONF" 2>/dev/null || true

    pkill -x -USR1 -u "$USR_NAME" kitty 2>/dev/null || true
fi

# Ghostty Terminal
GHOSTTY_CONF="$XDG_CFG/ghostty/config"
if [ -f "$GHOSTTY_CONF" ]; then
    if grep -E -q '^[[:space:]]*font-family[[:space:]]*=' "$GHOSTTY_CONF"; then
        sed -i -E "s|^[[:space:]]*font-family[[:space:]]*=.*|font-family = $ESC_MONO|" "$GHOSTTY_CONF"
    else
        printf '\nfont-family = %s\n' "$MONO_FAMILY" >> "$GHOSTTY_CONF"
    fi
    if grep -E -q '^[[:space:]]*font-size[[:space:]]*=' "$GHOSTTY_CONF"; then
        sed -i -E "s|^[[:space:]]*font-size[[:space:]]*=.*|font-size = $ESC_MSIZE|" "$GHOSTTY_CONF"
    else
        printf 'font-size = %s\n' "$MONO_SIZE" >> "$GHOSTTY_CONF"
    fi
    pkill -x -USR2 -u "$USR_NAME" ghostty 2>/dev/null || true
fi

# Alacritty Terminal (TOML con recarga en vivo)
ALACRITTY_CONF="$XDG_CFG/alacritty/alacritty.toml"
if [ -f "$ALACRITTY_CONF" ]; then
    tmp_ala=$(mktemp)
    LC_ALL=C awk -v fam="$QM_MONO" -v sz="$MONO_SIZE_DEC" '
        /^\[/ {
            if (sec == "[font]" && !done_sz) { print "size = " sz; done_sz = 1 }
            if (sec == "[font.normal]" && !done_fam) { print "family = \"" fam "\""; done_fam = 1 }
            sec = $0
            sub(/[[:space:]]*#.*/, "", sec)
            gsub(/[[:space:]]+/, "", sec)
        }
        sec == "[font]" && /^[[:space:]]*size[[:space:]]*=/ {
            print "size = " sz
            done_sz = 1
            next
        }
        sec == "[font.normal]" && /^[[:space:]]*family[[:space:]]*=/ {
            print "family = \"" fam "\""
            done_fam = 1
            next
        }
        { print }
        END {
            if (sec == "[font]" && !done_sz) print "size = " sz
            if (sec == "[font.normal]" && !done_fam) print "family = \"" fam "\""
            if (!done_sz) { print "\n[font]\nsize = " sz }
            if (!done_fam) { print "\n[font.normal]\nfamily = \"" fam "\"\nstyle = \"Regular\"" }
        }
    ' "$ALACRITTY_CONF" > "$tmp_ala" && mv -f "$tmp_ala" "$ALACRITTY_CONF" || rm -f "$tmp_ala"
fi

# Foot Terminal (INI)
FOOT_CONF="$XDG_CFG/foot/foot.ini"
if [ -f "$FOOT_CONF" ]; then
    _set_ini_key "$FOOT_CONF" "main" "font" "$MONO_FAMILY:size=$MONO_SIZE"
fi

# WezTerm (Lua con recarga en vivo)
WEZTERM_CONF="$XDG_CFG/wezterm/wezterm.lua"
if [ -f "$WEZTERM_CONF" ]; then
    tmp_wez=$(mktemp)
    LC_ALL=C awk -v fam="$QM_MONO" -v sz="$MONO_SIZE_DEC" '
        /^[[:space:]]*config\.font[[:space:]]*=/ {
            print "config.font = wezterm.font(\"" fam "\")"
            next
        }
        /^[[:space:]]*config\.font_size[[:space:]]*=/ {
            print "config.font_size = " sz
            next
        }
        { print }
    ' "$WEZTERM_CONF" > "$tmp_wez" && mv -f "$tmp_wez" "$WEZTERM_CONF" || rm -f "$tmp_wez"
fi

echo "OK: fuentes del sistema aplicadas"
