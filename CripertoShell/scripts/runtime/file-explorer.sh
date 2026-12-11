#!/bin/bash
unset QS_CONFIG_NAME
export QML_IMPORT_PATH="${HOME}/.config/quickshell:${HOME}/.config${QML_IMPORT_PATH:+:$QML_IMPORT_PATH}"

SCRIPT="$(realpath "$0")"
SCRIPT_DIR="$(dirname "$SCRIPT")"
SHELL_ROOT="$(cd "$SCRIPT_DIR/../.." && pwd)"
XDG_DIR="${XDG_RUNTIME_DIR:-/dev/shm}"
LOCKFILE="$XDG_DIR/qs-custom-launcher.lock"

QS_LAUNCHER="$SHELL_ROOT/modules/launcher/custom-launcher.qml"
QS_HELPER="$SHELL_ROOT/bin/qs-helper"
[ -x "$QS_HELPER" ] || QS_HELPER="$(command -v qs-helper 2>/dev/null || true)"

sh_quote() {
    local q="'\\''"
    printf "'%s'" "${1//\'/$q}"
}

join_path() {
    local base="$1"
    local name="$2"
    if [ "$base" = "/" ]; then
        printf '/%s\n' "$name"
    else
        printf '%s/%s\n' "${base%/}" "$name"
    fi
}

normalize_dir() {
    local raw="${1:-$HOME}"
    [ -n "$raw" ] || raw="$HOME"
    if [ -d "$raw" ]; then
        cd "$raw" 2>/dev/null && pwd && return 0
    fi
    cd "$HOME" 2>/dev/null && pwd && return 0
    printf '/\n'
}

close_launcher() {
    if [ -n "$QS_HELPER" ] && [ -x "$QS_HELPER" ]; then
        "$QS_HELPER" custom-launcher --close >/dev/null 2>&1 || true
    else
        qs -c CripertoShell ipc call customLauncher close >/dev/null 2>&1 || true
        rm -f "$LOCKFILE"
    fi
}

is_open_folder_sel() {
    local explore_path="$1"
    local sel="$2"
    case "$sel" in
        ".")
            return 0
            ;;
        "open_folder")
            [ ! -e "$(join_path "$explore_path" "$sel")" ] && return 0
            return 1
            ;;
    esac
    if [ ! -e "$(join_path "$explore_path" "$sel")" ]; then
        if [ -z "${_OPEN_FOLDER_LABEL_CACHED+x}" ]; then
            # shellcheck source=../lib/i18n.sh
            source "$SHELL_ROOT/scripts/lib/i18n.sh"
            _OPEN_FOLDER_LABEL_CACHED="$(qs_t "launcher.file_explorer.open_folder")"
        fi
        [ "$sel" = "$_OPEN_FOLDER_LABEL_CACHED" ] && return 0
    fi
    return 1
}

resolve_target_path() {
    local explore_path="$1"
    local sel="$2"
    if is_open_folder_sel "$explore_path" "$sel"; then
        printf '%s\n' "$explore_path"
        return 0
    fi
    case "$sel" in
        "..")
            dirname "$explore_path"
            ;;
        */)
            join_path "$explore_path" "${sel%/}"
            ;;
        *)
            join_path "$explore_path" "$sel"
            ;;
    esac
}

format_metadata_preview() {
    local desc="$1"
    local stat_line="$2"
    LC_ALL=C awk -v desc="$desc" -v stat_line="$stat_line" '
        function human_size(sz) {
            if (sz < 1024) return sprintf("%d B", sz)
            if (sz < 1048576) return sprintf("%.1f KB", sz / 1024.0)
            if (sz < 1073741824) return sprintf("%.1f MB", sz / 1048576.0)
            if (sz < 1099511627776) return sprintf("%.1f GB", sz / 1073741824.0)
            return sprintf("%.1f TB", sz / 1099511627776.0)
        }
        BEGIN {
            meta = ""
            if (stat_line != "") {
                p = index(stat_line, "\t")
                if (p > 0) {
                    sz = substr(stat_line, 1, p - 1) + 0
                    mtime = substr(stat_line, p + 1)
                    if (length(mtime) >= 16) mtime = substr(mtime, 1, 16)
                    meta = human_size(sz)
                    if (mtime != "") meta = meta " · " mtime
                }
            }
            if (desc != "" && meta != "") {
                printf "%s\n\n%s\n", desc, meta
            } else if (desc != "") {
                printf "%s\n", desc
            } else if (meta != "") {
                printf "%s\n", meta
            }
        }
    '
}

