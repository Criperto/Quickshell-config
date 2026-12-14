#!/bin/bash
# Aplica los colores de pywal al tema CripertoGTK (GTK3 y GTK4)
# Uso: ./gtk-pywal.sh [opacidad_0_100] [hot_reload_0_o_1]
# Se llama desde wallpaper.sh tras pywal, y desde apply-window-opacity.sh

set -eu

_SELF_PATH="$(readlink -f "${BASH_SOURCE[0]}" 2>/dev/null || realpath "${BASH_SOURCE[0]}" 2>/dev/null || printf '%s' "${BASH_SOURCE[0]}")"
SCRIPT_DIR="$(cd "$(dirname "$_SELF_PATH")" && pwd)"
XDG_DATA="${XDG_DATA_HOME:-$HOME/.local/share}"
XDG_CFG="${XDG_CONFIG_HOME:-$HOME/.config}"
XDG_CACHE="${XDG_CACHE_HOME:-$HOME/.cache}"
THEME_DIR="$XDG_DATA/themes/CripertoGTK"

if [ -z "${DBUS_SESSION_BUS_ADDRESS:-}" ] && [ -S "${XDG_RUNTIME_DIR:-/run/user/$(id -u)}/bus" ]; then
    export DBUS_SESSION_BUS_ADDRESS="unix:path=${XDG_RUNTIME_DIR:-/run/user/$(id -u)}/bus"
fi

if [ ! -d "$THEME_DIR" ] && [ -d "$SCRIPT_DIR/CripertoGTK" ]; then
    mkdir -p "$XDG_DATA/themes"
    cp -a "$SCRIPT_DIR/CripertoGTK" "$THEME_DIR"
fi

# Asegurar que los iconos simbólicos propios del CSD existan en el tema instalado
if [ -d "$THEME_DIR/gtk-3.0/assets" ] && [ -d "$SCRIPT_DIR/CripertoGTK/gtk-3.0/assets" ]; then
    cp -f "$SCRIPT_DIR/CripertoGTK/gtk-3.0/assets"/window-*-symbolic.svg "$THEME_DIR/gtk-3.0/assets/" 2>/dev/null || true
fi
if [ -d "$THEME_DIR/gtk-4.0/assets/scalable" ] && [ -d "$SCRIPT_DIR/CripertoGTK/gtk-4.0/assets/scalable" ]; then
    cp -f "$SCRIPT_DIR/CripertoGTK/gtk-4.0/assets/scalable"/window-*-symbolic.svg "$THEME_DIR/gtk-4.0/assets/scalable/" 2>/dev/null || true
fi

# Resolver tema de iconos activo respetando configuración persistida antes que fallbacks
_resolve_active_icon_theme_name() {
    local theme=""
    local icon_conf="$XDG_CFG/cripertoshell/icontheme.conf"
    if [ -r "$icon_conf" ]; then
        theme=$(awk -F'=' '/^[[:space:]]*appTheme[[:space:]]*=/{print substr($0,index($0,"=")+1);exit}' "$icon_conf" 2>/dev/null | xargs || true)
    fi
    local qs_theme_cache="$XDG_CACHE/quickshell/qs-icon-theme.txt"
    if [ -z "$theme" ] && [ -s "$qs_theme_cache" ]; then
        theme=$(head -n1 "$qs_theme_cache" 2>/dev/null | tr -d '[:space:]')
    elif [ -z "$theme" ] && [ -s "$HOME/.cache/qs-icon-theme.txt" ]; then
        theme=$(head -n1 "$HOME/.cache/qs-icon-theme.txt" 2>/dev/null | tr -d '[:space:]')
    fi
    if [ -z "$theme" ] && [ -r "$XDG_CFG/gtk-3.0/settings.ini" ]; then
        theme=$(sed -n 's/^[[:space:]]*gtk-icon-theme-name[[:space:]]*=[[:space:]]*//p' "$XDG_CFG/gtk-3.0/settings.ini" | head -n1 | tr -d '[:space:]')
    fi
    if [ -z "$theme" ] && command -v gsettings >/dev/null 2>&1 && [ -n "${DBUS_SESSION_BUS_ADDRESS:-}" ]; then
        theme=$(gsettings get org.gnome.desktop.interface icon-theme 2>/dev/null | tr -d "'[:space:]" || true)
    fi
    printf '%s' "$theme"
}

_resolve_active_icon_dir() {
    local theme
    theme=$(_resolve_active_icon_theme_name)
    [ -z "$theme" ] && return 0

    local base
    for base in "$XDG_DATA/icons" "$HOME/.icons"; do
        if [ -d "$base/$theme/actions" ] && [ -w "$base/$theme/actions" ]; then
            printf '%s' "$base/$theme"
            return 0
        fi
    done
    return 0
}

ICON_SRC_DIR="$SCRIPT_DIR/../icons"
ACTIVE_ICON_DIR=$(_resolve_active_icon_dir || true)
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

# Plantillas base versionadas dentro de CripertoShell (Git es el control de versiones)
SRC_GTK3="$SCRIPT_DIR/CripertoGTK/gtk-3.0/gtk-dark.css"
SRC_GTK4="$SCRIPT_DIR/CripertoGTK/gtk-4.0/gtk-dark.css"

