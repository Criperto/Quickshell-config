#!/bin/bash
# Aplica tema y tamaño de cursor:
#   1. Si existe ~/.config/hypr/env.lua, actualiza hl.env() por regex.
#   2. Aplica fallback universal XDG/GTK (~/.icons/default/index.theme, GTK 2/3/4, GSettings).
#   3. Si hay sesión Hyprland activa, dispara hyprctl setcursor (y reload si hubo env.lua).
# Uso: apply-cursor-theme.sh <NombreTema> <Tamaño>
set -eu
THEME="${1:?theme required}"
SIZE="${2:?size required}"
XDG_CFG="${XDG_CONFIG_HOME:-$HOME/.config}"
ENVFILE="$XDG_CFG/hypr/env.lua"
HAS_ENV_LUA=0

# Escape para sed (cubre /,&,|)
T=$(printf '%s' "$THEME" | sed -e 's/[\/&|]/\\&/g')
S=$(printf '%s' "$SIZE"  | sed -e 's/[\/&|]/\\&/g')

if [ -f "$ENVFILE" ]; then
    HAS_ENV_LUA=1
    # Patrón: (hl.env("KEY",<ws>")<viejo>(")) → preserva whitespace original.
    sed -i -E "s|(hl\.env\(\"XCURSOR_THEME\",[[:space:]]*\")[^\"]*(\"\))|\1$T\2|"    "$ENVFILE"
    sed -i -E "s|(hl\.env\(\"XCURSOR_SIZE\",[[:space:]]*\")[^\"]*(\"\))|\1$S\2|"      "$ENVFILE"
    sed -i -E "s|(hl\.env\(\"HYPRCURSOR_THEME\",[[:space:]]*\")[^\"]*(\"\))|\1$T\2|" "$ENVFILE"
    sed -i -E "s|(hl\.env\(\"HYPRCURSOR_SIZE\",[[:space:]]*\")[^\"]*(\"\))|\1$S\2|"   "$ENVFILE"
else
    echo "INFO: $ENVFILE no existe; aplicando cursor_fallback universal XDG/GTK" >&2
fi

# ── Fallback universal: ~/.icons/default/index.theme ────────────────────────
_set_ini_key() {
    local file="$1" section="$2" key="$3" val="$4"
    mkdir -p "$(dirname "$file")"
    [ -f "$file" ] || printf '[%s]\n' "$section" > "$file"
    if grep -q "^${key}=" "$file"; then
        sed -i "s|^${key}=.*|${key}=${val}|" "$file"
    elif grep -q "^\[${section}\]" "$file"; then
        sed -i "/^\[${section}\]/a ${key}=${val}" "$file"
    else
        printf '\n[%s]\n%s=%s\n' "$section" "$key" "$val" >> "$file"
    fi
}

_set_ini_key "$HOME/.icons/default/index.theme" "Icon Theme" "Inherits" "$THEME"
_set_ini_key "$HOME/.icons/default/index.theme" "Icon Theme" "Size" "$SIZE"

# ── GTK 3 y GTK 4 ───────────────────────────────────────────────────────────
_set_ini_key "$XDG_CFG/gtk-3.0/settings.ini" "Settings" "gtk-cursor-theme-name" "$THEME"
_set_ini_key "$XDG_CFG/gtk-3.0/settings.ini" "Settings" "gtk-cursor-theme-size" "$SIZE"
_set_ini_key "$XDG_CFG/gtk-4.0/settings.ini" "Settings" "gtk-cursor-theme-name" "$THEME"
_set_ini_key "$XDG_CFG/gtk-4.0/settings.ini" "Settings" "gtk-cursor-theme-size" "$SIZE"

# ── GTK 2 ───────────────────────────────────────────────────────────────────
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

# ── GSettings (GTK + apps XDG) ──────────────────────────────────────────────
if command -v gsettings >/dev/null 2>&1; then
    gsettings set org.gnome.desktop.interface cursor-theme "$THEME" 2>/dev/null || true
    gsettings set org.gnome.desktop.interface cursor-size  "$SIZE"  2>/dev/null || true
fi

# ── Sesión Hyprland viva (si está corriendo) ────────────────────────────────
if [ -n "${HYPRLAND_INSTANCE_SIGNATURE:-}" ] && command -v hyprctl >/dev/null 2>&1; then
    hyprctl setcursor "$THEME" "$SIZE" 2>/dev/null || true
    [ "$HAS_ENV_LUA" -eq 1 ] && hyprctl reload 2>/dev/null || true
fi

echo "OK: cursor aplicado → $THEME ($SIZE px)"
