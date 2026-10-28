#!/bin/bash
# setup.sh — Crea todos los symlinks necesarios del config de quickshell
# y configura permisos sudo para cpupower (vía cpupower-unsudo.sh).
#
# Uso: ./setup.sh
#   Re-ejecutable: ln -sf sobreescribe sin error.

set -e

SCRIPT_DIR="$(cd "$(dirname "$(readlink -f "$0")")" && pwd)"
QSDIR="$(dirname "$SCRIPT_DIR")"

echo "📂 Quickshell config dir: $QSDIR"

# ── Instalación de dependencias ──────────────────────────────────────────────
echo ""
echo "📦 Instalando dependencias (meta-paquete + sistema)..."
paru -S --needed \
    quickshell-git \
    hyprland \
    pipewire \
    libpulse \
    playerctl \
    networkmanager \
    bluez-utils \
    wayfreeze-git \
    awww \
    bottom \
    mpvpaper

echo ""
echo "📦 Instalando meta-paquete quickshell-deps..."
(cd "$QSDIR/scripts/quickshell-deps" && makepkg -si --needed --noconfirm)

# ── Directorios de caché ─────────────────────────────────────────────────────
mkdir -p ~/.cache/qs-wallpaper/thumbs

# ── Symlinks ─────────────────────────────────────────────────────────────────
# Formato: "destino_relativo_a_QSDIR|link_relativo_a_QSDIR"
LINKS=(
)

echo ""
echo "🔗 Creando symlinks..."
for entry in "${LINKS[@]}"; do
    IFS='|' read -r target link <<< "$entry"
    target_abs="$QSDIR/$target"
    link_abs="$QSDIR/$link"
    link_dir="$(dirname "$link_abs")"

    if [ ! -e "$target_abs" ]; then
        echo "  ⚠️  Target no existe: $target — saltando $link"
        continue
    fi

    mkdir -p "$link_dir"

    # Calcular path relativo de target respecto al dir del link
    rel_target="$(realpath --relative-to="$link_dir" "$target_abs")"

    ln -sf "$rel_target" "$link_abs"
    echo "  ✅ $link → $rel_target"
done

# ── Symlinks para scripts en local bin ───────────────────────────────────────
echo ""
echo "🔗 Creando symlinks en local bin..."
mkdir -p ~/.local/bin
ln -sf ~/.config/quickshell/scripts/qs-reload ~/.local/bin/qs-reload
ln -sf ~/.config/quickshell/scripts/qs-slurp ~/.local/bin/qs-slurp
ln -sf ~/.config/quickshell/scripts/qs-notes ~/.local/bin/qs-notes

# ── Integración XDG Desktop Applications & MIME ──────────────────────────────
echo ""
echo "🔗 Configurando entrada .desktop y asociaciones MIME..."
mkdir -p ~/.local/share/applications
ln -sf ~/.config/quickshell/notes/quickshell-notes.desktop ~/.local/share/applications/quickshell-notes.desktop
xdg-mime default quickshell-notes.desktop text/markdown text/x-markdown 2>/dev/null || true
update-desktop-database ~/.local/share/applications 2>/dev/null || true

# ── Symlinks para Temas y Pywal (CripertoGTK y Qt) ───────────────────────────
echo ""
echo "🔗 Configurando symlinks para temas (GTK/Kvantum) y Pywal..."

# Plantillas de Pywal (Qt)
mkdir -p ~/.config/wal/templates
if [ ! -f ~/.config/quickshell/scripts/theme/qt/pywal.kvconfig ] && [ -f ~/.config/quickshell/scripts/theme/qt/pywal.kvconfig.bak ]; then
    cp ~/.config/quickshell/scripts/theme/qt/pywal.kvconfig.bak ~/.config/quickshell/scripts/theme/qt/pywal.kvconfig
fi
ln -sf ~/.config/quickshell/scripts/theme/qt/pywal.kvconfig ~/.config/wal/templates/pywal.kvconfig
ln -sf ~/.config/quickshell/scripts/theme/qt/pywal.svg ~/.config/wal/templates/pywal.svg

# Kvantum (Qt)
mkdir -p ~/.config/Kvantum/pywal
ln -sf ../../../.cache/wal/pywal.kvconfig ~/.config/Kvantum/pywal/pywal.kvconfig
ln -sf ../../../.cache/wal/pywal.svg ~/.config/Kvantum/pywal/pywal.svg

# CripertoGTK y CripertoBridge (temas instalados para GTK)
mkdir -p ~/.local/share/themes
cp -rn ~/.config/quickshell/scripts/theme/gtk/CripertoGTK/. ~/.local/share/themes/CripertoGTK/
cp -rn ~/.config/quickshell/scripts/theme/gtk/CripertoBridge/. ~/.local/share/themes/CripertoBridge/

# Overrides de GTK4
mkdir -p ~/.config/gtk-4.0
ln -sfn ~/.local/share/themes/CripertoGTK/gtk-4.0/assets ~/.config/gtk-4.0/assets
ln -sf ~/.local/share/themes/CripertoGTK/gtk-4.0/gtk-dark.css ~/.config/gtk-4.0/gtk-dark.css
# Eliminar symlink viejo de gtk.css si existe (lo genera gtk-pywal.sh como archivo real)
rm -f ~/.config/gtk-4.0/gtk.css

# Overrides de GTK3 (para activos de checkbox/radio/deslizadores)
mkdir -p ~/.config/gtk-3.0/assets
ln -sfn ~/.local/share/themes/CripertoGTK/gtk-3.0/assets/scalable ~/.config/gtk-3.0/assets/scalable
ln -sf ~/.local/share/themes/CripertoGTK/gtk-3.0/assets/scale-* ~/.config/gtk-3.0/assets/
ln -sf ~/.local/share/themes/CripertoGTK/gtk-3.0/assets/selectionmode-* ~/.config/gtk-3.0/assets/

# Generar gtk.css iniciales con la paleta actual (si hay colores de pywal)
if [ -f ~/.cache/wal/colors ]; then
    echo "🎨 Generando gtk.css con la paleta actual..."
    ~/.config/wal/postrun/gtk-pywal.sh
fi

# ── Configurar permisos sudo para cpupower ───────────────────────────────────
echo ""
echo "🔐 Configurando permisos sudo para cpupower..."
sudo "$SCRIPT_DIR/cpupower-unsudo.sh" "$USER"

echo ""
echo "✅ Setup completo."
