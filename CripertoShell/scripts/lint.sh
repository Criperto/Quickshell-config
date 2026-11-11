#!/usr/bin/env bash
# scripts/lint.sh — Script de calidad, linting y formateo para Quickshell QML
set -eo pipefail

SHELL_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$SHELL_DIR"

echo "🔍 Ejecutando comprobación de sintaxis y calidad con qmllint..."

# Ejecutar qmllint si está disponible en el sistema
if command -v qmllint >/dev/null 2>&1; then
    qmllint shell.qml MainPanel.qml Theme.qml \
        modules/bar/BarOverlapController.qml \
        modules/bar/PrivacyDotWindow.qml \
        modules/bar/widgets/*.qml || true
    echo "✓ qmllint finalizado."
else
    echo "⚠️ qmllint no encontrado en PATH (omitiendo static analysis Qt)."
fi

# Formatear si se solicita con --format
if [[ "$1" == "--format" ]]; then
    if command -v qmlformat >/dev/null 2>&1; then
        echo "🎨 Formateando archivos QML con qmlformat..."
        qmlformat -i shell.qml MainPanel.qml Theme.qml modules/bar/*.qml modules/bar/widgets/*.qml
        echo "✓ Formateo completado."
    else
        echo "⚠️ qmlformat no encontrado en PATH."
    fi
fi
