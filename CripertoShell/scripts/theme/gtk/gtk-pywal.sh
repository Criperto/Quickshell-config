#!/bin/bash
# Aplica los colores de pywal al tema CripertoGTK (GTK3 y GTK4)
# Uso: ./gtk-pywal.sh [opacidad_0_100] [hot_reload_0_o_1]
# Se llama desde wallpaper.sh tras pywal, y desde apply-window-opacity.sh

set -eu

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
THEME_DIR=~/.local/share/themes/CripertoGTK

# Asegurar que los iconos simbólicos propios del CSD existan en el tema instalado
if [ -d "$THEME_DIR/gtk-3.0/assets" ] && [ -d "$SCRIPT_DIR/CripertoGTK/gtk-3.0/assets" ]; then
    cp -f "$SCRIPT_DIR/CripertoGTK/gtk-3.0/assets"/window-*-symbolic.svg "$THEME_DIR/gtk-3.0/assets/" 2>/dev/null || true
fi
if [ -d "$THEME_DIR/gtk-4.0/assets/scalable" ] && [ -d "$SCRIPT_DIR/CripertoGTK/gtk-4.0/assets/scalable" ]; then
    cp -f "$SCRIPT_DIR/CripertoGTK/gtk-4.0/assets/scalable"/window-*-symbolic.svg "$THEME_DIR/gtk-4.0/assets/scalable/" 2>/dev/null || true
fi

# Sincronizar iconos personalizados de buscar y menú (...) al tema de iconos activo (GTK3/GTK4/Qt)
_resolve_active_icon_dir() {
    local theme=""
    if [ -r "$HOME/.cache/qs-icon-theme.txt" ]; then
        theme=$(head -n1 "$HOME/.cache/qs-icon-theme.txt" 2>/dev/null | tr -d '[:space:]')
    fi
    if [ -z "$theme" ] && command -v gsettings >/dev/null 2>&1; then
        theme=$(gsettings get org.gnome.desktop.interface icon-theme 2>/dev/null | tr -d "'[:space:]" || true)
    fi
    if [ -z "$theme" ] && [ -r "${XDG_CONFIG_HOME:-$HOME/.config}/gtk-3.0/settings.ini" ]; then
        theme=$(sed -n 's/^[[:space:]]*gtk-icon-theme-name[[:space:]]*=[[:space:]]*//p' "${XDG_CONFIG_HOME:-$HOME/.config}/gtk-3.0/settings.ini" | head -n1 | tr -d '[:space:]')
    fi
    [ -z "$theme" ] && return 0

    local base
    for base in "${XDG_DATA_HOME:-$HOME/.local/share}/icons" "$HOME/.icons"; do
        if [ -d "$base/$theme/actions" ] && [ -w "$base/$theme/actions" ]; then
            printf '%s' "$base/$theme"
            return 0
        fi
    done
}

ICON_SRC_DIR="$SCRIPT_DIR/../icons"
ACTIVE_ICON_DIR=$(_resolve_active_icon_dir)
if [ -d "$ICON_SRC_DIR" ] && [ -n "$ACTIVE_ICON_DIR" ] && [ -d "$ACTIVE_ICON_DIR/actions" ]; then
    ICONS_CHANGED=0
    sync_svg_sized() {
        local src="$1" dst="$2" sz="$3"
        [ -f "$src" ] && [ -d "$(dirname "$dst")" ] || return 0
        local tmp
        tmp=$(mktemp)
        sed "s/width=\"16\" height=\"16\"/width=\"${sz}\" height=\"${sz}\"/" "$src" > "$tmp"
        if ! cmp -s "$tmp" "$dst"; then
            cp -f "$tmp" "$dst"
            ICONS_CHANGED=1
        fi
        rm -f "$tmp"
    }
    sync_svg_sized "$ICON_SRC_DIR/edit-find-symbolic.svg" "$ACTIVE_ICON_DIR/actions/symbolic/edit-find-symbolic.svg" 16
    sync_svg_sized "$ICON_SRC_DIR/edit-find-symbolic.svg" "$ACTIVE_ICON_DIR/actions/16/edit-find.svg" 16
    sync_svg_sized "$ICON_SRC_DIR/edit-find-symbolic.svg" "$ACTIVE_ICON_DIR/actions/22/edit-find.svg" 22
    sync_svg_sized "$ICON_SRC_DIR/edit-find-symbolic.svg" "$ACTIVE_ICON_DIR/actions/24/edit-find.svg" 24
    sync_svg_sized "$ICON_SRC_DIR/edit-find-symbolic.svg" "$ACTIVE_ICON_DIR/actions/32/system-search.svg" 32
    sync_svg_sized "$ICON_SRC_DIR/edit-find-symbolic.svg" "$ACTIVE_ICON_DIR/status/22/system-search-symbolic.svg" 22
    sync_svg_sized "$ICON_SRC_DIR/edit-find-symbolic.svg" "$ACTIVE_ICON_DIR/status/24/system-search-symbolic.svg" 24

    sync_svg_sized "$ICON_SRC_DIR/open-menu-symbolic.svg" "$ACTIVE_ICON_DIR/actions/symbolic/open-menu-symbolic.svg" 16
    sync_svg_sized "$ICON_SRC_DIR/open-menu-symbolic.svg" "$ACTIVE_ICON_DIR/actions/symbolic/view-more-symbolic.svg" 16
    sync_svg_sized "$ICON_SRC_DIR/open-menu-symbolic.svg" "$ACTIVE_ICON_DIR/actions/16/open-menu.svg" 16
    sync_svg_sized "$ICON_SRC_DIR/open-menu-symbolic.svg" "$ACTIVE_ICON_DIR/actions/22/open-menu.svg" 22
    sync_svg_sized "$ICON_SRC_DIR/open-menu-symbolic.svg" "$ACTIVE_ICON_DIR/actions/24/open-menu.svg" 24

    # Chevrons de dirección (go-*, pan-*, status tiny arrows) alineados a CripertoShell/icons/chevron-{left,right,down}.svg
    for dir in symbolic; do
        sync_svg_sized "$ICON_SRC_DIR/go-previous-symbolic.svg" "$ACTIVE_ICON_DIR/actions/$dir/go-previous-symbolic.svg" 16
        sync_svg_sized "$ICON_SRC_DIR/go-next-symbolic.svg"     "$ACTIVE_ICON_DIR/actions/$dir/go-next-symbolic.svg" 16
        sync_svg_sized "$ICON_SRC_DIR/go-down-symbolic.svg"     "$ACTIVE_ICON_DIR/actions/$dir/go-down-symbolic.svg" 16
        sync_svg_sized "$ICON_SRC_DIR/go-up-symbolic.svg"       "$ACTIVE_ICON_DIR/actions/$dir/go-up-symbolic.svg" 16
        sync_svg_sized "$ICON_SRC_DIR/go-previous-symbolic.svg" "$ACTIVE_ICON_DIR/actions/$dir/pan-start-symbolic.svg" 16
        sync_svg_sized "$ICON_SRC_DIR/go-next-symbolic.svg"     "$ACTIVE_ICON_DIR/actions/$dir/pan-end-symbolic.svg" 16
        sync_svg_sized "$ICON_SRC_DIR/go-down-symbolic.svg"     "$ACTIVE_ICON_DIR/actions/$dir/pan-down-symbolic.svg" 16
        sync_svg_sized "$ICON_SRC_DIR/go-up-symbolic.svg"       "$ACTIVE_ICON_DIR/actions/$dir/pan-up-symbolic.svg" 16
        sync_svg_sized "$ICON_SRC_DIR/go-down-symbolic.svg"     "$ACTIVE_ICON_DIR/status/$dir/arrow-down-tiny-symbolic.svg" 16
        sync_svg_sized "$ICON_SRC_DIR/go-up-symbolic.svg"       "$ACTIVE_ICON_DIR/status/$dir/arrow-up-tiny-symbolic.svg" 16
    done
    for sz in 16 22 24 32; do
        sync_svg_sized "$ICON_SRC_DIR/go-previous-symbolic.svg" "$ACTIVE_ICON_DIR/actions/$sz/go-previous.svg" "$sz"
        sync_svg_sized "$ICON_SRC_DIR/go-next-symbolic.svg"     "$ACTIVE_ICON_DIR/actions/$sz/go-next.svg" "$sz"
        sync_svg_sized "$ICON_SRC_DIR/go-down-symbolic.svg"     "$ACTIVE_ICON_DIR/actions/$sz/go-down.svg" "$sz"
        sync_svg_sized "$ICON_SRC_DIR/go-up-symbolic.svg"       "$ACTIVE_ICON_DIR/actions/$sz/go-up.svg" "$sz"
        sync_svg_sized "$ICON_SRC_DIR/object-select-symbolic.svg" "$ACTIVE_ICON_DIR/actions/$sz/dialog-ok-apply.svg" "$sz"
    done

    # Icono de check (object-select, adw-entry-apply, check-plain, checkmark) alineado a CripertoShell/icons/check.svg
    sync_svg_sized "$ICON_SRC_DIR/object-select-symbolic.svg" "$ACTIVE_ICON_DIR/actions/symbolic/object-select-symbolic.svg" 16
    sync_svg_sized "$ICON_SRC_DIR/object-select-symbolic.svg" "$ACTIVE_ICON_DIR/actions/symbolic/adw-entry-apply-symbolic.svg" 16
    sync_svg_sized "$ICON_SRC_DIR/object-select-symbolic.svg" "$ACTIVE_ICON_DIR/actions/symbolic/check-plain-symbolic.svg" 16
    sync_svg_sized "$ICON_SRC_DIR/object-select-symbolic.svg" "$ACTIVE_ICON_DIR/status/symbolic/checkmark-symbolic.svg" 16
    sync_svg_sized "$ICON_SRC_DIR/object-select-symbolic.svg" "$ACTIVE_ICON_DIR/status/symbolic/theme-check-symbolic.svg" 16

    if [ "$ICONS_CHANGED" = "1" ]; then
        command -v gtk-update-icon-cache >/dev/null 2>&1 && gtk-update-icon-cache -f -q "$ACTIVE_ICON_DIR" 2>/dev/null || true
        command -v gtk4-update-icon-cache >/dev/null 2>&1 && gtk4-update-icon-cache -f -q "$ACTIVE_ICON_DIR" 2>/dev/null || true
    fi
fi

if [ -d "$THEME_DIR" ]; then
    SHELL_CHEVRON_DOWN="$SCRIPT_DIR/../../../icons/chevron-down.svg"
    if [ -f "$SHELL_CHEVRON_DOWN" ]; then
        for gtk_ver in gtk-3.0 gtk-4.0; do
            dst_chevron="$THEME_DIR/$gtk_ver/assets/scalable/chevron-down-symbolic.svg"
            if [ -d "$(dirname "$dst_chevron")" ] && ! cmp -s "$SHELL_CHEVRON_DOWN" "$dst_chevron"; then
                cp -f "$SHELL_CHEVRON_DOWN" "$dst_chevron"
            fi
        done
    fi

    SHELL_CHECK="$SCRIPT_DIR/../../../icons/check.svg"
    if [ -f "$SHELL_CHECK" ]; then
        for gtk_ver in gtk-3.0 gtk-4.0; do
            for check_asset in check-symbolic.svg check-symbolic@2.svg small-check-symbolic.svg small-check-symbolic@2.svg; do
                dst_check="$THEME_DIR/$gtk_ver/assets/scalable/$check_asset"
                if [ -d "$(dirname "$dst_check")" ] && ! cmp -s "$SHELL_CHECK" "$dst_check"; then
                    cp -f "$SHELL_CHECK" "$dst_check"
                fi
            done
        done
    fi
fi

SRC_GTK3="$THEME_DIR/gtk-3.0/gtk-dark.css.bak"
if [ ! -f "$SRC_GTK3" ] && [ -f "$THEME_DIR/gtk-3.0/gtk-dark.css" ]; then
    cp -n "$THEME_DIR/gtk-3.0/gtk-dark.css" "$SRC_GTK3"
fi

SRC_GTK4="$THEME_DIR/gtk-4.0/gtk-dark.css.bak"
if [ ! -f "$SRC_GTK4" ] && [ -f "$THEME_DIR/gtk-4.0/gtk-dark.css" ]; then
    cp -n "$THEME_DIR/gtk-4.0/gtk-dark.css" "$SRC_GTK4"
fi

OUT_GTK3="$THEME_DIR/gtk-3.0/gtk-dark.css"
OUT_GTK4=~/.config/gtk-4.0/gtk.css

# Evitar que ~/.config/gtk-3.0/gtk.css (PRIORITY_USER) tape la recarga dinámica de CripertoGTK
rm -f ~/.config/gtk-3.0/gtk.css
# Asegurar que ~/.config/gtk-4.0/gtk.css sea archivo real (no symlink al tema) y enlazar assets para url("assets/...")
mkdir -p ~/.config/gtk-4.0
[ -L "$OUT_GTK4" ] && rm -f "$OUT_GTK4"
if [ -d "$THEME_DIR/gtk-4.0/assets" ] && { [ -L ~/.config/gtk-4.0/assets ] || [ ! -e ~/.config/gtk-4.0/assets ]; }; then
    ln -sfn "$THEME_DIR/gtk-4.0/assets" ~/.config/gtk-4.0/assets
fi

OPACITY="${1:-}"
HOT_RELOAD="${2:-1}"

# Leer opacidad de general.conf si no se especificó como argumento
if [ -z "$OPACITY" ]; then
    CONF="${XDG_CONFIG_HOME:-$HOME/.config}/cripertoshell/general.conf"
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
ALPHA_POPOVER=$(awk -v a="$ALPHA" 'BEGIN { p = a + 0.08; if (p > 0.90) p = 0.90; if (p < 0.20) p = 0.20; printf "%.2f", p }')

