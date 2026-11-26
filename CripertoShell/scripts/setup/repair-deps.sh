#!/usr/bin/env bash
# repair-deps.sh — Asistente interactivo de reparación de dependencias para CripertoShell.
# Uso: repair-deps.sh [--pkgs "pkg1 pkg2 ..."] [--rebuild-helper] [--auto-check]

set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SHELL_ROOT="$(cd "$SCRIPT_DIR/../.." && pwd)"
BUILD_HELPER="$SHELL_ROOT/scripts/setup/build-helper.sh"
INSTALLER_STATE_FILE="${XDG_STATE_HOME:-$HOME/.local/state}/criperto-os/installer-dir"
CLONE_TARGET_DIR="${XDG_CACHE_HOME:-$HOME/.cache}/criperto-os-installer"
REPO_CLONE_URL="https://github.com/Criperto/CripertoShell.git"

# Colores ANSI (si stdout es TTY)
if [[ -t 1 ]]; then
    C_RST=$'\033[0m'
    C_BLD=$'\033[1m'
    C_RED=$'\033[1;31m'
    C_GRN=$'\033[1;32m'
    C_YLW=$'\033[1;33m'
    C_BLU=$'\033[1;34m'
    C_CYN=$'\033[1;36m'
    C_DIM=$'\033[0;90m'
else
    C_RST="" C_BLD="" C_RED="" C_GRN="" C_YLW="" C_BLU="" C_CYN="" C_DIM=""
fi

REBUILD_HELPER=0
AUTO_CHECK=0
SHOULD_PAUSE=1
RAW_PKGS_INPUT=""
declare -a MISSING_PKGS=()
declare -A _SEEN_PKGS=()

_on_exit() {
    qs -c CripertoShell ipc call deps recheck >/dev/null 2>&1 || true
    if [[ "${SHOULD_PAUSE:-0}" -eq 1 && -t 0 ]]; then
        printf '\n'
        read -n 1 -r -p "Presioná cualquier tecla para cerrar..." || true
        printf '\n'
    fi
}
trap _on_exit EXIT

_usage() {
    cat <<'EOF'
Uso: repair-deps.sh [opciones]

Opciones:
  --pkgs "pkg1 pkg2 ..."   Lista de paquetes o binarios faltantes (separados por espacio o coma)
  --rebuild-helper         Recompila qs-helper mediante build-helper.sh
  --auto-check             Escanea binarios/dependencias base y verifica qs-helper
  -h, --help               Muestra esta ayuda y sale
EOF
}

_map_bin_to_pkg() {
    local token="${1:-}"
    case "$token" in
        qs)                     printf '%s\n' "quickshell" ;;
        hyprctl|Hyprland)       printf '%s\n' "hyprland" ;;
        hypridle)               printf '%s\n' "hypridle" ;;
        hyprsunset)             printf '%s\n' "hyprsunset" ;;
        magick|convert)         printf '%s\n' "imagemagick" ;;
        pactl|paplay|parecord)  printf '%s\n' "libpulse" ;;
        nmcli)                  printf '%s\n' "networkmanager" ;;
        bluetoothctl)           printf '%s\n' "bluez-utils" ;;
        wl-copy|wl-paste)       printf '%s\n' "wl-clipboard" ;;
        cliphist)               printf '%s\n' "cliphist" ;;
        grim)                   printf '%s\n' "grim" ;;
        wf-recorder)            printf '%s\n' "wf-recorder" ;;
        gpu-screen-recorder)    printf '%s\n' "gpu-screen-recorder" ;;
        xdg-open)               printf '%s\n' "xdg-utils" ;;
        xdg-user-dir)           printf '%s\n' "xdg-user-dirs" ;;
        notify-send)            printf '%s\n' "libnotify" ;;
        gsettings)              printf '%s\n' "glib2" ;;
        jq)                     printf '%s\n' "jq" ;;
        inotifywait)            printf '%s\n' "inotify-tools" ;;
        powerprofilesctl)       printf '%s\n' "power-profiles-daemon" ;;
        upower)                 printf '%s\n' "upower" ;;
        btm)                    printf '%s\n' "bottom" ;;
        qalc)                   printf '%s\n' "libqalculate" ;;
        cargo|rustc)            printf '%s\n' "rust" ;;
        python3)                printf '%s\n' "python" ;;
        qrencode)               printf '%s\n' "qrencode" ;;
        brightnessctl)          printf '%s\n' "brightnessctl" ;;
        killall|fuser)          printf '%s\n' "psmisc" ;;
        lspci)                  printf '%s\n' "pciutils" ;;
        iw)                     printf '%s\n' "iw" ;;
        curl)                   printf '%s\n' "curl" ;;
        fc-list|fc-cache)       printf '%s\n' "fontconfig" ;;
        awk|gawk)               printf '%s\n' "gawk" ;;
        xdg-desktop-portal-hyprland) printf '%s\n' "xdg-desktop-portal-hyprland" ;;
        xdg-desktop-portal-gtk)      printf '%s\n' "xdg-desktop-portal-gtk" ;;
        xdg-desktop-portal)          printf '%s\n' "xdg-desktop-portal" ;;
        *)                      printf '%s\n' "$token" ;;
    esac
}

