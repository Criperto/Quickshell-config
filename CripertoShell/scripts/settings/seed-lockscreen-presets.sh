#!/usr/bin/env bash
# seed-lockscreen-presets.sh
# Si no existen presets de usuario en ~/.config/cripertoshell/presets/lockscreens/,
# duplica modules/lockscreen/presets/default.json con el nombre localizado
# en minúsculas/guion bajo según el idioma activo (i18n.conf o $LANG),
# crea el symlink active.json y actualiza activePreset en lockscreen.conf.
set -euo pipefail

XDG_CFG="${XDG_CONFIG_HOME:-$HOME/.config}"
QS_DIR="${1:-$XDG_CFG/quickshell/CripertoShell}"
CFG_DIR="${2:-$XDG_CFG/cripertoshell}"

PRESETS_DIR="$CFG_DIR/presets/lockscreens"
FALLBACK_DEFAULT="$QS_DIR/modules/lockscreen/presets/default.json"
LOCK_CONF="$CFG_DIR/lockscreen.conf"
I18N_CONF="$CFG_DIR/i18n.conf"

mkdir -p "$PRESETS_DIR" "$CFG_DIR"

# Buscar presets de usuario existentes (excluyendo active.json y default*.json)
has_user_presets=0
first_user_preset=""
while IFS= read -r -d '' f; do
    base="$(basename "$f" .json)"
    if [[ "$base" != "active" && "$base" != "default" && "$base" != "default_liquidglass" && "$base" != "default_classic" ]]; then
        has_user_presets=1
        [[ -z "$first_user_preset" ]] && first_user_preset="$base"
    fi
done < <(find "$PRESETS_DIR" -maxdepth 1 -name '*.json' -print0 2>/dev/null | sort -z)

if [[ "$has_user_presets" -eq 1 ]]; then
    # Asegurar active.json si falta o apunta a un target inexistente
    if [[ ! -e "$PRESETS_DIR/active.json" ]]; then
        cur_conf=""
        if [[ -f "$LOCK_CONF" ]]; then
            cur_conf="$(sed -n 's/^[[:space:]]*activePreset[[:space:]]*=[[:space:]]*//p' "$LOCK_CONF" | head -n1 | tr -d "'\"" | xargs || true)"
        fi
        if [[ -n "$cur_conf" && -f "$PRESETS_DIR/${cur_conf}.json" ]]; then
            ln -sf "${cur_conf}.json" "$PRESETS_DIR/active.json"
        elif [[ -n "$cur_conf" && -f "$QS_DIR/modules/lockscreen/presets/${cur_conf}.json" ]]; then
            ln -sf "$QS_DIR/modules/lockscreen/presets/${cur_conf}.json" "$PRESETS_DIR/active.json"
        elif [[ -n "$first_user_preset" ]]; then
            ln -sf "${first_user_preset}.json" "$PRESETS_DIR/active.json"
        fi
    fi
    exit 0
fi

[[ -f "$FALLBACK_DEFAULT" ]] || exit 0

# Resolver idioma activo: i18n.conf -> variables de entorno LANG/LC_* -> en
lang=""
if [[ -f "$I18N_CONF" ]]; then
    lang="$(sed -n 's/^[[:space:]]*language[[:space:]]*=[[:space:]]*//p' "$I18N_CONF" | head -n1 | tr -d "'\"" | xargs || true)"
fi
if [[ -z "$lang" ]]; then
    sys_locale="${LC_ALL:-${LC_MESSAGES:-${LANG:-en}}}"
    case "$sys_locale" in
        es_AR*|es_UY*|es_PY*|es_BO*|es_CL*|es_419*) lang="es_ar" ;;
        es*) lang="es_es" ;;
        en_CA*) lang="en_ca" ;;
        pt*) lang="pt" ;;
        fr*) lang="fr" ;;
        de*) lang="de" ;;
        ja*) lang="ja" ;;
        ko*) lang="ko" ;;
        ru*) lang="ru" ;;
        zh*) lang="zh" ;;
        hi*) lang="hi" ;;
        vi*) lang="vi" ;;
        th*) lang="th" ;;
        *)   lang="en" ;;
    esac
fi

lang_cfg="$QS_DIR/languages/$lang/config.json"
[[ -f "$lang_cfg" ]] || lang_cfg="$QS_DIR/languages/en/config.json"

preset_name=""
if command -v jq >/dev/null 2>&1 && [[ -f "$lang_cfg" ]]; then
    preset_name="$(jq -r '.lockscreen.default_preset_name // empty' "$lang_cfg" 2>/dev/null || true)"
fi
if [[ -z "$preset_name" && -f "$lang_cfg" ]]; then
    preset_name="$(sed -n 's/.*"default_preset_name"[[:space:]]*:[[:space:]]*"\([^"]*\)".*/\1/p' "$lang_cfg" | head -n1 || true)"
fi
if [[ -z "$preset_name" || "$preset_name" == "default" || "$preset_name" == "default_liquidglass" || "$preset_name" == "default_classic" || "$preset_name" == "active" ]]; then
    if [[ "$lang" == es* ]]; then
        preset_name="por_defecto"
    else
        preset_name="default_preset"
    fi
fi

target_file="$PRESETS_DIR/${preset_name}.json"
if command -v jq >/dev/null 2>&1; then
    jq --arg name "$preset_name" '.name = $name' "$FALLBACK_DEFAULT" > "${target_file}.tmp" && mv -f "${target_file}.tmp" "$target_file"
else
    cp -f "$FALLBACK_DEFAULT" "$target_file"
    sed -i "0,/\"name\"[[:space:]]*:[[:space:]]*\"[^\"]*\"/s//\"name\": \"${preset_name}\"/" "$target_file" 2>/dev/null || true
fi

cur_preset=""
if [[ -f "$LOCK_CONF" ]]; then
    cur_preset="$(sed -n 's/^[[:space:]]*activePreset[[:space:]]*=[[:space:]]*//p' "$LOCK_CONF" | head -n1 | tr -d "'\"" | xargs || true)"
fi

if [[ -n "$cur_preset" && "$cur_preset" != "default" && -f "$QS_DIR/modules/lockscreen/presets/${cur_preset}.json" ]]; then
    ln -sf "$QS_DIR/modules/lockscreen/presets/${cur_preset}.json" "$PRESETS_DIR/active.json"
else
    ln -sf "${preset_name}.json" "$PRESETS_DIR/active.json"
    if [[ -f "$LOCK_CONF" ]]; then
        if grep -q '^[[:space:]]*activePreset[[:space:]]*=' "$LOCK_CONF"; then
            sed -i "s|^[[:space:]]*activePreset[[:space:]]*=.*|activePreset = ${preset_name}|" "$LOCK_CONF"
        else
            printf 'activePreset = %s\n' "$preset_name" >> "$LOCK_CONF"
        fi
    else
        printf 'activePreset = %s\n' "$preset_name" > "$LOCK_CONF"
    fi
fi

printf '%s\n' "$preset_name"