# Leer colores de pywal
C0=$(sed -n '1p' ~/.cache/wal/colors 2>/dev/null || echo "#181818")   # background oscuro
C1=$(sed -n '2p' ~/.cache/wal/colors 2>/dev/null || echo "#e06c75")   # color1 rojo
C2=$(sed -n '3p' ~/.cache/wal/colors 2>/dev/null || echo "#98c379")   # color2 verde
C3=$(sed -n '4p' ~/.cache/wal/colors 2>/dev/null || echo "#e5c07b")   # color3 amarillo
C4=$(sed -n '5p' ~/.cache/wal/colors 2>/dev/null || echo "#61afef")   # color4 accent
C7=$(sed -n '8p' ~/.cache/wal/colors 2>/dev/null || echo "#abb2bf")   # color7 foreground
C8=$(sed -n '9p' ~/.cache/wal/colors 2>/dev/null || echo "#282c34")   # color8 bg alt

# ── GTK3 (directo en CripertoGTK para que gsettings pueda recargar en vivo) ──
sed \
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
    "$SRC_GTK3" > "$OUT_GTK3"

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
.background {
    background-color: @window_bg_color;
}

/* En GTK3 CSD estándar, window.background pinta desde debajo de la headerbar;
   quitar su radio superior evita muescas transparentes en los bordes bajo el topbar */
window.background.csd:not(.unified),
.background.csd:not(.unified) {
    border-top-left-radius: 0;
    border-top-right-radius: 0;
}

/* Pestañas (Tabs): mismo estilo limpio sin borde en el highlight activo */
tabbox > tab,
tabbox > tab:hover,
tabbox > tab:checked,
tabbox > tab:selected,
notebook > header tab,
notebook > header tab:hover,
notebook > header tab:checked,
notebook > header tab:selected {
    border-radius: 10px;
    border-color: transparent;
    box-shadow: none;
}

/* ViewSwitcher y StackSwitcher (ej. cabeceras tipo libhandy/GTK3): igualados al estilo limpio de pestañas */
headerbar.windowhandle viewswitcher,
headerbar stackswitcher,
viewswitcher {
    border: none;
    border-radius: 10px;
    background-color: transparent;
    background-image: none;
    box-shadow: none;
}

headerbar.windowhandle viewswitcher button:not(.titlebutton):not(.suggested-action):not(.destructive-action),
headerbar stackswitcher.linked:not(.vertical) > button:not(.suggested-action):not(.destructive-action),
headerbar stackswitcher > button:not(.suggested-action):not(.destructive-action),
viewswitcher button:not(.suggested-action):not(.destructive-action),
stackswitcher > button:not(.suggested-action):not(.destructive-action) {
    min-height: 24px;
    min-width: 24px;
    margin: 2px 2px;
    padding: 3px 10px;
    border: 1px solid transparent;
    border-radius: 10px;
    background-color: transparent;
    background-image: none;
    box-shadow: none;
    outline: none;
    animation: none;
    font-weight: 500;
    color: alpha(@theme_fg_color, 0.7);
    transition: all 75ms cubic-bezier(0, 0, 0.2, 1);
}

headerbar.windowhandle viewswitcher button:not(.titlebutton):not(.suggested-action):not(.destructive-action):hover,
headerbar stackswitcher.linked:not(.vertical) > button:not(.suggested-action):not(.destructive-action):hover,
headerbar stackswitcher > button:not(.suggested-action):not(.destructive-action):hover,
viewswitcher button:not(.suggested-action):not(.destructive-action):hover,
stackswitcher > button:not(.suggested-action):not(.destructive-action):hover {
    background-color: rgba(255, 255, 255, 0.04);
    background-image: none;
    border-color: transparent;
    box-shadow: none;
    animation: none;
    color: @theme_fg_color;
}

headerbar.windowhandle viewswitcher button:not(.titlebutton):not(.suggested-action):not(.destructive-action):active,
headerbar stackswitcher.linked:not(.vertical) > button:not(.suggested-action):not(.destructive-action):active,
headerbar stackswitcher > button:not(.suggested-action):not(.destructive-action):active,
viewswitcher button:not(.suggested-action):not(.destructive-action):active,
stackswitcher > button:not(.suggested-action):not(.destructive-action):active {
    background-color: rgba(255, 255, 255, 0.08);
    background-image: none;
    border-color: transparent;
    box-shadow: none;
    animation: none;
    color: @theme_fg_color;
}

headerbar.windowhandle viewswitcher button:not(.titlebutton):not(.suggested-action):not(.destructive-action):checked,
headerbar.windowhandle viewswitcher button:not(.titlebutton):not(.suggested-action):not(.destructive-action):checked:hover,
headerbar stackswitcher.linked:not(.vertical) > button:not(.suggested-action):not(.destructive-action):checked,
headerbar stackswitcher > button:not(.suggested-action):not(.destructive-action):checked,
viewswitcher button:not(.suggested-action):not(.destructive-action):checked,
stackswitcher > button:not(.suggested-action):not(.destructive-action):checked {
    background-color: alpha(@accent_color, 0.14);
    background-image: none;
    border-color: transparent;
    box-shadow: none;
    animation: none;
    color: @accent_color;
}

headerbar.windowhandle viewswitcher button:not(.titlebutton):not(.suggested-action):not(.destructive-action):backdrop,
headerbar stackswitcher > button:not(.suggested-action):not(.destructive-action):backdrop,
viewswitcher button:not(.suggested-action):not(.destructive-action):backdrop {
    color: alpha(@theme_fg_color, 0.7);
}

headerbar.windowhandle viewswitcher button:not(.titlebutton):not(.suggested-action):not(.destructive-action):checked:backdrop,
headerbar stackswitcher > button:not(.suggested-action):not(.destructive-action):checked:backdrop,
viewswitcher button:not(.suggested-action):not(.destructive-action):checked:backdrop {
    background-color: alpha(@accent_color, 0.14);
    color: @accent_color;
}

/* En GTK3 CSD, el contenedor principal (box.vertical / grid) debe ser transparente
   para que la ventana mantenga una única capa translúcida uniforme en lugar de
   acumular opacidad o bloquear la transparencia */
window.background.csd > box.vertical,
window.background > box.vertical,
window.csd > box.vertical,
window.background.csd > grid,
window.background > grid {
    background-color: transparent;
}

/* Decoraciones de ventana CSD y contenedores de Libhandy/HdyWindowMixin */
decoration,
decoration:backdrop,
.solid-csd decoration,
.solid-csd decoration:backdrop,
window.background.csd.unified > decoration,
window.background.csd.unified > decoration:backdrop,
window.background.csd.unified > decoration-overlay,
window.background.csd.unified > decoration-overlay:backdrop {
    background-color: transparent;
    background-image: none;
}

/* Barras superiores, encabezados y barras de herramientas */
window.csd > headerbar,
window.csd > headerbar:backdrop,
headerbar.titlebar,
headerbar.titlebar:backdrop,
.titlebar,
.titlebar:backdrop {
    background-color: @window_bg_color;
    background-image: none;
    border-bottom: none;
    box-shadow: none;
}

box.vertical headerbar,
box.vertical headerbar:backdrop,
box.vertical headerbar.titlebar,
box.vertical headerbar.titlebar:backdrop,
box.vertical .titlebar,
box.vertical .titlebar:backdrop,
hdyleaflet headerbar,
hdyleaflet headerbar:backdrop,
hdyleaflet headerbar.titlebar,
hdyleaflet headerbar.titlebar:backdrop,
hdyleaflet .titlebar,
hdyleaflet .titlebar:backdrop,
leaflet headerbar,
leaflet headerbar:backdrop,
leaflet headerbar.titlebar,
leaflet headerbar.titlebar:backdrop,
leaflet .titlebar,
leaflet .titlebar:backdrop,
headerbar:not(.titlebar),
headerbar:not(.titlebar):backdrop,
toolbar:not(.osd),
.toolbar:not(.osd) {
    background-color: transparent;
    background-image: none;
    border-bottom: none;
    box-shadow: none;
}

headerbar,
headerbar:backdrop,
.titlebar,
.titlebar:backdrop {
    min-height: 36px;
    padding: 0 6px;
}

headerbar entry,
headerbar spinbutton,
headerbar button:not(.titlebutton),
headerbar stackswitcher {
    margin-top: 3px;
    margin-bottom: 3px;
}

/* Botones de iconos en la barra superior (GTK3): sin fondo circular, tinte en el icono como - [] X */
headerbar button.image-button:not(.suggested-action):not(.destructive-action):not(.titlebutton):not(.minimize):not(.maximize):not(.close),
headerbar button.popup:not(.text-button):not(.suggested-action):not(.destructive-action):not(.titlebutton):not(.minimize):not(.maximize):not(.close),
headerbar button.circular:not(.text-button):not(.suggested-action):not(.destructive-action):not(.titlebutton):not(.minimize):not(.maximize):not(.close),
.titlebar button.image-button:not(.suggested-action):not(.destructive-action):not(.titlebutton):not(.minimize):not(.maximize):not(.close),
.titlebar button.popup:not(.text-button):not(.suggested-action):not(.destructive-action):not(.titlebutton):not(.minimize):not(.maximize):not(.close),
.titlebar button.circular:not(.text-button):not(.suggested-action):not(.destructive-action):not(.titlebutton):not(.minimize):not(.maximize):not(.close),
headerbar button.image-button:not(.suggested-action):not(.destructive-action):not(.titlebutton):not(.minimize):not(.maximize):not(.close):hover,
headerbar button.popup:not(.text-button):not(.suggested-action):not(.destructive-action):not(.titlebutton):not(.minimize):not(.maximize):not(.close):hover,
headerbar button.circular:not(.text-button):not(.suggested-action):not(.destructive-action):not(.titlebutton):not(.minimize):not(.maximize):not(.close):hover,
.titlebar button.image-button:not(.suggested-action):not(.destructive-action):not(.titlebutton):not(.minimize):not(.maximize):not(.close):hover,
.titlebar button.popup:not(.text-button):not(.suggested-action):not(.destructive-action):not(.titlebutton):not(.minimize):not(.maximize):not(.close):hover,
.titlebar button.circular:not(.text-button):not(.suggested-action):not(.destructive-action):not(.titlebutton):not(.minimize):not(.maximize):not(.close):hover,
headerbar button.image-button:not(.suggested-action):not(.destructive-action):not(.titlebutton):not(.minimize):not(.maximize):not(.close):active,
headerbar button.popup:not(.text-button):not(.suggested-action):not(.destructive-action):not(.titlebutton):not(.minimize):not(.maximize):not(.close):active,
headerbar button.circular:not(.text-button):not(.suggested-action):not(.destructive-action):not(.titlebutton):not(.minimize):not(.maximize):not(.close):active,
.titlebar button.image-button:not(.suggested-action):not(.destructive-action):not(.titlebutton):not(.minimize):not(.maximize):not(.close):active,
.titlebar button.popup:not(.text-button):not(.suggested-action):not(.destructive-action):not(.titlebutton):not(.minimize):not(.maximize):not(.close):active,
.titlebar button.circular:not(.text-button):not(.suggested-action):not(.destructive-action):not(.titlebutton):not(.minimize):not(.maximize):not(.close):active,
headerbar button.image-button:not(.suggested-action):not(.destructive-action):not(.titlebutton):not(.minimize):not(.maximize):not(.close):checked,
headerbar button.popup:not(.text-button):not(.suggested-action):not(.destructive-action):not(.titlebutton):not(.minimize):not(.maximize):not(.close):checked,
headerbar button.circular:not(.text-button):not(.suggested-action):not(.destructive-action):not(.titlebutton):not(.minimize):not(.maximize):not(.close):checked,
.titlebar button.image-button:not(.suggested-action):not(.destructive-action):not(.titlebutton):not(.minimize):not(.maximize):not(.close):checked,
.titlebar button.popup:not(.text-button):not(.suggested-action):not(.destructive-action):not(.titlebutton):not(.minimize):not(.maximize):not(.close):checked,
.titlebar button.circular:not(.text-button):not(.suggested-action):not(.destructive-action):not(.titlebutton):not(.minimize):not(.maximize):not(.close):checked,
headerbar button.image-button:not(.suggested-action):not(.destructive-action):not(.titlebutton):not(.minimize):not(.maximize):not(.close):focus,
headerbar button.popup:not(.text-button):not(.suggested-action):not(.destructive-action):not(.titlebutton):not(.minimize):not(.maximize):not(.close):focus,
.titlebar button.image-button:not(.suggested-action):not(.destructive-action):not(.titlebutton):not(.minimize):not(.maximize):not(.close):focus,
.titlebar button.popup:not(.text-button):not(.suggested-action):not(.destructive-action):not(.titlebutton):not(.minimize):not(.maximize):not(.close):focus,
headerbar button.image-button:not(.suggested-action):not(.destructive-action):not(.titlebutton):not(.minimize):not(.maximize):not(.close):disabled,
headerbar button.popup:not(.text-button):not(.suggested-action):not(.destructive-action):not(.titlebutton):not(.minimize):not(.maximize):not(.close):disabled,
.titlebar button.image-button:not(.suggested-action):not(.destructive-action):not(.titlebutton):not(.minimize):not(.maximize):not(.close):disabled,
.titlebar button.popup:not(.text-button):not(.suggested-action):not(.destructive-action):not(.titlebutton):not(.minimize):not(.maximize):not(.close):disabled,
headerbar button.image-button:not(.suggested-action):not(.destructive-action):not(.titlebutton):not(.minimize):not(.maximize):not(.close):backdrop,
headerbar button.popup:not(.text-button):not(.suggested-action):not(.destructive-action):not(.titlebutton):not(.minimize):not(.maximize):not(.close):backdrop,
.titlebar button.image-button:not(.suggested-action):not(.destructive-action):not(.titlebutton):not(.minimize):not(.maximize):not(.close):backdrop,
.titlebar button.popup:not(.text-button):not(.suggested-action):not(.destructive-action):not(.titlebutton):not(.minimize):not(.maximize):not(.close):backdrop {
    background-color: transparent;
    background-image: none;
    border-color: transparent;
    box-shadow: none;
    outline: none;
    animation: none;
    color: @theme_fg_color;
    transition: color 160ms ease;
}