_add_pkg_token() {
    local raw="$1"
    raw="${raw#"${raw%%[![:space:]]*}"}"
    raw="${raw%"${raw##*[![:space:]]}"}"
    [[ -n "$raw" ]] || return 0

    if [[ "$raw" == "qs-helper" ]]; then
        REBUILD_HELPER=1
        return 0
    fi

    local mapped
    mapped="$(_map_bin_to_pkg "$raw")"
    if [[ -n "$mapped" && -z "${_SEEN_PKGS[$mapped]:-}" ]]; then
        _SEEN_PKGS["$mapped"]=1
        MISSING_PKGS+=("$mapped")
    fi
}

_ingest_pkgs_string() {
    local input="$1"
    local normalized="${input//,/ }"
    local tok
    for tok in $normalized; do
        _add_pkg_token "$tok"
    done
}

_check_qs_helper_broken() {
    local bin=""
    if [[ -x "$SHELL_ROOT/bin/qs-helper" ]]; then
        bin="$SHELL_ROOT/bin/qs-helper"
    elif [[ -x "$HOME/.local/bin/qs-helper" ]]; then
        bin="$HOME/.local/bin/qs-helper"
    elif command -v qs-helper >/dev/null 2>&1; then
        bin="$(command -v qs-helper)"
    fi

    if [[ -z "$bin" ]]; then
        return 0
    fi
    if ! "$bin" help >/dev/null 2>&1; then
        return 0
    fi
    return 1
}

_run_auto_check() {
    local pair bin pkg
    local -a checks=(
        "qs:quickshell"
        "hyprctl:hyprland"
        "matugen:matugen"
        "magick:imagemagick"
        "jq:jq"
        "inotifywait:inotify-tools"
        "pactl:libpulse"
        "nmcli:networkmanager"
        "wl-copy:wl-clipboard"
        "cliphist:cliphist"
        "grim:grim"
        "notify-send:libnotify"
        "gsettings:glib2"
        "brightnessctl:brightnessctl"
        "qrencode:qrencode"
        "iw:iw"
        "lspci:pciutils"
        "killall:psmisc"
        "curl:curl"
        "cargo:rust"
    )
    for pair in "${checks[@]}"; do
        bin="${pair%%:*}"
        pkg="${pair#*:}"
        if ! command -v "$bin" >/dev/null 2>&1; then
            _add_pkg_token "$pkg"
        fi
    done

    if [[ ! -d /usr/share/xdg-desktop-portal/portals ]]; then
        _add_pkg_token "xdg-desktop-portal"
    fi
    if [[ ! -f /usr/share/xdg-desktop-portal/portals/hyprland.portal && ! -x /usr/lib/xdg-desktop-portal-hyprland ]]; then
        _add_pkg_token "xdg-desktop-portal-hyprland"
    fi

    if _check_qs_helper_broken; then
        REBUILD_HELPER=1
    fi
}

_locate_setup_sh() {
    if [[ -r "$INSTALLER_STATE_FILE" ]]; then
        local stored_dir=""
        stored_dir="$(awk 'NF { print; exit }' "$INSTALLER_STATE_FILE" 2>/dev/null || true)"
        stored_dir="${stored_dir%/}"
        if [[ -n "$stored_dir" && -f "$stored_dir/setup.sh" ]]; then
            printf '%s\n' "$stored_dir/setup.sh"
            return 0
        fi
    fi

    local candidate
    for candidate in \
        "$HOME/CripertoShell/setup.sh" \
        "$HOME/Proyectos/OS/setup.sh" \
        "$HOME/.cache/criperto-repos/CripertoShell/setup.sh"
    do
        if [[ -f "$candidate" ]]; then
            printf '%s\n' "$candidate"
            return 0
        fi
    done

    return 1
}

_manual_commands_summary() {
    local cmds=()
    if [[ "${#MISSING_PKGS[@]}" -gt 0 ]]; then
        if command -v paru >/dev/null 2>&1; then
            cmds+=("paru -S --needed ${MISSING_PKGS[*]}")
        else
            cmds+=("sudo pacman -S --needed ${MISSING_PKGS[*]}  # (o paru -S --needed si incluye paquetes AUR)")
        fi
    fi
    if [[ "$REBUILD_HELPER" -eq 1 ]]; then
        cmds+=("bash \"$BUILD_HELPER\"")
    fi
    if [[ "${#cmds[@]}" -eq 0 ]]; then
        printf '  %s(No hay comandos pendientes)%s\n' "$C_DIM" "$C_RST"
    else
        local c
        for c in "${cmds[@]}"; do
            printf '  %s%s%s\n' "$C_CYN" "$c" "$C_RST"
        done
    fi
}

_do_quick_repair() {
    local failed=0

    if [[ "${#MISSING_PKGS[@]}" -gt 0 ]]; then
        if command -v paru >/dev/null 2>&1; then
            printf '\n%s==> Instalando paquetes faltantes con paru...%s\n' "$C_BLU" "$C_RST"
            if ! paru -S --needed "${MISSING_PKGS[@]}"; then
                printf '%sERROR: paru falló al instalar los paquetes.%s\n' "$C_RED" "$C_RST" >&2
                failed=1
            fi
        elif command -v pacman >/dev/null 2>&1; then
            local -a official_pkgs=() aur_pkgs=()
            local pkg
            for pkg in "${MISSING_PKGS[@]}"; do
                if pacman -Si "$pkg" >/dev/null 2>&1; then
                    official_pkgs+=("$pkg")
                else
                    aur_pkgs+=("$pkg")
                fi
            done

            if [[ "${#official_pkgs[@]}" -gt 0 ]]; then
                printf '\n%s==> Instalando paquetes oficiales con sudo pacman...%s\n' "$C_BLU" "$C_RST"
                if ! sudo pacman -S --needed "${official_pkgs[@]}"; then
                    printf '%sERROR: pacman falló al instalar paquetes oficiales.%s\n' "$C_RED" "$C_RST" >&2
                    failed=1
                fi
            fi

            if [[ "${#aur_pkgs[@]}" -gt 0 ]]; then
                printf '\n%sAVISO:%s paru no está instalado. Los siguientes paquetes requieren AUR o verificación manual:\n  %s%s%s\n' \
                    "$C_YLW" "$C_RST" "$C_YLW" "${aur_pkgs[*]}" "$C_RST"
                printf 'Podés instalarlos luego con paru o usando la opción [2] (./setup.sh).\n'
                failed=1
            fi
        else
            printf '%sERROR: No se encontró paru ni pacman en el sistema.%s\n' "$C_RED" "$C_RST" >&2
            failed=1
        fi
    fi

    if [[ "$REBUILD_HELPER" -eq 1 ]]; then
        if [[ -f "$BUILD_HELPER" ]]; then
            printf '\n%s==> Recompilando qs-helper...%s\n' "$C_BLU" "$C_RST"
            if ! bash "$BUILD_HELPER"; then
                printf '%sERROR: Falló la compilación de qs-helper.%s\n' "$C_RED" "$C_RST" >&2
                failed=1
            fi
        else
            printf '%sERROR: No se encontró %s%s\n' "$C_RED" "$BUILD_HELPER" "$C_RST" >&2
            failed=1
        fi
    fi

    if [[ "$failed" -eq 0 ]]; then
        printf '\n%s==> Reparación rápida completada correctamente.%s\n' "$C_GRN" "$C_RST"
    fi
    return "$failed"
}

_do_full_setup() {
    local setup_path="${1:-}"
    if [[ -n "$setup_path" && -f "$setup_path" ]]; then
        printf '\n%s==> Ejecutando %s...%s\n' "$C_BLU" "$setup_path" "$C_RST"
        (cd "$(dirname "$setup_path")" && bash "./setup.sh")
        return $?
    fi

    if ! command -v git >/dev/null 2>&1; then
        printf '\n%sNo se encontró setup.sh ni git en el sistema.%s\n' "$C_RED" "$C_RST"
        printf 'Instalá git (sudo pacman -S git) y cloná %s manualmente.\n' "$REPO_CLONE_URL"
        return 1
    fi

    printf '\n%sNo se detectó setup.sh localmente.%s\n' "$C_YLW" "$C_RST"
    local ans=""
    read -r -p "¿Clonar ${REPO_CLONE_URL} en ${CLONE_TARGET_DIR}? [S/n]: " ans || true
    if [[ "${ans,,}" == "n" || "${ans,,}" == "no" ]]; then
        printf 'Operación cancelada.\n'
        return 0
    fi

    if [[ -d "$CLONE_TARGET_DIR/.git" ]]; then
        printf '%s==> Actualizando repositorio existente en %s...%s\n' "$C_BLU" "$CLONE_TARGET_DIR" "$C_RST"
        git -C "$CLONE_TARGET_DIR" pull --ff-only || true
    else
        rm -rf "$CLONE_TARGET_DIR"
        mkdir -p "$(dirname "$CLONE_TARGET_DIR")"
        printf '%s==> Clonando %s...%s\n' "$C_BLU" "$REPO_CLONE_URL" "$C_RST"
        if ! git clone --depth 1 "$REPO_CLONE_URL" "$CLONE_TARGET_DIR"; then
            printf '%sERROR: No se pudo clonar el repositorio.%s\n' "$C_RED" "$C_RST" >&2
            return 1
        fi
    fi

    if [[ -f "$CLONE_TARGET_DIR/setup.sh" ]]; then
        (cd "$CLONE_TARGET_DIR" && bash "./setup.sh")
        return $?
    fi

    printf '%sAVISO: El repositorio clonado en %s no contiene setup.sh en la raíz.%s\n' \
        "$C_YLW" "$CLONE_TARGET_DIR" "$C_RST"
    return 1
}

while [[ $# -gt 0 ]]; do
    case "$1" in
        --pkgs)
            shift
            if [[ $# -eq 0 ]]; then
                printf 'Error: --pkgs requiere un argumento.\n' >&2
                SHOULD_PAUSE=0
                exit 2
            fi
            RAW_PKGS_INPUT+=" $1"
            shift
            ;;
        --pkgs=*)
            RAW_PKGS_INPUT+=" ${1#--pkgs=}"
            shift
            ;;
        --rebuild-helper)
            REBUILD_HELPER=1
            shift
            ;;
        --auto-check)
            AUTO_CHECK=1
            shift
            ;;
        -h|--help)
            SHOULD_PAUSE=0
            _usage
            exit 0
            ;;
        *)
            printf 'Opción desconocida: %s\n' "$1" >&2
            SHOULD_PAUSE=0
            _usage >&2
            exit 2
            ;;
    esac
