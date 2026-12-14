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

if [ -z "${DBUS_SESSION_BUS_ADDRESS:-}" ] && [ -S "${XDG_RUNTIME_DIR:-/run/user/$(id -u)}/bus" ]; then
    export DBUS_SESSION_BUS_ADDRESS="unix:path=${XDG_RUNTIME_DIR:-/run/user/$(id -u)}/bus"
fi

# GTK 3 y GTK 4
_set_ini_key "$XDG_CFG/gtk-3.0/settings.ini" "Settings" "gtk-icon-theme-name" "$THEME"
_set_ini_key "$XDG_CFG/gtk-4.0/settings.ini" "Settings" "gtk-icon-theme-name" "$THEME"

# GTK 2
_set_flat_kv "$HOME/.gtkrc-2.0" "gtk-icon-theme-name" "\"$THEME\""

# qt6ct y qt5ct
_set_ini_key "$XDG_CFG/qt6ct/qt6ct.conf" "Appearance" "icon_theme" "$THEME"
_set_ini_key "$XDG_CFG/qt5ct/qt5ct.conf" "Appearance" "icon_theme" "$THEME"

# xsettingsd (apps GTK3/XWayland residentes)
XSETTINGSD_CONF="$XDG_CFG/xsettingsd/xsettingsd.conf"
if [ -f "$XSETTINGSD_CONF" ]; then
    if grep -q '^Net/IconThemeName ' "$XSETTINGSD_CONF"; then
        ESC_THEME=$(_esc_sed "$THEME")
        sed -i "s|^Net/IconThemeName .*|Net/IconThemeName \"$ESC_THEME\"|" "$XSETTINGSD_CONF"
    else
        printf 'Net/IconThemeName "%s"\n' "$THEME" >> "$XSETTINGSD_CONF"
    fi
    if pgrep -x "xsettingsd" >/dev/null 2>&1; then
        pkill -HUP -x "xsettingsd" 2>/dev/null || true
    fi
fi

# GSettings (GTK apps + xdg-desktop-portal-gtk)
if command -v gsettings >/dev/null 2>&1 && [ -n "${DBUS_SESSION_BUS_ADDRESS:-}" ]; then
    gsettings set org.gnome.desktop.interface icon-theme "$THEME" 2>/dev/null || true
fi

# Cache atómica que usa IconResolver del shell y gtk-pywal.sh
mkdir -p "$XDG_CACHE/quickshell"
TMP_ICON_CACHE=$(mktemp "$XDG_CACHE/quickshell/.qs-icon-theme.XXXXXX")
if printf '%s\n' "$THEME" > "$TMP_ICON_CACHE"; then
    mv -f "$TMP_ICON_CACHE" "$XDG_CACHE/quickshell/qs-icon-theme.txt"
else
    rm -f "$TMP_ICON_CACHE"
fi

echo "OK: tema de iconos aplicado → $THEME"