if [ ! -f "$SRC_GTK3" ] || [ ! -f "$SRC_GTK4" ]; then
    echo "Error: plantillas base de CripertoGTK no encontradas en $SCRIPT_DIR/CripertoGTK" >&2
    exit 1
fi

mkdir -p "$THEME_DIR/gtk-3.0"
OUT_GTK3="$THEME_DIR/gtk-3.0/gtk-dark.css"
OUT_GTK4="$XDG_CFG/gtk-4.0/gtk.css"

# Evitar que $XDG_CFG/gtk-3.0/gtk.css (PRIORITY_USER) tape la recarga dinámica de CripertoGTK
rm -f "$XDG_CFG/gtk-3.0/gtk.css"
# Asegurar que $XDG_CFG/gtk-4.0/gtk.css sea archivo real (no symlink al tema) y enlazar assets para url("assets/...")
mkdir -p "$XDG_CFG/gtk-4.0"
[ -L "$OUT_GTK4" ] && rm -f "$OUT_GTK4"
if [ -d "$THEME_DIR/gtk-4.0/assets" ] && { [ -L "$XDG_CFG/gtk-4.0/assets" ] || [ ! -e "$XDG_CFG/gtk-4.0/assets" ]; }; then
    ln -sfn "$THEME_DIR/gtk-4.0/assets" "$XDG_CFG/gtk-4.0/assets"
fi

OPACITY="${1:-}"
HOT_RELOAD="${2:-1}"

# Leer opacidad de general.conf si no se especificó como argumento
if [ -z "$OPACITY" ]; then
    CONF="${XDG_CONFIG_HOME:-$HOME/.config}/cripertoshell/general.conf"
    if [ -f "$CONF" ]; then
        OPACITY=$(grep -E '^[[:space:]]*panelOpacity[[:space:]]*=' "$CONF" 2>/dev/null | cut -d= -f2 | tr -d '[:space:]' || true)
    fi
fi
OPACITY="${OPACITY:-80}"
if ! [[ "$OPACITY" =~ ^[0-9]+$ ]]; then OPACITY=80; fi
if [ "$OPACITY" -gt 100 ]; then OPACITY=100; fi
if [ "$OPACITY" -lt 10 ]; then OPACITY=10; fi

# Calcular canales alfa para capas
ALPHA=$(LC_ALL=C awk -v op="$OPACITY" 'BEGIN { printf "%.2f", op / 100 }')
ALPHA_HEADER=$(LC_ALL=C awk -v a="$ALPHA" 'BEGIN { h = a + 0.10; printf "%.2f", (h > 1.0 ? 1.0 : h) }')
ALPHA_CARD=$(LC_ALL=C awk -v a="$ALPHA" 'BEGIN { c = a + 0.08; printf "%.2f", (c > 1.0 ? 1.0 : c) }')
ALPHA_POPOVER=$(LC_ALL=C awk -v a="$ALPHA" 'BEGIN { p = a + 0.08; if (p > 0.90) p = 0.90; if (p < 0.20) p = 0.20; printf "%.2f", p }')

# Leer colores de pywal
WAL_COLORS="$XDG_CACHE/wal/colors"
C0=$(sed -n '1p' "$WAL_COLORS" 2>/dev/null || echo "#181818")   # background oscuro
C1=$(sed -n '2p' "$WAL_COLORS" 2>/dev/null || echo "#e06c75")   # color1 rojo
C2=$(sed -n '3p' "$WAL_COLORS" 2>/dev/null || echo "#98c379")   # color2 verde
C3=$(sed -n '4p' "$WAL_COLORS" 2>/dev/null || echo "#e5c07b")   # color3 amarillo
C4=$(sed -n '5p' "$WAL_COLORS" 2>/dev/null || echo "#61afef")   # color4 accent
C7=$(sed -n '8p' "$WAL_COLORS" 2>/dev/null || echo "#abb2bf")   # color7 foreground
C8=$(sed -n '9p' "$WAL_COLORS" 2>/dev/null || echo "#282c34")   # color8 bg alt

# GTK3 (directo en CripertoGTK para que gsettings pueda recargar en vivo)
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
    -e "s/#CF9DA6/$C1/g" \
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
.toolbar:not(.osd),
menubar,
.menubar,
menubar:backdrop,
.menubar:backdrop,
notebook,
notebook.frame,
notebook > stack {
    background-color: transparent;
    background-image: none;
    border-bottom: none;
    box-shadow: none;
}