headerbar button.image-button:not(.suggested-action):not(.destructive-action):not(.titlebutton):not(.minimize):not(.maximize):not(.close):backdrop,
headerbar button.popup:not(.text-button):not(.suggested-action):not(.destructive-action):not(.titlebutton):not(.minimize):not(.maximize):not(.close):backdrop,
.titlebar button.image-button:not(.suggested-action):not(.destructive-action):not(.titlebutton):not(.minimize):not(.maximize):not(.close):backdrop,
.titlebar button.popup:not(.text-button):not(.suggested-action):not(.destructive-action):not(.titlebutton):not(.minimize):not(.maximize):not(.close):backdrop {
    color: alpha(@theme_fg_color, 0.72);
}

headerbar button.image-button:not(.suggested-action):not(.destructive-action):not(.titlebutton):not(.minimize):not(.maximize):not(.close):hover,
headerbar button.image-button:not(.suggested-action):not(.destructive-action):not(.titlebutton):not(.minimize):not(.maximize):not(.close):backdrop:hover,
headerbar button.image-button:not(.suggested-action):not(.destructive-action):not(.titlebutton):not(.minimize):not(.maximize):not(.close):active,
headerbar button.popup:not(.text-button):not(.suggested-action):not(.destructive-action):not(.titlebutton):not(.minimize):not(.maximize):not(.close):hover,
headerbar button.popup:not(.text-button):not(.suggested-action):not(.destructive-action):not(.titlebutton):not(.minimize):not(.maximize):not(.close):backdrop:hover,
headerbar button.popup:not(.text-button):not(.suggested-action):not(.destructive-action):not(.titlebutton):not(.minimize):not(.maximize):not(.close):active,
headerbar button.circular:not(.text-button):not(.suggested-action):not(.destructive-action):not(.titlebutton):not(.minimize):not(.maximize):not(.close):hover,
headerbar button.circular:not(.text-button):not(.suggested-action):not(.destructive-action):not(.titlebutton):not(.minimize):not(.maximize):not(.close):active,
.titlebar button.image-button:not(.suggested-action):not(.destructive-action):not(.titlebutton):not(.minimize):not(.maximize):not(.close):hover,
.titlebar button.image-button:not(.suggested-action):not(.destructive-action):not(.titlebutton):not(.minimize):not(.maximize):not(.close):backdrop:hover,
.titlebar button.image-button:not(.suggested-action):not(.destructive-action):not(.titlebutton):not(.minimize):not(.maximize):not(.close):active,
.titlebar button.popup:not(.text-button):not(.suggested-action):not(.destructive-action):not(.titlebutton):not(.minimize):not(.maximize):not(.close):hover,
.titlebar button.popup:not(.text-button):not(.suggested-action):not(.destructive-action):not(.titlebutton):not(.minimize):not(.maximize):not(.close):backdrop:hover,
.titlebar button.popup:not(.text-button):not(.suggested-action):not(.destructive-action):not(.titlebutton):not(.minimize):not(.maximize):not(.close):active,
.titlebar button.circular:not(.text-button):not(.suggested-action):not(.destructive-action):not(.titlebutton):not(.minimize):not(.maximize):not(.close):hover,
.titlebar button.circular:not(.text-button):not(.suggested-action):not(.destructive-action):not(.titlebutton):not(.minimize):not(.maximize):not(.close):active {
    background-color: transparent;
    background-image: none;
    box-shadow: none;
    animation: none;
    color: @success_color;
}

headerbar button.image-button:not(.suggested-action):not(.destructive-action):not(.titlebutton):not(.minimize):not(.maximize):not(.close):checked,
headerbar button.image-button:not(.suggested-action):not(.destructive-action):not(.titlebutton):not(.minimize):not(.maximize):not(.close):checked:hover,
headerbar button.image-button:not(.suggested-action):not(.destructive-action):not(.titlebutton):not(.minimize):not(.maximize):not(.close):backdrop:checked,
headerbar button.popup:not(.text-button):not(.suggested-action):not(.destructive-action):not(.titlebutton):not(.minimize):not(.maximize):not(.close):checked,
headerbar button.popup:not(.text-button):not(.suggested-action):not(.destructive-action):not(.titlebutton):not(.minimize):not(.maximize):not(.close):checked:hover,
headerbar button.popup:not(.text-button):not(.suggested-action):not(.destructive-action):not(.titlebutton):not(.minimize):not(.maximize):not(.close):backdrop:checked,
headerbar button.circular:not(.text-button):not(.suggested-action):not(.destructive-action):not(.titlebutton):not(.minimize):not(.maximize):not(.close):checked,
.titlebar button.image-button:not(.suggested-action):not(.destructive-action):not(.titlebutton):not(.minimize):not(.maximize):not(.close):checked,
.titlebar button.image-button:not(.suggested-action):not(.destructive-action):not(.titlebutton):not(.minimize):not(.maximize):not(.close):checked:hover,
.titlebar button.image-button:not(.suggested-action):not(.destructive-action):not(.titlebutton):not(.minimize):not(.maximize):not(.close):backdrop:checked,
.titlebar button.popup:not(.text-button):not(.suggested-action):not(.destructive-action):not(.titlebutton):not(.minimize):not(.maximize):not(.close):checked,
.titlebar button.popup:not(.text-button):not(.suggested-action):not(.destructive-action):not(.titlebutton):not(.minimize):not(.maximize):not(.close):checked:hover,
.titlebar button.popup:not(.text-button):not(.suggested-action):not(.destructive-action):not(.titlebutton):not(.minimize):not(.maximize):not(.close):backdrop:checked,
.titlebar button.circular:not(.text-button):not(.suggested-action):not(.destructive-action):not(.titlebutton):not(.minimize):not(.maximize):not(.close):checked {
    background-color: transparent;
    background-image: none;
    box-shadow: none;
    color: @accent_color;
}

headerbar button.image-button:not(.suggested-action):not(.destructive-action):not(.titlebutton):not(.minimize):not(.maximize):not(.close):disabled,
headerbar button.popup:not(.text-button):not(.suggested-action):not(.destructive-action):not(.titlebutton):not(.minimize):not(.maximize):not(.close):disabled,
.titlebar button.image-button:not(.suggested-action):not(.destructive-action):not(.titlebutton):not(.minimize):not(.maximize):not(.close):disabled,
.titlebar button.popup:not(.text-button):not(.suggested-action):not(.destructive-action):not(.titlebutton):not(.minimize):not(.maximize):not(.close):disabled {
    background-color: transparent;
    color: alpha(@theme_fg_color, 0.30);
}

headerbar button.titlebutton:not(.suggested-action):not(.destructive-action),
headerbar.default-decoration button.titlebutton:not(.suggested-action):not(.destructive-action),
.titlebar button.titlebutton:not(.suggested-action):not(.destructive-action),
.titlebar.default-decoration button.titlebutton:not(.suggested-action):not(.destructive-action),
headerbar button.titlebutton:not(.suggested-action):not(.destructive-action):hover,
headerbar.default-decoration button.titlebutton:not(.suggested-action):not(.destructive-action):hover,
.titlebar button.titlebutton:not(.suggested-action):not(.destructive-action):hover,
.titlebar.default-decoration button.titlebutton:not(.suggested-action):not(.destructive-action):hover,
headerbar button.titlebutton:not(.suggested-action):not(.destructive-action):active,
headerbar.default-decoration button.titlebutton:not(.suggested-action):not(.destructive-action):active,
.titlebar button.titlebutton:not(.suggested-action):not(.destructive-action):active,
.titlebar.default-decoration button.titlebutton:not(.suggested-action):not(.destructive-action):active,
headerbar button.titlebutton:not(.suggested-action):not(.destructive-action):checked,
.titlebar button.titlebutton:not(.suggested-action):not(.destructive-action):checked,
headerbar button.titlebutton:not(.suggested-action):not(.destructive-action):focus,
.titlebar button.titlebutton:not(.suggested-action):not(.destructive-action):focus,
headerbar button.titlebutton:not(.suggested-action):not(.destructive-action):disabled,
.titlebar button.titlebutton:not(.suggested-action):not(.destructive-action):disabled,
headerbar button.titlebutton:not(.suggested-action):not(.destructive-action):backdrop,
.titlebar button.titlebutton:not(.suggested-action):not(.destructive-action):backdrop {
    min-width: 24px;
    min-height: 24px;
    padding: 0;
    margin: 2px 2px;
    border: none;
    border-radius: 0;
    box-shadow: none;
    outline: none;
    opacity: 1;
    background-color: transparent;
    background-repeat: no-repeat;
    background-position: center;
    background-size: 16px 16px;
    color: @theme_fg_color;
    transition: color 160ms ease;
    animation: none;
}

headerbar button.titlebutton:not(.suggested-action):not(.destructive-action):backdrop,
headerbar button.titlebutton:not(.suggested-action):not(.destructive-action):backdrop:disabled,
.titlebar button.titlebutton:not(.suggested-action):not(.destructive-action):backdrop,
.titlebar button.titlebutton:not(.suggested-action):not(.destructive-action):backdrop:disabled {
    color: alpha(@theme_fg_color, 0.72);
}

headerbar button.titlebutton:not(.suggested-action):not(.destructive-action) image,
.titlebar button.titlebutton:not(.suggested-action):not(.destructive-action) image {
    opacity: 0;
}

headerbar button.titlebutton.minimize:not(.suggested-action):not(.destructive-action),
headerbar.default-decoration button.titlebutton.minimize:not(.suggested-action):not(.destructive-action),
.titlebar button.titlebutton.minimize:not(.suggested-action):not(.destructive-action),
.titlebar.default-decoration button.titlebutton.minimize:not(.suggested-action):not(.destructive-action) {
    background-image: -gtk-recolor(url("assets/window-minimize-symbolic.svg"));
}

headerbar button.titlebutton.maximize:not(.suggested-action):not(.destructive-action),
headerbar.default-decoration button.titlebutton.maximize:not(.suggested-action):not(.destructive-action),
.titlebar button.titlebutton.maximize:not(.suggested-action):not(.destructive-action),
.titlebar.default-decoration button.titlebutton.maximize:not(.suggested-action):not(.destructive-action) {
    background-image: -gtk-recolor(url("assets/window-maximize-symbolic.svg"));
}

window.maximized headerbar button.titlebutton.maximize:not(.suggested-action):not(.destructive-action),
window.maximized .titlebar button.titlebutton.maximize:not(.suggested-action):not(.destructive-action),
.maximized headerbar button.titlebutton.maximize:not(.suggested-action):not(.destructive-action),
.maximized .titlebar button.titlebutton.maximize:not(.suggested-action):not(.destructive-action) {
    background-image: -gtk-recolor(url("assets/window-restore-symbolic.svg"));
}

headerbar button.titlebutton.close:not(.suggested-action):not(.destructive-action),
headerbar.default-decoration button.titlebutton.close:not(.suggested-action):not(.destructive-action),
.titlebar button.titlebutton.close:not(.suggested-action):not(.destructive-action),
.titlebar.default-decoration button.titlebutton.close:not(.suggested-action):not(.destructive-action) {
    background-image: -gtk-recolor(url("assets/window-close-symbolic.svg"));
}

headerbar button.titlebutton.minimize:not(.suggested-action):not(.destructive-action):hover,
headerbar button.titlebutton.minimize:not(.suggested-action):not(.destructive-action):backdrop:hover,
headerbar.default-decoration button.titlebutton.minimize:not(.suggested-action):not(.destructive-action):hover,
.titlebar button.titlebutton.minimize:not(.suggested-action):not(.destructive-action):hover,
.titlebar button.titlebutton.minimize:not(.suggested-action):not(.destructive-action):backdrop:hover,
headerbar button.titlebutton.minimize:not(.suggested-action):not(.destructive-action):active,
.titlebar button.titlebutton.minimize:not(.suggested-action):not(.destructive-action):active,
headerbar button.titlebutton.maximize:not(.suggested-action):not(.destructive-action):hover,
headerbar button.titlebutton.maximize:not(.suggested-action):not(.destructive-action):backdrop:hover,
headerbar.default-decoration button.titlebutton.maximize:not(.suggested-action):not(.destructive-action):hover,
.titlebar button.titlebutton.maximize:not(.suggested-action):not(.destructive-action):hover,
.titlebar button.titlebutton.maximize:not(.suggested-action):not(.destructive-action):backdrop:hover,
headerbar button.titlebutton.maximize:not(.suggested-action):not(.destructive-action):active,
.titlebar button.titlebutton.maximize:not(.suggested-action):not(.destructive-action):active {
    background-color: transparent;
    box-shadow: none;
    color: @success_color;
}

headerbar button.titlebutton.close:not(.suggested-action):not(.destructive-action):hover,
headerbar button.titlebutton.close:not(.suggested-action):not(.destructive-action):backdrop:hover,
headerbar.default-decoration button.titlebutton.close:not(.suggested-action):not(.destructive-action):hover,
.titlebar button.titlebutton.close:not(.suggested-action):not(.destructive-action):hover,
.titlebar button.titlebutton.close:not(.suggested-action):not(.destructive-action):backdrop:hover,
headerbar button.titlebutton.close:not(.suggested-action):not(.destructive-action):active,
.titlebar button.titlebutton.close:not(.suggested-action):not(.destructive-action):active {
    background-color: transparent;
    box-shadow: none;
    color: @accent_color;
}

