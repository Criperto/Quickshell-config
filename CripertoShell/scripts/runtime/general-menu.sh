#!/bin/bash
# general-menu.sh — Menú General Dinámico para Quickshell
# Basado en custom-launcher.qml y i18n.sh

unset QS_CONFIG_NAME
export QML_IMPORT_PATH="${HOME}/.config/quickshell:${HOME}/.config${QML_IMPORT_PATH:+:$QML_IMPORT_PATH}"

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SHELL_ROOT="$(cd "$SCRIPT_DIR/../.." && pwd)"
source "$SHELL_ROOT/scripts/lib/i18n.sh"

XDG_DIR="${XDG_RUNTIME_DIR:-/dev/shm}"
LOCKFILE="$XDG_DIR/qs-custom-launcher.lock"
QS_LAUNCHER="$SHELL_ROOT/modules/launcher/custom-launcher.qml"
QS_HELPER="$SHELL_ROOT/bin/qs-helper"
[ -x "$QS_HELPER" ] || QS_HELPER="$(command -v qs-helper 2>/dev/null || true)"
SCRIPT="$SCRIPT_DIR/general-menu.sh"
FLATPAK_CACHE="/tmp/qs-flatpak-index.tsv"

# Logging
# Activo solo cuando stderr es una terminal (lanzado desde consola).
LOG_ACTIVE=0
[ -t 2 ] && LOG_ACTIVE=1

_LOG_START_NS=$(date +%s%N)

_log() {
    [ "$LOG_ACTIVE" -eq 0 ] && return
    local level="$1"; shift
    local now elapsed_ms
    now=$(date +%s%N)
    elapsed_ms=$(( (now - _LOG_START_NS) / 1000000 ))
    local ts
    ts=$(date '+%H:%M:%S')
    local color_reset="\033[0m"
    local color
    case "$level" in
        ACTION)  color="\033[1;34m" ;;   # azul negrita
        EXEC)    color="\033[1;33m" ;;   # amarillo negrita
        RESULT)  color="\033[1;32m" ;;   # verde negrita
        IPC)     color="\033[1;36m" ;;   # cyan negrita
        TIMING)  color="\033[0;90m" ;;   # gris
        WARN)    color="\033[1;31m" ;;   # rojo
        *)       color="\033[0m"    ;;
    esac
    printf "${color}[%s +%5dms] %-7s${color_reset} %s\n" "$ts" "$elapsed_ms" "$level" "$*" >&2
}

_log_timer_start() {
    _TIMER_NS=$(date +%s%N)
}

_log_timer_end() {
    [ "$LOG_ACTIVE" -eq 0 ] && return
    local label="$1"
    local end_ns elapsed_ms
    end_ns=$(date +%s%N)
    elapsed_ms=$(( (end_ns - _TIMER_NS) / 1000000 ))
    _log TIMING "$label → ${elapsed_ms}ms"
}

# Funciones de Utilidad

close_launcher() {
    if [ -n "$QS_HELPER" ] && [ -x "$QS_HELPER" ]; then
        "$QS_HELPER" custom-launcher --close
    else
        qs -c CripertoShell ipc call customLauncher close 2>/dev/null || true
        rm -f "$LOCKFILE"
    fi
}

launch_in_terminal() {
    local open_term="$SHELL_ROOT/scripts/lib/open-terminal.sh"
    local rc=0
    if [ -x "$open_term" ]; then
        "$open_term" "$@" || rc=$?
    elif [ -r "$open_term" ]; then
        bash "$open_term" "$@" || rc=$?
    else
        rc=127
    fi

    if [ "$rc" -eq 127 ]; then
        _log WARN "No se encontró un emulador de terminal para ejecutar: $*"
        if ! qs -c CripertoShell ipc call deps open >/dev/null 2>&1; then
            if command -v notify-send >/dev/null 2>&1; then
                notify-send -u critical "CripertoShell" \
                    "$(qs_t "launcher.general_menu.no_terminal")" \
                    >/dev/null 2>&1 || true
            fi
        fi
    fi
    return "$rc"
}

refresh_or_run() {
    if [ -n "$QS_HELPER" ] && [ -x "$QS_HELPER" ]; then
        _log_timer_start
        "$QS_HELPER" custom-launcher
        _log_timer_end "qs-helper custom-launcher"
        exit 0
    fi
    if qs ipc -p "$QS_LAUNCHER" show &>/dev/null; then
        JSON_DATA=$(jq -nc 'env | with_entries(select(.key | startswith("CUSTOM_")))')
        _log_timer_start
        qs ipc -p "$QS_LAUNCHER" call custom-launcher refresh "$JSON_DATA"
        _log_timer_end "IPC refresh"
        exit 0
    fi
    _log IPC "Lanzando nueva instancia del launcher"
    exec qs -p "$QS_LAUNCHER"
}

# Menú Principal

show_main() {
    export CUSTOM_ICON="settings.svg"
    export CUSTOM_PLACEHOLDER="$(qs_t "launcher.general_menu.placeholder_main")"
    export CUSTOM_LINES=12
    export CUSTOM_CLOSE_ON_EXEC=0
    export CUSTOM_ICONS_IN_ROWS=1
    export CUSTOM_LIST_CMD="bash $(printf %q "$SCRIPT") list_main"
    export CUSTOM_EXEC_CMD="bash $(printf %q "$SCRIPT") exec_main"
    refresh_or_run
}

