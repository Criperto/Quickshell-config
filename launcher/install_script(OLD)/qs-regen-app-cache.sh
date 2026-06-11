#!/bin/sh
# qs-regen-app-cache.sh
# Regenera ~/.cache/qs-app-launcher-v6.tsv independientemente del app-launcher.
#
# USO:
#   qs-regen-app-cache.sh          # regenera solo si el caché no existe
#   qs-regen-app-cache.sh --force  # borra el caché y regenera siempre
#   qs-regen-app-cache.sh -f       # ídem
#
# AUTOSTART (ejemplo systemd user unit):
#   [Unit]
#   Description=Regenerar caché del app-launcher de Quickshell
#   After=graphical-session.target
#
#   [Service]
#   Type=oneshot
#   ExecStart=%h/.config/quickshell/qs-regen-app-cache.sh --force
#
#   [Install]
#   WantedBy=graphical-session.target
#
# O en ~/.config/hypr/hyprland.conf:
#   exec-once = ~/.config/quickshell/qs-regen-app-cache.sh

LOG="$HOME/.cache/qs-launcher-debug.log"
exec 2>>"$LOG"
echo "=== $(date) [regen-script] ===" >> "$LOG"

CACHE="$HOME/.cache/qs-app-launcher-v6.tsv"
mkdir -p "$(dirname "$CACHE")"

# ── Flags ─────────────────────────────────────────────────────────────────────
FORCE=0
for arg in "$@"; do
    case "$arg" in --force|-f) FORCE=1 ;; esac
done

if [ "$FORCE" -eq 1 ]; then
    echo "[regen] --force: regenerando caché en segundo plano (sobreescritura atómica)..." >> "$LOG"
    printf "Modo --force activado: forzando la regeneración del caché.\n" >&2
else
    if [ -f "$CACHE" ] && [ -s "$CACHE" ]; then
        echo "[regen] Caché existe y no se pidió --force. Nada que hacer." >> "$LOG"
        printf "Caché existente. No se usa --force. Saliendo.\n" >&2
        exit 0
    fi
    printf "Modo normal: generando caché por primera vez.\n" >&2
fi

# Garantizar acceso a D-Bus aunque el llamador (ej. Quickshell) no lo tenga en su entorno.
# El path unix:path=/run/user/UID/bus es el socket estándar del user bus de systemd.
export DBUS_SESSION_BUS_ADDRESS="${DBUS_SESSION_BUS_ADDRESS:-unix:path=/run/user/$(id -u)/bus}"
echo "[regen] DBUS=$DBUS_SESSION_BUS_ADDRESS" >> "$LOG"

echo "[regen] Generando caché desde cero..." >> "$LOG"

# ── Contar archivos .desktop (en orden de prioridad XDG, de mayor a menor) ────
# Orden: usuario > flatpak usuario > flatpak sistema > /usr/local > /usr/share
# Esto garantiza que el paso de deduplicación por basename mantenga la entrada
# de mayor prioridad cuando el mismo .desktop existe en varios lugares.
XDG_DATA_HOME="${XDG_DATA_HOME:-$HOME/.local/share}"
XDG_DATA_DIRS="${XDG_DATA_DIRS:-/usr/local/share:/usr/share}"

FIND_TMP=$(mktemp)
{
    [ -d "$XDG_DATA_HOME/applications" ] && find "$XDG_DATA_HOME/applications" -name "*.desktop" 2>/dev/null | while IFS= read -r f; do printf '%s\t%s\n' "$XDG_DATA_HOME/applications" "$f"; done
    [ -d "$HOME/.local/share/flatpak/exports/share/applications" ] && find "$HOME/.local/share/flatpak/exports/share/applications" -name "*.desktop" 2>/dev/null | while IFS= read -r f; do printf '%s\t%s\n' "$HOME/.local/share/flatpak/exports/share/applications" "$f"; done
    [ -d "/var/lib/flatpak/exports/share/applications" ] && find "/var/lib/flatpak/exports/share/applications" -name "*.desktop" 2>/dev/null | while IFS= read -r f; do printf '%s\t%s\n' "/var/lib/flatpak/exports/share/applications" "$f"; done
    IFS=:
    for d in $XDG_DATA_DIRS; do
        [ -d "$d/applications" ] && find "$d/applications" -name "*.desktop" 2>/dev/null | while IFS= read -r f; do printf '%s\t%s\n' "$d/applications" "$f"; done
    done
    unset IFS
} > "$FIND_TMP"