/* GNOME Disks y vistas divididas en GTK3 / Libhandy (HdyLeaflet, TreeView, ScrolledWindow) */
hdyleaflet,
leaflet,
hdyleaflet > box,
leaflet > box,
hdyleaflet > box.vertical > scrolledwindow.view,
window.background.csd > hdyleaflet > box.vertical > scrolledwindow.view,
window.background.csd > leaflet > box.vertical > scrolledwindow.view,
treeview,
treeview.view,
scrolledwindow,
scrolledwindow.view,
scrolledwindow viewport,
viewport.frame,
#disks-window,
#disks-window box,
#disks-window scrolledwindow,
#disks-window treeview,
#disks-window treeview.view,
#disks-window #disks-devtab {
    background-color: transparent;
    background-image: none;
}

/* Árbol de dispositivos (hover y selección) */
treeview.view:hover,
treeview:hover {
    background-color: alpha(currentColor, 0.05);
}
treeview.view:selected,
treeview:selected {
    background-color: alpha(@accent_color, 0.35);
    color: @theme_selected_fg_color;
}

/* Diagrama de particiones y volúmenes de GNOME Disks */
.gnome-disk-utility-grid {
    background-color: @card_bg_color;
    border: 1px solid rgba(255, 255, 255, 0.12);
}
.gnome-disk-utility-grid:selected {
    background-image: none;
    background-color: alpha(@accent_color, 0.40);
    border-color: @accent_color;
}
#devtab-grid-toolbar {
    background-color: transparent;
}

/* Divisor vertical sutil entre panel de unidades y panel de detalles en Leaflet */
hdyleaflet > separator,
leaflet > separator,
hdyleaflet > box:first-child {
    border-right: 1px solid rgba(255, 255, 255, 0.08);
}

window.background.popup,
window.popup,
window.background.popup.csd {
    background-color: transparent;
    box-shadow: none;
    border: none;
}

window.background.popup menu,
window.background.popup .menu,
window.background.popup .context-menu,
window.popup.menu,
window.popup.context-menu,
window.popup > menu,
window.popup > .menu,
.csd menu,
.csd .menu,
.csd .context-menu,
menu,
.menu,
.context-menu {
    background-color: @popover_bg_color;
    border-radius: 12px;
    border: none;
    box-shadow: none;
    padding: 6px;
    margin: 0;
}

menu menuitem,
.menu menuitem,
.context-menu menuitem {
    min-height: 22px;
    padding: 5px 12px;
    margin: 2px 4px;
    border-radius: 6px;
    border: none;
    box-shadow: none;
    background-color: transparent;
    color: @theme_fg_color;
    transition: background-color 80ms ease, color 80ms ease;
}

menu > menuitem:first-child,
.menu > menuitem:first-child,
.context-menu > menuitem:first-child {
    border-top-left-radius: 12px;
    border-top-right-radius: 12px;
}

menu > menuitem:last-child,
.menu > menuitem:last-child,
.context-menu > menuitem:last-child {
    border-bottom-left-radius: 12px;
    border-bottom-right-radius: 12px;
}

menu menuitem:hover,
menu menuitem:selected,
.menu menuitem:hover,
.menu menuitem:selected,
.context-menu menuitem:hover,
.context-menu menuitem:selected {
    background-color: alpha(@accent_color, 0.12);
    color: @accent_color;
    box-shadow: none;
    border: none;
}

menu menuitem:hover accelerator,
menu menuitem:selected accelerator,
.menu menuitem:hover accelerator,
.menu menuitem:selected accelerator,
.context-menu menuitem:hover accelerator,
.context-menu menuitem:selected accelerator,
menu menuitem:hover arrow,
.menu menuitem:hover arrow,
.context-menu menuitem:hover arrow {
    color: @accent_color;
}

menu menuitem:disabled,
.menu menuitem:disabled,
.context-menu menuitem:disabled {
    color: alpha(@theme_fg_color, 0.40);
}

menu menuitem:disabled accelerator,
.menu menuitem:disabled accelerator,
.context-menu menuitem:disabled accelerator {
    color: alpha(@theme_fg_color, 0.30);
}

menu separator,
.menu separator,
.context-menu separator {
    min-height: 1px;
    background-color: alpha(@theme_fg_color, 0.08);
    margin: 4px 12px;
    border: none;
}

popover.background,
.csd popover.background {
    background-color: @popover_bg_color;
    border-radius: 12px;
    border: none;
    box-shadow: none;
}

popover.background.combo viewport.frame,
popover.background.combo viewport.frame > list {
    background-color: transparent;
    border: none;
}

popover.background.combo viewport.frame > list > row {
    margin: 2px 4px;
    border-radius: 6px;
}

popover.background.combo viewport.frame > list > row:hover,
popover.background.combo viewport.frame > list > row:selected {
    background-color: alpha(@accent_color, 0.12);
    color: @accent_color;
}

/* Dropdown de GtkComboBox (appears-as-list: true) unificado con GTK 4 */
window#gtk-combobox-popup-window,
window#gtk-combobox-popup-window.background {
    background-color: transparent;
    border: none;
    box-shadow: none;
    margin: 0;
    padding: 0;
}

window#gtk-combobox-popup-window > scrolledwindow,
window#gtk-combobox-popup-window > scrolledwindow.frame {
    background-color: @popover_bg_color;
    border-radius: 12px;
    border: none;
    box-shadow: none;
    padding: 6px;
}

window#gtk-combobox-popup-window > scrolledwindow > viewport,
window#gtk-combobox-popup-window treeview.view {
    background-color: transparent;
    border: none;
    box-shadow: none;
    border-radius: 6px;
    color: @theme_fg_color;
    -GtkTreeView-horizontal-separator: 16;
    -GtkTreeView-vertical-separator: 10;
}

window#gtk-combobox-popup-window treeview.view:hover,
window#gtk-combobox-popup-window treeview.view:selected,
window#gtk-combobox-popup-window treeview.view:selected:focus {
    background-color: alpha(@accent_color, 0.12);
    color: @accent_color;
}

/* Checkboxes y Radios unificados exactamente con GTK 4 */
checkbutton,
radiobutton {
    outline: none;
}

checkbutton.text-button,
radiobutton.text-button {
    padding: 2px;
}

checkbutton.text-button label:not(:only-child),
radiobutton.text-button label:not(:only-child) {
    margin: 0 4px;
}

window.background.csd check,
window.solid-csd check,
popover check,
popover modelbutton check,
check {
    min-height: 16px;
    min-width: 16px;
    padding: 0;
    margin: 3px;
    border: 1.5px solid alpha(@theme_text_color, 0.40);
    background-clip: border-box;
    background-color: transparent;
    background-image: none;
    border-radius: 6px;
    box-shadow: none;
    -gtk-icon-source: none;
    transition: all 120ms cubic-bezier(0, 0, 0.2, 1);
}

window.background.csd radio,
window.solid-csd radio,
popover radio,
popover modelbutton radio,
radio {
    min-height: 16px;
    min-width: 16px;
    padding: 0;
    margin: 3px;
    border: 1.5px solid alpha(@theme_text_color, 0.45);
    background-clip: border-box;
    background-color: transparent;
    background-image: none;
    border-radius: 9999px;
    box-shadow: none;
    -gtk-icon-source: none;
    transition: all 120ms cubic-bezier(0, 0, 0.2, 1);
}

window.background.csd check:hover,
popover check:hover,
popover modelbutton:hover check:not(:checked):not(:indeterminate):not(:disabled),
check:hover {
    border-color: alpha(@accent_color, 0.50);
    background-color: transparent;
    background-image: none;
}

window.background.csd radio:hover,
popover radio:hover,
popover modelbutton:hover radio:not(:checked):not(:indeterminate):not(:disabled),
radio:hover {
    border-color: alpha(@accent_color, 0.55);
    background-color: transparent;
    background-image: none;
}

window.background.csd check:active,
popover check:active,
check:active {
    border-color: alpha(@accent_color, 0.75);
}

window.background.csd radio:active,
popover radio:active,
radio:active {
    border-color: alpha(@accent_color, 0.85);
}

window.background.csd check:checked,
window.background.csd check:indeterminate,
popover check:checked,
popover check:indeterminate,
popover modelbutton check:checked,
popover modelbutton check:indeterminate,
check:checked,
check:indeterminate {
    border-color: alpha(@accent_color, 0.75);
    background-color: alpha(@accent_color, 0.24);
    background-image: none;
    color: @accent_color;
}

window.background.csd check:checked,
popover check:checked,
popover modelbutton check:checked,
check:checked {
    -gtk-icon-source: -gtk-recolor(url("assets/scalable/check-symbolic.svg"));
}

window.background.csd check:indeterminate,
popover check:indeterminate,
popover modelbutton check:indeterminate,
check:indeterminate {
    -gtk-icon-source: -gtk-recolor(url("assets/scalable/line-symbolic.svg"));
}

window.background.csd check:checked:hover,
window.background.csd check:indeterminate:hover,
popover check:checked:hover,
popover check:indeterminate:hover,
popover modelbutton:hover check:checked,
popover modelbutton:hover check:indeterminate,
check:checked:hover,
check:indeterminate:hover {
    background-color: alpha(@accent_color, 0.35);
    border-color: alpha(@accent_color, 0.85);
    color: @accent_color;
}

window.background.csd check:checked:active,
window.background.csd check:indeterminate:active,
popover check:checked:active,
popover check:indeterminate:active,
popover modelbutton check:checked:active,
popover modelbutton check:indeterminate:active,
check:checked:active,
check:indeterminate:active {
    background-color: alpha(@accent_color, 0.45);
    border-color: alpha(@accent_color, 0.95);
    color: @accent_color;
}

window.background.csd check:checked:disabled,
window.background.csd check:indeterminate:disabled,
popover check:checked:disabled,
popover check:indeterminate:disabled,
check:checked:disabled,
check:indeterminate:disabled {
    background-color: alpha(@accent_color, 0.10);
    border-color: alpha(@accent_color, 0.20);
    color: alpha(@accent_color, 0.20);
}

window.background.csd radio:checked,
window.background.csd radio:indeterminate,
popover radio:checked,
popover radio:indeterminate,
popover modelbutton radio:checked,
popover modelbutton radio:indeterminate,
radio:checked,
radio:indeterminate {
    border-color: alpha(@accent_color, 0.85);
    background-color: transparent;
    color: @accent_color;
}

window.background.csd radio:checked,
popover radio:checked,
popover modelbutton radio:checked,
radio:checked {
    -gtk-icon-source: none;
    background-image: radial-gradient(circle, @accent_color 0px, @accent_color 2.8px, transparent 3.2px);
}

window.background.csd radio:indeterminate,
popover radio:indeterminate,
popover modelbutton radio:indeterminate,
radio:indeterminate {
    -gtk-icon-source: -gtk-recolor(url("assets/scalable/line-symbolic.svg"));
}

window.background.csd radio:checked:hover,
window.background.csd radio:indeterminate:hover,
popover radio:checked:hover,
popover radio:indeterminate:hover,
popover modelbutton:hover radio:checked,
popover modelbutton:hover radio:indeterminate,
radio:checked:hover,
radio:indeterminate:hover {
    background-color: transparent;
    border-color: alpha(@accent_color, 0.95);
    color: @accent_color;
}

window.background.csd radio:checked:active,
window.background.csd radio:indeterminate:active,
popover radio:checked:active,
popover radio:indeterminate:active,
popover modelbutton radio:checked:active,
popover modelbutton radio:indeterminate:active,
radio:checked:active,
radio:indeterminate:active {
    background-color: transparent;
    border-color: alpha(@accent_color, 1.0);
    color: @accent_color;
}

window.background.csd check:disabled,
window.background.csd radio:disabled,
popover check:disabled,
popover radio:disabled,
check:disabled,
radio:disabled {
    border-color: alpha(@theme_text_color, 0.20);
    color: alpha(@theme_text_color, 0.20);
    background-color: transparent;
    background-image: none;
}

window.background.csd radio:checked:disabled,
popover radio:checked:disabled,
radio:checked:disabled {
    background-color: transparent;
    border-color: alpha(@accent_color, 0.20);
    -gtk-icon-source: none;
    background-image: radial-gradient(circle, alpha(@theme_text_color, 0.3) 0px, alpha(@theme_text_color, 0.3) 2.8px, transparent 3.2px);
}

window.background.csd radio:indeterminate:disabled,
popover radio:indeterminate:disabled,
radio:indeterminate:disabled {
    background-color: transparent;
    border-color: alpha(@accent_color, 0.20);
    color: alpha(@accent_color, 0.20);
}

/* --- Thunar File Manager (GTK3): Transparencia Uniforme & Opción B Minimalista --- */
.thunar,
window.thunar,
window.thunar.background,
window.background.csd.thunar {
    background-color: @window_bg_color;
}

/* Contenedores estructurales transparentes */
.thunar > grid,
.thunar > grid.horizontal,
.thunar paned,
.thunar paned.horizontal,
.thunar notebook,
.thunar notebook stack,
.thunar .view-box {
    background-color: transparent;
    background-image: none;
    box-shadow: none;
    border: none;
}

/* Barra de menús superior */
.thunar menubar,
.thunar .menubar {
    background-color: transparent;
    background-image: none;
    border: none;
    box-shadow: none;
}

.thunar menubar > menuitem {
    background-color: transparent;
    color: @theme_fg_color;
}

.thunar menubar > menuitem:hover {
    background-color: alpha(currentColor, 0.08);
    color: white;
}

/* Barra de herramientas / ubicación */
.thunar toolbar#location-toolbar,
.thunar #location-toolbar,
.thunar toolbar {
    background-color: transparent;
    background-image: none;
    box-shadow: none;
    border-bottom: 1px solid rgba(255, 255, 255, 0.08);
}

/* Opción B: Botones de barra de herramientas completamente transparentes en reposo (minimalista plano) */
.thunar #location-toolbar toolbutton button,
.thunar #location-toolbar button,
.thunar toolbar button,
.thunar .path-bar-button,
.thunar .location-button {
    background-color: transparent;
    background-image: none;
    border: none;
    box-shadow: none;
    color: @theme_fg_color;
}