list_main() {
    echo "apps.svg|||$(qs_t "launcher.general_menu.applications")|||apps"
    echo "folder.svg|||$(qs_t "launcher.general_menu.file_explorer")|||file_explorer"
    echo "image.svg|||$(qs_t "launcher.general_menu.wallpaper_selector")|||wallpaper_selector"
    echo "download.svg|||$(qs_t "launcher.general_menu.packages")|||packages"
    echo "notifications.svg|||$(qs_t "launcher.general_menu.notifications")|||notifications"
    echo "bolt.svg|||$(qs_t "launcher.general_menu.energy_modes")|||energy"
    echo "refresh.svg|||$(qs_t "launcher.general_menu.qs_control")|||qs_control"
    echo "smile.svg|||$(qs_t "launcher.general_menu.emoji_picker")|||emoji_picker"
    echo "keyboard.svg|||$(qs_t "launcher.general_menu.shortcuts")|||shortcuts"
    echo "settings.svg|||$(qs_t "launcher.general_menu.configuration")|||config"
    echo "logout.svg|||$(qs_t "launcher.general_menu.system")|||system"
}

exec_main() {
    local sel
    read -r sel
    [ -z "$sel" ] && exit 0

    case "$sel" in
        apps)
            [ -f "$LOCKFILE" ] && rm -f "$LOCKFILE"
            qs -c CripertoShell ipc call panel launcher
            ;;
        file_explorer)
            nohup setsid bash "$SCRIPT_DIR/file-explorer.sh" "$HOME" &>/dev/null &
            ;;
        wallpaper_selector)
            close_launcher
            nohup setsid qs -c CripertoShell ipc call wallpaper toggle &>/dev/null &
            ;;
        packages)
            bash "$SCRIPT" show_packages
            ;;
        notifications)
            bash "$SCRIPT" show_notifications
            ;;
        energy)
            bash "$SCRIPT" show_energy
            ;;
        qs_control)
            bash "$SCRIPT" show_qs_control
            ;;
        emoji_picker)
            [ -f "$LOCKFILE" ] && rm -f "$LOCKFILE"
            qs -c CripertoShell ipc call panel emoji
            ;;
        shortcuts)
            close_launcher
            qs -p "$SHELL_ROOT/modules/shortcuts_viewer/shortcuts-viewer.qml" &>/dev/null &
            ;;
        config)
            bash "$SCRIPT" show_config
            ;;
        system)
            close_launcher
            qs -c CripertoShell ipc call wlogout open >/dev/null 2>&1 \
                || qs -p "$SHELL_ROOT/modules/wlogout/shell.qml" &>/dev/null &
            ;;
    esac
}

# Submenú: Paquetes

show_packages() {
    export CUSTOM_ICON="download.svg"
    export CUSTOM_PLACEHOLDER="$(qs_t "launcher.general_menu.packages")"
    export CUSTOM_LINES=6
    export CUSTOM_CLOSE_ON_EXEC=0
    export CUSTOM_ICONS_IN_ROWS=1
    export CUSTOM_LIST_CMD="bash $(printf %q "$SCRIPT") list_packages"
    export CUSTOM_EXEC_CMD="bash $(printf %q "$SCRIPT") exec_packages"
    refresh_or_run
}

list_packages() {
    echo "download.svg|||$(qs_t "launcher.general_menu.pacman_title")|||pacman"
    if command -v yay &>/dev/null; then
        echo "download.svg|||$(qs_t "launcher.general_menu.aur_yay_title")|||yay"
    fi
    if command -v paru &>/dev/null; then
        echo "download.svg|||$(qs_t "launcher.general_menu.aur_paru_title")|||paru"
    fi
    if command -v flatpak &>/dev/null; then
        echo "download.svg|||$(qs_t "launcher.general_menu.flatpak_title")|||flatpak"
    fi
    echo "chevron-left.svg|||$(qs_t "launcher.general_menu.back")|||back_main"
}

exec_packages() {
    local sel
    read -r sel
    [ -z "$sel" ] && exit 0

    case "$sel" in
        back_main)
            bash "$SCRIPT" show_main
            ;;
        pacman|yay|paru|flatpak)
            bash "$SCRIPT" show_pm_actions "$sel"
            ;;
    esac
}

# Submenú: Acciones del Gestor de Paquetes

show_pm_actions() {
    local pm="$1"
    export CUSTOM_ICON="download.svg"

    local pm_title
    case "$pm" in
        pacman) pm_title="$(qs_t "launcher.general_menu.pacman_title")" ;;
        yay) pm_title="$(qs_t "launcher.general_menu.aur_yay_title")" ;;
        paru) pm_title="$(qs_t "launcher.general_menu.aur_paru_title")" ;;
        flatpak) pm_title="$(qs_t "launcher.general_menu.flatpak_title")" ;;
    esac

    export CUSTOM_PLACEHOLDER="$pm_title"
    export CUSTOM_LINES=6
    export CUSTOM_CLOSE_ON_EXEC=0
    export CUSTOM_ICONS_IN_ROWS=1
    export CUSTOM_LIST_CMD="bash $(printf %q "$SCRIPT") list_pm_actions $pm"
    export CUSTOM_EXEC_CMD="bash $(printf %q "$SCRIPT") exec_pm_actions $pm"
    refresh_or_run
}

