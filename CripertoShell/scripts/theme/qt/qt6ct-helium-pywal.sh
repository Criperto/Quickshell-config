#!/bin/bash
# Sincroniza qt6ct/qt5ct style-colors.conf desde pywal con una paleta aislada
# (usada por Helium vía QT_STYLE_OVERRIDE=Fusion) donde Highlight/Button/Accent
# toman el color de Window para evitar barras pastel de bajo contraste sin
# alterar las apps Kvantum del sistema.

set -eu

WAL_CACHE="${XDG_CACHE_HOME:-$HOME/.cache}/wal"
WAL_COLORS="$WAL_CACHE/colors"
WAL_KVCONFIG="$WAL_CACHE/pywal.kvconfig"
CONF_DIR="${XDG_CONFIG_HOME:-$HOME/.config}"

# Leer línea N (1-based) de ~/.cache/wal/colors normalizada a 6 hex lowercase
wal_color() {
    local line_no="$1"
    local fallback="$2"
    local val=""
    if [[ -r "$WAL_COLORS" ]]; then
        val=$(sed -n "${line_no}p" "$WAL_COLORS" 2>/dev/null | tr -d '#[:space:]' | tr '[:upper:]' '[:lower:]')
    fi
    if [[ "$val" =~ ^[0-9a-f]{6}$ ]]; then
        printf '%s' "$val"
    else
        printf '%s' "$fallback"
    fi
}

# Leer clave de [GeneralColors] en ~/.cache/wal/pywal.kvconfig normalizada
kv_color() {
    local key="$1"
    local fallback="$2"
    local val=""
    if [[ -r "$WAL_KVCONFIG" ]]; then
        val=$(awk -F= -v k="$key" '
            $1 == k {
                v = $2
                gsub(/[#[:space:]]/, "", v)
                print tolower(v)
                exit
            }
        ' "$WAL_KVCONFIG" 2>/dev/null || true)
    fi
    if [[ "$val" =~ ^[0-9a-f]{6}$ ]]; then
        printf '%s' "$val"
    else
        printf '%s' "$fallback"
    fi
}

# Ajustar brillo lineal simple sobre un hex RRGGBB (factor >= 0, offset entero)
adjust_hex() {
    local hex="$1"
    local factor="$2"
    local offset="$3"
    awk -v h="$hex" -v f="$factor" -v off="$offset" 'BEGIN {
        r = strtonum("0x" substr(h, 1, 2))
        g = strtonum("0x" substr(h, 3, 2))
        b = strtonum("0x" substr(h, 5, 2))
        nr = int(r * f + off + 0.5); if (nr < 0) nr = 0; if (nr > 255) nr = 255
        ng = int(g * f + off + 0.5); if (ng < 0) ng = 0; if (ng > 255) ng = 255
        nb = int(b * f + off + 0.5); if (nb < 0) nb = 0; if (nb > 255) nb = 255
        printf "%02x%02x%02x", nr, ng, nb
    }'
}

C0=$(wal_color 1 "181818")
C2=$(wal_color 3 "98c379")
C7=$(wal_color 8 "c4c3c9")
C8=$(wal_color 9 "655f75")

WIN_BG=$(kv_color "window.color" "$(adjust_hex "$C0" 1.08 12)")
DARK_BG=$(kv_color "dark.color" "$(adjust_hex "$C0" 1.04 6)")
LIGHT_BG=$(kv_color "light.color" "$(adjust_hex "$WIN_BG" 1.10 42)")
MIDLIGHT_BG=$(kv_color "mid.light.color" "$(adjust_hex "$WIN_BG" 1.08 38)")
ALT_BASE=$(kv_color "mid.color" "$WIN_BG")
FG=$(kv_color "text.color" "$C7")
DISABLED=$(kv_color "disabled.text.color" "$C8")
LINK=$(kv_color "link.color" "$C2")

# Roles QPalette (0..20 en Qt5, 0..21 en Qt6):
# 0:WindowText 1:Button 2:Light 3:Midlight 4:Dark 5:Mid 6:Text 7:BrightText
# 8:ButtonText 9:Base 10:Window 11:Shadow 12:Highlight 13:HighlightedText
# 14:Link 15:LinkVisited 16:AlternateBase 17:NoRole 18:ToolTipBase
# 19:ToolTipText 20:PlaceholderText [21:Accent]
QT5_ACTIVE="#ff${FG}, #ff${WIN_BG}, #ff${LIGHT_BG}, #ff${MIDLIGHT_BG}, #ff${DARK_BG}, #ff${WIN_BG}, #ff${FG}, #ffffffff, #ff${FG}, #ff${C0}, #ff${WIN_BG}, #ff000000, #ff${WIN_BG}, #ff${FG}, #ff${LINK}, #ff${LINK}, #ff${ALT_BASE}, #ff000000, #ff${DARK_BG}, #ff${FG}, #80${FG}"
QT5_DISABLED="#ff${DISABLED}, #ff${WIN_BG}, #ff${LIGHT_BG}, #ff${MIDLIGHT_BG}, #ff${DARK_BG}, #ff${WIN_BG}, #ff${DISABLED}, #ffffffff, #ff${DISABLED}, #ff${C0}, #ff${WIN_BG}, #ff000000, #ff${WIN_BG}, #66${FG}, #ff${LINK}, #ff${LINK}, #ff${ALT_BASE}, #ff000000, #ff${DARK_BG}, #ff${FG}, #80${FG}"
QT5_INACTIVE="$QT5_ACTIVE"

write_palette_file() {
    local target="$1"
    local include_accent="$2"
    local dir tmp
    dir=$(dirname "$target")
    mkdir -p "$dir"
    tmp=$(mktemp "$dir/.style-colors.conf.XXXXXX")

    if [[ "$include_accent" -eq 1 ]]; then
        cat > "$tmp" <<EOF
[ColorScheme]
active_colors=${QT5_ACTIVE}, #ff${WIN_BG}
disabled_colors=${QT5_DISABLED}, #ff${DISABLED}
inactive_colors=${QT5_INACTIVE}, #ff${WIN_BG}
EOF
    else
        cat > "$tmp" <<EOF
[ColorScheme]
active_colors=${QT5_ACTIVE}
disabled_colors=${QT5_DISABLED}
inactive_colors=${QT5_INACTIVE}
EOF
    fi
    mv -f "$tmp" "$target"
}

write_palette_file "$CONF_DIR/qt6ct/style-colors.conf" 1
write_palette_file "$CONF_DIR/qt5ct/style-colors.conf" 0
