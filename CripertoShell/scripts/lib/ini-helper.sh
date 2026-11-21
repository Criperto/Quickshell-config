#!/bin/bash
# Shared INI/KV config editing helpers with safe sed escaping.

_esc_sed() {
    printf '%s' "$1" | sed -e 's/[\/&|]/\\&/g'
}

_set_ini_key() {
    local file="$1" section="$2" key="$3" val="$4"
    local esc_val
    esc_val=$(_esc_sed "$val")
    mkdir -p "$(dirname "$file")"
    [ -f "$file" ] || printf '[%s]\n' "$section" > "$file"
    if grep -q "^${key}=" "$file"; then
        sed -i "s|^${key}=.*|${key}=${esc_val}|" "$file"
    elif grep -q "^\[${section}\]" "$file"; then
        sed -i "/^\[${section}\]/a ${key}=${esc_val}" "$file"
    else
        printf '\n[%s]\n%s=%s\n' "$section" "$key" "$val" >> "$file"
    fi
}

_set_flat_kv() {
    local file="$1" key="$2" val="$3"
    local esc_val
    esc_val=$(_esc_sed "$val")
    mkdir -p "$(dirname "$file")"
    [ -f "$file" ] || : > "$file"
    if grep -q "^${key}" "$file"; then
        sed -i "s|^${key}=.*|${key}=${esc_val}|" "$file"
    else
        printf '%s=%s\n' "$key" "$val" >> "$file"
    fi
}
