#!/bin/bash
# resolve-icons.sh THEME NAME1 NAME2 ...
# Busca iconos de apps con cadena de herencia (Inherits=) + fallback a
# tema-base (strip último -sufijo) + hicolor.
# Salida: name|/path/absoluto  (o name| si no se encontró)
set -eu

THEME="${1:?theme required}"; shift
NAMES=("$@")

ICON_BASES=()
for D in "$HOME/.local/share/icons" "/usr/share/icons" "$HOME/.icons"; do
    [ -d "$D" ] && ICON_BASES+=("$D")
done

theme_dirs() {
    local t="$1"
    for B in "${ICON_BASES[@]}"; do
        [ -d "$B/$t" ] && echo "$B/$t"
    done
}

get_parents() {
    local t="$1"
    for B in "${ICON_BASES[@]}"; do
        local f="$B/$t/index.theme"
        [ -f "$f" ] || continue
        grep '^Inherits' "$f" | head -1 | sed 's/^Inherits=//' | tr ',' '\n' | sed 's/[[:space:]]//g'
        return
    done
}

build_search_dirs() {
    local t="$1" visited="$2"
    [[ ":${visited}:" == *":${t}:"* ]] && return
    visited="${visited}:${t}"
    theme_dirs "$t"
    while IFS= read -r p; do
        [ -z "$p" ] && continue
        build_search_dirs "$p" "$visited"
    done < <(get_parents "$t" 2>/dev/null || true)
}

# Intenta derivar tema-base quitando último componente separado por guión.
# Ej: Win11-black-dark → Win11-black, Tela-red-dark → Tela-red
base_theme_of() {
    local t="$1"
    [[ "$t" == *-* ]] && echo "${t%-*}" || true
}

SEARCH_DIRS=()
while IFS= read -r d; do
    SEARCH_DIRS+=("$d")
done < <(build_search_dirs "$THEME" "")

# Fallback: tema-base (sin el último -sufijo)
BASE_T=$(base_theme_of "$THEME")
if [ -n "$BASE_T" ] && [ "$BASE_T" != "$THEME" ]; then
    while IFS= read -r d; do
        SEARCH_DIRS+=("$d")
    done < <(build_search_dirs "$BASE_T" "$THEME" 2>/dev/null || true)
fi

# Siempre agregar hicolor al final.
for B in "${ICON_BASES[@]}"; do
    [ -d "$B/hicolor" ] && SEARCH_DIRS+=("$B/hicolor")
done

AWK_RANK='{ if ($0 ~ /scalable/) printf "999\t%s\n", $0; else { for(i=1;i<=NF;i++) if($i ~ /^[0-9]+x[0-9]+$/) { split($i,a,"x"); printf "%d\t%s\n", a[1], $0; next } printf "1\t%s\n", $0 } }'

for n in "${NAMES[@]}"; do
    found=""
    for B in "${SEARCH_DIRS[@]}"; do
        [ -d "$B" ] || continue
        f=$(find "$B" -maxdepth 5 \( -name "${n}.svg" -o -name "${n}.png" \) 2>/dev/null | \
            awk -F/ "$AWK_RANK" | sort -k1,1nr | head -1 | cut -f2-)
        if [ -n "$f" ]; then found="$f"; break; fi
    done
    printf '%s|%s\n' "$n" "$found"
done
