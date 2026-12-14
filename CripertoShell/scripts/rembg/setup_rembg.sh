#!/usr/bin/env bash
# setup_rembg.sh — Gestor automático del entorno virtual para rembg en Quickshell
set -e

XDG_DATA_HOME="${XDG_DATA_HOME:-$HOME/.local/share}"
XDG_CACHE_HOME="${XDG_CACHE_HOME:-$HOME/.cache}"
VENV_DIR="$XDG_DATA_HOME/quickshell/rembg_venv"
VENV_PYTHON="$VENV_DIR/bin/python3"
VENV_PIP="$VENV_DIR/bin/pip"

mkdir -p "$(dirname "$VENV_DIR")"

check_venv() {
    if [ -x "$VENV_PYTHON" ] && "$VENV_PYTHON" -B -c "import rembg, onnxruntime" 2>/dev/null; then
        return 0
    fi
    return 1
}

setup_venv() {
    echo "[rembg-setup] Configurando entorno virtual en: $VENV_DIR"
    
    if [ ! -x "$VENV_PYTHON" ]; then
        echo "[rembg-setup] Creando venv con --system-site-packages..."
        python3 -m venv --system-site-packages "$VENV_DIR"
    fi

    echo "[rembg-setup] Instalando / verificando dependencias de rembg..."
    "$VENV_PIP" install --upgrade --quiet rembg onnxruntime

    if check_venv; then
        echo "[rembg-setup] Entorno listo y verificado correctamente."
        return 0
    else
        echo "[rembg-setup] ERROR: Falló la verificación post-instalación." >&2
        return 1
    fi
}

case "${1:-}" in
    --check)
        if check_venv; then
            echo "ready"
            exit 0
        else
            echo "missing"
            exit 1
        fi
        ;;
    --reinstall)
        echo "[rembg-setup] Reinstalando entorno por completo..."
        rm -rf "$VENV_DIR"
        setup_venv
        ;;
    --update)
        if [ -x "$VENV_PIP" ]; then
            echo "[rembg-setup] Actualizando paquetes..."
            "$VENV_PIP" install --upgrade rembg onnxruntime
        else
            echo "[rembg-setup] Entorno no encontrado; instalando..."
            setup_venv
        fi
        ;;
    *)
        rm -f "$XDG_CACHE_HOME/qs-wallpaper/rembg.disabled"
        if ! check_venv; then
            setup_venv
        else
            echo "[rembg-setup] El entorno ya está listo."
        fi
        ;;
esac
