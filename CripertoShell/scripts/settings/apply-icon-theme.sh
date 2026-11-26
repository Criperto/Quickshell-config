#!/bin/bash
# Aplica tema de iconos para GTK 2/3/4, qt5ct, qt6ct y GSettings.
# Uso: apply-icon-theme.sh <NombreTema>
set -eu
THEME="${1:?theme required}"
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=../lib/ini-helper.sh
source "$SCRIPT_DIR/../lib/ini-helper.sh"

XDG_CFG="${XDG_CONFIG_HOME:-$HOME/.config}"
XDG_CACHE="${XDG_CACHE_HOME:-$HOME/.cache}"

# GTK 3 y GTK 4
_set_ini_key "$XDG_CFG/gtk-3.0/settings.ini" "Settings" "gtk-icon-theme-name" "$THEME"
_set_ini_key "$XDG_CFG/gtk-4.0/settings.ini" "Settings" "gtk-icon-theme-name" "$THEME"

# GTK 2
_set_flat_kv "$HOME/.gtkrc-2.0" "gtk-icon-theme-name" "\"$THEME\""

# qt6ct y qt5ct
_set_ini_key "$XDG_CFG/qt6ct/qt6ct.conf" "Appearance" "icon_theme" "$THEME"
_set_ini_key "$XDG_CFG/qt5ct/qt5ct.conf" "Appearance" "icon_theme" "$THEME"

# GSettings (GTK apps + apps que respetan XDG)
if command -v gsettings >/dev/null 2>&1; then
    gsettings set org.gnome.desktop.interface icon-theme "$THEME" 2>/dev/null || true
fi

# Cache que usa IconResolver del shell
mkdir -p "$XDG_CACHE/quickshell"
printf '%s\n' "$THEME" > "$XDG_CACHE/quickshell/qs-icon-theme.txt"

echo "OK: tema de iconos aplicado → $THEME"
