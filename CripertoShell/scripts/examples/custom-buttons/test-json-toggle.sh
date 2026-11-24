#!/usr/bin/env bash
# Script de prueba JSON para Botones Personalizados (QuickSettings SidePanel)
# Demuestra: active, text dinámico, subtitle dinámico e icon dinámico + clic derecho (--reset).
# Modo recomendado en ConfigApp: auto o json

STATE_FILE="/tmp/qs_custom_json_toggle.state"

read_state() {
    if [[ -f "$STATE_FILE" ]] && grep -qx "1" "$STATE_FILE" 2>/dev/null; then
        echo "1"
    else
        echo "0"
    fi
}

case "${1:-}" in
    --toggle)
        cur="$(read_state)"
        if [[ "$cur" == "1" ]]; then
            echo "0" > "$STATE_FILE"
            command -v notify-send >/dev/null && notify-send -t 1800 "Botón JSON" "Estado cambiado a INACTIVO"
        else
            echo "1" > "$STATE_FILE"
            command -v notify-send >/dev/null && notify-send -t 1800 "Botón JSON" "Estado cambiado a ACTIVO"
        fi
        ;;
    --reset)
        echo "0" > "$STATE_FILE"
        command -v notify-send >/dev/null && notify-send -t 1800 "Botón JSON" "Reiniciado a INACTIVO (clic derecho)"
        ;;
    --status|*)
        cur="$(read_state)"
        if [[ "$cur" == "1" ]]; then
            printf '{"active":true,"text":"Turbo ON","subtitle":"Modo prueba","icon":"bolt.svg"}\n'
        else
            printf '{"active":false,"text":"Turbo OFF","subtitle":"Listo","icon":"power-saver.svg"}\n'
        fi
        ;;
esac
