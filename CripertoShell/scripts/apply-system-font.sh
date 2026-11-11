#!/bin/bash
# Aplica configuración de fuentes para GTK 2/3/4, qt5ct, qt6ct, GSettings y Kitty.
# Uso: apply-system-font.sh <Family> <Size> <MonoFamily> <MonoSize>
set -eu

FAMILY="${1:?family required}"
SIZE="${2:?size required}"
MONO_FAMILY="${3:?monospace family required}"
MONO_SIZE="${4:?monospace size required}"

# ── GTK 3 ───────────────────────────────────────────────────────────────
mkdir -p ~/.config/gtk-3.0
F=~/.config/gtk-3.0/settings.ini
[ -f "$F" ] || printf '[Settings]\n' > "$F"
if grep -q '^gtk-font-name' "$F"; then
    sed -i "s|^gtk-font-name=.*|gtk-font-name=$FAMILY $SIZE|" "$F"
else
    if grep -q '^\[Settings\]' "$F"; then
        sed -i "/^\[Settings\]/a gtk-font-name=$FAMILY $SIZE" "$F"
    else
        printf '[Settings]\ngtk-font-name=%s %s\n' "$FAMILY" "$SIZE" >> "$F"
    fi
fi

# ── GTK 4 ───────────────────────────────────────────────────────────────
mkdir -p ~/.config/gtk-4.0
F=~/.config/gtk-4.0/settings.ini
[ -f "$F" ] || printf '[Settings]\n' > "$F"
if grep -q '^gtk-font-name' "$F"; then
    sed -i "s|^gtk-font-name=.*|gtk-font-name=$FAMILY $SIZE|" "$F"
else
    if grep -q '^\[Settings\]' "$F"; then
        sed -i "/^\[Settings\]/a gtk-font-name=$FAMILY $SIZE" "$F"
    else
        printf '[Settings]\ngtk-font-name=%s %s\n' "$FAMILY" "$SIZE" >> "$F"
    fi
fi

# ── GTK 2 ───────────────────────────────────────────────────────────────
F=~/.gtkrc-2.0
[ -f "$F" ] || : > "$F"
if grep -q '^gtk-font-name' "$F"; then
    sed -i "s|^gtk-font-name=.*|gtk-font-name=\"$FAMILY $SIZE\"|" "$F"
else
    printf 'gtk-font-name="%s %s"\n' "$FAMILY" "$SIZE" >> "$F"
fi

# ── qt5ct ───────────────────────────────────────────────────────────────
mkdir -p ~/.config/qt5ct
F=~/.config/qt5ct/qt5ct.conf
[ -f "$F" ] || printf '[Appearance]\n' > "$F"
# Asegurar sección [Fonts]
if ! grep -q '^\[Fonts\]' "$F"; then
    printf '\n[Fonts]\n' >> "$F"
fi

# Actualizar general
if grep -q '^general=' "$F"; then
    sed -i "s|^general=.*|general=\"$FAMILY,$SIZE,-1,5,50,0,0,0,0,0,Regular\"|" "$F"
else
    sed -i "/^\[Fonts\]/a general=\"$FAMILY,$SIZE,-1,5,50,0,0,0,0,0,Regular\"" "$F"
fi

# Actualizar fixed
if grep -q '^fixed=' "$F"; then
    sed -i "s|^fixed=.*|fixed=\"$MONO_FAMILY,$MONO_SIZE,-1,5,50,0,0,0,0,0,Regular\"|" "$F"
else
    sed -i "/^\[Fonts\]/a fixed=\"$MONO_FAMILY,$MONO_SIZE,-1,5,50,0,0,0,0,0,Regular\"" "$F"
fi

# ── qt6ct ───────────────────────────────────────────────────────────────
mkdir -p ~/.config/qt6ct
F=~/.config/qt6ct/qt6ct.conf
[ -f "$F" ] || printf '[Appearance]\n' > "$F"
# Asegurar sección [Fonts]
if ! grep -q '^\[Fonts\]' "$F"; then
    printf '\n[Fonts]\n' >> "$F"
fi

# Actualizar general
if grep -q '^general=' "$F"; then
    sed -i "s|^general=.*|general=\"$FAMILY,$SIZE,-1,5,400,0,0,0,0,0,0,0,0,0,0,1,Regular,0,0\"|" "$F"
else
    sed -i "/^\[Fonts\]/a general=\"$FAMILY,$SIZE,-1,5,400,0,0,0,0,0,0,0,0,0,0,1,Regular,0,0\"" "$F"
fi

# Actualizar fixed
if grep -q '^fixed=' "$F"; then
    sed -i "s|^fixed=.*|fixed=\"$MONO_FAMILY,$MONO_SIZE,-1,5,400,0,0,0,0,0,0,0,0,0,0,1,Regular,0,0\"|" "$F"
else
    sed -i "/^\[Fonts\]/a fixed=\"$MONO_FAMILY,$MONO_SIZE,-1,5,400,0,0,0,0,0,0,0,0,0,0,1,Regular,0,0\"" "$F"
fi

# ── GSettings ───────────────────────────────────────────────────────────
gsettings set org.gnome.desktop.interface font-name "$FAMILY $SIZE" 2>/dev/null || true
gsettings set org.gnome.desktop.interface document-font-name "$FAMILY $SIZE" 2>/dev/null || true
gsettings set org.gnome.desktop.interface monospace-font-name "$MONO_FAMILY $MONO_SIZE" 2>/dev/null || true

# ── Kitty Terminal ──────────────────────────────────────────────────────
KITTY_CONF=~/.config/kitty/kitty.conf
if [ -f "$KITTY_CONF" ]; then
    # Actualizar font_family
    if grep -q '^font_family' "$KITTY_CONF"; then
        sed -i "s|^font_family.*|font_family      $MONO_FAMILY|" "$KITTY_CONF"
    else
        printf '\nfont_family      %s\n' "$MONO_FAMILY" >> "$KITTY_CONF"
    fi
    # Actualizar font_size
    if grep -q '^font_size' "$KITTY_CONF"; then
        sed -i "s|^font_size.*|font_size        $MONO_SIZE.0|" "$KITTY_CONF"
    else
        printf 'font_size        %s.0\n' "$MONO_SIZE" >> "$KITTY_CONF"
    fi
    # Ajustar bold/italic a auto para prevenir inconsistencias en la fuente nueva
    sed -i "s|^bold_font.*|bold_font        auto|" "$KITTY_CONF" 2>/dev/null || true
    sed -i "s|^italic_font.*|italic_font        auto|" "$KITTY_CONF" 2>/dev/null || true
    sed -i "s|^bold_italic_font.*|bold_italic_font auto|" "$KITTY_CONF" 2>/dev/null || true

    # Recargar todas las instancias de Kitty activas
    killall -USR1 kitty 2>/dev/null || true
    pkill -USR1 -f kitty 2>/dev/null || true
fi

echo "OK: fuentes del sistema aplicadas"
