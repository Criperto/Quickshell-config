#!/bin/bash
# Aplica tema y tamaño de cursor: edita env.lua por regex (sin hardcodear líneas),
# sincroniza GSettings y dispara hyprctl reload.
# Uso: apply-cursor-theme.sh <NombreTema> <Tamaño>
set -eu
THEME="${1:?theme required}"
SIZE="${2:?size required}"
ENVFILE="$HOME/.config/hypr/env.lua"

if [ ! -f "$ENVFILE" ]; then
    echo "ERROR: $ENVFILE no existe" >&2
    exit 1
fi

# Escape para sed (cubre /,&,|)
T=$(printf '%s' "$THEME" | sed -e 's/[\/&|]/\\&/g')
S=$(printf '%s' "$SIZE"  | sed -e 's/[\/&|]/\\&/g')

# Patrón: (hl.env("KEY",<ws>")<viejo>(")) → preserva whitespace original.
sed -i -E "s|(hl\.env\(\"XCURSOR_THEME\",[[:space:]]*\")[^\"]*(\"\))|\1$T\2|"    "$ENVFILE"
sed -i -E "s|(hl\.env\(\"XCURSOR_SIZE\",[[:space:]]*\")[^\"]*(\"\))|\1$S\2|"      "$ENVFILE"
sed -i -E "s|(hl\.env\(\"HYPRCURSOR_THEME\",[[:space:]]*\")[^\"]*(\"\))|\1$T\2|" "$ENVFILE"
sed -i -E "s|(hl\.env\(\"HYPRCURSOR_SIZE\",[[:space:]]*\")[^\"]*(\"\))|\1$S\2|"   "$ENVFILE"

# GSettings (GTK + apps XDG)
gsettings set org.gnome.desktop.interface cursor-theme "$THEME" 2>/dev/null || true
gsettings set org.gnome.desktop.interface cursor-size  "$SIZE"  2>/dev/null || true

# Sesión Hyprland viva: setcursor cambia inmediato, reload aplica env.lua.
hyprctl setcursor "$THEME" "$SIZE" 2>/dev/null || true
hyprctl reload 2>/dev/null || true

echo "OK: cursor aplicado → $THEME ($SIZE px)"