overshoot.top,
overshoot.bottom,
overshoot.left,
overshoot.right {
    background-image: none;
    background-color: transparent;
    border: none;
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
    background-image: none;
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
    color: @theme_fg_color;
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
    color: @theme_fg_color;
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
    color: @theme_selected_fg_color;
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

/* --- Nemo File Manager (GTK3): Transparencia Uniforme & Estilo Nautilus/Thunar --- */
.nemo-window,
window.nemo-window,
window.background.nemo-window,
window.background.csd.nemo-window {
    background-color: @window_bg_color;
}

/* Contenedores estructurales y vistas transparentes */
.nemo-window > grid,
.nemo-window paned,
.nemo-window paned.horizontal,
.nemo-window paned > box,
.nemo-window .nemo-window-pane,
.nemo-window notebook,
.nemo-window notebook > stack,
.nemo-window overlay,
.nemo-window scrolledwindow,
.nemo-window scrolledwindow.view,
.nemo-window scrolledwindow viewport,
.nemo-window scrolledwindow.view > widget:not(:selected),
.nemo-window .view:not(:selected):not(:hover),
.nemo-window iconview.view:not(:selected):not(:hover),
.nemo-window treeview.view:not(:selected):not(:hover) {
    background-color: transparent;
    background-image: none;
    box-shadow: none;
    border: none;
}

.nemo-window .nemo-inactive-pane .view:not(:selected):not(:hover) {
    background-color: rgba(0, 0, 0, 0.10);
    background-image: none;
}

.nemo-window .view:selected,
.nemo-window .view selection,
.nemo-window iconview.view:selected {
    background-color: alpha(@accent_color, 0.35);
    background-image: none;
    color: @theme_selected_fg_color;
}

/* Barra de menús superior */
.nemo-window menubar,
.nemo-window .menubar {
    background-color: transparent;
    background-image: none;
    border: none;
    box-shadow: none;
}

.nemo-window menubar > menuitem {
    background-color: transparent;
    color: @theme_fg_color;
}

.nemo-window menubar > menuitem:hover {
    background-color: alpha(currentColor, 0.08);
    color: @theme_fg_color;
}

/* Barra principal, botones y PathBar */
.nemo-window .primary-toolbar,
.nemo-window toolbar.primary-toolbar {
    background-color: transparent;
    background-image: none;
    box-shadow: none;
    border: none;
    border-bottom: 1px solid rgba(255, 255, 255, 0.08);
}

.nemo-window .primary-toolbar button,
.nemo-window .toolbar button {
    background-color: transparent;
    background-image: none;
    border: none;
    box-shadow: none;
    color: @theme_fg_color;
}

.nemo-window .primary-toolbar button:hover,
.nemo-window .toolbar button:hover {
    background-color: alpha(currentColor, 0.08);
    box-shadow: none;
    color: @theme_fg_color;
}

.nemo-window .primary-toolbar button:not(.text-button):active,
.nemo-window .primary-toolbar button:not(.text-button):checked,
.nemo-window .primary-toolbar button:active,
.nemo-window .primary-toolbar button:checked,
.nemo-window .toolbar button:active,
.nemo-window .toolbar button:checked {
    background-color: alpha(@accent_color, 0.24);
    box-shadow: none;
    color: @accent_color;
}

.nemo-window .primary-toolbar button:not(.text-button):checked:hover,
.nemo-window .primary-toolbar button:checked:hover,
.nemo-window .toolbar button:checked:hover {
    background-color: alpha(@accent_color, 0.35);
    box-shadow: none;
    color: @accent_color;
}

.nemo-window infobar > revealer > box,
.nemo-window infobar:backdrop > revealer > box {
    background-color: alpha(@theme_bg_color, 0.45);
    color: @theme_fg_color;
}

.nemo-window infobar.error > revealer > box,
.nemo-window infobar.error:backdrop > revealer > box {
    background-color: alpha(@error_color, 0.18);
    color: @theme_fg_color;
    border-bottom: 1px solid alpha(@error_color, 0.35);
}

.nemo-window .primary-toolbar .path-bar > button.text-button {
    border-radius: 8px;
    border-image: none;
    background-color: transparent;
    background-image: none;
    color: alpha(@theme_fg_color, 0.72);
}

.nemo-window .primary-toolbar .path-bar > button.text-button:hover,
.nemo-window .primary-toolbar .path-bar > button.text-button:active {
    background-color: alpha(currentColor, 0.08);
    color: @theme_fg_color;
}

.nemo-window .primary-toolbar .path-bar > button.text-button:checked {
    border-image: none;
    background-color: alpha(@accent_color, 0.22);
    color: @accent_color;
    font-weight: 600;
}

/* Campos de ruta / búsqueda (Opción B minimalista) */
.nemo-window .primary-toolbar entry,
.nemo-window .nemo-window-pane widget.entry,
.nemo-window entry,
.nemo-window entry:backdrop {
    background-color: transparent;
    background-image: none;
    border: 1px solid rgba(255, 255, 255, 0.10);
    border-radius: 8px;
    box-shadow: none;
    color: @theme_text_color;
}

.nemo-window .primary-toolbar entry:focus,
.nemo-window .nemo-window-pane widget.entry:focus,
.nemo-window entry:focus {
    background-color: alpha(currentColor, 0.06);
    border: 1px solid alpha(@accent_color, 0.50);
    box-shadow: none;
    color: @theme_text_color;
}

/* Panel lateral izquierdo (Places / Tree) transparente */
.nemo-window paned > .sidebar,
.nemo-window paned > .sidebar > scrolledwindow.frame,
.nemo-window .nemo-places-sidebar,
.nemo-window paned > .sidebar treeview,
.nemo-window paned > .sidebar treeview.view,
.nemo-window paned > .sidebar > scrolledwindow.frame treeview.view:not(:selected):not(:hover) {
    background-color: transparent;
    background-image: none;
    box-shadow: none;
    border: none;
    border-radius: 0;
    color: @theme_fg_color;
}

.nemo-window paned > .sidebar {
    border-right: 1px solid rgba(255, 255, 255, 0.08);
}

.nemo-window paned > .sidebar .places-treeview,
.nemo-window .places-treeview {
    -NemoPlacesTreeView-disk-full-bg-color: rgba(255, 255, 255, 0.16);
    -NemoPlacesTreeView-disk-full-fg-color: @accent_color;
}

.nemo-window paned > .sidebar treeview.view.expander {
    color: alpha(@theme_fg_color, 0.65);
}

.nemo-window paned > .sidebar treeview.view.expander:hover,
.nemo-window paned > .sidebar treeview.view.expander:active {
    color: @theme_fg_color;
}

.nemo-window paned > .sidebar treeview.view:hover,
.nemo-window paned > .sidebar treeview.view row:hover {
    background-color: alpha(currentColor, 0.06);
    background-image: none;
}

.nemo-window paned > .sidebar treeview.view:selected,
.nemo-window paned > .sidebar treeview.view row:selected,
.nemo-window paned > .sidebar treeview.view:selected:focus,
.nemo-window paned > .sidebar treeview.view:selected:backdrop {
    background-color: alpha(@accent_color, 0.16);
    background-image: none;
    color: @accent_color;
    font-weight: 600;
}

.nemo-window paned > .sidebar treeview.view:selected label,
.nemo-window paned > .sidebar treeview.view:selected cell,
.nemo-window paned > .sidebar treeview.view:selected image,
.nemo-window paned > .sidebar treeview.view:selected:backdrop label,
.nemo-window paned > .sidebar treeview.view:selected:backdrop cell,
.nemo-window paned > .sidebar treeview.view:selected:backdrop image {
    color: @accent_color;
}

.nemo-window paned > .sidebar treeview.view:selected:hover,
.nemo-window paned > .sidebar treeview.view row:selected:hover {
    background-color: alpha(@accent_color, 0.22);
    background-image: none;
    color: @accent_color;
}

/* Barra de estado inferior y barra flotante */
.nemo-window > grid > widget > box.toolbar {
    background-color: transparent;
    background-image: none;
    box-shadow: none;
    border-top: 1px solid rgba(255, 255, 255, 0.08);
}

.nemo-window statusbar,
.nemo-window statusbar frame,
.nemo-window statusbar frame > border,
.nemo-window statusbar label {
    background-color: transparent;
    background-image: none;
    border: none;
    box-shadow: none;
}

.nemo-window notebook > stack > box > overlay .floating-bar,
.nemo-window .floating-bar {
    background-color: @popover_bg_color;
    color: @theme_fg_color;
    border: 1px solid rgba(255, 255, 255, 0.12);
    border-radius: 8px;
    box-shadow: none;
}

.nemo-window notebook > stack > box > overlay .floating-bar button,
.nemo-window .floating-bar button {
    background-color: transparent;
    color: @theme_fg_color;
}

/* --- PCManFM File Manager (GTK3): Transparencia Uniforme & Estilo Nautilus/Thunar --- */
window.background > box.vertical > menubar#menubar {
    background-color: transparent;
    background-image: none;
    border: none;
    box-shadow: none;
}

