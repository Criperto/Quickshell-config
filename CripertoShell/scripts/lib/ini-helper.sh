#!/bin/bash
# Shared INI/KV config editing helpers with safe sed escaping.

_esc_sed() {
    printf '%s' "$1" | sed -e 's/[\/&|]/\\&/g'
}

_set_ini_key() {
    local file="$1" section="$2" key="$3" val="$4"
    local dir tmp
    dir=$(dirname "$file")
    mkdir -p "$dir"
    [ -f "$file" ] || printf '[%s]\n' "$section" > "$file"
    tmp=$(mktemp "${dir}/.$(basename "$file").tmp.XXXXXX")
    if LC_ALL=C awk -v target_sec="$section" -v k="$key" -v v="$val" '
        BEGIN { in_sec = 0; seen_sec = 0; done_key = 0 }
        /^[[:space:]]*\[/ {
            if (in_sec && !done_key) {
                print k "=" v
                done_key = 1
            }
            sec_line = $0
            sub(/^[[:space:]]*\[/, "", sec_line)
            sub(/\][[:space:]]*(#.*)?$/, "", sec_line)
            in_sec = (sec_line == target_sec)
            if (in_sec) seen_sec = 1
            print
            next
        }
        in_sec && !done_key && index($0, k "=") == 1 {
            print k "=" v
            done_key = 1
            next
        }
        { print }
        END {
            if (in_sec && !done_key) {
                print k "=" v
            } else if (!seen_sec) {
                if (NR > 0) print ""
                print "[" target_sec "]"
                print k "=" v
            }
        }
    ' "$file" > "$tmp"; then
        mv -f "$tmp" "$file"
    else
        rm -f "$tmp"
        return 1
    fi
}

_set_flat_kv() {
    local file="$1" key="$2" val="$3"
    local esc_val
    esc_val=$(_esc_sed "$val")
    mkdir -p "$(dirname "$file")"
    [ -f "$file" ] || : > "$file"
    if grep -q "^${key}=" "$file"; then
        sed -i "s|^${key}=.*|${key}=${esc_val}|" "$file"
    else
        printf '%s=%s\n' "$key" "$val" >> "$file"
    fi
}
