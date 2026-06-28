-- Módulo de programas — importar con: local prog = require("programs")
local M = {}

-- =============================================================================
-- 1. SETUP / SCRIPTS / QUICKSHELL (Componentes del entorno)
-- =============================================================================
M.qsreload            = "qs-reload"
M.overview            = "qs ipc call overview toggle"
M.menu                = "qs ipc call panel launcher"
M.clipboard           = "qs ipc call panel clipboard"
M.mixer               = "qs ipc call mixer open"
M.configApp           = "qs ipc call configApp toggle"
M.gameoverlay         = "qs ipc call gameOverlay toggle"
M.wallpaper           = "qs -p ~/.config/quickshell/wallpaper_selector/wallpaper-picker.qml"
M.emojiPicker         = "qs -p ~/.config/quickshell/emoji_picker/emoji-picker.qml"
M.wlogout             = "qs -p ~/.config/quickshell/wlogout/shell.qml"
M.anime               = "env QT_FORCE_HTTP1_1=1 qs -p ~/.config/quickshell/anime/shell.qml"

-- Scripts personalizados
M.screenshot          = "~/.config/hypr/scripts/screenshot.sh"
M.screenshotcut       = "~/.config/hypr/scripts/slurp-custom.sh"
M.screenrecord        = "~/.config/hypr/scripts/record-toggle.sh"
M.screenrecord_region = "~/.config/hypr/scripts/record-toggle.sh --region"
M.quickFileManager    = "~/.config/quickshell/scripts/file-explorer.sh"
M.lock                = "loginctl lock-session"

-- Lanzadores y editores avanzados
M.config              = [[CUSTOM_ICON="settings.svg" CUSTOM_LIST_CMD="find $HOME/.config/hypr/ -maxdepth 1 \( -name '*.lua' -o -name '*.conf' \) -printf '%f\n' | sed -E 's/\.(lua|conf)$//'" CUSTOM_EXEC_CMD="xargs -I{} sh -c 'test -f \"$HOME/.config/hypr/{}.lua\" && exec kitty nvim \"$HOME/.config/hypr/{}.lua\"; exec kitty nvim \"$HOME/.config/hypr/{}.conf\"'" CUSTOM_PLACEHOLDER="Configuraciones:" CUSTOM_TOKENIZE=1 CUSTOM_MATCH=fuzzy qs -p ~/.config/quickshell/launcher/custom-launcher.qml]]
M.quickTerminal       = [[CUSTOM_FORMAT="f" CUSTOM_EXEC_CMD='fish -c "$1 &"' CUSTOM_PLACEHOLDER="Ejecutar..." CUSTOM_ICON="terminal.svg" qs -p ~/.config/quickshell/launcher/custom-launcher.qml]]

--M.togglewindows       = "~/.config/hypr/scripts/toggle_float.sh"
--M.test                = "qs -p ~/.config/quickshell/Designs/kitchen-sink.qml"

-- =============================================================================
-- 2. PROGRAMAS GENÉRICOS (Aplicaciones de usuario)
-- =============================================================================
M.browser             = "zen-browser"
M.mail                = 'zen-browser "mail.proton.me/u/0/inbox"'
M.terminal            = "kitty"
M.fileManager         = "pcmanfm-qt"
M.calculator          = "gnome-calculator"
M.tools               = "sone"

return M