done

if [[ -n "${RAW_PKGS_INPUT// /}" ]]; then
    _ingest_pkgs_string "$RAW_PKGS_INPUT"
fi

if [[ "$AUTO_CHECK" -eq 1 ]] || [[ "${#MISSING_PKGS[@]}" -eq 0 && "$REBUILD_HELPER" -eq 0 ]]; then
    _run_auto_check
elif _check_qs_helper_broken; then
    REBUILD_HELPER=1
fi

SETUP_SH_PATH="$(_locate_setup_sh 2>/dev/null || true)"

printf '\n%s╔══════════════════════════════════════════════════════════════════╗%s\n' "$C_CYN" "$C_RST"
printf '%s║  CripertoShell — Reparación de Dependencias / Dependency Repair  ║%s\n' "$C_CYN" "$C_RST"
printf '%s╚══════════════════════════════════════════════════════════════════╝%s\n\n' "$C_CYN" "$C_RST"

printf '%sPaquetes faltantes / Missing packages:%s\n' "$C_BLD" "$C_RST"
if [[ "${#MISSING_PKGS[@]}" -gt 0 ]]; then
    for pkg in "${MISSING_PKGS[@]}"; do
        printf '  %s•%s %s\n' "$C_YLW" "$C_RST" "$pkg"
    done
