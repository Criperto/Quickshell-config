#!/bin/bash
unset QS_CONFIG_NAME
export QML_IMPORT_PATH="${HOME}/.config/quickshell:${HOME}/.config${QML_IMPORT_PATH:+:$QML_IMPORT_PATH}"

EXPLORE_PATH="${1:-$HOME}"
EXPLORE_PATH="$(cd "$EXPLORE_PATH" 2>/dev/null && pwd || echo "$HOME")"
SCRIPT="$(realpath "$0")"
SCRIPT_DIR="$(dirname "$SCRIPT")"
SHELL_ROOT="$(cd "$SCRIPT_DIR/../.." && pwd)"
source "$SHELL_ROOT/scripts/lib/i18n.sh"
XDG_DIR="${XDG_RUNTIME_DIR:-/dev/shm}"
LOCKFILE="$XDG_DIR/qs-custom-launcher.lock"

QS_LAUNCHER="$SHELL_ROOT/modules/launcher/custom-launcher.qml"
QS_HELPER="$SHELL_ROOT/bin/qs-helper"
[ -x "$QS_HELPER" ] || QS_HELPER="$(command -v qs-helper 2>/dev/null || true)"
OPEN_FOLDER_LABEL="$(qs_t "launcher.file_explorer.open_folder")"

export CUSTOM_ICON="folder.svg"
export CUSTOM_PLACEHOLDER="  $EXPLORE_PATH"
export CUSTOM_LINES=12
export CUSTOM_TOKENIZE=1
export CUSTOM_MESG="$(qs_t "launcher.file_explorer.navigation_hint")"
export CUSTOM_ICONS_IN_ROWS=1
export CUSTOM_CLOSE_ON_EXEC=0

export CUSTOM_LIST_CMD="ls -1ap $(printf %q "$EXPLORE_PATH") 2>/dev/null | awk -v open_lbl=$(printf %q "$OPEN_FOLDER_LABEL") -v explore_path=$(printf %q "$EXPLORE_PATH") '
BEGIN {
    if (explore_path != \"/\") {
        print \"folder.svg|||\" open_lbl \"|||\" open_lbl
        print \"folder.svg|||..|||..\"
    }
}
{
    if (\$0 == \"./\" || \$0 == \"../\" || \$0 == \"\") next;
    if (\$0 ~ /\\/$/) {
        print \"folder.svg|||\" \$0 \"|||\" \$0
    } else {
        lower = tolower(\$0)
        icon = \"draft.svg\"
        if (lower ~ /\\.(txt|md|doc|docx|odt|rtf|org|log|tex|epub|pages)\$/) {
            icon = \"docs.svg\"
        } else if (lower ~ /\\.pdf\$/) {
            icon = \"pdf.svg\"
        } else if (lower ~ /\\.(png|jpg|jpeg|webp|gif|svg|bmp|tiff|ico|heic|heif|psd|ai)\$/) {
            icon = \"image.svg\"
        } else if (lower ~ /\\.(mp4|mkv|webm|avi|mov|flv|wmv|m4v|mpg|mpeg|3gp)\$/) {
            icon = \"movie.svg\"
        } else if (lower ~ /\\.(mp3|flac|wav|ogg|m4a|wma|aac|opus|mid|midi)\$/) {
            icon = \"library-music.svg\"
        } else if (lower ~ /\\.(xls|xlsx|ods|csv|tsv)\$/) {
            icon = \"table.svg\"
        } else if (lower ~ /\\.(ppt|pptx|odp|key)\$/) {
            icon = \"slideshow.svg\"
        } else if (lower ~ /\\.(zip|tar|gz|xz|bz2|7z|rar|tgz|tbz2|zst|lzma)\$/) {
            icon = \"folder-zip.svg\"
        } else if (lower ~ /\\.(py|sh|js|ts|json|html|css|c|cpp|h|hpp|rs|go|java|kt|php|rb|pl|lua|sql|yaml|yml|qml|xml|bash|zsh|fish|toml|ini|cfg|conf|dart|swift|scala|clj|hs|ex|erl)\$/ || lower == \"makefile\") {
            icon = \"code.svg\"
        }
        print icon \"|||\" \$0 \"|||\" \$0
    }
}'"

export CUSTOM_EXEC_CMD="sel=\$(cat)
[ -z \"\$sel\" ] && exit 0
case \"\$sel\" in
    ..)
        nohup setsid bash $(printf %q "$SCRIPT") $(printf %q "$(dirname "$EXPLORE_PATH")") &>/dev/null &
        ;;
    $(printf %q "$OPEN_FOLDER_LABEL"))
        if [ -n $(printf %q "$QS_HELPER") ] && [ -x $(printf %q "$QS_HELPER") ]; then
            $(printf %q "$QS_HELPER") custom-launcher --close
        else
            rm -f $(printf %q "$LOCKFILE")
        fi
        xdg-open $(printf %q "$EXPLORE_PATH") 2>/dev/null &
        ;;
    */)
        nohup setsid bash $(printf %q "$SCRIPT") $(printf %q "$EXPLORE_PATH")/\${sel%%/} &>/dev/null &
        ;;
    *)
        if [ -n $(printf %q "$QS_HELPER") ] && [ -x $(printf %q "$QS_HELPER") ]; then
            $(printf %q "$QS_HELPER") custom-launcher --close
        else
            rm -f $(printf %q "$LOCKFILE")
        fi
        xdg-open $(printf %q "$EXPLORE_PATH")/\$sel 2>/dev/null &
        ;;
esac"

if [ -n "$QS_HELPER" ] && [ -x "$QS_HELPER" ]; then
    exec "$QS_HELPER" custom-launcher
fi

# Fallback si qs-helper no está disponible
if qs ipc -p "$QS_LAUNCHER" show &>/dev/null; then
    JSON_DATA=$(jq -nc 'env | with_entries(select(.key | startswith("CUSTOM_")))')
    qs ipc -p "$QS_LAUNCHER" call custom-launcher refresh "$JSON_DATA"
    exit 0
fi

exec qs -p "$QS_LAUNCHER"
