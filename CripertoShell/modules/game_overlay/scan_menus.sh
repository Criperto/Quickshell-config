#!/bin/bash
# Escanea los .qml del directorio buscando propiedades menuIcon y menuLabel.
# Imprime una línea JSON por cada archivo que las tenga.
DIR="$(cd "$(dirname "$0")" && pwd)"

for f in "$DIR"/*.qml; do
    fname="$(basename "$f")"
    # Ignorar archivos internos del overlay
    case "$fname" in
        GameOverlay.qml|shell.qml|Theme.qml) continue ;;
    esac

    # Extraer valores (sin PCRE, compatible con cualquier grep)
    icon=$(grep -o 'menuIcon: *"[^"]*"' "$f" | grep -o '"[^"]*"$' | tr -d '"')
    label=$(grep -o 'menuLabel: *"[^"]*"' "$f" | grep -o '"[^"]*"$' | tr -d '"')

    if [ -n "$icon" ]; then
        printf '{"icon":"%s","label":"%s","file":"%s"}\n' "$icon" "$label" "$fname"
    fi
done
