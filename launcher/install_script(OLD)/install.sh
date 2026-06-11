#!/bin/sh
# install.sh — Instala todos los archivos del app-launcher
# Ejecutar desde el directorio donde están los archivos descargados.
#
# Uso:  chmod +x install.sh && ./install.sh

set -e

echo "==> Copiando app-launcher.qml..."
mkdir -p "$HOME/.config/quickshell"
#cp app-launcher.qml "$HOME/.config/quickshell/"

echo "==> Instalando unidades systemd..."
mkdir -p "$HOME/.config/systemd/user"
cp qs-cache-invalidate.service "$HOME/.config/systemd/user/"
cp qs-cache-invalidate.path    "$HOME/.config/systemd/user/"
systemctl --user daemon-reload
systemctl --user enable --now qs-cache-invalidate.path
echo "    Unidad path activa."

echo "==> Instalando hook de pacman (requiere sudo)..."
sudo mkdir -p /etc/pacman.d/hooks
sudo cp qs-app-launcher.hook /etc/pacman.d/hooks/
echo "    Hook pacman instalado."

echo ""
echo "✓ Listo. La caché se invalidará automáticamente al instalar,"
echo "  actualizar o desinstalar paquetes con pacman, yay o flatpak."
echo "  En el launcher podés pulsar DEL en cualquier momento para forzar"
echo "  la regeneración manual."
