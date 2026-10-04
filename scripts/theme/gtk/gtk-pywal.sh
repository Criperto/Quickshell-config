#!/bin/bash
# Aplica los colores de pywal al tema CripertoGTK (GTK3 y GTK4)
# Uso: ./gtk-pywal.sh [opacidad_0_100] [reiniciar_portal_0_o_1]
# Se llama desde wallpaper.sh tras pywal, y desde apply-window-opacity.sh

set -eu

THEME_GTK3=~/.local/share/themes/CripertoGTK/gtk-3.0/gtk-dark.css
THEME_GTK4=~/.local/share/themes/CripertoGTK/gtk-4.0/gtk-dark.css
OUT_GTK3=~/.config/gtk-3.0/gtk.css
OUT_GTK4=~/.config/gtk-4.0/gtk.css

OPACITY="${1:-}"
RESTART_PORTAL="${2:-1}"

# Leer opacidad de general.conf si no se especificó como argumento
if [ -z "$OPACITY" ]; then
    CONF="$HOME/.config/quickshell/config/general.conf"
    if [ -f "$CONF" ]; then
        OPACITY=$(grep -E '^[[:space:]]*panelOpacity[[:space:]]*=' "$CONF" 2>/dev/null | cut -d= -f2 | tr -d '[:space:]')
    fi
fi
OPACITY="${OPACITY:-80}"
if ! [[ "$OPACITY" =~ ^[0-9]+$ ]]; then OPACITY=80; fi
if [ "$OPACITY" -gt 100 ]; then OPACITY=100; fi
if [ "$OPACITY" -lt 10 ]; then OPACITY=10; fi

# Calcular canales alfa para capas
ALPHA=$(awk -v op="$OPACITY" 'BEGIN { printf "%.2f", op / 100 }')
ALPHA_HEADER=$(awk -v a="$ALPHA" 'BEGIN { h = a + 0.10; printf "%.2f", (h > 1.0 ? 1.0 : h) }')
ALPHA_CARD=$(awk -v a="$ALPHA" 'BEGIN { c = a + 0.08; printf "%.2f", (c > 1.0 ? 1.0 : c) }')
ALPHA_POPOVER=$(awk -v a="$ALPHA" 'BEGIN { p = a + 0.25; if (p < 0.85) p = 0.85; printf "%.2f", (p > 1.0 ? 1.0 : p) }')

# Leer colores de pywal
C0=$(sed -n '1p' ~/.cache/wal/colors 2>/dev/null || echo "#181818")   # background oscuro
C1=$(sed -n '2p' ~/.cache/wal/colors 2>/dev/null || echo "#e06c75")   # color1 rojo
C2=$(sed -n '3p' ~/.cache/wal/colors 2>/dev/null || echo "#98c379")   # color2 verde
C3=$(sed -n '4p' ~/.cache/wal/colors 2>/dev/null || echo "#e5c07b")   # color3 amarillo
C4=$(sed -n '5p' ~/.cache/wal/colors 2>/dev/null || echo "#61afef")   # color4 accent
C7=$(sed -n '8p' ~/.cache/wal/colors 2>/dev/null || echo "#abb2bf")   # color7 foreground
C8=$(sed -n '9p' ~/.cache/wal/colors 2>/dev/null || echo "#282c34")   # color8 bg alt

# ── GTK3 ───────────────────────────────────────────────────────────────────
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

# Anexar overrides dinámicos de opacidad para GTK3
cat <<EOF >> "$OUT_GTK3"

/* --- Dynamic Window Opacity Overrides ($OPACITY%) --- */
@define-color window_bg_color alpha(@theme_bg_color, $ALPHA);
@define-color view_bg_color alpha(@theme_bg_color, $ALPHA);
@define-color headerbar_bg_color alpha(@theme_bg_color, $ALPHA_HEADER);
@define-color card_bg_color alpha(@theme_bg_color, $ALPHA_CARD);
@define-color popover_bg_color alpha(@theme_bg_color, $ALPHA_POPOVER);

window,
window.background,
.background,
window.background.csd > box.vertical,
window.background > box.vertical,
window.csd > box.vertical,
window.background.csd > grid,
window.background > grid,
.nautilus-window placessidebar,
.nautilus-window .sidebar {
    background-color: @window_bg_color;
    border-radius: 12px;
}

headerbar,
headerbar:backdrop,
.titlebar,
.titlebar:backdrop,
toolbar:not(.osd),
.toolbar:not(.osd) {
    background-color: transparent;
    border-bottom: 1px solid rgba(255, 255, 255, 0.08);
    box-shadow: none;
}

