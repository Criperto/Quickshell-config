#!/usr/bin/env bash
# progress_notify.sh — barra de progreso con notify-send
# Uso: ./progress_notify.sh [-t segundos] [-d]
#
# Requiere libnotify con soporte --print-id (≥ 0.7.3) y --replace-id.

DURACION=5
REVERSO=0

usage() {
    echo "Uso: $0 [-t segundos] [-d]"
    echo "  -t  Duración total en segundos (default: 5)"
    echo "  -d  Cuenta regresiva (100→0 en vez de 0→100)"
    exit 1
}

while getopts "t:dh" opt; do
    case $opt in
        t) DURACION="$OPTARG" ;;
        d) REVERSO=1 ;;
        h) usage ;;
        *) usage ;;
    esac
done

if ! command -v notify-send &>/dev/null; then
    echo "Error: notify-send no encontrado." >&2; exit 1
fi
if ! command -v bc &>/dev/null; then
    echo "Error: bc no encontrado." >&2; exit 1
fi

if ! notify-send --help 2>&1 | grep -q -- '--print-id'; then
    echo "Error: tu versión de notify-send no soporta --print-id (requiere libnotify ≥ 0.7.3)." >&2
    exit 1
fi

PASOS=100
SLEEP=$(echo "scale=4; $DURACION / $PASOS" | bc)
TITULO=$( [[ $REVERSO -eq 1 ]] && echo "Progreso ↓" || echo "Progreso ↑" )
VALOR_INIT=$( [[ $REVERSO -eq 1 ]] && echo 100 || echo 0 )

# Primera notificación: capturar el ID real asignado por el servidor D-Bus
NOTIF_ID=$(notify-send \
    --print-id \
    --urgency=normal \
    --expire-time=60000 \
    -h "int:value:${VALOR_INIT}" \
    "$TITULO" "${VALOR_INIT}%")

if [[ -z "$NOTIF_ID" || ! "$NOTIF_ID" =~ ^[0-9]+$ ]]; then
    echo "Error: no se pudo obtener el ID. notify-send devolvió: '$NOTIF_ID'" >&2
    exit 1
fi

echo "Notification ID: $NOTIF_ID"

print_bar() {
    local pct=$1
    local width=40
    local filled=$(( pct * width / 100 ))
    local empty=$(( width - filled ))
    local bar=""
    for ((j=0; j<filled; j++)); do bar+="█"; done
    for ((j=0; j<empty;  j++)); do bar+="░"; done
    printf "\r  [%s] %3d%%" "$bar" "$pct"
}

print_bar "$VALOR_INIT"

for i in $(seq 1 $PASOS); do
    [[ $REVERSO -eq 1 ]] && VALOR=$(( 100 - i )) || VALOR=$i

    notify-send \
        --replace-id="$NOTIF_ID" \
        --urgency=normal \
        --expire-time=60000 \
        -h "int:value:${VALOR}" \
        "$TITULO" "${VALOR}%"

    print_bar "$VALOR"
    sleep "$SLEEP"
done

# Notificación final con expire corto
VALOR_FINAL=$( [[ $REVERSO -eq 1 ]] && echo 0 || echo 100 )
notify-send \
    --replace-id="$NOTIF_ID" \
    --urgency=normal \
    --expire-time=3000 \
    -h "int:value:${VALOR_FINAL}" \
    "✓ Completado" "Listo"

echo -e "\nHecho."
