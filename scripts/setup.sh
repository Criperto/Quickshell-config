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
    # ── Theme.qml ──────────────────────────────────────────────────────────────
    "Theme.qml|TEST/Theme.qml"
    "Theme.qml|anime/Theme.qml"
    "Theme.qml|scripts/Theme.qml"
    "Theme.qml|launcher/Theme.qml"
    "Theme.qml|lockscreen/Theme.qml"
    "Theme.qml|emoji_picker/Theme.qml"
    "Theme.qml|wlogout/Theme.qml"
    "Theme.qml|wallpaper_selector/Theme.qml"
    "Theme.qml|icons/Theme.qml"
    "Theme.qml|Overview/Theme.qml"
    "Theme.qml|Designs/Theme.qml"
    "Theme.qml|game_overlay/Theme.qml"
    # ── I18n.qml ───────────────────────────────────────────────────────────────
    "Singletons/I18n.qml|anime/I18n.qml"
    "Singletons/I18n.qml|Designs/I18n.qml"
    "Singletons/I18n.qml|emoji_picker/I18n.qml"
    "Singletons/I18n.qml|game_overlay/I18n.qml"
    "Singletons/I18n.qml|launcher/I18n.qml"
    "Singletons/I18n.qml|lockscreen/I18n.qml"
    "Singletons/I18n.qml|wallpaper_selector/I18n.qml"
    "Singletons/I18n.qml|wlogout/I18n.qml"
    "Singletons/I18n.qml|Overview/I18n.qml"
    # ── Lockscreen extras ──────────────────────────────────────────────────────
    "Singletons/MediaPrefs.qml|lockscreen/MediaPrefs.qml"
    "Singletons/MediaColors.qml|lockscreen/MediaColors.qml"
    "Services/WaveProgressBar.qml|lockscreen/WaveProgressBar.qml"
    # ── Game Overlay extras ────────────────────────────────────────────────────
    "Singletons/MediaPrefs.qml|game_overlay/MediaPrefs.qml"
    "Singletons/MediaColors.qml|game_overlay/MediaColors.qml"
    "Services/WaveProgressBar.qml|game_overlay/WaveProgressBar.qml"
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
