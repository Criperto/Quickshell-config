#!/bin/bash
# Aplica los colores de pywal al tema CripertoGTK (GTK3 y GTK4)
# Se llama desde wallpaper.sh después de que pywal genera los colores

THEME_GTK3=~/.local/share/themes/CripertoGTK/gtk-3.0/gtk-dark.css
THEME_GTK4=~/.local/share/themes/CripertoGTK/gtk-4.0/gtk-dark.css
OUT_GTK3=~/.config/gtk-3.0/gtk.css
OUT_GTK4=~/.config/gtk-4.0/gtk.css

# Leer colores de pywal
C0=$(sed -n '1p' ~/.cache/wal/colors)   # background oscuro
C1=$(sed -n '2p' ~/.cache/wal/colors)   # color1 rojo
C2=$(sed -n '3p' ~/.cache/wal/colors)   # color2 verde
C3=$(sed -n '4p' ~/.cache/wal/colors)   # color3 amarillo
C4=$(sed -n '5p' ~/.cache/wal/colors)   # color4 accent
C7=$(sed -n '8p' ~/.cache/wal/colors)   # color7 foreground
C8=$(sed -n '9p' ~/.cache/wal/colors)   # color8 bg alt (un poco más claro)

# GTK3
sed \
    -e 's|\.\./\.\./\.\./\.\./\.\./\.cache|../../.cache|g' \
    -e "s/#313744/$C0/g" \
    -e "s/#404859/$C0/g" \
    -e "s/#292e38/$C0/g" \
    -e "s/#282c37/$C0/g" \
    -e "s/#232733/$C0/g" \
    -e "s/#23272f/$C0/g" \
    -e "s/#171f36/$C0/g" \
    -e "s/#262b35/$C0/g" \
    -e "s/#1c1f26/$C0/g" \
    -e "s/#293046/$C8/g" \
    -e "s/#2b303b/$C8/g" \
    -e "s/#464b57/$C8/g" \
    -e "s/#438FFF/$C4/g" \
    -e "s/#438fff/$C4/g" \
    -e "s/#dbdee5/$C1/g" \
    -e "s/#bdc3d0/$C1/g" \
    -e "s/#FDD633/$C3/g" \
    -e "s/#F28B82/$C1/g" \
    -e "s/#81C995/$C2/g" \
    -e "s/\bwhite\b/$C7/g" \
    "$THEME_GTK3" > "$OUT_GTK3"

# GTK4
sed \
    -e 's|\.\./\.\./\.\./\.\./\.\./\.cache|../../.cache|g' \
    -e "s/#313744/$C0/g" \
    -e "s/#404859/$C0/g" \
    -e "s/#292e38/$C0/g" \
    -e "s/#282c37/$C0/g" \
    -e "s/#232733/$C0/g" \
    -e "s/#23272f/$C0/g" \
    -e "s/#171f36/$C0/g" \
    -e "s/#262b35/$C0/g" \
    -e "s/#1c1f26/$C0/g" \
    -e "s/#293046/$C8/g" \
    -e "s/#2b303b/$C8/g" \
    -e "s/#464b57/$C8/g" \
    -e "s/#438FFF/$C4/g" \
    -e "s/#438fff/$C4/g" \
    -e "s/#CF9DA6/$C1/g" \
    -e "s/#dbdee5/$C1/g" \
    -e "s/#bdc3d0/$C1/g" \
    -e "s/#FDD633/$C3/g" \
    -e "s/#F28B82/$C1/g" \
    -e "s/#81C995/$C2/g" \
    -e "s/\bwhite\b/$C7/g" \
    "$THEME_GTK4" > "$OUT_GTK4"

# Reiniciar portal GTK para aplicar cambios de tema
systemctl --user restart xdg-desktop-portal-gtk
