#!/usr/bin/env bash
# Script de prueba por Exit Code para Botones Personalizados (QuickSettings SidePanel)
# Demuestra el modo exit_code: exit 0 = activo, exit 1 = inactivo (como pgrep / systemctl is-active).
# Modo recomendado en ConfigApp: exit_code (o auto sin stdout)

LOCK_FILE="/tmp/qs_custom_exitcode.lock"

case "${1:-}" in
    --toggle)
        if [[ -f "$LOCK_FILE" ]]; then
            rm -f "$LOCK_FILE"
        else
            touch "$LOCK_FILE"
        fi
        ;;
    --off)
        rm -f "$LOCK_FILE"
        ;;
    --status|*)
        [[ -f "$LOCK_FILE" ]]
        exit $?
        ;;
esac