window.background > box.vertical > menubar#menubar > menuitem {
    background-color: transparent;
    color: @theme_fg_color;
}

window.background > box.vertical > menubar#menubar > menuitem:hover {
    background-color: alpha(currentColor, 0.08);
    color: @theme_fg_color;
}

window.background > box.vertical > toolbar#toolbar {
    background-color: transparent;
    background-image: none;
    box-shadow: none;
    border: none;
    border-bottom: 1px solid rgba(255, 255, 255, 0.08);
}

window.background > box.vertical > toolbar#toolbar button,
window.background > box.vertical > toolbar#toolbar toolbutton button {
    background-color: transparent;
    background-image: none;
    border: none;
    box-shadow: none;
    color: @theme_fg_color;
}

window.background > box.vertical > toolbar#toolbar button:hover,
window.background > box.vertical > toolbar#toolbar toolbutton button:hover {
    background-color: alpha(currentColor, 0.08);
    color: @theme_fg_color;
}

window.background > box.vertical > toolbar#toolbar button:active,
window.background > box.vertical > toolbar#toolbar button:checked,
window.background > box.vertical > toolbar#toolbar toolbutton button:active,
window.background > box.vertical > toolbar#toolbar toolbutton button:checked {
    background-color: alpha(@accent_color, 0.24);
    color: @accent_color;
}

window.background > box.vertical > toolbar#toolbar button.radio:checked {
    background-color: alpha(@accent_color, 0.22);
    color: @accent_color;
    font-weight: 600;
}

window.background > box.vertical > toolbar#toolbar entry,
window.background > box.vertical > toolbar#toolbar entry:backdrop {
    background-color: transparent;
    background-image: none;
    border: 1px solid rgba(255, 255, 255, 0.10);
    border-radius: 8px;
    box-shadow: none;
    color: @theme_text_color;
}

window.background > box.vertical > toolbar#toolbar entry:focus {
    background-color: alpha(currentColor, 0.06);
    border: 1px solid alpha(@accent_color, 0.50);
    box-shadow: none;
    color: @theme_text_color;
}