TOTAL=$(wc -l < "$FIND_TMP")
echo "[regen] .desktop encontrados: $TOTAL" >> "$LOG"

# ── Detectar tema de iconos GTK ───────────────────────────────────────────────
GTK_THEME=""
if command -v gsettings >/dev/null 2>&1; then
    t=$(gsettings get org.gnome.desktop.interface icon-theme 2>/dev/null | tr -d "'")
    [ -n "$t" ] && GTK_THEME="$t"
fi
if [ -z "$GTK_THEME" ]; then
    for cfg in "$HOME/.config/gtk-4.0/settings.ini" "$HOME/.config/gtk-3.0/settings.ini"; do
        if [ -f "$cfg" ]; then
            t=$(grep -m1 "^gtk-icon-theme-name" "$cfg" | sed 's/^[^=]*=\s*//' | tr -d '\r')
            [ -n "$t" ] && GTK_THEME="$t" && break
        fi
    done
fi
[ -z "$GTK_THEME" ] && [ -n "$ICON_THEME" ] && GTK_THEME="$ICON_THEME"

# Guardar tema detectado para que QML lo lea en tiempo de ejecución
echo "${GTK_THEME:-hicolor}" > "$HOME/.cache/qs-icon-theme.txt"

# ── Directorios base de iconos (XDG + Flatpak), en orden de prioridad ─────────
ICON_BASES=""
for d in \
    "$XDG_DATA_HOME/icons" \
    "$HOME/.icons" \
    "$HOME/.local/share/flatpak/exports/share/icons" \
    "/var/lib/flatpak/exports/share/icons"; do
    [ -d "$d" ] && ICON_BASES="$ICON_BASES $d"
done
IFS=:
for d in $XDG_DATA_DIRS; do
    [ -d "$d/icons" ] && ICON_BASES="$ICON_BASES $d/icons"
done
unset IFS

# ── Construir cadena completa de herencia del tema ────────────────────────────
build_theme_chain() {
    local start="$1"
    local visited="" chain="" queue="$start"
    while true; do
        local theme
        theme=$(printf '%s' "$queue" | awk '{print $1}')
        [ -z "$theme" ] && break
        queue=$(printf '%s' "$queue" | cut -s -d' ' -f2-)

        case " $visited " in *" $theme "*) continue ;; esac
        visited="$visited $theme"
        chain="$chain $theme"

        for base_dir in $ICON_BASES; do
            local idx="$base_dir/$theme/index.theme"
            if [ -f "$idx" ]; then
                local inherits
                inherits=$(grep -m1 "^Inherits=" "$idx" | cut -d= -f2- | tr ',' ' ' | tr -d '\r')
                for parent in $inherits; do
                    case " $visited " in *" $parent "*) ;;
                        *) queue="$queue $parent" ;;
                    esac
                done
                break
            fi
        done
    done
    case " $chain " in *" hicolor "*) ;; *) chain="$chain hicolor" ;; esac
    printf '%s' "$chain"
}

if [ -n "$GTK_THEME" ]; then
    THEME_CHAIN=$(build_theme_chain "$GTK_THEME")
else
    THEME_CHAIN="hicolor"
fi

