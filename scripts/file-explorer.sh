#!/bin/bash
EXPLORE_PATH="${1:-$HOME}"
EXPLORE_PATH="$(cd "$EXPLORE_PATH" 2>/dev/null && pwd || echo "$HOME")"
SCRIPT="$(realpath "$0")"
source "$(dirname "$SCRIPT")/i18n.sh"
XDG_DIR="${XDG_RUNTIME_DIR:-/dev/shm}"
LOCKFILE="$XDG_DIR/qs-custom-launcher.lock"

QS_LAUNCHER="$(dirname "$(dirname "$SCRIPT")")/launcher/custom-launcher.qml"
OPEN_FOLDER_LABEL="$(qs_t "launcher.file_explorer.open_folder")"

TMPLIST=$(mktemp "$XDG_DIR/qs-list-XXXXXX.sh")
cat > "$TMPLIST" << ENDSCRIPT
#!/bin/sh
[ $(printf %q "$EXPLORE_PATH") != / ] && printf '%s\n' $(printf %q "$OPEN_FOLDER_LABEL")
ls -1ap $(printf %q "$EXPLORE_PATH") | tail -n +2 2>/dev/null
ENDSCRIPT
chmod +x "$TMPLIST"

TMPEXEC=$(mktemp "$XDG_DIR/qs-exec-XXXXXX.sh")
cat > "$TMPEXEC" << ENDSCRIPT
#!/bin/sh
sel=\$(cat)
[ -z "\$sel" ] && exit 0
rm -f $(printf %q "$TMPLIST")
case "\$sel" in
    ..)
        rm -f $(printf %q "$LOCKFILE")
        nohup setsid bash $(printf %q "$SCRIPT") $(printf %q "$(dirname "$EXPLORE_PATH")") &>/dev/null &
        ;;
    $(printf %q "$OPEN_FOLDER_LABEL"))
        rm -f $(printf %q "$LOCKFILE")
        xdg-open $(printf %q "$EXPLORE_PATH") 2>/dev/null &
        ;;
    */)
        rm -f $(printf %q "$LOCKFILE")
        nohup setsid bash $(printf %q "$SCRIPT") $(printf %q "$EXPLORE_PATH")"/\${sel%%/}" &>/dev/null &
        ;;
    *)
        xdg-open $(printf %q "$EXPLORE_PATH")/"\$sel" 2>/dev/null &
        ;;
esac
ENDSCRIPT
chmod +x "$TMPEXEC"

export CUSTOM_ICON="folder.svg"
export CUSTOM_PLACEHOLDER="  $EXPLORE_PATH"
export CUSTOM_LIST_CMD="$TMPLIST"
export CUSTOM_LINES=12
export CUSTOM_TOKENIZE=1
export CUSTOM_MESG="$(qs_t "launcher.file_explorer.navigation_hint")"

# Para navegar usamos nohup + setsid + & para desanclar el nuevo qs
# del árbol de procesos del viejo qs antes de que este muera:
#   - rm -f lockfile: el nuevo qs no encuentra el lock y arranca
#   - nohup:          ignora SIGHUP si el padre muere
#   - setsid:         nueva sesión, no recibe señales del proceso group viejo
#   - &>/dev/null &:  completamente en background
export CUSTOM_EXEC_CMD="$TMPEXEC"

cleanup() {
    rm -f "$TMPLIST" "$TMPEXEC"
}
trap cleanup EXIT INT TERM

qs -p "$QS_LAUNCHER"