window.background > box.vertical > notebook,
window.background > box.vertical > notebook > header,
window.background > box.vertical > notebook > stack,
window.background > box.vertical > notebook > stack > paned.horizontal {
    background-color: transparent;
    background-image: none;
    box-shadow: none;
    border: none;
    border-radius: 0;
}

window.background > box.vertical > notebook > header {
    border-bottom: 1px solid rgba(255, 255, 255, 0.08);
}

/* Panel lateral (FmSidePane / FmPlacesView) */
window.background > box.vertical > notebook > stack > paned.horizontal > box.vertical {
    background-color: transparent;
    background-image: none;
    border-right: 1px solid rgba(255, 255, 255, 0.08);
}

window.background > box.vertical > notebook > stack > paned.horizontal > box.vertical > box.horizontal > button.flat {
    background-color: transparent;
    background-image: none;
    border: none;
    box-shadow: none;
    color: @theme_fg_color;
}

window.background > box.vertical > notebook > stack > paned.horizontal > box.vertical > box.horizontal > button.flat:hover {
    background-color: alpha(currentColor, 0.08);
}

window.background > box.vertical > notebook > stack > paned.horizontal > box.vertical scrolledwindow,
window.background > box.vertical > notebook > stack > paned.horizontal > box.vertical scrolledwindow treeview.view:not(:selected):not(:hover) {
    background-color: transparent;
    background-image: none;
    border: none;
}

window.background > box.vertical > notebook > stack > paned.horizontal > box.vertical scrolledwindow treeview.view:hover,
window.background > box.vertical > notebook > stack > paned.horizontal > box.vertical scrolledwindow treeview.view row:hover {
    background-color: alpha(currentColor, 0.06);
    background-image: none;
}

window.background > box.vertical > notebook > stack > paned.horizontal > box.vertical scrolledwindow treeview.view:selected,
window.background > box.vertical > notebook > stack > paned.horizontal > box.vertical scrolledwindow treeview.view row:selected,
window.background > box.vertical > notebook > stack > paned.horizontal > box.vertical scrolledwindow treeview.view:selected:focus,
window.background > box.vertical > notebook > stack > paned.horizontal > box.vertical scrolledwindow treeview.view:selected:backdrop,
window.background > box.vertical > notebook > stack > paned.horizontal > box.vertical scrolledwindow treeview.view:selected:not(.progressbar):not(.trough) {
    background-color: alpha(@accent_color, 0.16);
    background-image: none;
    color: @accent_color;
    font-weight: 600;
}

window.background > box.vertical > notebook > stack > paned.horizontal > box.vertical scrolledwindow treeview.view:selected:hover,
window.background > box.vertical > notebook > stack > paned.horizontal > box.vertical scrolledwindow treeview.view row:selected:hover {
    background-color: alpha(@accent_color, 0.22);
    background-image: none;
    color: @accent_color;
}

window.background > box.vertical > notebook > stack > paned.horizontal > box.vertical scrolledwindow treeview.view:selected label,
window.background > box.vertical > notebook > stack > paned.horizontal > box.vertical scrolledwindow treeview.view:selected cell,
window.background > box.vertical > notebook > stack > paned.horizontal > box.vertical scrolledwindow treeview.view:selected image,
window.background > box.vertical > notebook > stack > paned.horizontal > box.vertical scrolledwindow treeview.view:selected:backdrop label,
window.background > box.vertical > notebook > stack > paned.horizontal > box.vertical scrolledwindow treeview.view:selected:backdrop cell,
window.background > box.vertical > notebook > stack > paned.horizontal > box.vertical scrolledwindow treeview.view:selected:backdrop image {
    color: @accent_color;
}

/* Vista principal de archivos (FmStandardView / ExoIconView / ExoTreeView) */
window.background > box.vertical > notebook > stack > paned.horizontal > box.horizontal,
window.background > box.vertical > notebook > stack > paned.horizontal > box.horizontal scrolledwindow,
window.background > box.vertical > notebook > stack > paned.horizontal > box.horizontal scrolledwindow > widget:not(:selected):not(:hover),
window.background > box.vertical > notebook > stack > paned.horizontal > box.horizontal scrolledwindow > treeview.view:not(:selected):not(:hover),
window.background > box.vertical > notebook > stack > paned.horizontal > box.horizontal scrolledwindow .view:not(:selected):not(:hover) {
    background-color: transparent;
    background-image: none;
    border: none;
    box-shadow: none;
}

window.background > box.vertical > notebook > stack > paned.horizontal > box.horizontal scrolledwindow > widget:selected,
window.background > box.vertical > notebook > stack > paned.horizontal > box.horizontal scrolledwindow > treeview.view:selected {
    background-color: alpha(@accent_color, 0.35);
    background-image: none;
    color: @theme_selected_fg_color;
}

/* Barra de estado inferior de PCManFM */
window.background > box.vertical > statusbar {
    background-color: transparent;
    background-image: none;
    border-top: 1px solid rgba(255, 255, 255, 0.08);
    box-shadow: none;
}

