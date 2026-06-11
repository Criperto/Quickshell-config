#!/bin/bash
# Uso: sudo ./dmidecode-unsudo.sh [usuario]
# Si no se pasa usuario, usa el que ejecutó sudo (o el usuario actual)

USER="${1:-${SUDO_USER:-$(whoami)}}"

RULE="$USER ALL=(ALL) NOPASSWD: /usr/bin/dmidecode -t 17"
FILE="/etc/sudoers.d/dmidecode"

if ! id "$USER" &>/dev/null; then
    echo "Error: el usuario '$USER' no existe"
    exit 1
fi

echo "$RULE" | sudo tee "$FILE" > /dev/null
sudo visudo -c -f "$FILE"

if [ $? -eq 0 ]; then
    echo "OK: $FILE configurado para '$USER'"
else
    echo "Error de sintaxis, eliminando archivo..."
    sudo rm "$FILE"
    exit 1
fi
