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
echo "📦 Instalando dependencias necesarias..."
yay -S --needed \
    quickshell-git \
    hyprland \
    pipewire \
    libpulse \
    playerctl \
    networkmanager \
    bluez-utils \
    wl-clipboard \
    grim \
    slurp \
    wayfreeze-git \
    cliphist \
    xdg-utils \
    xdg-user-dirs \
    libnotify \
    glib2 \
    cpupower \
    inotify-tools \
    ffmpeg \
    gpu-screen-recorder \
    libqalculate \
    awww \
    kitty \
    bottom \
    jq \
    python \
    python-evdev \
    pam \
    hypridle \
    mpvpaper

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

# ── Sub-script: cpupower sin sudo ────────────────────────────────────────────
CPUPOWER_SH="$SCRIPT_DIR/cpupower-unsudo.sh"

echo ""
echo "⚙️  Configurando cpupower NOPASSWD..."
if [ ! -x "$CPUPOWER_SH" ]; then
    echo "  ⚠️  $CPUPOWER_SH no existe o no es ejecutable — saltando."
else
    if [ "$EUID" -eq 0 ]; then
        "$CPUPOWER_SH" "${SUDO_USER:-$(whoami)}"
    else
        echo "  🔐 Requiere sudo para escribir /etc/sudoers.d/cpupower"
        sudo "$CPUPOWER_SH" "$(whoami)"
    fi
fi

echo ""
echo "✅ Setup completo."