list_pm_actions() {
    local pm="$1"
    echo "add.svg|||$(qs_t "launcher.general_menu.install_pkg")|||install"
    echo "delete.svg|||$(qs_t "launcher.general_menu.remove_pkg")|||remove"
    if [ "$pm" != "flatpak" ]; then
        echo "remove.svg|||$(qs_t "launcher.general_menu.remove_pkg_deps")|||remove_deps"
    fi
    echo "refresh.svg|||$(qs_t "launcher.general_menu.update_system")|||update"
    echo "settings.svg|||$(qs_t "launcher.general_menu.repair_pm")|||repair"
    echo "chevron-left.svg|||$(qs_t "launcher.general_menu.back")|||back_packages"
}

exec_pm_actions() {
    local pm="$1"
    local sel
    read -r sel
    [ -z "$sel" ] && exit 0

    case "$sel" in
        back_packages)
            bash "$SCRIPT" show_packages
            ;;
        install)
            bash "$SCRIPT" show_install_search "$pm"
            ;;
        remove|remove_deps)
            bash "$SCRIPT" show_remove_list "$pm" "$sel"
            ;;
        update)
            close_launcher
            case "$pm" in
                pacman) launch_in_terminal sudo -A pacman -Syu ;;
                yay|paru) launch_in_terminal "$pm" -Syu ;;
                flatpak) launch_in_terminal flatpak update ;;
            esac
            ;;
        repair)
            close_launcher
            case "$pm" in
                pacman|yay|paru) launch_in_terminal sudo -A rm -f /var/lib/pacman/db.lck ;;
                flatpak) launch_in_terminal sudo -A flatpak repair ;;
            esac
            ;;
    esac
}

# Submenú: Búsqueda de Paquetes (Instalación)

# Construye (o refresca) el índice local de flatpak en background.
# El archivo TSV tiene columnas: application\tname\tversion
flatpak_ensure_cache() {
    local force="${1:-}"
    # Reconstruir si: no existe, tiene más de 60 min, o se pide force
    if [ "$force" = "force" ] || [ ! -f "$FLATPAK_CACHE" ] || \
       [ -n "$(find "$FLATPAK_CACHE" -mmin +60 2>/dev/null)" ]; then
        _log IPC "Reconstruyendo índice de Flatpak en segundo plano..."
        flatpak remote-ls --cached --app --system --columns=application,name,version \
            2>/dev/null > "${FLATPAK_CACHE}.tmp" && \
            mv "${FLATPAK_CACHE}.tmp" "$FLATPAK_CACHE"
        _log TIMING "Flatpak index: $(wc -l < "$FLATPAK_CACHE") apps"
    fi
}

show_install_search() {
    local pm="$1"
    local pm_title
    case "$pm" in
        pacman) pm_title="Pacman" ;;
        yay) pm_title="yay" ;;
        paru) pm_title="paru" ;;
        flatpak) pm_title="Flatpak" ;;
    esac

    local ph
    ph=$(qs_t "launcher.general_menu.search_pkg_placeholder" | sed "s/{pm}/$pm_title/")

    # Para flatpak, precalentar el índice en segundo plano al abrir el submenú
    if [ "$pm" = "flatpak" ]; then
        flatpak_ensure_cache &
    fi

    export CUSTOM_ICON="search.svg"
    export CUSTOM_PLACEHOLDER="$ph"
    export CUSTOM_LINES=8
    export CUSTOM_CLOSE_ON_EXEC=0
    export CUSTOM_ICONS_IN_ROWS=1
    export CUSTOM_EXEC_SEARCH_CMD="bash $(printf %q "$SCRIPT") search_packages $pm \"\$1\""
    export CUSTOM_EXEC_CMD="bash $(printf %q "$SCRIPT") exec_install $pm"
    refresh_or_run
}

