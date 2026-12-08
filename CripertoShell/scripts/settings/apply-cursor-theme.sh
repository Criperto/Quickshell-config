#!/bin/bash
# Aplica tema y tamaño de cursor:
#   1. Si existe ~/.config/hypr/env.lua, actualiza hl.env() por regex.
#   2. Aplica fallback universal XDG/GTK (~/.icons/default/index.theme, GTK 2/3/4, GSettings).
#   3. Si hay sesión Hyprland activa, dispara hyprctl setcursor (y reload si hubo env.lua).
# Uso: apply-cursor-theme.sh <NombreTema> <Tamaño>
set -eu
THEME="${1:?theme required}"
SIZE="${2:?size required}"
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=../lib/ini-helper.sh
source "$SCRIPT_DIR/../lib/ini-helper.sh"

XDG_CFG="${XDG_CONFIG_HOME:-$HOME/.config}"
HYPR_DIR="$XDG_CFG/hypr"
ENV_BASE="$HYPR_DIR/defaults/env.lua"
[ -f "$ENV_BASE" ] || ENV_BASE="$HYPR_DIR/env.lua"
ENVFILE="$HYPR_DIR/local/env.local.lua"
HAS_ENV_LUA=0

# Escape para sed (cubre /,&,|)
T=$(_esc_sed "$THEME")
S=$(_esc_sed "$SIZE")

_upsert_hypr_env() {
    local file="$1"
    local key="$2"
    local val="$3"
    local tmp="${file}.tmp.$$"
    awk -v k="$key" -v v="$val" '
        BEGIN { done = 0 }
        !done && $0 ~ "^[[:space:]]*hl\\.env\\(\"" k "\"[[:space:]]*," {
            printf "hl.env(\"%s\", \"%s\")\n", k, v
            done = 1
            next
        }
        { print }
        END {
            if (!done) printf "hl.env(\"%s\", \"%s\")\n", k, v
        }
    ' "$file" > "$tmp" && mv -f "$tmp" "$file"
}

if [ -f "$ENVFILE" ] || [ -f "$ENV_BASE" ]; then
    HAS_ENV_LUA=1
    mkdir -p "$HYPR_DIR/local"
    [ -f "$ENVFILE" ] || printf '%s\n' '-- Overrides locales de entorno (CripertoShell)' > "$ENVFILE"
    _upsert_hypr_env "$ENVFILE" "XCURSOR_THEME" "$THEME"
    _upsert_hypr_env "$ENVFILE" "XCURSOR_SIZE" "$SIZE"
    _upsert_hypr_env "$ENVFILE" "HYPRCURSOR_THEME" "$THEME"
    _upsert_hypr_env "$ENVFILE" "HYPRCURSOR_SIZE" "$SIZE"
else
    echo "INFO: $ENVFILE no existe; aplicando cursor_fallback universal XDG/GTK" >&2
fi

_set_ini_key "$HOME/.icons/default/index.theme" "Icon Theme" "Inherits" "$THEME"
_set_ini_key "$HOME/.icons/default/index.theme" "Icon Theme" "Size" "$SIZE"

# GTK 3 y GTK 4
_set_ini_key "$XDG_CFG/gtk-3.0/settings.ini" "Settings" "gtk-cursor-theme-name" "$THEME"
_set_ini_key "$XDG_CFG/gtk-3.0/settings.ini" "Settings" "gtk-cursor-theme-size" "$SIZE"
_set_ini_key "$XDG_CFG/gtk-4.0/settings.ini" "Settings" "gtk-cursor-theme-name" "$THEME"
_set_ini_key "$XDG_CFG/gtk-4.0/settings.ini" "Settings" "gtk-cursor-theme-size" "$SIZE"

# GTK 2
GTK2_RC="$HOME/.gtkrc-2.0"
[ -f "$GTK2_RC" ] || : > "$GTK2_RC"
if grep -q '^gtk-cursor-theme-name' "$GTK2_RC"; then
    sed -i "s|^gtk-cursor-theme-name=.*|gtk-cursor-theme-name=\"$T\"|" "$GTK2_RC"
else
    printf 'gtk-cursor-theme-name="%s"\n' "$THEME" >> "$GTK2_RC"
fi
if grep -q '^gtk-cursor-theme-size' "$GTK2_RC"; then
    sed -i "s|^gtk-cursor-theme-size=.*|gtk-cursor-theme-size=$S|" "$GTK2_RC"
else
    printf 'gtk-cursor-theme-size=%s\n' "$SIZE" >> "$GTK2_RC"
fi

# GSettings (GTK + apps XDG)
if command -v gsettings >/dev/null 2>&1; then
    gsettings set org.gnome.desktop.interface cursor-theme "$THEME" 2>/dev/null || true
    gsettings set org.gnome.desktop.interface cursor-size  "$SIZE"  2>/dev/null || true
fi

# Sesión Hyprland viva (si está corriendo)
if [ -n "${HYPRLAND_INSTANCE_SIGNATURE:-}" ] && command -v hyprctl >/dev/null 2>&1; then
    hyprctl setcursor "$THEME" "$SIZE" 2>/dev/null || true
    [ "$HAS_ENV_LUA" -eq 1 ] && hyprctl reload 2>/dev/null || true
fi

# Propagar variables de cursor a systemd user si UWSM está activo
if command -v uwsm >/dev/null 2>&1 && uwsm check is-active >/dev/null 2>&1 && command -v systemctl >/dev/null 2>&1; then
    XCURSOR_THEME="$THEME" XCURSOR_SIZE="$SIZE" HYPRCURSOR_THEME="$THEME" HYPRCURSOR_SIZE="$SIZE" \
        systemctl --user import-environment XCURSOR_THEME XCURSOR_SIZE HYPRCURSOR_THEME HYPRCURSOR_SIZE 2>/dev/null || true
fi

echo "OK: cursor aplicado → $THEME ($SIZE px)"
