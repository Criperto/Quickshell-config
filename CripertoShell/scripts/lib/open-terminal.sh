#!/usr/bin/env bash
# open-terminal.sh — Resuelve y ejecuta comandos en el emulador de terminal preferido.
# Uso directo: open-terminal.sh [--wait] <cmd> [args...]
# Uso sourced: source open-terminal.sh && open_terminal_cmd [--wait] <cmd> [args...]

_open_terminal_read_conf() {
    local conf="${XDG_CONFIG_HOME:-$HOME/.config}/cripertoshell/hyprland.conf"
    [[ -r "$conf" ]] || return 1

    local val
    val=$(awk '
        /^[[:space:]]*#/ { next }
        /^[[:space:]]*terminal[[:space:]]*=/ {
            line = substr($0, index($0, "=") + 1)
            sub(/[[:space:]]+#.*$/, "", line)
            gsub(/^[[:space:]]+|[[:space:]]+$/, "", line)
            if ((line ~ /^".*"$/) || (line ~ /^'\''.*'\''$/)) {
                line = substr(line, 2, length(line) - 2)
            }
            last = line
        }
        END { if (last != "") print last }
    ' "$conf" 2>/dev/null)

    [[ -n "$val" && "$val" != "auto" && "$val" != "default" ]] || return 1
    printf '%s\n' "$val"
}

open_terminal_resolve() {
    local cfg_term=""
    cfg_term="$(_open_terminal_read_conf 2>/dev/null || true)"
    if [[ -n "$cfg_term" ]] && command -v "$cfg_term" >/dev/null 2>&1; then
        printf '%s\n' "$cfg_term"
        return 0
    fi

    if [[ -n "${TERMINAL:-}" ]] && command -v "$TERMINAL" >/dev/null 2>&1; then
        printf '%s\n' "$TERMINAL"
        return 0
    fi

    if command -v xdg-terminal-exec >/dev/null 2>&1; then
        printf '%s\n' "xdg-terminal-exec"
        return 0
    fi

    local candidate
    for candidate in kitty ghostty alacritty foot wezterm konsole gnome-terminal xterm; do
        if command -v "$candidate" >/dev/null 2>&1; then
            printf '%s\n' "$candidate"
            return 0
        fi
    done

    return 1
}

open_terminal_cmd() {
    local wait_mode=0
    if [[ "${1:-}" == "--wait" ]]; then
        wait_mode=1
        shift
    fi
    if [[ "${1:-}" == "--" ]]; then
        shift
    fi

    local term=""
    if ! term="$(open_terminal_resolve)"; then
        printf 'open-terminal.sh: no terminal emulator found in PATH (tried cripertoshell/hyprland.conf, $TERMINAL, xdg-terminal-exec, kitty, ghostty, alacritty, foot, wezterm, konsole, gnome-terminal, xterm).\n' >&2
        return 127
    fi

    local -a cmd_arr=("$term")
    if [[ $# -gt 0 ]]; then
        local term_base
        term_base="$(basename -- "$term")"
        case "$term_base" in
            xdg-terminal-exec)
                cmd_arr+=("$@")
                ;;
            kitty|foot|gnome-terminal)
                cmd_arr+=(-- "$@")
                ;;
            wezterm|wezterm-gui)
                cmd_arr+=(start -- "$@")
                ;;
            ghostty|alacritty|konsole|xterm)
                cmd_arr+=(-e "$@")
                ;;
            *)
                cmd_arr+=(-e "$@")
                ;;
        esac
    fi

    if [[ "$wait_mode" -eq 1 ]]; then
        "${cmd_arr[@]}"
        return $?
    fi

    if command -v setsid >/dev/null 2>&1; then
        nohup setsid "${cmd_arr[@]}" </dev/null >/dev/null 2>&1 &
    else
        nohup "${cmd_arr[@]}" </dev/null >/dev/null 2>&1 &
    fi
    return 0
}

if [[ "${BASH_SOURCE[0]}" == "${0}" ]]; then
    open_terminal_cmd "$@"
    exit $?
fi