search_packages() {
    local pm="$1"
    local query="$2"
    if [ -z "$query" ]; then
        echo "search.svg|||$(qs_t "launcher.general_menu.empty_search")|||empty"
        echo "chevron-left.svg|||$(qs_t "launcher.general_menu.back")|||empty"
        return
    fi

    local _score_awk='
    /^[a-zA-Z0-9_\-]/ {
        pkgname = $1; sub(/^.*\//, "", pkgname)
        ver_status = ""
        for (i=2; i<=NF; i++) ver_status = ver_status (i>2 ? " " : "") $i
        getline
        if (seen[pkgname]++) next
        pn = tolower(pkgname); q = tolower(Q)
        score = 10
        if (pn == q)              score = 100
        else if (index(pn,q)==1)  score = 80
        else if (index(pn,q)>0)   score = 60
        printf "%03d\tdownload.svg|||%s (%s)|||%s\n", score, pkgname, ver_status, pkgname
    }'

    case "$pm" in
        pacman)
            pacman -Ss "$query" 2>/dev/null | awk -v Q="$query" "$_score_awk" | sort -rn | cut -f2- | head -n 50
            ;;
        yay|paru)
            # Buscar en repositorios oficiales y en AUR, deduplicar por nombre
            (pacman -Ss "$query" 2>/dev/null; "$pm" -Ss --aur "$query" 2>/dev/null) | awk -v Q="$query" "$_score_awk" | sort -rn | cut -f2- | head -n 50
            ;;
        flatpak)
            # Usar cache local (TSV: application\tname\tversion) para búsqueda instantánea
            # Si el cache no existe todavía, construirlo ahora (primera vez)
            if [ ! -f "$FLATPAK_CACHE" ]; then
                echo "search.svg|||$(qs_t "launcher.general_menu.building_flatpak")|||empty"
                flatpak_ensure_cache
            fi

            if [ -f "$FLATPAK_CACHE" ]; then
                grep -i "$query" "$FLATPAK_CACHE" 2>/dev/null | head -n 50 | \
                awk -F'\t' '{
                    id = $1; name = $2; ver = $3
                    gsub(/^[ \t]+|[ \t]+$/, "", id)
                    gsub(/^[ \t]+|[ \t]+$/, "", name)
                    gsub(/^[ \t]+|[ \t]+$/, "", ver)
                    # Excluir BaseApp, Locale y Debug que no son apps reales
                    if (id != "" && id !~ /\.BaseApp$/ && id !~ /\.(Locale|Debug)$/) {
                        print "download.svg|||" name " (" id ") [" ver "]|||" id
                    }
                }'
                # Reconstruir el índice en background si tiene más de 60 min
                flatpak_ensure_cache &
            else
                echo "search.svg|||$(qs_t "launcher.general_menu.flatpak_error")|||empty"
            fi
            ;;
    esac
}

exec_install() {
    local pm="$1"
    local pkg
    read -r pkg
    if [ -z "$pkg" ] || [ "$pkg" = "empty" ]; then
        bash "$SCRIPT" show_pm_actions "$pm"
        return
    fi

    close_launcher
    case "$pm" in
        pacman) launch_in_terminal sudo -A pacman -S --needed --noconfirm "$pkg" ;;
        yay|paru) launch_in_terminal "$pm" -S --needed --noconfirm "$pkg" ;;
        flatpak) launch_in_terminal flatpak install -y "$pkg" ;;
    esac
}

# Submenú: Selección de Paquetes (Eliminación)

show_remove_list() {
    local pm="$1"
    local action_type="$2"
    local pm_title
    case "$pm" in
        pacman) pm_title="Pacman" ;;
        yay) pm_title="yay" ;;
        paru) pm_title="paru" ;;
        flatpak) pm_title="Flatpak" ;;
    esac

    local ph
    ph=$(qs_t "launcher.general_menu.remove_pkg_placeholder" | sed "s/{pm}/$pm_title/")

    local total_pkgs=0
    case "$pm" in
        pacman) total_pkgs=$(pacman -Q 2>/dev/null | wc -l) ;;
        yay|paru) total_pkgs=$(pacman -Qm 2>/dev/null | wc -l) ;;
        flatpak) total_pkgs=$(flatpak list --app 2>/dev/null | wc -l) ;;
    esac

    export CUSTOM_ICON="delete.svg"
    export CUSTOM_PLACEHOLDER="$ph"
    export CUSTOM_LINES=8
    export CUSTOM_CLOSE_ON_EXEC=0
    export CUSTOM_ICONS_IN_ROWS=1
    export CUSTOM_ICONS_COLORIZE=1

    if [ "$total_pkgs" -le 100 ]; then
        # Lista estática completa si es menor o igual a 100
        export CUSTOM_EXEC_SEARCH_CMD=""
        export CUSTOM_LIST_CMD="bash $(printf %q "$SCRIPT") list_installed_full $pm"
    else
        # Búsqueda dinámica si es mayor a 100
        export CUSTOM_LIST_CMD=""
        export CUSTOM_EXEC_SEARCH_CMD="bash $(printf %q "$SCRIPT") search_installed_dynamic $pm \"\$1\""
    fi

    export CUSTOM_EXEC_CMD="bash $(printf %q "$SCRIPT") exec_remove $pm $action_type"
    refresh_or_run
}

list_installed_full() {
    local pm="$1"
    case "$pm" in
        pacman)
            pacman -Q 2>/dev/null | awk '{print "delete.svg::#ff6b6b|||" $1 " (" $2 ")|||" $1}'
            ;;
        yay|paru)
            pacman -Qm 2>/dev/null | awk '{print "delete.svg::#ff6b6b|||" $1 " (" $2 ")|||" $1}'
            ;;
        flatpak)
            flatpak list --app --columns=application,name,version 2>/dev/null | awk -F'\t' '{
                id = $1; name = $2; ver = $3
                gsub(/^[ \t]+|[ \t]+$/, "", id)
                gsub(/^[ \t]+|[ \t]+$/, "", name)
                gsub(/^[ \t]+|[ \t]+$/, "", ver)
                if (id != "") {
                    print "delete.svg::#ff6b6b|||" name " (" id ") [" ver "]|||" id
                }
            }'
            ;;
    esac
    echo "chevron-left.svg|||$(qs_t "launcher.general_menu.back")|||back_pm_actions"
}

