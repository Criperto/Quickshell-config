#!/usr/bin/env bash
# TEST/cursor-theme-test.sh — Muestra una lista de imágenes de ~/Imágenes como iconos locales

# Encontrar imágenes en ~/Imágenes (solo primer nivel, sin subcarpetas)
images=$(find /home/tomas/Imágenes -maxdepth 1 -type f \( -name "*.png" -o -name "*.jpg" -o -name "*.jpeg" -o -name "*.webp" -o -name "*.svg" \) 2>/dev/null)

list_images() {
    echo "$images" | while read -r img_path; do
        [ -z "$img_path" ] && continue
        local img_name
        img_name=$(basename "$img_path")

        # Formato: <icono_spec>|||<display>|||<value>
        # Pasamos la ruta absoluta como icono, el nombre de archivo como display, y la ruta como valor
        echo "${img_path}|||${img_name}|||${img_path}"
    done
}

# Ejecutar el launcher con las variables de prueba
export CUSTOM_PLACEHOLDER="Imágenes de usuario (iconos locales)..."
export CUSTOM_ICON="image.svg"
export CUSTOM_LINES=8
export CUSTOM_CLOSE_ON_EXEC=1
export CUSTOM_ICONS_IN_ROWS=1
export CUSTOM_ICONS_COLORIZE=0 # Desactivar colorización para mostrar los colores reales de las imágenes

export CUSTOM_LIST_CMD="bash $(printf %q "$0") list"
export CUSTOM_EXEC_CMD="echo \"Has seleccionado la imagen: \$1\""

# Si pasamos el argumento "list", imprimir las imágenes
if [ "${1:-}" = "list" ]; then
    list_images
    exit 0
fi

# De lo contrario, abrir el launcher
exec qs -p /home/tomas/.config/quickshell/modules/launcher/custom-launcher.qml
