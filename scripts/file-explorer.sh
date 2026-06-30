#!/bin/bash
EXPLORE_PATH="${1:-$HOME}"
EXPLORE_PATH="$(cd "$EXPLORE_PATH" 2>/dev/null && pwd || echo "$HOME")"
SCRIPT="$(realpath "$0")"
source "$(dirname "$SCRIPT")/i18n.sh"
XDG_DIR="${XDG_RUNTIME_DIR:-/dev/shm}"
LOCKFILE="$XDG_DIR/qs-custom-launcher.lock"

QS_LAUNCHER="$(dirname "$(dirname "$SCRIPT")")/launcher/custom-launcher.qml"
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
        print \"draft.svg|||\" \$0 \"|||\" \$0
    }
}'"

export CUSTOM_EXEC_CMD="sel=\$(cat)
[ -z \"\$sel\" ] && exit 0
case \"\$sel\" in
    ..)
        nohup setsid bash $(printf %q "$SCRIPT") $(printf %q "$(dirname "$EXPLORE_PATH")") &>/dev/null &
        ;;
    $(printf %q "$OPEN_FOLDER_LABEL"))
        rm -f $(printf %q "$LOCKFILE")
        xdg-open $(printf %q "$EXPLORE_PATH") 2>/dev/null &
        ;;
    */)
        nohup setsid bash $(printf %q "$SCRIPT") $(printf %q "$EXPLORE_PATH")/\${sel%%/} &>/dev/null &
        ;;
    *)
        rm -f $(printf %q "$LOCKFILE")
        xdg-open $(printf %q "$EXPLORE_PATH")/\$sel 2>/dev/null &
        ;;
esac"

# Si ya hay un launcher de quickshell activo, actualizamos su contenido por IPC
if qs ipc -p "$QS_LAUNCHER" show &>/dev/null; then
    JSON_DATA=$(python3 -c '
import json, os
custom_env = {k: v for k, v in os.environ.items() if k.startswith("CUSTOM_")}
print(json.dumps(custom_env))
')
    qs ipc -p "$QS_LAUNCHER" call custom-launcher refresh "$JSON_DATA"
    exit 0
fi

exec qs -p "$QS_LAUNCHER"