search_installed_dynamic() {
    local pm="$1"
    local query="$2"

    if [ -z "$query" ]; then
        echo "search.svg|||$(qs_t "launcher.general_menu.empty_search_installed")|||empty"
        echo "chevron-left.svg|||$(qs_t "launcher.general_menu.back")|||back_pm_actions"
        return
    fi

    local _inst_awk='
    /^[a-zA-Z0-9_\-]+/ {
        full_pkg = $1
        sub(/^local\//, "", full_pkg)
        version_status = $0
        sub(/^[^ ]+ /, "", version_status)
        if (getline desc > 0) {
            sub(/^[ \t]+/, "", desc)
            print "delete.svg::#ff6b6b|||" full_pkg " (" version_status ") - " desc "|||" full_pkg
        }
    }'

    case "$pm" in
        pacman)
            pacman -Qs "$query" 2>/dev/null | awk "$_inst_awk" | head -n 50
            ;;
        yay|paru)
            pacman -Qms "$query" 2>/dev/null | awk "$_inst_awk" | head -n 50
            ;;
        flatpak)
            flatpak list --app --columns=application,name,version 2>/dev/null | grep -i "$query" | head -n 50 | awk -F'\t' '{
                id = $1; name = $2; ver = $3
                gsub(/^[ \t]+|[ \t]+$/, "", id)
                gsub(/^[ \t]+|[ \t]+$/, "", name)
                gsub(/^[ \t]+|[ \t]+$/, "", ver)
                if (id != "") {
                    print "delete.svg::#ff6b6b|||" name " (" id ") [" ver "]|||" id
                }
            }'
            ;;
    esac
}

exec_remove() {
    local pm="$1"
    local action_type="$2"
    local pkg
    read -r pkg
    if [ "$pkg" = "back_pm_actions" ] || [ -z "$pkg" ]; then
        bash "$SCRIPT" show_pm_actions "$pm"
        return
    fi

    close_launcher
    case "$pm" in
        pacman)
            if [ "$action_type" = "remove_deps" ]; then
                launch_in_terminal sudo -A pacman -Rns "$pkg"
            else
                launch_in_terminal sudo -A pacman -R "$pkg"
            fi
            ;;
        yay|paru)
            if [ "$action_type" = "remove_deps" ]; then
                launch_in_terminal "$pm" -Rns "$pkg"
            else
                launch_in_terminal "$pm" -R "$pkg"
            fi
            ;;
        flatpak)
            launch_in_terminal flatpak uninstall "$pkg"
            ;;
    esac
}

# Submenú: Notificaciones

show_notifications() {
    export CUSTOM_ICON="notifications.svg"
    export CUSTOM_PLACEHOLDER="$(qs_t "launcher.general_menu.notifications")"
    export CUSTOM_LINES=4
    export CUSTOM_CLOSE_ON_EXEC=0
    export CUSTOM_ICONS_IN_ROWS=1
    export CUSTOM_ICONS_COLORIZE=1
    export CUSTOM_LIST_CMD="bash $(printf %q "$SCRIPT") list_notifications"
    export CUSTOM_EXEC_CMD="bash $(printf %q "$SCRIPT") exec_notifications"
    refresh_or_run
}

list_notifications() {
    local json
    json=$(qs -c CripertoShell ipc call shell getNotificationState 2>/dev/null)

    local dnd="false"
    local unread=0
    local accent="#ff0000"
    local muted="#888888"
    local text="#ffffff"

    if [ -n "$json" ] && [ "$json" != "null" ]; then
        IFS=$'\t' read -r dnd unread accent muted text < <(printf '%s' "$json" | jq -r '[.doNotDisturb, .unreadCount, .accentColor, .mutedColor, .textColor] | @tsv')
    fi

    local state_text
    local notif_icon
    if [ "$dnd" = "true" ]; then
        state_text=" [$(qs_t "launcher.general_menu.active")]"
        notif_icon="notifications-off.svg::${muted}"
    else
        state_text=" [$(qs_t "launcher.general_menu.inactive")]"
        if [ "$unread" -gt 0 ]; then
            notif_icon="notifications-unread.svg::${accent}"
        else
            notif_icon="notifications.svg::${text}"
        fi
    fi

    echo "${notif_icon}|||$(qs_t "launcher.general_menu.toggle_dnd")$state_text|||toggle_dnd"
    echo "delete.svg::#ff6b6b|||$(qs_t "launcher.general_menu.clear_history")|||clear_history"
    echo "chevron-left.svg|||$(qs_t "launcher.general_menu.back")|||back_main"
}

exec_notifications() {
    local sel
    read -r sel
    [ -z "$sel" ] && exit 0

    case "$sel" in
        back_main)
            bash "$SCRIPT" show_main
            ;;
        toggle_dnd)
            qs -c CripertoShell ipc call shell toggleDnd
            bash "$SCRIPT" show_notifications
            ;;
        clear_history)
            qs -c CripertoShell ipc call shell clearAllNotifications
            bash "$SCRIPT" show_notifications
            ;;
    esac
}

# Submenú: Modos de energía