window.background > box.vertical > statusbar frame,
/* Botones de icono y botones circulares (GTK3): cuadrado redondeado en lugar de círculo */
button.image-button:not(.titlebutton):not(.minimize):not(.maximize):not(.close),
.button.image-button:not(.titlebutton):not(.minimize):not(.maximize):not(.close),
toolbar button,
.toolbar button,
toolbar button.image-button,
menubutton.image-button > button,
menubutton.circular > button,
button.circular:not(.titlebutton),
button.close:not(.titlebutton),
.inline-toolbar button:not(.text-button),
.floating-bar button,
placessidebar.sidebar row button.sidebar-button,
spinbutton button,
.nemo-window .primary-toolbar button,
.nemo-window .toolbar button,
.nemo-window .primary-toolbar button:not(.text-button),
.nemo-window .toolbar button:not(.text-button),
.thunar toolbar button,
.thunar #location-toolbar button,
window.background > box.vertical > toolbar#toolbar button {
    border-radius: 8px;
}

window.background > box.vertical > statusbar frame > border {
    background-color: transparent;
    border: none;
    box-shadow: none;
}

/* FileChooser, Dialogs y MessageDialog (xdg-desktop-portal-gtk): transparencia y acentos alineados con Nautilus/GTK4 */
.csd filechooser,
filechooser,
filechooser > box,
filechooser paned,
filechooser #pathbarbox,
filechooser stack.view,
filechooser stack.view scrolledwindow,
filechooser stack.view scrolledwindow > viewport.frame,
filechooser stack.view scrolledwindow list,
filechooser stack.view > placesview,
filechooser stack.view > placesview > actionbar,
filechooser stack.view > placesview > actionbar > revealer > box,
filechooser actionbar,
filechooser actionbar > revealer > box,
filechooser .dialog-action-box,
dialog.background.csd > box.vertical.dialog-vbox,
dialog.background.csd > box.vertical.dialog-vbox > stack,
dialog.background.csd > box.vertical.dialog-vbox > stack > scrolledwindow,
dialog.background.csd > box.vertical.dialog-vbox > stack > stack > scrolledwindow,
dialog.background > box.dialog-vbox.vertical > grid.horizontal > scrolledwindow.frame,
messagedialog.background,
messagedialog.csd.background,
messagedialog .titlebar,
messagedialog .titlebar:backdrop {
    background-color: transparent;
    background-image: none;
    box-shadow: none;
}

filechooser #pathbarbox {
    border-bottom: 1px solid rgba(255, 255, 255, 0.08);
}

filechooser .dialog-action-box {
    border-top: 1px solid rgba(255, 255, 255, 0.08);
}

filechooser stack.view treeview.view:not(:selected):not(:hover),
filechooser stack.view scrolledwindow treeview.view:not(:selected):not(:hover),
filechooser stack.view > placesview list row:not(:selected):not(:hover) {
    background-color: transparent;
    background-image: none;
}

filechooser stack.view treeview.view:hover,
filechooser stack.view > placesview list row:hover {
    background-color: alpha(@theme_fg_color, 0.06);
    background-image: none;
}

filechooser stack.view treeview.view:selected,
filechooser stack.view treeview.view:selected:focus,
filechooser stack.view treeview.view:selected:backdrop,
filechooser stack.view > placesview list row:selected,
filechooser stack.view > placesview list row:selected:focus {
    background-color: alpha(@accent_color, 0.22);
    background-image: none;
    color: @theme_fg_color;
}

/* PlacesSidebar en FileChooser (GTK3) igualado al panel lateral de Nautilus */
placessidebar,
placessidebar.sidebar,
.csd filechooser placessidebar,
placessidebar.sidebar > viewport.frame,
placessidebar.sidebar list,
placessidebar.sidebar row:not(:selected):not(:hover) {
    background-color: transparent;
    background-image: none;
    box-shadow: none;
}

placessidebar.sidebar,
.csd filechooser placessidebar {
    border-right: 1px solid rgba(255, 255, 255, 0.08);
}

placessidebar.sidebar row:hover {
    background-color: alpha(@theme_fg_color, 0.06);
    background-image: none;
}

placessidebar.sidebar row:selected,
placessidebar.sidebar row:selected:hover,
placessidebar.sidebar row:selected:focus,
placessidebar.sidebar row:selected:backdrop {
    background-color: alpha(@accent_color, 0.16);
    background-image: none;
    color: @accent_color;
    font-weight: 600;
}

placessidebar.sidebar row:selected image.sidebar-icon,
placessidebar.sidebar row:selected label.sidebar-label,
placessidebar.sidebar row:selected button.sidebar-button {
    color: @accent_color;
}

/* ComboBox (*.jpeg / filtro en FileChooser) con estética translúcida sin bloque sólido en :checked */
combobox button.combo,
combobox > box > button.combo,
combobox > .linked > button.combo,
filechooser combobox button.combo {
    background-color: rgba(255, 255, 255, 0.05);
    background-image: none;
    border: 1px solid rgba(255, 255, 255, 0.10);
    border-radius: 8px;
    color: @theme_fg_color;
    box-shadow: none;
}

combobox button.combo:hover,
combobox > box > button.combo:hover,
combobox > .linked > button.combo:hover,
filechooser combobox button.combo:hover {
    background-color: rgba(255, 255, 255, 0.10);
    color: @theme_fg_color;
}

combobox button.combo:checked,
combobox button.combo:active,
combobox button.combo:checked:hover,
combobox > box > button.combo:checked,
combobox > box > button.combo:active,
combobox > .linked > button.combo:checked,
combobox > .linked > button.combo:active,
filechooser combobox button.combo:checked,
filechooser combobox button.combo:active {
    background-color: alpha(@accent_color, 0.16);
    background-image: none;
    border: 1px solid alpha(@accent_color, 0.42);
    color: @accent_color;
    box-shadow: none;
}