window.background.popup,
window.popup {
    background-color: transparent;
    box-shadow: none;
}

window.background.popup menu,
window.background.popup .menu,
window.background.popup .context-menu,
menu,
.menu,
.context-menu {
    background-color: @popover_bg_color;
    border-radius: 12px;
    border: 1px solid rgba(255, 255, 255, 0.12);
    box-shadow: none;
    margin: 0;
}
EOF

# ── GTK4 ───────────────────────────────────────────────────────────────────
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

# Anexar overrides dinámicos de opacidad para GTK4
cat <<EOF >> "$OUT_GTK4"

/* --- Dynamic Window Opacity Overrides ($OPACITY%) --- */
@define-color window_bg_color alpha(@theme_bg_color, $ALPHA);
@define-color view_bg_color alpha(@theme_bg_color, $ALPHA);
@define-color headerbar_bg_color alpha(@theme_bg_color, $ALPHA_HEADER);
@define-color card_bg_color alpha(@theme_bg_color, $ALPHA_CARD);
@define-color popover_bg_color alpha(@theme_bg_color, $ALPHA_POPOVER);

window,
window.background,
.background,
.nautilus-window,
.nautilus-window.background,
.nautilus-window.background:backdrop {
    background-color: @window_bg_color;
}

/* En Nautilus, hacer transparentes todos los paneles, vistas, listas y encabezados
   para que la ventana entera tenga exactamente la misma transparencia limpia que la topbar */
.nautilus-window .sidebar-pane,
.nautilus-window navigation-split-view > .sidebar-pane,
.nautilus-window overlay-split-view > .sidebar-pane,
.nautilus-window placessidebar,
.nautilus-window flap.unfolded > placessidebar,
.nautilus-window .content-pane,
.nautilus-window toolbarview,
.nautilus-window scrolledwindow,
.nautilus-window scrolledwindow > viewport,
.nautilus-window .nautilus-grid-view,
.nautilus-window .nautilus-grid-view .view,
.nautilus-window .nautilus-grid-view child.activatable,
.nautilus-window .nautilus-grid-view child.activatable #NautilusViewCell,
.nautilus-window .nautilus-list-view,
.nautilus-window .nautilus-list-view columnview.view,
.nautilus-window .nautilus-list-view listview.view,
.nautilus-window .nautilus-list-view listview.view > row.activatable,
.nautilus-window .nautilus-network-view,
.nautilus-window placesview,
.nautilus-window placesview list,
.nautilus-window columnview.view > header,
.nautilus-window columnview.view > header > button,
.nautilus-window columnview.view > header > button:disabled {
    background-color: transparent;
    background-image: none;
    box-shadow: none;
}

/* Divisoria vertical sutil entre panel lateral y panel de contenido */
.nautilus-window .sidebar-pane,
.nautilus-window navigation-split-view > .sidebar-pane,
.nautilus-window overlay-split-view > .sidebar-pane {
    border-right: 1px solid rgba(255, 255, 255, 0.08);
}

/* Línea divisoria en encabezados de columna */
.nautilus-window columnview.view > header {
    border-bottom: 1px solid rgba(255, 255, 255, 0.08);
}

/* Hover y selección en la lista/cuadrícula de archivos */
.nautilus-window listview.view > row.activatable:hover,
.nautilus-window .nautilus-grid-view child.activatable:hover {
    background-color: alpha(currentColor, 0.07);
}

.nautilus-window listview.view > row.activatable:selected,
.nautilus-window .nautilus-grid-view child.activatable:selected {
    background-color: alpha(@accent_color, 0.35);
}

headerbar,
headerbar:backdrop,
.titlebar,
.titlebar:backdrop,
toolbar:not(.osd),
.toolbar:not(.osd) {
    background-color: transparent;
    border-bottom: 1px solid rgba(255, 255, 255, 0.08);
    box-shadow: none;
}

popover.background,
popover {
    background-color: transparent;
    box-shadow: none;
}

popover > contents,
.menu,
.context-menu {
    background-color: @popover_bg_color;
    border-radius: 12px;
    border: 1px solid rgba(255, 255, 255, 0.12);
    box-shadow: none;
}
EOF

# Reiniciar portal GTK solo si se solicitó explícitamente (default tras wallpaper/pywal)
if [ "$RESTART_PORTAL" = "1" ]; then
    systemctl --user restart xdg-desktop-portal-gtk 2>/dev/null || true
fi
