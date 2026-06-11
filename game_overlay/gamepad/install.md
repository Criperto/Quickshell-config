#una sola vez
sudo usermod -aG input,uinput $USER

echo 'KERNEL=="uinput", GROUP="uinput", MODE="0660"' | \
  sudo tee /etc/udev/rules.d/99-uinput.rules

sudo udevadm control --reload-rules && sudo udevadm trigger
# Reiniciar sesión para que el grupo tome efecto

# para correrlo en background
# ~/.config/systemd/user/gamepad-overlay.service
[Unit]
Description=Gamepad → keyboard for game overlay

[Service]
ExecStart=python3 /ruta/al/gamepad_overlay.py
Restart=always

[Install]
WantedBy=default.target

# comando
systemctl --user enable --now gamepad-overlay