/* Botón suggested-action (Guardar / Abrir) alineado en GTK3 */
button.suggested-action,
headerbar button.suggested-action {
    background-color: alpha(@accent_color, 0.24);
    background-image: none;
    border: 1px solid alpha(@accent_color, 0.45);
    color: @theme_fg_color;
    box-shadow: none;
}

button.suggested-action:hover,
headerbar button.suggested-action:hover {
    background-color: alpha(@accent_color, 0.34);
    border-color: alpha(@accent_color, 0.60);
    color: @theme_fg_color;
}

button.suggested-action:active,
button.suggested-action:checked,
headerbar button.suggested-action:active,
headerbar button.suggested-action:checked {
    background-color: alpha(@accent_color, 0.42);
    color: @theme_fg_color;
}
EOF

# Sincronizar gtk.css dentro de ~/.local/share/themes/CripertoGTK/gtk-3.0/
if [ -d "$THEME_DIR/gtk-3.0" ]; then
    cp -f "$OUT_GTK3" "$THEME_DIR/gtk-3.0/gtk.css"
fi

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

/* Variables CSS modernas de Libadwaita 1.6+ (Nautilus 51+) sincronizadas con Matugen */
:root {
    --accent-bg-color: @accent_color;
    --accent-fg-color: @theme_fg_color;
    --accent-color: @accent_color;
    --window-bg-color: @window_bg_color;
    --window-fg-color: @theme_fg_color;
    --view-bg-color: @view_bg_color;
    --view-fg-color: @theme_fg_color;
    --headerbar-bg-color: @headerbar_bg_color;
    --headerbar-fg-color: @theme_fg_color;
    --headerbar-backdrop-color: @headerbar_bg_color;
    --sidebar-bg-color: transparent;
    --sidebar-fg-color: @theme_fg_color;
    --sidebar-backdrop-color: transparent;
    --secondary-sidebar-bg-color: transparent;
    --secondary-sidebar-fg-color: @theme_fg_color;
    --secondary-sidebar-backdrop-color: transparent;
    --card-bg-color: @card_bg_color;
    --card-fg-color: @theme_fg_color;
    --dialog-bg-color: @window_bg_color;
    --dialog-fg-color: @theme_fg_color;
    --popover-bg-color: @popover_bg_color;
    --popover-fg-color: @theme_fg_color;
}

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
.nautilus-window .nautilus-grid-view,
.nautilus-grid-view .view,
.nautilus-window .nautilus-grid-view .view,
.nautilus-grid-view child.activatable,
.nautilus-grid-view child.activatable #NautilusViewCell,
.nautilus-list-view,
.nautilus-window .nautilus-list-view,
.nautilus-window .nautilus-list-view columnview.view,
.nautilus-window .nautilus-network-view,
.nautilus-window .nautilus-network-view columnview.view,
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
.nautilus-window placesview,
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

/* Botones de icono y botones circulares (GTK4): cuadrado redondeado en lugar de círculo */
button.image-button:not(.titlebutton):not(.minimize):not(.maximize):not(.close),
.button.image-button:not(.titlebutton):not(.minimize):not(.maximize):not(.close),
toolbar button,
.toolbar button,
actionbar button,
toolbar button.image-button,
menubutton.image-button > button,
menubutton.circular > button,
button.circular:not(.titlebutton),
button.close:not(.titlebutton),
.inline-toolbar button:not(.text-button),
.floating-bar button,
placessidebar .navigation-sidebar > row button.sidebar-button,
popover box.circular-buttons button.circular.image-button.model,
popover button.image-button,
popover button.circular,
tabbar tab button.image-button,
spinbutton > button {
    border-radius: 8px;
}

/* Paridad de selección en barra lateral (Nautilus / Libadwaita AdwSidebar & navigation-sidebar) */
placessidebar .navigation-sidebar > row:selected,
placessidebar .navigation-sidebar > row:selected:focus-visible:focus-within,
.sidebar-pane .navigation-sidebar > row:selected,
.sidebar-pane .navigation-sidebar > row:selected:focus-visible:focus-within,
.navigation-sidebar > row:selected,
.navigation-sidebar > row:selected:focus-visible:focus-within {
    background-color: alpha(@accent_color, 0.16);
    color: @accent_color;
}

placessidebar .navigation-sidebar > row:selected:hover,
placessidebar .navigation-sidebar > row:selected:focus-visible:focus-within:hover,
.sidebar-pane .navigation-sidebar > row:selected:hover,
.sidebar-pane .navigation-sidebar > row:selected:focus-visible:focus-within:hover,
.navigation-sidebar > row:selected:hover,
.navigation-sidebar > row:selected:focus-visible:focus-within:hover {
    background-color: alpha(@accent_color, 0.24);
    color: @accent_color;
}

button.suggested-action,
headerbar button.suggested-action {
    background-color: alpha(@accent_color, 0.24);
    border: 1px solid alpha(@accent_color, 0.45);
    color: @theme_fg_color;
    box-shadow: none;
}