.thunar #location-toolbar toolbutton button:hover,
.thunar #location-toolbar button:hover,
.thunar toolbar button:hover,
.thunar .path-bar-button:hover,
.thunar .location-button:hover {
    background-color: alpha(currentColor, 0.08);
    box-shadow: none;
    color: white;
}

.thunar #location-toolbar toolbutton button:active,
.thunar #location-toolbar toolbutton button:checked,
.thunar #location-toolbar button:active,
.thunar #location-toolbar button:checked,
.thunar toolbar button:active,
.thunar toolbar button:checked,
.thunar .path-bar-button:active,
.thunar .path-bar-button:checked,
.thunar .location-button:active,
.thunar .location-button:checked {
    background-color: alpha(@accent_color, 0.35);
    box-shadow: none;
    color: white;
}

/* Barra de ruta / campo de texto de ubicación (Opción B: transparente, sutil y minimalista plano) */
.thunar entry,
window.thunar entry,
.thunar toolbar entry,
.thunar toolbar toolitem entry,
.thunar .path-bar entry,
.thunar .path-bar,
.thunar #location-toolbar entry,
.thunar entry:backdrop,
.thunar toolbar entry:backdrop {
    background-color: transparent;
    background-image: none;
    border: 1px solid rgba(255, 255, 255, 0.10);
    border-radius: 8px;
    box-shadow: none;
    color: @theme_text_color;
}

.thunar entry:focus,
window.thunar entry:focus,
.thunar toolbar entry:focus,
.thunar toolbar toolitem entry:focus,
.thunar .path-bar entry:focus,
.thunar #location-toolbar entry:focus {
    background-color: alpha(currentColor, 0.06);
    border: 1px solid alpha(@accent_color, 0.50);
    box-shadow: none;
    color: @theme_text_color;
}

.thunar entry image,
.thunar toolbar entry image {
    background-color: transparent;
    border: none;
    box-shadow: none;
}

/* Panel lateral (sidebar / shortcuts pane) */
.thunar .sidebar,
.thunar .shortcuts-pane,
.thunar scrolledwindow.shortcuts-pane,
.thunar scrolledwindow.shortcuts-pane viewport,
.thunar scrolledwindow.sidebar,
.thunar scrolledwindow.sidebar viewport,
.thunar .sidebar treeview,
.thunar .sidebar treeview.view,
.thunar .shortcuts-pane treeview,
.thunar .shortcuts-pane treeview.view {
    background-color: transparent;
    background-image: none;
    box-shadow: none;
    border-color: transparent;
}

.thunar paned > .shortcuts-pane,
.thunar paned > box:first-child,
.thunar .sidebar {
    border-right: 1px solid rgba(255, 255, 255, 0.08);
}

.thunar .shortcuts-pane treeview.view:hover,
.thunar .sidebar treeview.view:hover {
    background-color: transparent;
}

.thunar .shortcuts-pane treeview.view row:hover,
.thunar .shortcuts-pane treeview.view:hover row,
.thunar .sidebar treeview.view row:hover {
    background-color: alpha(currentColor, 0.06);
}

.thunar .shortcuts-pane treeview.view:selected,
.thunar .shortcuts-pane treeview:selected,
.thunar .shortcuts-pane treeview.view row:selected,
.thunar .shortcuts-pane treeview row:selected,
.thunar .sidebar treeview.view:selected,
.thunar .sidebar treeview:selected,
.thunar .sidebar treeview.view row:selected,
.thunar .sidebar treeview row:selected,
.thunar .shortcuts-pane treeview.view:selected:focus,
.thunar .sidebar treeview.view:selected:focus,
.thunar .shortcuts-pane treeview.view:selected:backdrop,
.thunar .sidebar treeview.view:selected:backdrop {
    background-color: alpha(@accent_color, 0.16);
    color: @accent_color;
    font-weight: 600;
}

.thunar .shortcuts-pane treeview.view:selected:hover,
.thunar .shortcuts-pane treeview.view row:selected:hover,
.thunar .sidebar treeview.view:selected:hover,
.thunar .sidebar treeview.view row:selected:hover {
    background-color: alpha(@accent_color, 0.22);
    color: @accent_color;
}

.thunar .shortcuts-pane treeview.view:selected label,
.thunar .shortcuts-pane treeview.view row:selected label,
.thunar .sidebar treeview.view:selected label,
.thunar .sidebar treeview.view row:selected label,
.thunar .shortcuts-pane treeview.view:selected cell,
.thunar .sidebar treeview.view:selected cell,
.thunar .shortcuts-pane treeview.view:selected image,
.thunar .shortcuts-pane treeview.view row:selected image,
.thunar .sidebar treeview.view:selected image,
.thunar .sidebar treeview.view row:selected image,
.thunar .shortcuts-pane treeview.view:selected:backdrop label,
.thunar .sidebar treeview.view:selected:backdrop label,
.thunar .shortcuts-pane treeview.view:selected:backdrop image,
.thunar .sidebar treeview.view:selected:backdrop image {
    color: @accent_color;
}

/* Vista principal de archivos (iconos, lista detallada, vista compacta) */
.thunar .standard-view,
.thunar .standard-view.frame,
.thunar scrolledwindow.standard-view,
.thunar scrolledwindow.standard-view viewport,
.thunar .standard-view .view,
.thunar .standard-view view,
.thunar .standard-view iconview,
.thunar .standard-view treeview,
.thunar .standard-view treeview.view,
.thunar .standard-view ExoIconView,
.thunar .standard-view.frame scrolledwindow,
.thunar .standard-view.frame scrolledwindow viewport {
    background-color: transparent;
    background-image: none;
    box-shadow: none;
    border: none;
}

.thunar .standard-view .view:hover,
.thunar .standard-view view:hover,
.thunar .standard-view iconview:hover {
    background-color: transparent;
}

.thunar .standard-view .view:selected,
.thunar .standard-view view:selected,
.thunar .standard-view iconview:selected {
    background-color: alpha(@accent_color, 0.35);
    color: @theme_selected_fg_color;
}

/* Encabezados de columna en vista de lista detallada (Nombre, Fecha, Tamaño, Tipo) */
treeview header,
treeview.view header,
treeview header button,
treeview.view header button,
treeview header button:disabled,
treeview.view header button:disabled,
treeview.view header.button.dnd,
treeview.view button.dnd,
.thunar treeview header,
.thunar treeview.view header,
.thunar treeview header button,
.thunar treeview.view header button,
.thunar treeview header button:disabled,
.thunar treeview.view header button:disabled,
.thunar .standard-view treeview header,
.thunar .standard-view treeview.view header,
.thunar .standard-view treeview header button,
.thunar .standard-view treeview.view header button {
    background-color: transparent;
    background-image: none;
    box-shadow: none;
    border-radius: 0;
    border: none;
    border-bottom: 1px solid rgba(255, 255, 255, 0.08);
}

treeview header button:hover,
treeview.view header button:hover,
.thunar treeview header button:hover,
.thunar treeview.view header button:hover,
.thunar .standard-view treeview header button:hover,
.thunar .standard-view treeview.view header button:hover {
    background-color: alpha(currentColor, 0.06);
    box-shadow: none;
}

treeview header button:active,
treeview.view header button:active,
.thunar treeview header button:active,
.thunar treeview.view header button:active,
.thunar .standard-view treeview header button:active,
.thunar .standard-view treeview.view header button:active {
    background-color: alpha(@accent_color, 0.25);
    box-shadow: none;
}

/* Panel de vista previa y vista dividida */
.thunar .preview-pane,
.thunar .preview-pane scrolledwindow,
.thunar .preview-pane scrolledwindow viewport,
.thunar .split-view-inactive-pane {
    background-color: transparent;
    background-image: none;
}

/* Barra de estado inferior */
.thunar statusbar,
.thunar statusbar frame,
.thunar statusbar frame > border,
.thunar statusbar label {
    background-color: transparent;
    background-image: none;
    box-shadow: none;
}

.thunar statusbar {
    border-top: 1px solid rgba(255, 255, 255, 0.08);
}
EOF

# Sincronizar gtk.css dentro de ~/.local/share/themes/CripertoGTK/gtk-3.0/
if [ -d "$THEME_DIR/gtk-3.0" ]; then
    cp -f "$OUT_GTK3" "$THEME_DIR/gtk-3.0/gtk.css"
fi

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
    "$SRC_GTK4" > "$OUT_GTK4"

# En GTK 4.24+, backdrop-filter >= 10px emite ext_background_effect_surface_v1.set_blur_region para que Hyprland aplique el blur real
if [ "$OPACITY" -lt 100 ]; then
    GTK4_BACKDROP_FILTER="backdrop-filter: blur(20px);"
else
    GTK4_BACKDROP_FILTER="backdrop-filter: none;"
fi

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
    $GTK4_BACKDROP_FILTER
}

/* Paneles laterales, vistas divididas y contenedores en Nautilus, Baobab y Libadwaita */
.sidebar-pane,
navigation-split-view > .sidebar-pane,
overlay-split-view > .sidebar-pane,
split-view > .sidebar-pane,
placessidebar,
flap.unfolded > placessidebar,
.content-pane,
toolbarview,
scrolledwindow,
scrolledwindow > viewport,
.nautilus-grid-view,
.nautilus-grid-view .view,
.nautilus-grid-view child.activatable,
.nautilus-grid-view child.activatable #NautilusViewCell,
.nautilus-list-view,
columnview.view,
columnview.view listview,
columnview.view listview.view,
columnview.view listview > row,
columnview.view cell,
columnview.view > header,
columnview.view > header > button,
columnview.view > header > button:disabled,
treeview.view,
treeview.view > header > button,
treeview.view > header > button:disabled,
placesview,
placesview list,
statuspage,
statuspage > scrolledwindow,
statuspage > scrolledwindow > viewport,
.nautilus-window statuspage,
.nautilus-window tabview stack,
.nautilus-window tabview stack statuspage {
    background-color: transparent;
    background-image: none;
    box-shadow: none;
}

/* Tarjetas y listas tipo boxed-list (ej. pantalla inicial de Baobab) */
list.boxed-list,
listview.boxed-list {
    background-color: @card_bg_color;
    border: 1px solid rgba(255, 255, 255, 0.10);
}

/* Divisoria vertical sutil entre panel lateral y panel de contenido */
.sidebar-pane,
navigation-split-view > .sidebar-pane,
overlay-split-view > .sidebar-pane,
split-view > .sidebar-pane {
    border-right: 1px solid rgba(255, 255, 255, 0.08);
}

/* Línea divisoria en encabezados de columna */
columnview.view > header {
    border-bottom: 1px solid rgba(255, 255, 255, 0.08);
}

/* Hover y selección en listas, cuadrículas y árbol de carpetas de Baobab/Nautilus */
listview.view > row.activatable:hover,
columnview.view listview > row:hover,
columnview.view listview.view > row:hover,
.nautilus-grid-view child.activatable:hover {
    background-color: alpha(currentColor, 0.07);
}

listview.view > row.activatable:selected,
columnview.view listview > row:selected,
columnview.view listview.view > row:selected,
.nautilus-grid-view child.activatable:selected {
    background-color: alpha(@accent_color, 0.35);
}

/* Pestañas (Tabs): sin borde en el highlight activo (igualado en GTK3, GTK4 y Qt) */
tabbar tabbox > tabboxchild > tab,
tabbar tabbox > tabboxchild > tab:hover,
tabbar tabbox > tabboxchild > tab:checked,
tabbar tabbox > tabboxchild > tab:selected,
notebook > header > tabs > tab,
notebook > header > tabs > tab:hover,
notebook > header > tabs > tab:checked,
notebook > header > tabs > tab:selected {
    border-radius: 10px;
    border-color: transparent;
    box-shadow: none;
}

/* ViewSwitcher y StackSwitcher (ej. gnome-software en GTK4 / Libadwaita):
   igualados al estilo limpio de pestañas (notebook > header > tabs > tab) */
viewswitcher,
viewswitcher.wide,
viewswitcher.narrow,
viewswitchertitle viewswitcher,
headerbar stackswitcher {
    margin: 0;
    border: none;
    border-radius: 10px;
    border-spacing: 4px;
    background-color: transparent;
    background-image: none;
    box-shadow: none;
}

viewswitcher button.toggle,
viewswitcher.wide button.toggle,
viewswitcher.wide button.toggle.flat,
viewswitcher.narrow button.toggle,
headerbar viewswitcher button.toggle:not(.suggested-action):not(.destructive-action),
headerbar viewswitcher.wide button.toggle:not(.suggested-action):not(.destructive-action),
headerbar viewswitcher.narrow button.toggle:not(.suggested-action):not(.destructive-action),
toolbarview > .top-bar viewswitcher button.toggle:not(.suggested-action):not(.destructive-action),
toolbarview > .top-bar viewswitcher.wide button.toggle:not(.suggested-action):not(.destructive-action),
toolbarview > .top-bar viewswitcher.narrow button.toggle:not(.suggested-action):not(.destructive-action),
headerbar stackswitcher.linked:not(.vertical) > button:not(.suggested-action):not(.destructive-action),
stackswitcher > button.toggle:not(.suggested-action):not(.destructive-action) {
    min-height: 24px;
    min-width: 24px;
    margin: 3px 0;
    padding: 3px 6px;
    border: 1px solid transparent;
    border-radius: 10px;
    background-color: transparent;
    background-image: none;
    box-shadow: none;
    outline: none;
    animation: none;
    font-weight: 500;
    color: alpha(@theme_fg_color, 0.7);
    transition: all 75ms cubic-bezier(0, 0, 0.2, 1);
}

viewswitcher button.toggle > stack > box.wide,
viewswitcher button.toggle > stack > box.narrow {
    padding: 0 6px;
    border-spacing: 6px;
}