else
    printf '  %s✓ Ninguno / None%s\n' "$C_GRN" "$C_RST"
fi

printf '\n%sEstado de qs-helper:%s ' "$C_BLD" "$C_RST"
if [[ "$REBUILD_HELPER" -eq 1 ]]; then
    printf '%sRequiere recompilación / Needs rebuild%s\n' "$C_YLW" "$C_RST"
else
    printf '%sOK%s\n' "$C_GRN" "$C_RST"
fi

if [[ -n "$SETUP_SH_PATH" ]]; then
    printf '%sInstalador CripertoOS:%s %s\n' "$C_BLD" "$C_RST" "$SETUP_SH_PATH"
else
    printf '%sInstalador CripertoOS:%s %sno encontrado localmente%s\n' "$C_BLD" "$C_RST" "$C_DIM" "$C_RST"
fi

printf '\n%sOpciones / Options:%s\n' "$C_BLD" "$C_RST"
printf '  %s[1]%s Reparación rápida (Recomendado) — instalar faltantes + build-helper\n' "$C_GRN" "$C_RST"
if [[ -n "$SETUP_SH_PATH" ]]; then
    printf '  %s[2]%s Ejecutar ./setup.sh completo de CripertoOS\n' "$C_BLU" "$C_RST"
else
    printf '  %s[2]%s Clonar y ejecutar ./setup.sh de CripertoOS\n' "$C_BLU" "$C_RST"
fi
printf '  %s[3]%s Salir (mostrar comandos manuales)\n\n' "$C_DIM" "$C_RST"

choice=""
read -r -p "Elegí una opción [1/2/3] (default: 1): " choice || true
choice="${choice:-1}"

case "$choice" in
    1)
        if [[ "${#MISSING_PKGS[@]}" -eq 0 && "$REBUILD_HELPER" -eq 0 ]]; then
            printf '\n%sTodo está en orden; no hay acciones necesarias.%s\n' "$C_GRN" "$C_RST"
        else
            _do_quick_repair || exit 1
        fi
        ;;
    2)
        _do_full_setup "$SETUP_SH_PATH" || exit 1
        ;;
    3)
        printf '\n%sComandos manuales:%s\n' "$C_BLD" "$C_RST"
        _manual_commands_summary
        exit 0
        ;;
    *)
        printf '\n%sOpción inválida: %s%s\n' "$C_RED" "$choice" "$C_RST" >&2
        printf '%sComandos manuales:%s\n' "$C_BLD" "$C_RST"
        _manual_commands_summary
        exit 1
        ;;
esac
