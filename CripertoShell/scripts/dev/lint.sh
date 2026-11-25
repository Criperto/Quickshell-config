#!/usr/bin/env bash
# scripts/lint.sh — Static analysis and optional formatting for CripertoShell QML
set -eo pipefail

SHELL_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
cd "$SHELL_DIR"

mapfile -t QML_FILES < <(find . -name '*.qml' -not -path './tools/*' | sort)

if command -v qmllint >/dev/null 2>&1; then
    echo "Running qmllint on ${#QML_FILES[@]} QML files..."
    qmllint "${QML_FILES[@]}"
    echo "qmllint passed."
else
    echo "qmllint not found in PATH." >&2
    exit 1
fi

if [[ "${1:-}" == "--format" ]]; then
    if command -v qmlformat >/dev/null 2>&1; then
        echo "Formatting QML files with qmlformat..."
        qmlformat -i "${QML_FILES[@]}"
        echo "Formatting complete."
    else
        echo "qmlformat not found in PATH." >&2
        exit 1
    fi
fi
