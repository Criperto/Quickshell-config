#!/bin/bash
# i18n.sh — Helper de internacionalización para scripts de shell de Hyprland.
#
# Uso:
#   source CripertoShell/scripts/lib/i18n.sh
#   qs_t "applets.screenshot.saved_title"
#
# Lee el idioma activo desde ~/.config/cripertoshell/i18n.conf, busca en
# languages/<lang>/<archivo>.json con jq (fallback a en y luego key cruda).

_QS_I18N_LIB_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
_QS_DEFAULT_LANG_DIR="$(cd "$_QS_I18N_LIB_DIR/../.." && pwd)/languages"
if [[ -d "$_QS_DEFAULT_LANG_DIR" ]]; then
    QS_LANG_DIR="$_QS_DEFAULT_LANG_DIR"
else
    QS_LANG_DIR="${XDG_CONFIG_HOME:-$HOME/.config}/quickshell/CripertoShell/languages"
fi
QS_I18N_CONF="${XDG_CONFIG_HOME:-$HOME/.config}/cripertoshell/i18n.conf"

# Devuelve el código de idioma activo (auto-detecta locale del sistema con fallback a "en")
_qs_lang() {
    local lang=""
    local conf_file=""
    for conf_file in "$QS_I18N_CONF" "$HOME/.config/cripertoshell/i18n.conf"; do
        if [[ -f "$conf_file" ]]; then
            lang=$(sed -nE 's/^[[:space:]]*language[[:space:]]*=[[:space:]]*([A-Za-z0-9_]+).*/\1/p' "$conf_file" 2>/dev/null | head -n1 || true)
            [[ -n "$lang" ]] && break
        fi
    done
    if [[ -n "$lang" && -d "$QS_LANG_DIR/$lang" ]]; then
        echo "$lang"
        return 0
    fi
    local lang_first="${LANGUAGE:-}"
    lang_first="${lang_first%%:*}"
    local loc="${LC_ALL:-${LC_MESSAGES:-${lang_first:-${LANG:-}}}}"
    loc="${loc%%.*}"
    loc="${loc%%@*}"
    loc="${loc//-/_}"
    case "${loc,,}" in
        es_ar|es_uy|es_py|es_bo|es_cl|es_419|es_mx|es_pe|es_ec|es_co|es_ve)
            lang="es_ar" ;;
        es*) lang="es_es" ;;
        en_ca) lang="en_ca" ;;
        pt*) lang="pt" ;;
        ja*) lang="ja" ;;
        zh*) lang="zh" ;;
        de*) lang="de" ;;
        fr*) lang="fr" ;;
        ru*) lang="ru" ;;
        hi*) lang="hi" ;;
        ko*) lang="ko" ;;
        vi*) lang="vi" ;;
        th*) lang="th" ;;
        *)   lang="en" ;;
    esac
    [[ -d "$QS_LANG_DIR/$lang" ]] || lang="en"
    echo "$lang"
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