viewswitcher button.toggle:hover,
viewswitcher.wide button.toggle:hover,
viewswitcher.wide button.toggle.flat:hover,
viewswitcher.narrow button.toggle:hover,
headerbar viewswitcher button.toggle:not(.suggested-action):not(.destructive-action):hover,
headerbar viewswitcher.wide button.toggle:not(.suggested-action):not(.destructive-action):hover,
headerbar viewswitcher.narrow button.toggle:not(.suggested-action):not(.destructive-action):hover,
toolbarview > .top-bar viewswitcher button.toggle:not(.suggested-action):not(.destructive-action):hover,
headerbar stackswitcher.linked:not(.vertical) > button:not(.suggested-action):not(.destructive-action):hover,
stackswitcher > button.toggle:not(.suggested-action):not(.destructive-action):hover {
    background-color: rgba(255, 255, 255, 0.04);
    background-image: none;
    border-color: transparent;
    box-shadow: none;
    animation: none;
    color: @theme_fg_color;
}

viewswitcher button.toggle:active,
viewswitcher.wide button.toggle:active,
viewswitcher.wide button.toggle.flat:active,
viewswitcher.narrow button.toggle:active,
headerbar viewswitcher button.toggle:not(.suggested-action):not(.destructive-action):active,
headerbar viewswitcher.wide button.toggle:not(.suggested-action):not(.destructive-action):active,
headerbar viewswitcher.narrow button.toggle:not(.suggested-action):not(.destructive-action):active,
toolbarview > .top-bar viewswitcher button.toggle:not(.suggested-action):not(.destructive-action):active,
headerbar stackswitcher.linked:not(.vertical) > button:not(.suggested-action):not(.destructive-action):active,
stackswitcher > button.toggle:not(.suggested-action):not(.destructive-action):active {
    background-color: rgba(255, 255, 255, 0.08);
    background-image: none;
    border-color: transparent;
    box-shadow: none;
    animation: none;
    color: @theme_fg_color;
}

viewswitcher button.toggle:checked,
viewswitcher.wide button.toggle:checked,
viewswitcher.wide button.toggle.flat:checked,
viewswitcher.narrow button.toggle:checked,
headerbar viewswitcher button.toggle:not(.suggested-action):not(.destructive-action):checked,
headerbar viewswitcher.wide button.toggle:not(.suggested-action):not(.destructive-action):checked,
headerbar viewswitcher.narrow button.toggle:not(.suggested-action):not(.destructive-action):checked,
toolbarview > .top-bar viewswitcher button.toggle:not(.suggested-action):not(.destructive-action):checked,
toolbarview > .top-bar viewswitcher.wide button.toggle:not(.suggested-action):not(.destructive-action):checked,
toolbarview > .top-bar viewswitcher.narrow button.toggle:not(.suggested-action):not(.destructive-action):checked,
headerbar stackswitcher.linked:not(.vertical) > button:not(.suggested-action):not(.destructive-action):checked,
stackswitcher > button.toggle:not(.suggested-action):not(.destructive-action):checked {
    background-color: alpha(@accent_color, 0.14);
    background-image: none;
    border-color: transparent;
    box-shadow: none;
    animation: none;
    color: @accent_color;
}

viewswitcher button.toggle:checked:hover,
viewswitcher.wide button.toggle:checked:hover,
viewswitcher.wide button.toggle.flat:checked:hover,
viewswitcher.narrow button.toggle:checked:hover,
headerbar viewswitcher button.toggle:not(.suggested-action):not(.destructive-action):checked:hover,
headerbar viewswitcher.wide button.toggle:not(.suggested-action):not(.destructive-action):checked:hover,
headerbar viewswitcher.narrow button.toggle:not(.suggested-action):not(.destructive-action):checked:hover,
toolbarview > .top-bar viewswitcher button.toggle:not(.suggested-action):not(.destructive-action):checked:hover,
headerbar stackswitcher.linked:not(.vertical) > button:not(.suggested-action):not(.destructive-action):checked:hover,
stackswitcher > button.toggle:not(.suggested-action):not(.destructive-action):checked:hover {
    background-color: alpha(@accent_color, 0.18);
    color: @accent_color;
}

viewswitcher button.toggle:checked:backdrop,
viewswitcher.wide button.toggle:checked:backdrop,
viewswitcher.wide button.toggle.flat:checked:backdrop,
viewswitcher.narrow button.toggle:checked:backdrop,
headerbar viewswitcher button.toggle:not(.suggested-action):not(.destructive-action):checked:backdrop,
headerbar viewswitcher.wide button.toggle:not(.suggested-action):not(.destructive-action):checked:backdrop,
headerbar viewswitcher.narrow button.toggle:not(.suggested-action):not(.destructive-action):checked:backdrop,
toolbarview > .top-bar viewswitcher button.toggle:not(.suggested-action):not(.destructive-action):checked:backdrop {
    background-color: alpha(@accent_color, 0.14);
    color: @accent_color;
}

viewswitcher button.toggle:backdrop,
headerbar viewswitcher button.toggle:not(.suggested-action):not(.destructive-action):backdrop,
toolbarview > .top-bar viewswitcher button.toggle:not(.suggested-action):not(.destructive-action):backdrop {
    color: alpha(@theme_fg_color, 0.7);
}

viewswitcher button.toggle:disabled,
headerbar viewswitcher button.toggle:not(.suggested-action):not(.destructive-action):disabled {
    color: alpha(@theme_fg_color, 0.3);
}

viewswitcher button.toggle:checked:disabled,
headerbar viewswitcher button.toggle:not(.suggested-action):not(.destructive-action):checked:disabled {
    color: alpha(@theme_fg_color, 0.5);
}

viewswitcher button.toggle:focus,
viewswitcher button.toggle:focus-visible,
headerbar viewswitcher button.toggle:not(.suggested-action):not(.destructive-action):focus,
headerbar viewswitcher button.toggle:not(.suggested-action):not(.destructive-action):focus-visible {
    box-shadow: none;
    outline: none;
}

viewswitcher.wide button.toggle:checked indicatorbin.needs-attention > indicator,
viewswitcher.wide button.toggle.flat:checked indicatorbin.needs-attention > indicator,
headerbar viewswitcher.narrow button.toggle:checked indicator {
    background-color: @accent_color;
}

viewswitcher.wide button.toggle:checked indicatorbin.needs-attention > indicator > label,
viewswitcher.wide button.toggle.flat:checked indicatorbin.needs-attention > indicator > label,
headerbar viewswitcher.narrow button.toggle:checked indicator > label {
    color: @accent_fg_color;
}

/* Barras superiores, encabezados y barras de herramientas en GTK4 y Libadwaita */
toolbarview > .top-bar,
toolbarview > .top-bar.raised,
toolbarview > .top-bar.raised:backdrop,
toolbarview > .bottom-bar,
toolbarview > .bottom-bar.raised,
toolbarview > .bottom-bar.raised:backdrop,
headerbar,
headerbar:backdrop,
headerbar.default-decoration,
headerbar.default-decoration:backdrop,
headerbar > windowhandle,
.titlebar,
.titlebar:backdrop,
toolbar:not(.osd),
.toolbar:not(.osd) {
    background-color: transparent;
    background-image: none;
    box-shadow: none;
    border-bottom: none;
}

headerbar,
headerbar:backdrop,
headerbar.default-decoration,
headerbar.default-decoration:backdrop,
.titlebar,
.titlebar:backdrop {
    min-height: 36px;
}

headerbar > windowhandle > box {
    padding: 2px 6px;
}

/* Botones de iconos en la barra superior (GTK4 / Libadwaita, ej. gnome-software):
   sin fondo circular en hover/active/checked, tinte directo en el icono como - [] X */
headerbar button.image-button:not(.suggested-action):not(.destructive-action):not(.titlebutton):not(.minimize):not(.maximize):not(.close),
headerbar menubutton > button:not(.text-button):not(.suggested-action):not(.destructive-action):not(.titlebutton):not(.minimize):not(.maximize):not(.close),
headerbar button.circular:not(.text-button):not(.suggested-action):not(.destructive-action):not(.titlebutton):not(.minimize):not(.maximize):not(.close),
.titlebar button.image-button:not(.suggested-action):not(.destructive-action):not(.titlebutton):not(.minimize):not(.maximize):not(.close),
.titlebar menubutton > button:not(.text-button):not(.suggested-action):not(.destructive-action):not(.titlebutton):not(.minimize):not(.maximize):not(.close),
toolbarview > .top-bar button.image-button:not(.suggested-action):not(.destructive-action):not(.titlebutton):not(.minimize):not(.maximize):not(.close),
toolbarview > .top-bar menubutton > button:not(.text-button):not(.suggested-action):not(.destructive-action):not(.titlebutton):not(.minimize):not(.maximize):not(.close),
headerbar button.image-button:not(.suggested-action):not(.destructive-action):not(.titlebutton):not(.minimize):not(.maximize):not(.close):focus,
headerbar button.image-button:not(.suggested-action):not(.destructive-action):not(.titlebutton):not(.minimize):not(.maximize):not(.close):focus-visible,
headerbar menubutton > button:not(.text-button):not(.suggested-action):not(.destructive-action):not(.titlebutton):not(.minimize):not(.maximize):not(.close):focus,
headerbar menubutton > button:not(.text-button):not(.suggested-action):not(.destructive-action):not(.titlebutton):not(.minimize):not(.maximize):not(.close):focus-visible,
headerbar button.image-button:not(.suggested-action):not(.destructive-action):not(.titlebutton):not(.minimize):not(.maximize):not(.close):hover,
headerbar menubutton > button:not(.text-button):not(.suggested-action):not(.destructive-action):not(.titlebutton):not(.minimize):not(.maximize):not(.close):hover,
headerbar button.circular:not(.text-button):not(.suggested-action):not(.destructive-action):not(.titlebutton):not(.minimize):not(.maximize):not(.close):hover,
.titlebar button.image-button:not(.suggested-action):not(.destructive-action):not(.titlebutton):not(.minimize):not(.maximize):not(.close):hover,
.titlebar menubutton > button:not(.text-button):not(.suggested-action):not(.destructive-action):not(.titlebutton):not(.minimize):not(.maximize):not(.close):hover,
toolbarview > .top-bar button.image-button:not(.suggested-action):not(.destructive-action):not(.titlebutton):not(.minimize):not(.maximize):not(.close):hover,
toolbarview > .top-bar menubutton > button:not(.text-button):not(.suggested-action):not(.destructive-action):not(.titlebutton):not(.minimize):not(.maximize):not(.close):hover,
headerbar button.image-button:not(.suggested-action):not(.destructive-action):not(.titlebutton):not(.minimize):not(.maximize):not(.close):active,
headerbar menubutton > button:not(.text-button):not(.suggested-action):not(.destructive-action):not(.titlebutton):not(.minimize):not(.maximize):not(.close):active,
headerbar button.circular:not(.text-button):not(.suggested-action):not(.destructive-action):not(.titlebutton):not(.minimize):not(.maximize):not(.close):active,
.titlebar button.image-button:not(.suggested-action):not(.destructive-action):not(.titlebutton):not(.minimize):not(.maximize):not(.close):active,
.titlebar menubutton > button:not(.text-button):not(.suggested-action):not(.destructive-action):not(.titlebutton):not(.minimize):not(.maximize):not(.close):active,
toolbarview > .top-bar button.image-button:not(.suggested-action):not(.destructive-action):not(.titlebutton):not(.minimize):not(.maximize):not(.close):active,
toolbarview > .top-bar menubutton > button:not(.text-button):not(.suggested-action):not(.destructive-action):not(.titlebutton):not(.minimize):not(.maximize):not(.close):active,
headerbar button.image-button:not(.suggested-action):not(.destructive-action):not(.titlebutton):not(.minimize):not(.maximize):not(.close):checked,
headerbar menubutton > button:not(.text-button):not(.suggested-action):not(.destructive-action):not(.titlebutton):not(.minimize):not(.maximize):not(.close):checked,
headerbar button.circular:not(.text-button):not(.suggested-action):not(.destructive-action):not(.titlebutton):not(.minimize):not(.maximize):not(.close):checked,
.titlebar button.image-button:not(.suggested-action):not(.destructive-action):not(.titlebutton):not(.minimize):not(.maximize):not(.close):checked,
.titlebar menubutton > button:not(.text-button):not(.suggested-action):not(.destructive-action):not(.titlebutton):not(.minimize):not(.maximize):not(.close):checked,
toolbarview > .top-bar button.image-button:not(.suggested-action):not(.destructive-action):not(.titlebutton):not(.minimize):not(.maximize):not(.close):checked,
toolbarview > .top-bar menubutton > button:not(.text-button):not(.suggested-action):not(.destructive-action):not(.titlebutton):not(.minimize):not(.maximize):not(.close):checked,
headerbar button.image-button:not(.suggested-action):not(.destructive-action):not(.titlebutton):not(.minimize):not(.maximize):not(.close):disabled,
headerbar menubutton > button:not(.text-button):not(.suggested-action):not(.destructive-action):not(.titlebutton):not(.minimize):not(.maximize):not(.close):disabled,
headerbar button.image-button:not(.suggested-action):not(.destructive-action):not(.titlebutton):not(.minimize):not(.maximize):not(.close):backdrop,
headerbar menubutton > button:not(.text-button):not(.suggested-action):not(.destructive-action):not(.titlebutton):not(.minimize):not(.maximize):not(.close):backdrop {
    background-color: transparent;
    background-image: none;
    border-color: transparent;
    box-shadow: none;
    outline: none;
    animation: none;
    color: @theme_fg_color;
    transition: color 160ms ease;
}

