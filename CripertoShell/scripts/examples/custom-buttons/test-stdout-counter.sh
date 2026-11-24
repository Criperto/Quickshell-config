#!/usr/bin/env bash
# Script de prueba por Texto Stdout (2 líneas) para Botones Personalizados (QuickSettings SidePanel)
# Línea 1: on/off (activa/desactiva color accent).
# Línea 2: subtítulo dinámico mostrado debajo del título.
# Modo recomendado en ConfigApp: auto o stdout_text

VAL_FILE="/tmp/qs_custom_counter.val"

read_count() {
    local v="0"
    if [[ -f "$VAL_FILE" ]]; then
        v="$(tr -dc '0-9' < "$VAL_FILE")"
    fi
    echo "${v:-0}"
}

case "${1:-}" in
    --inc)
        cur="$(read_count)"
        echo "$((cur + 1))" > "$VAL_FILE"
        ;;
    --reset)
        echo "0" > "$VAL_FILE"
        ;;
    --status|*)
        cur="$(read_count)"
        if (( cur > 0 )); then
            printf 'on\nClicks: %s\n' "$cur"
        else
            printf 'off\nSin clicks\n'
        fi
        ;;
esac