button.suggested-action:hover,
headerbar button.suggested-action:hover {
    background-color: alpha(@accent_color, 0.34);
    border-color: alpha(@accent_color, 0.60);
    color: @theme_fg_color;
}

button.suggested-action:active,
button.suggested-action:checked,
headerbar button.suggested-action:active,
headerbar button.suggested-action:checked {
    background-color: alpha(@accent_color, 0.42);
    color: @theme_fg_color;
}

EOF

if [ -f "$SCRIPT_DIR/gtk4-widgets-checks.css" ]; then
    cat "$SCRIPT_DIR/gtk4-widgets-checks.css" >> "$OUT_GTK4"
fi

# Sincronizar el tema instalado para GTK4
if [ -d "$THEME_DIR/gtk-4.0" ]; then
    sed 's|\.\./\.\./\.cache|../../../../../.cache|g' "$OUT_GTK4" > "$THEME_DIR/gtk-4.0/gtk-dark.css"
    cp -f "$THEME_DIR/gtk-4.0/gtk-dark.css" "$THEME_DIR/gtk-4.0/gtk.css"
fi

# Hot-reload de tema para aplicaciones GTK3
if [ "${HOT_RELOAD:-1}" = "1" ]; then
    TARGET_GTK_THEME="CripertoGTK"

    # Asegurar que el tema puente autónomo exista en el usuario
    BRIDGE_DIR="$XDG_DATA/themes/CripertoBridge"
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

    # Sincronizar color-scheme, accent-color, icon-theme y hot-reload GTK3/portal en sesión D-Bus
    if command -v gsettings >/dev/null 2>&1 && [ -n "${DBUS_SESSION_BUS_ADDRESS:-}" ]; then
        THEME_CONF="$XDG_CFG/cripertoshell/theme.conf"
        LIGHT_MODE="false"
        if [ -r "$THEME_CONF" ]; then
            LIGHT_MODE=$(awk -F'=' '/^[[:space:]]*lightMode[[:space:]]*=/{print substr($0,index($0,"=")+1);exit}' "$THEME_CONF" 2>/dev/null | xargs || true)
        fi
        if [ "$LIGHT_MODE" = "true" ]; then
            gsettings set org.gnome.desktop.interface color-scheme "prefer-light" 2>/dev/null || true
        else
            gsettings set org.gnome.desktop.interface color-scheme "prefer-dark" 2>/dev/null || true
        fi

        # Mapear C1 (Matugen accent) al enum estándar de GNOME (blue/teal/green/yellow/orange/red/pink/purple/slate)
        GNOME_ACCENT=$(LC_ALL=C awk -v hex="$C1" 'BEGIN {
            gsub(/[#[:space:]]/, "", hex)
            if (length(hex) != 6) { print "blue"; exit }
            r = strtonum("0x" substr(hex, 1, 2)) / 255.0
            g = strtonum("0x" substr(hex, 3, 2)) / 255.0
            b = strtonum("0x" substr(hex, 5, 2)) / 255.0
            maxc = r; if (g > maxc) maxc = g; if (b > maxc) maxc = b
            minc = r; if (g < minc) minc = g; if (b < minc) minc = b
            d = maxc - minc
            l = (maxc + minc) / 2.0
            s = (d == 0) ? 0 : d / (1 - ((2*l - 1) >= 0 ? (2*l - 1) : -(2*l - 1)))
            if (s < 0.14) { print "slate"; exit }
            if (maxc == r) h = ((g - b) / d) + (g < b ? 6 : 0)
            else if (maxc == g) h = ((b - r) / d) + 2
            else h = ((r - g) / d) + 4
            deg = h * 60.0
            if (deg < 15 || deg >= 340) print "red"
            else if (deg < 42) print "orange"
            else if (deg < 70) print "yellow"
            else if (deg < 155) print "green"
            else if (deg < 192) print "teal"
            else if (deg < 252) print "blue"
            else if (deg < 298) print "purple"
            else print "pink"
        }' 2>/dev/null || echo "blue")
        gsettings set org.gnome.desktop.interface accent-color "$GNOME_ACCENT" 2>/dev/null || true

        RESOLVED_ICON_THEME=$(_resolve_active_icon_theme_name)
        if [ -n "$RESOLVED_ICON_THEME" ]; then
            CUR_GS_ICON=$(gsettings get org.gnome.desktop.interface icon-theme 2>/dev/null | tr -d "'[:space:]" || true)
            if [ "$CUR_GS_ICON" != "$RESOLVED_ICON_THEME" ]; then
                gsettings set org.gnome.desktop.interface icon-theme "$RESOLVED_ICON_THEME" 2>/dev/null || true
            fi
        fi

        # GTK3: alternar momentáneamente a CripertoBridge con margen suficiente para xdg-desktop-portal-gtk
        gsettings set org.gnome.desktop.interface gtk-theme "CripertoBridge" 2>/dev/null || true
        sleep 0.25
        gsettings set org.gnome.desktop.interface gtk-theme "$TARGET_GTK_THEME" 2>/dev/null || true
    fi

    # Forzar a xsettingsd si está en ejecución (apps XWayland / X11)
    if pgrep -x "xsettingsd" >/dev/null 2>&1; then
        pkill -HUP -x "xsettingsd" 2>/dev/null || true
    fi
fi