headerbar button.image-button:not(.suggested-action):not(.destructive-action):not(.titlebutton):not(.minimize):not(.maximize):not(.close):backdrop,
headerbar menubutton > button:not(.text-button):not(.suggested-action):not(.destructive-action):not(.titlebutton):not(.minimize):not(.maximize):not(.close):backdrop,
.titlebar button.image-button:not(.suggested-action):not(.destructive-action):not(.titlebutton):not(.minimize):not(.maximize):not(.close):backdrop,
toolbarview > .top-bar button.image-button:not(.suggested-action):not(.destructive-action):not(.titlebutton):not(.minimize):not(.maximize):not(.close):backdrop {
    color: alpha(@theme_fg_color, 0.72);
}

headerbar button.image-button:not(.suggested-action):not(.destructive-action):not(.titlebutton):not(.minimize):not(.maximize):not(.close):hover,
headerbar button.image-button:not(.suggested-action):not(.destructive-action):not(.titlebutton):not(.minimize):not(.maximize):not(.close):backdrop:hover,
headerbar button.image-button:not(.suggested-action):not(.destructive-action):not(.titlebutton):not(.minimize):not(.maximize):not(.close):active,
headerbar menubutton > button:not(.text-button):not(.suggested-action):not(.destructive-action):not(.titlebutton):not(.minimize):not(.maximize):not(.close):hover,
headerbar menubutton > button:not(.text-button):not(.suggested-action):not(.destructive-action):not(.titlebutton):not(.minimize):not(.maximize):not(.close):backdrop:hover,
headerbar menubutton > button:not(.text-button):not(.suggested-action):not(.destructive-action):not(.titlebutton):not(.minimize):not(.maximize):not(.close):active,
headerbar button.circular:not(.text-button):not(.suggested-action):not(.destructive-action):not(.titlebutton):not(.minimize):not(.maximize):not(.close):hover,
headerbar button.circular:not(.text-button):not(.suggested-action):not(.destructive-action):not(.titlebutton):not(.minimize):not(.maximize):not(.close):active,
.titlebar button.image-button:not(.suggested-action):not(.destructive-action):not(.titlebutton):not(.minimize):not(.maximize):not(.close):hover,
.titlebar button.image-button:not(.suggested-action):not(.destructive-action):not(.titlebutton):not(.minimize):not(.maximize):not(.close):active,
.titlebar menubutton > button:not(.text-button):not(.suggested-action):not(.destructive-action):not(.titlebutton):not(.minimize):not(.maximize):not(.close):hover,
.titlebar menubutton > button:not(.text-button):not(.suggested-action):not(.destructive-action):not(.titlebutton):not(.minimize):not(.maximize):not(.close):active,
toolbarview > .top-bar button.image-button:not(.suggested-action):not(.destructive-action):not(.titlebutton):not(.minimize):not(.maximize):not(.close):hover,
toolbarview > .top-bar button.image-button:not(.suggested-action):not(.destructive-action):not(.titlebutton):not(.minimize):not(.maximize):not(.close):active,
toolbarview > .top-bar menubutton > button:not(.text-button):not(.suggested-action):not(.destructive-action):not(.titlebutton):not(.minimize):not(.maximize):not(.close):hover,
toolbarview > .top-bar menubutton > button:not(.text-button):not(.suggested-action):not(.destructive-action):not(.titlebutton):not(.minimize):not(.maximize):not(.close):active {
    background-color: transparent;
    background-image: none;
    box-shadow: none;
    animation: none;
    color: @success_color;
}

headerbar button.image-button:not(.suggested-action):not(.destructive-action):not(.titlebutton):not(.minimize):not(.maximize):not(.close):checked,
headerbar button.image-button:not(.suggested-action):not(.destructive-action):not(.titlebutton):not(.minimize):not(.maximize):not(.close):checked:hover,
headerbar button.image-button:not(.suggested-action):not(.destructive-action):not(.titlebutton):not(.minimize):not(.maximize):not(.close):backdrop:checked,
headerbar menubutton > button:not(.text-button):not(.suggested-action):not(.destructive-action):not(.titlebutton):not(.minimize):not(.maximize):not(.close):checked,
headerbar menubutton > button:not(.text-button):not(.suggested-action):not(.destructive-action):not(.titlebutton):not(.minimize):not(.maximize):not(.close):checked:hover,
headerbar menubutton > button:not(.text-button):not(.suggested-action):not(.destructive-action):not(.titlebutton):not(.minimize):not(.maximize):not(.close):backdrop:checked,
headerbar button.circular:not(.text-button):not(.suggested-action):not(.destructive-action):not(.titlebutton):not(.minimize):not(.maximize):not(.close):checked,
.titlebar button.image-button:not(.suggested-action):not(.destructive-action):not(.titlebutton):not(.minimize):not(.maximize):not(.close):checked,
.titlebar button.image-button:not(.suggested-action):not(.destructive-action):not(.titlebutton):not(.minimize):not(.maximize):not(.close):checked:hover,
.titlebar menubutton > button:not(.text-button):not(.suggested-action):not(.destructive-action):not(.titlebutton):not(.minimize):not(.maximize):not(.close):checked,
.titlebar menubutton > button:not(.text-button):not(.suggested-action):not(.destructive-action):not(.titlebutton):not(.minimize):not(.maximize):not(.close):checked:hover,
toolbarview > .top-bar button.image-button:not(.suggested-action):not(.destructive-action):not(.titlebutton):not(.minimize):not(.maximize):not(.close):checked,
toolbarview > .top-bar button.image-button:not(.suggested-action):not(.destructive-action):not(.titlebutton):not(.minimize):not(.maximize):not(.close):checked:hover,
toolbarview > .top-bar menubutton > button:not(.text-button):not(.suggested-action):not(.destructive-action):not(.titlebutton):not(.minimize):not(.maximize):not(.close):checked,
toolbarview > .top-bar menubutton > button:not(.text-button):not(.suggested-action):not(.destructive-action):not(.titlebutton):not(.minimize):not(.maximize):not(.close):checked:hover {
    background-color: transparent;
    background-image: none;
    box-shadow: none;
    color: @accent_color;
}

headerbar button.image-button:not(.suggested-action):not(.destructive-action):not(.titlebutton):not(.minimize):not(.maximize):not(.close):disabled,
headerbar menubutton > button:not(.text-button):not(.suggested-action):not(.destructive-action):not(.titlebutton):not(.minimize):not(.maximize):not(.close):disabled,
.titlebar button.image-button:not(.suggested-action):not(.destructive-action):not(.titlebutton):not(.minimize):not(.maximize):not(.close):disabled,
toolbarview > .top-bar button.image-button:not(.suggested-action):not(.destructive-action):not(.titlebutton):not(.minimize):not(.maximize):not(.close):disabled {
    background-color: transparent;
    color: alpha(@theme_fg_color, 0.30);
}

/* Mantener botones internos dentro de popovers del headerbar sin afectar por el estilo plano de topbar */
headerbar popover button.image-button:not(.suggested-action):not(.destructive-action):hover,
headerbar popover button.circular:not(.suggested-action):not(.destructive-action):hover {
    background-color: alpha(currentColor, 0.08);
    color: @theme_fg_color;
}

windowcontrols {
    padding: 2px;
    border-spacing: 4px;
}

windowcontrols > button:not(.suggested-action):not(.destructive-action),
headerbar windowcontrols > button:not(.suggested-action):not(.destructive-action),
headerbar.default-decoration windowcontrols > button:not(.suggested-action):not(.destructive-action),
windowcontrols > button:not(.suggested-action):not(.destructive-action):hover,
headerbar windowcontrols > button:not(.suggested-action):not(.destructive-action):hover,
headerbar.default-decoration windowcontrols > button:not(.suggested-action):not(.destructive-action):hover,
windowcontrols > button:not(.suggested-action):not(.destructive-action):active,
headerbar windowcontrols > button:not(.suggested-action):not(.destructive-action):active,
headerbar.default-decoration windowcontrols > button:not(.suggested-action):not(.destructive-action):active,
windowcontrols > button:not(.suggested-action):not(.destructive-action):focus,
windowcontrols > button:not(.suggested-action):not(.destructive-action):focus-visible,
windowcontrols > button:not(.suggested-action):not(.destructive-action):disabled,
headerbar windowcontrols > button:not(.suggested-action):not(.destructive-action):disabled,
windowcontrols > button:not(.suggested-action):not(.destructive-action):backdrop,
headerbar windowcontrols > button:not(.suggested-action):not(.destructive-action):backdrop {
    min-width: 24px;
    min-height: 24px;
    padding: 0;
    margin: 2px 1px;
    border: none;
    border-radius: 0;
    box-shadow: none;
    outline: none;
    opacity: 1;
    background-color: transparent;
    background-repeat: no-repeat;
    background-position: center;
    background-size: 16px 16px;
    color: @theme_fg_color;
    transition: color 160ms ease;
    animation: none;
}

windowcontrols > button:not(.suggested-action):not(.destructive-action):backdrop,
windowcontrols > button:not(.suggested-action):not(.destructive-action):backdrop:disabled,
headerbar windowcontrols > button:not(.suggested-action):not(.destructive-action):backdrop,
headerbar windowcontrols > button:not(.suggested-action):not(.destructive-action):backdrop:disabled {
    color: alpha(@theme_fg_color, 0.72);
}

windowcontrols > button:not(.suggested-action):not(.destructive-action) > image,
windowcontrols > button:not(.suggested-action):not(.destructive-action) image {
    opacity: 0;
    background: none;
}

windowcontrols > button.minimize:not(.suggested-action):not(.destructive-action),
headerbar windowcontrols > button.minimize:not(.suggested-action):not(.destructive-action),
headerbar.default-decoration windowcontrols > button.minimize:not(.suggested-action):not(.destructive-action) {
    background-image: -gtk-recolor(url("assets/scalable/window-minimize-symbolic.svg"));
}

windowcontrols > button.maximize:not(.suggested-action):not(.destructive-action),
headerbar windowcontrols > button.maximize:not(.suggested-action):not(.destructive-action),
headerbar.default-decoration windowcontrols > button.maximize:not(.suggested-action):not(.destructive-action) {
    background-image: -gtk-recolor(url("assets/scalable/window-maximize-symbolic.svg"));
}

window.maximized windowcontrols > button.maximize:not(.suggested-action):not(.destructive-action),
window.maximized headerbar windowcontrols > button.maximize:not(.suggested-action):not(.destructive-action),
.maximized windowcontrols > button.maximize:not(.suggested-action):not(.destructive-action),
.maximized headerbar windowcontrols > button.maximize:not(.suggested-action):not(.destructive-action) {
    background-image: -gtk-recolor(url("assets/scalable/window-restore-symbolic.svg"));
}

windowcontrols > button.close:not(.suggested-action):not(.destructive-action),
headerbar windowcontrols > button.close:not(.suggested-action):not(.destructive-action),
headerbar.default-decoration windowcontrols > button.close:not(.suggested-action):not(.destructive-action) {
    background-image: -gtk-recolor(url("assets/scalable/window-close-symbolic.svg"));
}

windowcontrols > button.minimize:not(.suggested-action):not(.destructive-action):hover,
windowcontrols > button.minimize:not(.suggested-action):not(.destructive-action):backdrop:hover,
headerbar windowcontrols > button.minimize:not(.suggested-action):not(.destructive-action):hover,
headerbar windowcontrols > button.minimize:not(.suggested-action):not(.destructive-action):backdrop:hover,
headerbar.default-decoration windowcontrols > button.minimize:not(.suggested-action):not(.destructive-action):hover,
windowcontrols > button.minimize:not(.suggested-action):not(.destructive-action):active,
headerbar windowcontrols > button.minimize:not(.suggested-action):not(.destructive-action):active,
windowcontrols > button.maximize:not(.suggested-action):not(.destructive-action):hover,
windowcontrols > button.maximize:not(.suggested-action):not(.destructive-action):backdrop:hover,
headerbar windowcontrols > button.maximize:not(.suggested-action):not(.destructive-action):hover,
headerbar windowcontrols > button.maximize:not(.suggested-action):not(.destructive-action):backdrop:hover,
headerbar.default-decoration windowcontrols > button.maximize:not(.suggested-action):not(.destructive-action):hover,
windowcontrols > button.maximize:not(.suggested-action):not(.destructive-action):active,
headerbar windowcontrols > button.maximize:not(.suggested-action):not(.destructive-action):active {
    background-color: transparent;
    box-shadow: none;
    color: @success_color;
}

windowcontrols > button.close:not(.suggested-action):not(.destructive-action):hover,
windowcontrols > button.close:not(.suggested-action):not(.destructive-action):backdrop:hover,
headerbar windowcontrols > button.close:not(.suggested-action):not(.destructive-action):hover,
headerbar windowcontrols > button.close:not(.suggested-action):not(.destructive-action):backdrop:hover,
headerbar.default-decoration windowcontrols > button.close:not(.suggested-action):not(.destructive-action):hover,
windowcontrols > button.close:not(.suggested-action):not(.destructive-action):active,
headerbar windowcontrols > button.close:not(.suggested-action):not(.destructive-action):active {
    background-color: transparent;
    box-shadow: none;
    color: @accent_color;
}

popover,
popover.background,
popover.menu,
popover.background.menu,
popover.background:backdrop,
popover.menu:backdrop,
menubar > item popover.menu,
menubar > item popover.menu.background {
    background-color: transparent;
    background-image: none;
    border: none;
    box-shadow: none;
    padding: 0;
}

popover > contents,
popover.background > contents,
popover.menu > contents,
popover.background.menu > contents,
popover.background:backdrop > contents,
menubar > item popover.menu.background popover.menu.background > contents {
    background-color: @popover_bg_color;
    $GTK4_BACKDROP_FILTER
    border-radius: 12px;
    border: none;
    box-shadow: none;
    padding: 6px;
}