# ── Construir dirs de apps para un tema leyendo su index.theme ────────────────
build_app_dirs_from_theme() {
    local theme="$1"
    for base_dir in $ICON_BASES; do
        local idx="$base_dir/$theme/index.theme"
        [ -f "$idx" ] || continue
        local dlist_tmp
        dlist_tmp=$(mktemp)
        grep -m1 "^Directories=" "$idx" | cut -d= -f2- | tr ',' '\n' | tr -d '\r' > "$dlist_tmp"
        while IFS= read -r subdir; do
            [ -z "$subdir" ] && continue
            local full="$base_dir/$theme/$subdir"
            [ -d "$full" ] || continue
            local ctx
            ctx=$(awk -v s="[$subdir]" '
                $0==s{f=1;next} f&&/^\[/{exit}
                f&&/^Context=/{sub(/^Context=/,"");print;exit}
            ' "$idx")
            [ "$ctx" = "Applications" ] || [ "$ctx" = "apps" ] || continue
            local sz=0
            case "$subdir" in *calable*) sz=9999 ;; esac
            if [ "$sz" -eq 0 ] 2>/dev/null; then
                sz=$(awk -v s="[$subdir]" '
                    $0==s{f=1;next} f&&/^\[/{exit}
                    f&&/^Size=/{sub(/^Size=/,"");print;exit}
                ' "$idx")
                sz=${sz:-0}
            fi
            printf '%05d\t%s\n' "$sz" "$full"
        done < "$dlist_tmp" | sort -rn | cut -f2-
        rm -f "$dlist_tmp"
        break
    done
}

# ── Preconstruir lista de dirs para la cadena completa de temas ───────────────
DIRS_FILE=$(mktemp)
for _t in $THEME_CHAIN; do
    build_app_dirs_from_theme "$_t" >> "$DIRS_FILE"
done

# ── Resolver nombre de ícono a ruta absoluta ──────────────────────────────────
resolve_icon() {
    local name="$1"
    [ -z "$name" ] && return

    case "$name" in
        /*) [ -f "$name" ] && echo "$name" && return ;;
    esac

    local base
    base=$(echo "$name" | sed 's/\.\(svg\|png\|jpg\|jpeg\|xpm\|ico\)$//')

    while IFS= read -r dir; do
        [ -z "$dir" ] && continue
        for ext in svg png; do
            local try="$dir/$base.$ext"
            [ -f "$try" ] && echo "$try" && return
        done
    done < "$DIRS_FILE"

    local sizes="scalable 256x256 128x128 96x96 64x64 48x48 32x32 22x22 16x16"
    for _t in $THEME_CHAIN; do
        for base_dir in $ICON_BASES; do
            [ -d "$base_dir/$_t" ] || continue
            for size in $sizes; do
                for try in \
                    "$base_dir/$_t/$size/apps/$base.svg" \
                    "$base_dir/$_t/$size/apps/$base.png"; do
                    [ -f "$try" ] && echo "$try" && return
                done
            done
        done
    done

    for try in \
        "/usr/share/pixmaps/$base.svg" \
        "/usr/share/pixmaps/$base.png" \
        "/usr/share/pixmaps/$name"; do
        [ -f "$try" ] && echo "$try" && return
    done

    local found
    for base_dir in $ICON_BASES; do
        found=$(find "$base_dir" -path "*/apps/$base.svg" 2>/dev/null | head -1)
        [ -n "$found" ] && echo "$found" && return
        found=$(find "$base_dir" -path "*/apps/$base.png" 2>/dev/null | head -1)
        [ -n "$found" ] && echo "$found" && return
    done
}

# ── Procesar .desktop y escribir caché ───────────────────────────────────────
SEEN_TMP=$(mktemp)
CACHE_TMP=$(mktemp)

_COUNT=0
_SKIP=0
while IFS=$'\t' read -r _appdir f; do
    eval "$(awk '
        $0 == "[Desktop Entry]" { f=1; next }
        f && /^\[/ { exit }
        !f { next }
        {
            idx = index($0, "=")
            if (idx > 0) {
                key = substr($0, 1, idx - 1)
                val = substr($0, idx + 1)
                sub(/^[ \t]+/, "", key); sub(/[ \t]+$/, "", key)
                sub(/^[ \t]+/, "", val); sub(/[ \t\r]+$/, "", val)
                
                if (key == "Type") t = val
                else if (key == "NoDisplay") nd = val
                else if (key == "Hidden") hid = val
                else if (key == "Name") nm = val
                else if (key == "Name[es]") nmes = val
                else if (key == "Exec") ex = val
                else if (key == "TryExec") tx = val
                else if (key == "Icon") ic = val
                else if (key == "Terminal") tr = val
                else if (key == "OnlyShowIn") osi = val
                else if (key == "NotShowIn") nsi = val
            }
        }
        function esc(s) {
            gsub(/\047/, "\047\\\047\047", s)
            return s
        }
        END {
            printf "type=\047%s\047; nd=\047%s\047; hid=\047%s\047; name_default=\047%s\047; name_es=\047%s\047; exec=\047%s\047; try_exec=\047%s\047; icon_raw=\047%s\047; term=\047%s\047; only_show_in=\047%s\047; not_show_in=\047%s\047;\n", esc(t), esc(nd), esc(hid), esc(nm), esc(nmes), esc(ex), esc(tx), esc(ic), esc(tr), esc(osi), esc(nsi)
        }
    ' "$f")"

    if [ "$type" != "Application" ]; then _SKIP=$((_SKIP+1)); continue; fi

    if [ -z "$name_default" ] || [ -z "$exec" ]; then _SKIP=$((_SKIP+1)); continue; fi

    is_hidden="false"
    if [ "$nd" = "true" ] || [ "$hid" = "true" ]; then is_hidden="true"; fi

    if [ -n "$try_exec" ]; then
        if ! command -v "$try_exec" >/dev/null 2>&1; then
            _SKIP=$((_SKIP+1)); continue
        fi
    fi

    exec=$(printf '%s' "$exec" | sed 's/ %[uUfFdDnNickvm]//g; s/%[uUfFdDnNickvm]//g; s/%%/%/g')

    # ── Deduplicar por ID de Desktop respetando prioridad XDG ─────────────────────
    _id=$(printf '%s' "$f" | sed "s|^$_appdir/||" | tr '/' '-')
    if grep -qxF "$_id" "$SEEN_TMP" 2>/dev/null; then _SKIP=$((_SKIP+1)); continue; fi
    printf '%s\n' "$_id" >> "$SEEN_TMP"

    icon_path=$(resolve_icon "$icon_raw")
    [ -z "$icon_path" ] && icon_path="$icon_raw"

    line=$(printf '%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s' "$name_default" "$exec" "$icon_path" "$term" "$name_es" "$is_hidden" "$only_show_in" "$not_show_in")
    printf '%s\n' "$line" >> "$CACHE_TMP"

    _COUNT=$((_COUNT+1))
    # Progreso con porcentaje en terminal
    if [ $((_COUNT % 5)) -eq 0 ]; then
        if [ "$TOTAL" -gt 0 ]; then
            _pct=$((_COUNT * 100 / TOTAL))
            printf '\r  Procesando apps: %d/%d (%d%%)...' "$_COUNT" "$TOTAL" "$_pct" >&2
        else
            printf '\r  Procesadas %d...' "$_COUNT" >&2
        fi
    fi

done < "$FIND_TMP"

printf '\n' >&2
echo "[regen] Procesados: $_COUNT apps, saltados: $_SKIP" >> "$LOG"

rm -f "$FIND_TMP" "$DIRS_FILE" "$SEEN_TMP"

_cache_lines=$(wc -l < "$CACHE_TMP" 2>/dev/null || echo 0)
if [ -s "$CACHE_TMP" ]; then
    mv "$CACHE_TMP" "$CACHE"
    echo "[regen] Caché guardada: $_cache_lines apps en $CACHE" >> "$LOG"
    printf 'Caché generada: %d apps → %s\n' "$_cache_lines" "$CACHE"
else
    rm -f "$CACHE_TMP"
    echo "[regen] ERROR: CACHE_TMP vacía, caché NO generada" >> "$LOG"
    printf 'ERROR: no se encontraron apps. Ver %s\n' "$LOG" >&2
    exit 1
fi
