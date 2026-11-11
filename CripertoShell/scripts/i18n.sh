#!/bin/bash
# i18n.sh — Helper de internacionalización para scripts de shell de Hyprland.
#
# Uso:
#   source ~/.config/quickshell/scripts/i18n.sh
#   qs_t "applets.screenshot.saved_title"
#
# Lógica:
#   1. Lee el idioma activo desde ~/.config/quickshell/config/i18n.conf
#   2. Busca la clave en languages/<lang>/<archivo>.json con jq
#   3. Fallback a languages/en/<archivo>.json si no existe o está vacía
#   4. Fallback final: devuelve la key cruda
#
# Dependencias: jq

QS_LANG_DIR="${XDG_CONFIG_HOME:-$HOME/.config}/quickshell/CripertoShell/languages"
QS_I18N_CONF="${XDG_CONFIG_HOME:-$HOME/.config}/cripertoshell/i18n.conf"

# Devuelve el código de idioma activo (fallback: "en")
_qs_lang() {
    local lang
    lang=$(grep -oP '(?<=language=)\w+' "$QS_I18N_CONF" 2>/dev/null)
    echo "${lang:-en}"
}

# qs_t "applets.screenshot.saved_title"
# La primera parte de la clave (antes del primer punto) indica el archivo JSON.
# El resto es la ruta dentro del JSON (notación de punto para jq).
qs_t() {
    local key="$1"
    local lang
    lang=$(_qs_lang)

    # Separar nombre de archivo del resto del path
    local file_name="${key%%.*}"           # e.g. "applets"
    local rest="${key#*.}"                  # e.g. "screenshot.saved_title"

    # Construir jq path: "screenshot.saved_title" → ".screenshot.saved_title"
    local jq_path
    jq_path=$(echo "$rest" | awk -F. '{p=""; for(i=1;i<=NF;i++) p=p"."$i; print p}')

    local json_file="$QS_LANG_DIR/$lang/${file_name}.json"
    local fallback_file="$QS_LANG_DIR/en/${file_name}.json"

    local result=""

    # 1. Intenta idioma activo
    if [[ -f "$json_file" ]]; then
        result=$(jq -r "${jq_path} // empty" "$json_file" 2>/dev/null)
    fi

    # 2. Fallback a inglés si no encontró nada
    if [[ -z "$result" || "$result" == "null" ]]; then
        if [[ -f "$fallback_file" ]]; then
            result=$(jq -r "${jq_path} // empty" "$fallback_file" 2>/dev/null)
        fi
    fi

    # 3. Fallback final: la key cruda
    echo "${result:-$key}"
}