preview_dir() {
    local dir="$1"
    [ -d "$dir" ] || return 0
    if [ ! -r "$dir" ]; then
        local desc stat_line
        desc="$(file -bL -- "$dir" 2>/dev/null || true)"
        stat_line="$(LC_ALL=C stat -Lc $'%s\t%y' -- "$dir" 2>/dev/null || true)"
        format_metadata_preview "$desc" "$stat_line"
        return 0
    fi
    ls -1ap -- "${dir%/}/" 2>/dev/null | LC_ALL=C awk '
        $0 == "./" || $0 == "../" || $0 == "" { next }
        {
            items[++n] = $0
            if (n >= 25) exit
        }
        END {
            if (n == 1 && tolower(items[1]) ~ /\.(png|jpe?g|webp|gif|svg)$/) {
                print "- " items[1]
            } else {
                for (i = 1; i <= n; i++) print items[i]
            }
        }
    '
}

cmd_list() {
    local raw_path="${1:-$HOME}"
    local explore_path
    [ -d "$raw_path" ] || return 1
    explore_path="$(cd "$raw_path" 2>/dev/null && pwd)" || return 1

    # shellcheck source=../lib/i18n.sh
    source "$SHELL_ROOT/scripts/lib/i18n.sh"
    local open_lbl
    open_lbl="$(qs_t "launcher.file_explorer.open_folder")"

    find "${explore_path%/}/" -mindepth 1 -maxdepth 1 -printf '%y\t%Y\t%s\t%f\0' 2>/dev/null \
    | LC_ALL=C awk -v RS='\0' -v open_lbl="$open_lbl" -v explore_path="$explore_path" '
        BEGIN {
            for (i = 1; i < 32; i++) {
                ctrl[sprintf("%c", i)] = sprintf("\\u%04x", i)
            }
            ctrl["\b"] = "\\b"
            ctrl["\f"] = "\\f"
            ctrl["\n"] = "\\n"
            ctrl["\r"] = "\\r"
            ctrl["\t"] = "\\t"

            emit_row("folder.svg", open_lbl, "", ".")
            if (explore_path != "/") {
                emit_row("folder.svg", "..", "", "..")
            }
        }
        function json_escape(s,    out, i, n, ch) {
            gsub(/\\/, "\\\\", s)
            gsub(/"/, "\\\"", s)
            if (s ~ /[\001-\037]/) {
                out = ""
                n = length(s)
                for (i = 1; i <= n; i++) {
                    ch = substr(s, i, 1)
                    out = out ((ch in ctrl) ? ctrl[ch] : ch)
                }
                return out
            }
            return s
        }
        function human_size(sz) {
            if (sz < 1024) return sprintf("%d B", sz)
            if (sz < 1048576) return sprintf("%.1f KB", sz / 1024.0)
            if (sz < 1073741824) return sprintf("%.1f MB", sz / 1048576.0)
            if (sz < 1099511627776) return sprintf("%.1f GB", sz / 1073741824.0)
            return sprintf("%.1f TB", sz / 1099511627776.0)
        }
        function file_icon(name, y, Y,    lower) {
            if (y == "l" && Y == "N") return "link.svg"
            lower = tolower(name)
            if (lower ~ /\.(txt|md|doc|docx|odt|rtf|org|log|tex|epub|pages)$/) return "docs.svg"
            if (lower ~ /\.pdf$/) return "pdf.svg"
            if (lower ~ /\.(png|jpg|jpeg|webp|gif|svg|bmp|tiff|ico|heic|heif|psd|ai)$/) return "image.svg"
            if (lower ~ /\.(mp4|mkv|webm|avi|mov|flv|wmv|m4v|mpg|mpeg|3gp)$/) return "movie.svg"
            if (lower ~ /\.(mp3|flac|wav|ogg|m4a|wma|aac|opus|mid|midi)$/) return "library-music.svg"
            if (lower ~ /\.(xls|xlsx|ods|csv|tsv)$/) return "table.svg"
            if (lower ~ /\.(ppt|pptx|odp|key)$/) return "slideshow.svg"
            if (lower ~ /\.(zip|tar|gz|xz|bz2|7z|rar|tgz|tbz2|zst|lzma)$/) return "folder-zip.svg"
            if (lower ~ /\.(py|sh|js|mjs|cjs|ts|tsx|jsx|json|html|css|c|cpp|h|hpp|rs|go|java|kt|php|rb|pl|lua|sql|yaml|yml|qml|xml|bash|zsh|fish|toml|ini|cfg|conf|dart|swift|scala|clj|hs|ex|erl|nix|vue|svelte)$/ || lower == "makefile" || lower == "dockerfile" || lower == "cmakelists.txt") return "code.svg"
            return "draft.svg"
        }
        function emit_row(icon, display, badge, value) {
            printf "{\"icon\":\"%s\",\"display\":\"%s\",\"badge\":\"%s\",\"value\":\"%s\"}\n",
                json_escape(icon), json_escape(display), json_escape(badge), json_escape(value)
        }
        {
            if ($0 == "") next
            p1 = index($0, "\t"); if (p1 == 0) next
            y = substr($0, 1, p1 - 1)
            rest = substr($0, p1 + 1)
            p2 = index(rest, "\t"); if (p2 == 0) next
            Y = substr(rest, 1, p2 - 1)
            rest = substr(rest, p2 + 1)
            p3 = index(rest, "\t"); if (p3 == 0) next
            sz = substr(rest, 1, p3 - 1) + 0
            name = substr(rest, p3 + 1)
            if (name == "" || name == "." || name == "..") next

            is_hidden = (substr(name, 1, 1) == ".") ? "1" : "0"
            key = is_hidden "\001" tolower(name) "\001" name

            if (Y == "d") {
                dir_key[key] = 1
                dir_icon[key] = "folder.svg"
                dir_disp[key] = name "/"
                dir_badge[key] = "DIR"
                dir_val[key] = name "/"
            } else {
                file_key[key] = 1
                file_icon_map[key] = file_icon(name, y, Y)
                file_disp[key] = name
                if (y == "l") {
                    file_badge[key] = "LINK"
                } else if (Y == "f") {
                    file_badge[key] = human_size(sz)
                } else {
                    file_badge[key] = ""
                }
                file_val[key] = name
            }
        }
        END {
            PROCINFO["sorted_in"] = "@ind_str_asc"
            for (k in dir_key) {
                emit_row(dir_icon[k], dir_disp[k], dir_badge[k], dir_val[k])
            }
            for (k in file_key) {
                emit_row(file_icon_map[k], file_disp[k], file_badge[k], file_val[k])
            }
        }
    '
}