popover > contents scrolledwindow,
popover > contents viewport,
popover.background > contents stack > scrolledwindow > viewport,
popover.menu > contents scrolledwindow,
popover.menu > contents viewport {
    background-color: transparent;
    border: none;
    box-shadow: none;
}

popover.menu modelbutton,
popover.background modelbutton {
    min-height: 22px;
    padding: 5px 12px;
    margin: 2px 4px;
    border-radius: 6px;
    border: none;
    box-shadow: none;
    background: transparent;
    color: @theme_fg_color;
    transition: background-color 80ms ease, color 80ms ease;
}

popover.menu > contents stack > box:first-child > box:first-child > modelbutton:first-child,
popover.background > contents > box > modelbutton:first-child {
    border-top-left-radius: 12px;
    border-top-right-radius: 12px;
}

popover.menu > contents stack > box:last-child > box:last-child > modelbutton:last-child,
popover.background > contents > box > modelbutton:last-child {
    border-bottom-left-radius: 12px;
    border-bottom-right-radius: 12px;
}

popover.menu modelbutton:hover,
popover.menu modelbutton:selected,
popover.background modelbutton:hover,
popover.background modelbutton:selected {
    background-color: alpha(@accent_color, 0.12);
    color: @accent_color;
    border: none;
    box-shadow: none;
}

popover.menu modelbutton:hover accelerator,
popover.menu modelbutton:selected accelerator,
popover.background modelbutton:hover accelerator,
popover.background modelbutton:selected accelerator,
popover.menu modelbutton:hover arrow,
popover.background modelbutton:hover arrow {
    color: @accent_color;
}

popover.menu modelbutton:disabled,
popover.background modelbutton:disabled {
    color: alpha(@theme_fg_color, 0.40);
}

popover.menu modelbutton:disabled accelerator,
popover.background modelbutton:disabled accelerator {
    color: alpha(@theme_fg_color, 0.30);
}

popover.menu separator,
popover.background > contents separator {
    min-height: 1px;
    background-color: alpha(@theme_fg_color, 0.08);
    margin: 4px 12px;
    border: none;
}

dropdown popover listview,
combobox popover listview {
    background-color: transparent;
    margin: 0;
    padding: 0;
}

dropdown popover listview > row,
combobox popover listview > row {
    min-height: 22px;
    padding: 5px 12px;
    margin: 2px 4px;
    border-radius: 6px;
    color: @theme_fg_color;
    transition: background-color 80ms ease, color 80ms ease;
}

dropdown popover listview > row:first-child,
combobox popover listview > row:first-child {
    border-top-left-radius: 12px;
    border-top-right-radius: 12px;
}

dropdown popover listview > row:last-child,
combobox popover listview > row:last-child {
    border-bottom-left-radius: 12px;
    border-bottom-right-radius: 12px;
}

dropdown popover listview > row:hover,
dropdown popover listview > row:selected,
combobox popover listview > row:hover,
combobox popover listview > row:selected {
    background-color: alpha(@accent_color, 0.12);
    color: @accent_color;
}

/* --- Checkboxes & Radios Unificados (Ventanas, Nautilus & Popovers) --- */
window.background.csd check,
window.solid-csd check,
popover check,
popover modelbutton check,
check {
    min-height: 16px;
    min-width: 16px;
    -gtk-icon-size: 16px;
    padding: 0;
    margin: 3px;
    border: 1.5px solid alpha(@theme_text_color, 0.40);
    background-clip: border-box;
    background-color: transparent;
    background-image: none;
    border-radius: 6px;
    box-shadow: none;
    -gtk-icon-source: none;
    transition: all 120ms cubic-bezier(0, 0, 0.2, 1);
}

window.background.csd radio,
window.solid-csd radio,
popover radio,
popover modelbutton radio,
radio {
    min-height: 16px;
    min-width: 16px;
    -gtk-icon-size: 16px;
    padding: 0;
    margin: 3px;
    border: 1.5px solid alpha(@theme_text_color, 0.45);
    background-clip: border-box;
    background-color: transparent;
    background-image: none;
    border-radius: 9999px;
    box-shadow: none;
    -gtk-icon-source: none;
    transition: all 120ms cubic-bezier(0, 0, 0.2, 1);
}

popover check,
popover radio,
popover modelbutton check,
popover modelbutton radio {
    transition: none;
    margin: 0;
    padding: 0;
}

popover check:dir(ltr),
popover radio:dir(ltr),
popover modelbutton check:dir(ltr),
popover modelbutton radio:dir(ltr) {
    margin-right: 6px;
}

popover check:dir(rtl),
popover radio:dir(rtl),
popover modelbutton check:dir(rtl),
popover modelbutton radio:dir(rtl) {
    margin-left: 6px;
}

window.background.csd check:not(:checked):not(:indeterminate):not(:disabled):hover,
popover check:not(:checked):not(:indeterminate):not(:disabled):hover,
popover modelbutton:hover check:not(:checked):not(:indeterminate):not(:disabled),
check:not(:checked):not(:indeterminate):not(:disabled):hover {
    border-color: alpha(@accent_color, 0.50);
    background-color: transparent;
    background-image: none;
}

window.background.csd radio:not(:checked):not(:indeterminate):not(:disabled):hover,
popover radio:not(:checked):not(:indeterminate):not(:disabled):hover,
popover modelbutton:hover radio:not(:checked):not(:indeterminate):not(:disabled),
radio:not(:checked):not(:indeterminate):not(:disabled):hover {
    border-color: alpha(@accent_color, 0.55);
    background-color: transparent;
    background-image: none;
}

window.background.csd check:active:not(:checked):not(:indeterminate),
popover check:active:not(:checked):not(:indeterminate),
check:active:not(:checked):not(:indeterminate) {
    border-color: alpha(@accent_color, 0.75);
}

window.background.csd radio:active:not(:checked):not(:indeterminate),
popover radio:active:not(:checked):not(:indeterminate),
radio:active:not(:checked):not(:indeterminate) {
    border-color: alpha(@accent_color, 0.85);
}

window.background.csd check:checked,
window.background.csd check:indeterminate,
popover check:checked,
popover check:indeterminate,
popover check:active:checked,
popover check:active:indeterminate,
popover modelbutton check:checked,
popover modelbutton check:indeterminate,
check:checked,
check:indeterminate {
    border-color: alpha(@accent_color, 0.75);
    background-color: alpha(@accent_color, 0.24);
    background-image: none;
    color: @accent_color;
}

window.background.csd check:checked,
popover check:checked,
popover check:active:checked,
popover modelbutton check:checked,
check:checked {
    -gtk-icon-source: -gtk-scaled(-gtk-recolor(url("assets/scalable/check-symbolic.svg")), -gtk-recolor(url("assets/scalable/check-symbolic@2.svg")));
}

window.background.csd check:indeterminate,
popover check:indeterminate,
popover check:active:indeterminate,
popover modelbutton check:indeterminate,
check:indeterminate {
    -gtk-icon-source: -gtk-scaled(-gtk-recolor(url("assets/scalable/line-symbolic.svg")), -gtk-recolor(url("assets/scalable/line-symbolic@2.svg")));
}

window.background.csd check:checked:hover,
window.background.csd check:indeterminate:hover,
popover check:checked:hover,
popover check:indeterminate:hover,
popover modelbutton:hover check:checked,
popover modelbutton:hover check:indeterminate,
check:checked:hover,
check:indeterminate:hover {
    background-color: alpha(@accent_color, 0.35);
    border-color: alpha(@accent_color, 0.85);
    color: @accent_color;
}

window.background.csd check:checked:active,
window.background.csd check:indeterminate:active,
popover check:checked:active,
popover check:indeterminate:active,
popover check:active:checked:hover,
popover modelbutton check:checked:active,
popover modelbutton check:indeterminate:active,
check:checked:active,
check:indeterminate:active {
    background-color: alpha(@accent_color, 0.45);
    border-color: alpha(@accent_color, 0.95);
    color: @accent_color;
}

window.background.csd check:checked:disabled,
window.background.csd check:indeterminate:disabled,
popover check:checked:disabled,
popover check:indeterminate:disabled,
popover modelbutton check:checked:disabled,
popover modelbutton check:indeterminate:disabled,
check:checked:disabled,
check:indeterminate:disabled {
    background-color: alpha(@accent_color, 0.10);
    border-color: alpha(@accent_color, 0.20);
    color: alpha(@accent_color, 0.20);
}

window.background.csd radio:checked,
window.background.csd radio:indeterminate,
popover radio:checked,
popover radio:indeterminate,
popover radio:active:checked,
popover radio:active:indeterminate,
popover modelbutton radio:checked,
popover modelbutton radio:indeterminate,
radio:checked,
radio:indeterminate {
    border-color: alpha(@accent_color, 0.85);
    background-color: transparent;
    color: @accent_color;
}

window.background.csd radio:checked,
window.background.csd radio:checked:hover,
window.background.csd radio:checked:active,
popover radio:checked,
popover radio:checked:hover,
popover radio:checked:active,
popover radio:active:checked,
popover radio:active:checked:hover,
popover modelbutton radio:checked,
popover modelbutton:hover radio:checked,
radio:checked,
radio:checked:hover,
radio:checked:active {
    -gtk-icon-source: none;
    background-image: radial-gradient(circle, @accent_color 0%, @accent_color 33%, transparent 38%);
}

window.background.csd radio:indeterminate,
popover radio:indeterminate,
popover modelbutton radio:indeterminate,
radio:indeterminate {
    -gtk-icon-source: -gtk-scaled(-gtk-recolor(url("assets/scalable/line-symbolic.svg")), -gtk-recolor(url("assets/scalable/line-symbolic@2.svg")));
}

window.background.csd radio:checked:hover,
window.background.csd radio:indeterminate:hover,
popover radio:checked:hover,
popover radio:indeterminate:hover,
popover modelbutton:hover radio:checked,
popover modelbutton:hover radio:indeterminate,
radio:checked:hover,
radio:indeterminate:hover {
    background-color: transparent;
    border-color: alpha(@accent_color, 0.95);
    color: @accent_color;
}

window.background.csd radio:checked:active,
window.background.csd radio:indeterminate:active,
popover radio:checked:active,
popover radio:indeterminate:active,
popover modelbutton radio:checked:active,
popover modelbutton radio:indeterminate:active,
radio:checked:active,
radio:indeterminate:active {
    background-color: transparent;
    border-color: alpha(@accent_color, 1.0);
    color: @accent_color;
}

window.background.csd check:disabled,
window.background.csd radio:disabled,
popover check:disabled,
popover radio:disabled,
check:disabled,
radio:disabled {
    border-color: alpha(@theme_text_color, 0.20);
    color: alpha(@theme_text_color, 0.20);
    background-color: transparent;
    background-image: none;
}

window.background.csd radio:checked:disabled,
popover radio:checked:disabled,
popover modelbutton radio:checked:disabled,
radio:checked:disabled {
    background-color: transparent;
    border-color: alpha(@accent_color, 0.20);
    color: alpha(@accent_color, 0.20);
    -gtk-icon-source: none;
    background-image: radial-gradient(circle, alpha(@theme_text_color, 0.3) 0%, alpha(@theme_text_color, 0.3) 33%, transparent 38%);
}

window.background.csd radio:indeterminate:disabled,
popover radio:indeterminate:disabled,
popover modelbutton radio:indeterminate:disabled,
radio:indeterminate:disabled {
    background-color: transparent;
    border-color: alpha(@accent_color, 0.20);
    color: alpha(@accent_color, 0.20);
}
EOF

# Sincronizar el tema instalado para GTK4
if [ -d "$THEME_DIR/gtk-4.0" ]; then
    sed 's|\.\./\.\./\.cache|../../../../../.cache|g' "$OUT_GTK4" > "$THEME_DIR/gtk-4.0/gtk-dark.css"
    cp -f "$THEME_DIR/gtk-4.0/gtk-dark.css" "$THEME_DIR/gtk-4.0/gtk.css"
fi

# ── Hot-reload de tema para aplicaciones GTK3 ─────────────────────────────
if [ "${HOT_RELOAD:-1}" = "1" ]; then
    TARGET_GTK_THEME="CripertoGTK"

    # Asegurar que el tema puente autónomo exista en el usuario
    BRIDGE_DIR=~/.local/share/themes/CripertoBridge
    if [ ! -f "$BRIDGE_DIR/gtk-3.0/gtk.css" ]; then
        mkdir -p "$BRIDGE_DIR/gtk-3.0" "$BRIDGE_DIR/gtk-4.0"
        printf '/* CripertoBridge GTK3 */\n' > "$BRIDGE_DIR/gtk-3.0/gtk.css"
        printf '/* CripertoBridge GTK3 */\n' > "$BRIDGE_DIR/gtk-3.0/gtk-dark.css"
        printf '/* CripertoBridge GTK4 */\n' > "$BRIDGE_DIR/gtk-4.0/gtk.css"
        printf '/* CripertoBridge GTK4 */\n' > "$BRIDGE_DIR/gtk-4.0/gtk-dark.css"
        cat << 'EOFB' > "$BRIDGE_DIR/index.theme"
[Desktop Entry]
Type=X-GNOME-Metatheme
Name=CripertoBridge
Comment=Bridge theme for instant live CSS hot reload
Encoding=UTF-8

[X-GNOME-Metatheme]
GtkTheme=CripertoBridge
EOFB
    fi

    # GTK3: alternar momentáneamente a CripertoBridge y fijar siempre CripertoGTK como tema final
    gsettings set org.gnome.desktop.interface gtk-theme "CripertoBridge" 2>/dev/null || true
    sleep 0.08
    gsettings set org.gnome.desktop.interface gtk-theme "$TARGET_GTK_THEME" 2>/dev/null || true

    # Forzar a xsettingsd si está en ejecución (apps XWayland / X11)
    if pgrep -x "xsettingsd" >/dev/null 2>&1; then
        pkill -HUP -x "xsettingsd" 2>/dev/null || true
    fi
fi