show_energy() {
    export CUSTOM_ICON="bolt.svg"
    export CUSTOM_PLACEHOLDER="$(qs_t "launcher.general_menu.energy_modes")"
    export CUSTOM_LINES=5
    export CUSTOM_CLOSE_ON_EXEC=0
    export CUSTOM_ICONS_IN_ROWS=1
    export CUSTOM_LIST_CMD="bash $(printf %q "$SCRIPT") list_energy"
    export CUSTOM_EXEC_CMD="bash $(printf %q "$SCRIPT") exec_energy"
    refresh_or_run
}

list_energy() {
    local cur_prof
    cur_prof=$(qs -c CripertoShell ipc call shell getPowerProfile 2>/dev/null | tr -d '"')
    if [ -z "$cur_prof" ] || [ "$cur_prof" = "null" ]; then
        cur_prof=$(powerprofilesctl get 2>/dev/null)
    fi
    if [ -z "$cur_prof" ]; then
        cur_prof=$(qs -c CripertoShell ipc call shell getCpuGovernor 2>/dev/null | tr -d '"')
    fi

    local raw_profs
    raw_profs=$(qs -c CripertoShell ipc call shell getAvailablePowerProfiles 2>/dev/null | tr -d '[]" ' | tr ',' ' ')
    if [ -z "$raw_profs" ] || [ "$raw_profs" = "null" ]; then
        raw_profs=$(powerprofilesctl list 2>/dev/null | awk -F: '/^[ *]/ {sub(/^[ *]+/, "", $1); print $1}')
    fi
    if [ -z "$raw_profs" ]; then
        raw_profs="power-saver balanced"
    fi

    local active_suffix=" [$(qs_t "launcher.general_menu.active")]"

    for p in $raw_profs; do
        local icon name is_active=""
        case "$p" in
            power-saver|powersave)
                icon="power-saver.svg"
                name=$(qs_t "launcher.general_menu.power_save")
                [ "$cur_prof" = "power-saver" ] || [ "$cur_prof" = "powersave" ] && is_active="$active_suffix"
                ;;
            balanced|schedutil)
                icon="balance.svg"
                name=$(qs_t "launcher.general_menu.balance")
                [ "$cur_prof" = "balanced" ] || [ "$cur_prof" = "schedutil" ] && is_active="$active_suffix"
                ;;
            performance)
                icon="rocket-launch.svg"
                name=$(qs_t "launcher.general_menu.performance")
                [ "$cur_prof" = "performance" ] && is_active="$active_suffix"
                ;;
            *)
                icon="help.svg"
                # Formatear nombre: "eco_mode" o "custom-profile" -> "Eco Mode"
                name=$(echo "$p" | sed -E 's/[_-]+/ /g' | awk '{for(i=1;i<=NF;i++) $i=toupper(substr($i,1,1)) substr($i,2); print}')
                [ "$cur_prof" = "$p" ] && is_active="$active_suffix"
                ;;
        esac
        echo "${icon}|||${name}${is_active}|||${p}"
    done

    echo "chevron-left.svg|||$(qs_t "launcher.general_menu.back")|||back_main"
}

exec_energy() {
    local sel
    read -r sel
    [ -z "$sel" ] && exit 0

    case "$sel" in
        back_main)
            bash "$SCRIPT" show_main
            ;;
        *)
            qs -c CripertoShell ipc call shell setPowerProfile "$sel" 2>/dev/null \
                || qs -c CripertoShell ipc call shell setCpuGovernor "$sel" 2>/dev/null \
                || powerprofilesctl set "$sel" 2>/dev/null
            bash "$SCRIPT" show_energy
            ;;
    esac
}

# Submenú: Configuración

show_config() {
    export CUSTOM_ICON="settings.svg"
    export CUSTOM_PLACEHOLDER="$(qs_t "launcher.general_menu.configuration")"
    export CUSTOM_LINES=4
    export CUSTOM_CLOSE_ON_EXEC=0
    export CUSTOM_ICONS_IN_ROWS=1
    export CUSTOM_LIST_CMD="bash $(printf %q "$SCRIPT") list_config"
    export CUSTOM_EXEC_CMD="bash $(printf %q "$SCRIPT") exec_config"
    refresh_or_run
}

list_config() {
    echo "settings.svg|||Quickshell|||quickshell"
    echo "settings.svg|||Hyprland|||hyprland"
    echo "chevron-left.svg|||$(qs_t "launcher.general_menu.back")|||back_main"
}

exec_config() {
    local sel
    read -r sel
    [ -z "$sel" ] && exit 0

    case "$sel" in
        back_main)
            bash "$SCRIPT" show_main
            ;;
        quickshell)
            bash "$SCRIPT" show_config_quickshell
            ;;
        hyprland)
            bash "$SCRIPT" show_config_hyprland
            ;;
    esac
}

show_config_quickshell() {
    export CUSTOM_ICON="settings.svg"
    export CUSTOM_PLACEHOLDER="$(qs_t "launcher.general_menu.config_quickshell")"
    export CUSTOM_LINES=10
    export CUSTOM_CLOSE_ON_EXEC=0
    export CUSTOM_ICONS_IN_ROWS=1
    export CUSTOM_LIST_CMD="bash $(printf %q "$SCRIPT") list_config_quickshell"
    export CUSTOM_EXEC_CMD="bash $(printf %q "$SCRIPT") exec_config_quickshell"
    refresh_or_run
}