cmd_exec() {
    local explore_path sel target
    explore_path="$(normalize_dir "${1:-$HOME}")"
    if [ $# -ge 2 ]; then
        sel="$2"
    else
        IFS= read -r sel || true
    fi
    [ -z "$sel" ] && exit 0

    if is_open_folder_sel "$explore_path" "$sel"; then
        close_launcher
        nohup setsid xdg-open "$explore_path" </dev/null >/dev/null 2>&1 &
        return 0
    fi

    case "$sel" in
        "..")
            exec bash "$SCRIPT" "$(dirname "$explore_path")" </dev/null
            ;;
        */)
            target="$(join_path "$explore_path" "${sel%/}")"
            exec bash "$SCRIPT" "$target" </dev/null
            ;;
        *)
            target="$(join_path "$explore_path" "$sel")"
            if [ -d "$target" ]; then
                exec bash "$SCRIPT" "$target" </dev/null
            fi
            close_launcher
            nohup setsid xdg-open "$target" </dev/null >/dev/null 2>&1 &
            ;;
    esac
}

cmd_copy_path() {
    local explore_path sel target
    explore_path="$(normalize_dir "${1:-$HOME}")"
    if [ $# -ge 2 ]; then
        sel="$2"
    else
        IFS= read -r sel || true
    fi
    [ -z "$sel" ] && exit 0

    target="$(resolve_target_path "$explore_path" "$sel")"
    if [ -n "$target" ] && command -v wl-copy >/dev/null 2>&1; then
        wl-copy -- "$target" </dev/null >/dev/null 2>&1 || true
    fi
    close_launcher
}

cmd_open_fm() {
    local explore_path sel target fm_dir
    explore_path="$(normalize_dir "${1:-$HOME}")"
    if [ $# -ge 2 ]; then
        sel="$2"
    else
        IFS= read -r sel || true
    fi
    [ -z "$sel" ] && exit 0

    target="$(resolve_target_path "$explore_path" "$sel")"
    if is_open_folder_sel "$explore_path" "$sel"; then
        fm_dir="$explore_path"
    elif [ "$sel" = ".." ]; then
        fm_dir="$(dirname "$explore_path")"
    elif [[ "$sel" == */ ]] || [ -d "$target" ]; then
        fm_dir="$target"
    else
        fm_dir="$(dirname "$target")"
    fi

    close_launcher
    [ -n "$fm_dir" ] && nohup setsid xdg-open "$fm_dir" </dev/null >/dev/null 2>&1 &
}

cmd_preview() {
    local raw_path="${1:-$HOME}"
    local explore_path sel full_path lower_name mime_full mime_type charset desc stat_line
    [ -d "$raw_path" ] || return 0
    explore_path="$(cd "$raw_path" 2>/dev/null && pwd)" || return 0

    if [ $# -ge 2 ]; then
        sel="$2"
    else
        IFS= read -r sel || true
    fi
    [ -z "$sel" ] && return 0

    if is_open_folder_sel "$explore_path" "$sel"; then
        preview_dir "$explore_path"
        return 0
    fi

    case "$sel" in
        "..")
            [ "$explore_path" != "/" ] && preview_dir "$(dirname "$explore_path")"
            return 0
            ;;
        */)
            full_path="$(join_path "$explore_path" "${sel%/}")"
            preview_dir "$full_path"
            return 0
            ;;
    esac

    full_path="$(join_path "$explore_path" "$sel")"

    if [ -L "$full_path" ] && [ ! -e "$full_path" ]; then
        desc="$(file -b -- "$full_path" 2>/dev/null || true)"
        stat_line="$(LC_ALL=C stat -c $'%s\t%y' -- "$full_path" 2>/dev/null || true)"
        format_metadata_preview "$desc" "$stat_line"
        return 0
    fi

    [ -e "$full_path" ] || return 0

    if [ -d "$full_path" ]; then
        preview_dir "$full_path"
        return 0
    fi

    lower_name="${sel##*/}"
    lower_name="${lower_name,,}"
    if [[ "$lower_name" =~ \.(png|jpe?g|webp|gif|svg|bmp|ico)$ ]]; then
        if [ -f "$full_path" ] && [ -r "$full_path" ] && [ -s "$full_path" ]; then
            printf 'image:%s\n' "$full_path"
            return 0
        fi
    fi

    mime_full="$(file -bL --mime -- "$full_path" 2>/dev/null || true)"
    mime_type="${mime_full%%;*}"
    mime_type="${mime_type//[[:space:]]/}"
    charset=""
    if [[ "$mime_full" == *"charset="* ]]; then
        charset="${mime_full##*charset=}"
        charset="${charset//[[:space:]]/}"
    fi

    case "$mime_type" in
        image/png|image/jpeg|image/webp|image/gif|image/svg+xml|image/bmp|image/x-icon|image/vnd.microsoft.icon)
            if [ -f "$full_path" ] && [ -r "$full_path" ] && [ -s "$full_path" ]; then
                printf 'image:%s\n' "$full_path"
                return 0
            fi
            ;;
    esac

    if [ -r "$full_path" ] && [ -s "$full_path" ] && [ "$charset" != "binary" ]; then
        case "$mime_type" in
            text/*|application/json|application/javascript|application/x-javascript|application/ecmascript|application/xml|application/xhtml+xml|application/x-shellscript|application/x-sh|application/x-awk|application/x-perl|application/x-python|application/x-ruby|application/toml|application/yaml|application/x-yaml|application/sql|application/x-wine-extension-ini|application/csv|application/x-desktop)
                head -c 4096 -- "$full_path" 2>/dev/null | head -n 30 | tr -d '\000\r'
                return 0
                ;;
        esac
    fi

    desc="$(file -bL -- "$full_path" 2>/dev/null || true)"
    stat_line="$(LC_ALL=C stat -Lc $'%s\t%y' -- "$full_path" 2>/dev/null || true)"
    format_metadata_preview "$desc" "$stat_line"
}

cmd_open() {
    local explore_path q_script q_path
    local open_hint back_hint copy_path_hint open_fm_hint
    explore_path="$(normalize_dir "${1:-$HOME}")"

    # shellcheck source=../lib/i18n.sh
    source "$SHELL_ROOT/scripts/lib/i18n.sh"
    open_hint="$(qs_t "launcher.file_explorer.open_hint")"
    copy_path_hint="$(qs_t "launcher.file_explorer.copy_path_hint")"
    open_fm_hint="$(qs_t "launcher.file_explorer.open_fm_hint")"

    q_script="$(sh_quote "$SCRIPT")"
    q_path="$(sh_quote "$explore_path")"

    export CUSTOM_ICON="folder.svg"
    export CUSTOM_PLACEHOLDER="$explore_path"
    export CUSTOM_LINES=12
    export CUSTOM_TOKENIZE=1
    export CUSTOM_MESG=""
    export CUSTOM_ICONS_IN_ROWS=1
    export CUSTOM_JSON_ROWS=1
    export CUSTOM_CLOSE_ON_EXEC=0
    export CUSTOM_CWD="$explore_path"

    export CUSTOM_LIST_CMD="bash $q_script list $q_path"
    export CUSTOM_EXEC_CMD="bash $q_script exec $q_path"

    export CUSTOM_PREVIEW_CMD="bash $q_script preview $q_path \"\$1\""
    export CUSTOM_PREVIEW_POS="right"
    export CUSTOM_PREVIEW_WIDTH=340
    export CUSTOM_PREVIEW_HEIGHT=260
    export CUSTOM_PREVIEW_DEBOUNCE_MS=90
    export CUSTOM_PREVIEW_MODE="auto"

    export CUSTOM_KEY_CUSTOM_1="bash $q_script copy-path $q_path"
    export CUSTOM_KEY_CUSTOM_2="bash $q_script open-fm $q_path"

    if [ "$explore_path" != "/" ]; then
        back_hint="$(qs_t "launcher.file_explorer.back_hint")"
        export CUSTOM_BACK_CMD="bash $q_script $(sh_quote "$(dirname "$explore_path")")"
        export CUSTOM_HINTS="$(jq -cn \
            --arg open "$open_hint" \
            --arg back "$back_hint" \
            --arg copy "$copy_path_hint" \
            --arg fm "$open_fm_hint" \
            '[
                {key: "Enter", label: $open, actionId: "select"},
                {key: "Alt+←", label: $back, actionId: "back"},
                {key: "Ctrl+1", label: $copy, actionId: "custom_1"},
                {key: "Ctrl+2", label: $fm, actionId: "custom_2"}
            ]')"
    else
        export CUSTOM_BACK_CMD=""
        export CUSTOM_HINTS="$(jq -cn \
            --arg open "$open_hint" \
            --arg copy "$copy_path_hint" \
            --arg fm "$open_fm_hint" \
            '[
                {key: "Enter", label: $open, actionId: "select"},
                {key: "Ctrl+1", label: $copy, actionId: "custom_1"},
                {key: "Ctrl+2", label: $fm, actionId: "custom_2"}
            ]')"
    fi

    if [ -n "$QS_HELPER" ] && [ -x "$QS_HELPER" ]; then
        exec "$QS_HELPER" custom-launcher </dev/null
    fi

    # Fallback si qs-helper no está disponible
    if qs ipc -p "$QS_LAUNCHER" show &>/dev/null; then
        JSON_DATA=$(jq -nc 'env | with_entries(select(.key | startswith("CUSTOM_")))')
        qs ipc -p "$QS_LAUNCHER" call custom-launcher refresh "$JSON_DATA" </dev/null
        exit 0
    fi

    exec qs -p "$QS_LAUNCHER" </dev/null
}

if [ "${1:-}" = "--action" ]; then
    shift
    action="${1:-}"
    [ $# -gt 0 ] && shift
    case "$action" in
        list)      cmd_list "${1:-$HOME}" ;;
        exec)      cmd_exec "${1:-$HOME}" "${@:2}" ;;
        preview)   cmd_preview "${1:-$HOME}" "${@:2}" ;;
        copy-path) cmd_copy_path "${1:-$HOME}" "${@:2}" ;;
        open-fm)   cmd_open_fm "${1:-$HOME}" "${@:2}" ;;
        open|"")   cmd_open "${1:-$HOME}" ;;
        *)
            printf 'Unknown action: %s\n' "$action" >&2
            exit 1
            ;;
    esac
    exit $?
fi

case "${1:-}" in
    list|exec|preview|copy-path|open-fm)
        if [ $# -ge 2 ] || [ ! -d "$1" ]; then
            action="$1"
            shift
            case "$action" in
                list)      cmd_list "${1:-$PWD}" ;;
                exec)      cmd_exec "${1:-$PWD}" "${@:2}" ;;
                preview)   cmd_preview "${1:-$PWD}" "${@:2}" ;;
                copy-path) cmd_copy_path "${1:-$PWD}" "${@:2}" ;;
                open-fm)   cmd_open_fm "${1:-$PWD}" "${@:2}" ;;
            esac
            exit $?
        fi
        ;;
esac

cmd_open "${1:-$HOME}"
