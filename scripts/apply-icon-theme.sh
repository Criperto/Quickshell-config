#!/bin/bash
# Aplica tema de iconos para GTK 2/3/4, qt5ct, qt6ct y GSettings.
# Uso: apply-icon-theme.sh <NombreTema>
set -eu
THEME="${1:?theme required}"

# ── GTK 3 ───────────────────────────────────────────────────────────────
mkdir -p ~/.config/gtk-3.0
F=~/.config/gtk-3.0/settings.ini
[ -f "$F" ] || printf '[Settings]\n' > "$F"
if grep -q '^gtk-icon-theme-name' "$F"; then
    sed -i "s|^gtk-icon-theme-name=.*|gtk-icon-theme-name=$THEME|" "$F"
else
    if grep -q '^\[Settings\]' "$F"; then
        sed -i "/^\[Settings\]/a gtk-icon-theme-name=$THEME" "$F"
    else
        printf '[Settings]\ngtk-icon-theme-name=%s\n' "$THEME" >> "$F"
    fi
fi

# ── GTK 4 ───────────────────────────────────────────────────────────────
mkdir -p ~/.config/gtk-4.0
F=~/.config/gtk-4.0/settings.ini
[ -f "$F" ] || printf '[Settings]\n' > "$F"
if grep -q '^gtk-icon-theme-name' "$F"; then
    sed -i "s|^gtk-icon-theme-name=.*|gtk-icon-theme-name=$THEME|" "$F"
else
    if grep -q '^\[Settings\]' "$F"; then
        sed -i "/^\[Settings\]/a gtk-icon-theme-name=$THEME" "$F"
    else
        printf '[Settings]\ngtk-icon-theme-name=%s\n' "$THEME" >> "$F"
    fi
fi

# ── GTK 2 ───────────────────────────────────────────────────────────────
F=~/.gtkrc-2.0
[ -f "$F" ] || : > "$F"
if grep -q '^gtk-icon-theme-name' "$F"; then
    sed -i "s|^gtk-icon-theme-name=.*|gtk-icon-theme-name=\"$THEME\"|" "$F"
else
    printf 'gtk-icon-theme-name="%s"\n' "$THEME" >> "$F"
fi

# ── qt6ct ───────────────────────────────────────────────────────────────
mkdir -p ~/.config/qt6ct
F=~/.config/qt6ct/qt6ct.conf
if [ -f "$F" ] && grep -q '^icon_theme=' "$F"; then
    sed -i "s|^icon_theme=.*|icon_theme=$THEME|" "$F"
elif [ -f "$F" ] && grep -q '^\[Appearance\]' "$F"; then
    sed -i "/^\[Appearance\]/a icon_theme=$THEME" "$F"
elif [ -f "$F" ]; then
    printf '\n[Appearance]\nicon_theme=%s\n' "$THEME" >> "$F"
else
    printf '[Appearance]\nicon_theme=%s\n' "$THEME" > "$F"
fi

# ── qt5ct ───────────────────────────────────────────────────────────────
mkdir -p ~/.config/qt5ct
F=~/.config/qt5ct/qt5ct.conf
if [ -f "$F" ] && grep -q '^icon_theme=' "$F"; then
    sed -i "s|^icon_theme=.*|icon_theme=$THEME|" "$F"
elif [ -f "$F" ] && grep -q '^\[Appearance\]' "$F"; then
    sed -i "/^\[Appearance\]/a icon_theme=$THEME" "$F"
elif [ -f "$F" ]; then
    printf '\n[Appearance]\nicon_theme=%s\n' "$THEME" >> "$F"
else
    printf '[Appearance]\nicon_theme=%s\n' "$THEME" > "$F"
fi

# ── GSettings (GTK apps + apps que respetan XDG) ───────────────────────
gsettings set org.gnome.desktop.interface icon-theme "$THEME" 2>/dev/null || true

# ── Cache que usa IconResolver del shell ───────────────────────────────
printf '%s\n' "$THEME" > ~/.cache/qs-icon-theme.txt

echo "OK: tema de iconos aplicado → $THEME"