list_config_quickshell() {
    local json
    json=$(qs -c CripertoShell ipc call shell getConfigModules 2>/dev/null)
    if [ -z "$json" ] || [ "$json" = "null" ]; then
        echo "settings.svg|||$(qs_t "config.schema.title")|||hyprland"
        echo "chevron-left.svg|||$(qs_t "launcher.general_menu.back")|||back_config"
        return
    fi

    echo "$json" | jq -r '.[] | "\(.icon)|||\(.title)|||\(.id)"'

    echo "chevron-left.svg|||$(qs_t "launcher.general_menu.back")|||back_config"
}

exec_config_quickshell() {
    local sel
    read -r sel
    [ -z "$sel" ] && exit 0

    case "$sel" in
        back_config)
            bash "$SCRIPT" show_config
            ;;
        *)
            close_launcher
            qs -c CripertoShell ipc call configApp select "$sel"
            ;;
    esac
}

show_config_hyprland() {
    export CUSTOM_ICON="settings.svg"
    export CUSTOM_PLACEHOLDER="$(qs_t "launcher.general_menu.config_hyprland")"
    export CUSTOM_LINES=10
    export CUSTOM_CLOSE_ON_EXEC=0
    export CUSTOM_ICONS_IN_ROWS=1
    export CUSTOM_LIST_CMD="bash $(printf %q "$SCRIPT") list_config_hyprland"
    export CUSTOM_EXEC_CMD="bash $(printf %q "$SCRIPT") exec_config_hyprland"
    refresh_or_run
}

list_config_hyprland() {
    local hypr_dir="${XDG_CONFIG_HOME:-$HOME/.config}/hypr"
    {
        [ -d "$hypr_dir/local" ]    && find "$hypr_dir/local" -maxdepth 1 -name "*.local.lua" -printf "%f\n" 2>/dev/null | sed -E 's/\.local\.lua$/\tlocal/'
        [ -d "$hypr_dir/defaults" ] && find "$hypr_dir/defaults" -maxdepth 1 -name "*.lua" -printf "%f\n" 2>/dev/null | sed -E 's/\.lua$/\tlocal/'
        find "$hypr_dir" -maxdepth 1 -name "*.lua" ! -name "hyprland.lua" ! -name "*.local.lua" -printf "%f\n" 2>/dev/null | sed -E 's/\.lua$/\tlocal/'
        [ -f "$hypr_dir/hyprland.lua" ] && printf 'hyprland\troot_lua\n'
        [ -d "$hypr_dir/conf" ]     && find "$hypr_dir/conf" -maxdepth 1 -name "*.conf" -printf "%f\n" 2>/dev/null | sed -E 's/\.conf$/\tconf/'
        [ -d "$hypr_dir/defaults" ] && find "$hypr_dir/defaults" -maxdepth 1 -name "*.conf" -printf "%f\n" 2>/dev/null | sed -E 's/\.conf$/\tconf/'
        find "$hypr_dir" -maxdepth 1 -name "*.conf" -printf "%f\n" 2>/dev/null | sed -E 's/\.conf$/\tconf/'
    } | sort -u -t$'\t' -k1,2 | while IFS=$'\t' read -r name kind; do
        [ -z "$name" ] && continue
        case "$kind" in
            local)    echo "settings.svg|||${name}.local.lua|||lua:${name}" ;;
            root_lua) echo "settings.svg|||${name}.lua|||hyprland" ;;
            conf)     echo "settings.svg|||${name}.conf|||conf:${name}" ;;
        esac
    done
    echo "chevron-left.svg|||$(qs_t "launcher.general_menu.back")|||back_config"
}

exec_config_hyprland() {
    local sel
    read -r sel
    [ -z "$sel" ] && exit 0

    case "$sel" in
        back_config)
            bash "$SCRIPT" show_config
            ;;
        *)
            close_launcher
            local hypr_dir="${XDG_CONFIG_HOME:-$HOME/.config}/hypr"
            local cfg_target="" kind="" name="$sel"
            if [[ "$sel" == lua:* ]]; then
                kind="lua"; name="${sel#lua:}"
            elif [[ "$sel" == conf:* ]]; then
                kind="conf"; name="${sel#conf:}"
            fi

            if [ "$name" = "hyprland" ] && [ -f "$hypr_dir/hyprland.lua" ]; then
                cfg_target="$hypr_dir/hyprland.lua"
            elif [ "$kind" = "conf" ]; then
                if [ -f "$hypr_dir/${name}.conf" ]; then
                    cfg_target="$hypr_dir/${name}.conf"
                elif [ -f "$hypr_dir/conf/${name}.conf" ]; then
                    cfg_target="$hypr_dir/conf/${name}.conf"
                elif [ -f "$hypr_dir/defaults/${name}.conf" ]; then
                    cp -f "$hypr_dir/defaults/${name}.conf" "$hypr_dir/${name}.conf"
                    cfg_target="$hypr_dir/${name}.conf"
                fi
            elif [ -f "$hypr_dir/local/${name}.local.lua" ]; then
                cfg_target="$hypr_dir/local/${name}.local.lua"
            elif [ -f "$hypr_dir/defaults/${name}.lua" ]; then
                mkdir -p "$hypr_dir/local"
                case "$name" in
                    theme|input|windows)
                        printf -- "-- Overrides locales encima de defaults/%s.lua\nhl.config({\n})\n" "$name" > "$hypr_dir/local/${name}.local.lua"
                        ;;
                    env|perm|devices|gamemode)
                        printf -- "-- Overrides locales encima de defaults/%s.lua\n" "$name" > "$hypr_dir/local/${name}.local.lua"
                        ;;
                    *)
                        cp -f "$hypr_dir/defaults/${name}.lua" "$hypr_dir/local/${name}.local.lua"
                        ;;
                esac
                cfg_target="$hypr_dir/local/${name}.local.lua"
            elif [ -f "$hypr_dir/${name}.lua" ]; then
                mkdir -p "$hypr_dir/local"
                cp -f "$hypr_dir/${name}.lua" "$hypr_dir/local/${name}.local.lua"
                cfg_target="$hypr_dir/local/${name}.local.lua"
            elif [ -f "$hypr_dir/${name}.conf" ]; then
                cfg_target="$hypr_dir/${name}.conf"
            elif [ -f "$hypr_dir/conf/${name}.conf" ]; then
                cfg_target="$hypr_dir/conf/${name}.conf"
            fi
            [ -n "$cfg_target" ] && nohup setsid xdg-open "$cfg_target" &>/dev/null &
            ;;
    esac
}

