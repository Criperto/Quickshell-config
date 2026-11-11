#!/usr/bin/env bash
# ─────────────────────────────────────────────────────────────────────────────
# privacy_audit_logger.sh — Registrador atómico de auditoría de privacidad
#
# Registra sesiones de uso de apps en un archivo de texto con retención
# máxima de 3 días y separadores de bloque por fecha.
# ─────────────────────────────────────────────────────────────────────────────

set -euo pipefail

APP=""
DEVICE=""
START_EPOCH=0
END_EPOCH=0
LOG_FILE="${HOME}/.local/state/quickshell/privacy_audit.txt"

while [[ $# -gt 0 ]]; do
    case "$1" in
        --app)    APP="$2"; shift 2 ;;
        --device) DEVICE="$2"; shift 2 ;;
        --start)  START_EPOCH="${2%.*}"; shift 2 ;;
        --end)    END_EPOCH="${2%.*}"; shift 2 ;;
        --file)   LOG_FILE="$2"; shift 2 ;;
        *)        shift ;;
    esac
done

# Validar argumentos obligatorios
[[ -z "$APP" || -z "$DEVICE" || "$START_EPOCH" -eq 0 || "$END_EPOCH" -eq 0 ]] && exit 0

DURATION=$(( END_EPOCH - START_EPOCH ))
# Descartar sesiones menores a 1 segundo (sondas momentáneas del kernel / udev)
[[ $DURATION -lt 1 ]] && exit 0

# Formatear duración
if (( DURATION < 60 )); then
    DUR_STR="${DURATION}s"
elif (( DURATION < 3600 )); then
    m=$(( DURATION / 60 ))
    s=$(( DURATION % 60 ))
    printf -v DUR_STR "%dm %02ds" "$m" "$s"
else
    h=$(( DURATION / 3600 ))
    m=$(( (DURATION % 3600) / 60 ))
    s=$(( DURATION % 60 ))
    printf -v DUR_STR "%dh %02dm %02ds" "$h" "$m" "$s"
fi

START_TIME=$(date -d "@$START_EPOCH" "+%H:%M:%S")
END_TIME=$(date -d "@$END_EPOCH" "+%H:%M:%S")
DAY_KEY=$(date -d "@$START_EPOCH" "+%Y-%m-%d")
FIRST_RECORD_TS=$(date -d "@$START_EPOCH" "+%Y-%m-%d %H:%M:%S")

ENTRY_LINE="- App: $APP | Dispositivo: $DEVICE | Inicio: $START_TIME | Fin: $END_TIME | Duración: $DUR_STR"

mkdir -p "$(dirname "$LOG_FILE")"
touch "$LOG_FILE"

awk -v day_key="$DAY_KEY" \
    -v first_ts="$FIRST_RECORD_TS" \
    -v new_entry="$ENTRY_LINE" '
BEGIN {
    block_count = 0
}
{
    if ($0 ~ /^\[[0-9]{4}-[0-9]{2}-[0-9]{2} [0-9]{2}:[0-9]{2}:[0-9]{2}\]/) {
        block_count++
        hdr_date = substr($0, 2, 10)
        block_date[block_count] = hdr_date
        block_header[block_count] = $0
        lines_count[block_count] = 0
    } else if (block_count > 0 && NF > 0) {
        lines_count[block_count]++
        block_lines[block_count, lines_count[block_count]] = $0
    }
}
END {
    if (block_count > 0 && block_date[block_count] == day_key) {
        lines_count[block_count]++
        block_lines[block_count, lines_count[block_count]] = new_entry
    } else {
        block_count++
        block_date[block_count] = day_key
        block_header[block_count] = "[" first_ts "]"
        lines_count[block_count] = 1
        block_lines[block_count, 1] = new_entry
    }

    # Conservar hasta un máximo de 3 días
    start_block = (block_count > 3) ? (block_count - 2) : 1
    first_printed = 0
    for (b = start_block; b <= block_count; b++) {
        if (first_printed > 0) {
            print ""
        }
        print block_header[b]
        for (l = 1; l <= lines_count[b]; l++) {
            print block_lines[b, l]
        }
        first_printed = 1
    }
}
' "$LOG_FILE" > "${LOG_FILE}.tmp"

mv -f "${LOG_FILE}.tmp" "$LOG_FILE"