# Submenú: Control de Quickshell

show_qs_control() {
    export CUSTOM_ICON="refresh.svg"
    export CUSTOM_PLACEHOLDER="$(qs_t "launcher.general_menu.qs_control")"
    export CUSTOM_LINES=6
    export CUSTOM_CLOSE_ON_EXEC=0
    export CUSTOM_ICONS_IN_ROWS=1
    export CUSTOM_LIST_CMD="bash $(printf %q "$SCRIPT") list_qs_control"
    export CUSTOM_EXEC_CMD="bash $(printf %q "$SCRIPT") exec_qs_control"
    refresh_or_run
}

list_qs_control() {
    echo "refresh.svg|||$(qs_t "launcher.general_menu.qs_soft_reload")|||soft"
    echo "refresh.svg|||$(qs_t "launcher.general_menu.qs_hard_reload")|||hard"
    echo "download.svg|||$(qs_t "launcher.general_menu.qs_update_dotfiles")|||update"
    echo "terminal.svg|||$(qs_t "launcher.general_menu.qs_view_logs")|||logs"
    echo "chevron-left.svg|||$(qs_t "launcher.general_menu.back")|||back_main"
}

exec_qs_control() {
    local sel
    read -r sel
    [ -z "$sel" ] && exit 0
    case "$sel" in
        back_main)
            bash "$SCRIPT" show_main
            ;;
        soft)
            close_launcher
            launch_in_terminal bash "$SHELL_ROOT/scripts/cli/qs-reload"
            ;;
        hard)
            close_launcher
            launch_in_terminal bash "$SHELL_ROOT/scripts/cli/qs-reload" --hard
            ;;
        update)
            close_launcher
            launch_in_terminal bash "$SHELL_ROOT/scripts/cli/criperto-update"
            ;;
        logs)
            close_launcher
            launch_in_terminal qs log
            ;;
    esac
}

# Router de comandos

ACTION="${1:-show_main}"
shift 2>/dev/null || true

_log ACTION "→ $ACTION${*:+ '$*'}"  # Loguear la acción y sus argumentos

case "$ACTION" in
    show_main|list_main|exec_main|\
    show_packages|list_packages|exec_packages|\
    show_pm_actions|list_pm_actions|exec_pm_actions|\
    show_install_search|search_packages|exec_install|\
    show_remove_list|list_installed_full|search_installed_dynamic|exec_remove|\
    show_notifications|list_notifications|exec_notifications|\
    show_energy|list_energy|exec_energy|\
    show_config|list_config|exec_config|\
    show_config_quickshell|list_config_quickshell|exec_config_quickshell|\
    show_config_hyprland|list_config_hyprland|exec_config_hyprland|\
    show_qs_control|list_qs_control|exec_qs_control)
        _log_timer_start
        if [[ "$ACTION" == exec_* || "$ACTION" == search_* || "$ACTION" == list_* ]]; then
            # Capturar stdout para loguearlo cuando sea exec (la selección)
            if [[ "$ACTION" == exec_* ]]; then
                # Leer stdin antes de pasarlo a la función
                _SEL=$(cat)
                _log EXEC "Selección recibida: '$_SEL'"
                echo "$_SEL" | "$ACTION" "$@"
            else
                # list_* y search_*: contar líneas de salida
                _OUT=$("$ACTION" "$@")
                _LINES=$(echo "$_OUT" | wc -l)
                _log_timer_end "$ACTION (${_LINES} ítems)"
                echo "$_OUT"
            fi
        else
            "$ACTION" "$@"
            _log_timer_end "$ACTION"
        fi
        ;;
    *)
        _log WARN "Acción no reconocida: $ACTION"
        echo "Acción no reconocida: $ACTION" >&2
        exit 1
        ;;
esac
