#!/usr/bin/env bash
# test-scripts.sh — Isolated /tmp unit tests for CripertoShell bash scripts
set -euo pipefail

DEV_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SCRIPTS_DIR="$(cd "$DEV_DIR/.." && pwd)"
SHELL_DIR="$(cd "$SCRIPTS_DIR/.." && pwd)"

TMP_DIR="$(mktemp -d /tmp/qs-test-scripts.XXXXXX)"
trap 'rm -rf "$TMP_DIR"' EXIT

PASS=0
FAIL=0

assert_eq() {
    local actual="$1" expected="$2" label="$3"
    if [[ "$actual" == "$expected" ]]; then
        PASS=$((PASS + 1))
        printf '  ✓ [PASS] %s\n' "$label"
    else
        FAIL=$((FAIL + 1))
        printf '  ✗ [FAIL] %s: got=%q expected=%q\n' "$label" "$actual" "$expected" >&2
    fi
}

assert_contains() {
    local file="$1" pattern="$2" label="$3"
    if grep -Fq "$pattern" "$file"; then
        PASS=$((PASS + 1))
        printf '  ✓ [PASS] %s\n' "$label"
    else
        FAIL=$((FAIL + 1))
        printf '  ✗ [FAIL] %s: missing %q in %s\n' "$label" "$pattern" "$file" >&2
    fi
}

echo "=== 1. i18n.sh (_qs_lang locale detection) ==="
I18N_HOME="$TMP_DIR/i18n_home"
mkdir -p "$I18N_HOME/.config"
for pair in \
    "es_AR.UTF-8:es_ar" \
    "pt_BR.UTF-8:pt" \
    "ko_KR.UTF-8:ko" \
    "en_US.UTF-8:en"
do
    loc="${pair%%:*}"
    exp="${pair#*:}"
    got=$(env -i PATH="$PATH" HOME="$I18N_HOME" XDG_CONFIG_HOME="$I18N_HOME/.config" LANG="$loc" \
        bash -c "set -euo pipefail; unset LC_ALL LC_MESSAGES LANGUAGE; source '$SCRIPTS_DIR/lib/i18n.sh'; _qs_lang")
    assert_eq "$got" "$exp" "_qs_lang LANG=$loc -> $exp"
done

echo "=== 2. ini-helper.sh (_set_ini_key & _set_flat_kv) ==="
# shellcheck source=../lib/ini-helper.sh
source "$SCRIPTS_DIR/lib/ini-helper.sh"

INI_FILE="$TMP_DIR/test.ini"
cat > "$INI_FILE" <<'EOF'
[Other]
foo=1

[Target]
bar=keep
EOF
_set_ini_key "$INI_FILE" "Target" "foo" "2"
other_foo=$(awk -F= '/^\[Other\]/{in_o=1;next} /^\[/{in_o=0} in_o && $1=="foo"{print $2}' "$INI_FILE")
target_foo=$(awk -F= '/^\[Target\]/{in_t=1;next} /^\[/{in_t=0} in_t && $1=="foo"{print $2}' "$INI_FILE")
assert_eq "$other_foo" "1" "_set_ini_key isolates [Other]"
assert_eq "$target_foo" "2" "_set_ini_key sets [Target] foo=2"

KV_FILE="$TMP_DIR/test.kv"
cat > "$KV_FILE" <<'EOF'
gtk-font-name-extra=keep
EOF
_set_flat_kv "$KV_FILE" "gtk-font-name" '"Inter 11"'
_set_flat_kv "$KV_FILE" "gtk-font-name" '"Inter 12"'
assert_contains "$KV_FILE" "gtk-font-name-extra=keep" "_set_flat_kv preserves prefix-similar key"
assert_contains "$KV_FILE" 'gtk-font-name="Inter 12"' "_set_flat_kv updates exact key"
kv_count=$(grep -c '^gtk-font-name=' "$KV_FILE")
assert_eq "$kv_count" "1" "_set_flat_kv does not duplicate exact key"

echo "=== 3. apply-system-font.sh & apply-window-opacity.sh (Alacritty TOML) ==="
MOCK_HOME="$TMP_DIR/mock_home"
MOCK_BIN="$TMP_DIR/mock_bin"
mkdir -p "$MOCK_HOME/.config/alacritty" "$MOCK_HOME/.cache/wal" "$MOCK_BIN"
for cmd in gsettings pkill matugen kvantummanager hyprctl; do
    printf '#!/usr/bin/env bash\nexit 0\n' > "$MOCK_BIN/$cmd"
    chmod +x "$MOCK_BIN/$cmd"
done

ALA_CONF="$MOCK_HOME/.config/alacritty/alacritty.toml"
cat > "$ALA_CONF" <<'EOF'
[font]
size = 10.0

[font.normal]
family = "Monospace"
style = "Regular"

[window]
opacity = 0.90
EOF

HOME="$MOCK_HOME" XDG_CONFIG_HOME="$MOCK_HOME/.config" XDG_CACHE_HOME="$MOCK_HOME/.cache" PATH="$MOCK_BIN:$PATH" \
    bash "$SCRIPTS_DIR/settings/apply-system-font.sh" "Inter" "11" "JetBrainsMono Nerd Font" "12" >/dev/null
HOME="$MOCK_HOME" XDG_CONFIG_HOME="$MOCK_HOME/.config" XDG_CACHE_HOME="$MOCK_HOME/.cache" PATH="$MOCK_BIN:$PATH" \
    bash "$SCRIPTS_DIR/theme/apply-window-opacity.sh" 85 >/dev/null

font_sec_cnt=$(grep -c '^\[font\]$' "$ALA_CONF")
font_norm_cnt=$(grep -c '^\[font\.normal\]$' "$ALA_CONF")
win_sec_cnt=$(grep -c '^\[window\]$' "$ALA_CONF")
assert_eq "$font_sec_cnt" "1" "Alacritty [font] not duplicated"
assert_eq "$font_norm_cnt" "1" "Alacritty [font.normal] not duplicated"
assert_eq "$win_sec_cnt" "1" "Alacritty [window] not duplicated"
assert_contains "$ALA_CONF" "size = 12.0" "Alacritty font size updated"
assert_contains "$ALA_CONF" 'family = "JetBrainsMono Nerd Font"' "Alacritty font family updated"
assert_contains "$ALA_CONF" "opacity = 0.85" "Alacritty window opacity updated"

echo "=== 4. qs-reload (bash -n & cleanup_orphans with no matches) ==="
bash -n "$SCRIPTS_DIR/cli/qs-reload"
PASS=$((PASS + 1))
printf '  ✓ [PASS] qs-reload bash -n\n'

QS_BIN="$TMP_DIR/qs_bin"
mkdir -p "$QS_BIN"
printf '#!/usr/bin/env bash\nexit 0\n' > "$QS_BIN/pgrep"
printf '#!/usr/bin/env bash\necho "  PID  PPID CMD"\n' > "$QS_BIN/ps"
chmod +x "$QS_BIN/pgrep" "$QS_BIN/ps"

cleanup_fn=$(awk '/^cleanup_orphans\(\) \{/,/^\}/' "$SCRIPTS_DIR/cli/qs-reload")
if PATH="$QS_BIN:$PATH" bash -c "set -euo pipefail; $cleanup_fn; cleanup_orphans"; then
    PASS=$((PASS + 1))
    printf '  ✓ [PASS] qs-reload cleanup_orphans safe with no matching processes\n'
else
    FAIL=$((FAIL + 1))
    printf '  ✗ [FAIL] qs-reload cleanup_orphans failed\n' >&2
fi

echo "=== 5. privacy_audit_logger.sh (concurrent writes & backslash app name) ==="
AUDIT_FILE="$TMP_DIR/privacy_audit.txt"
bash "$SCRIPTS_DIR/runtime/privacy_audit_logger.sh" \
    --app 'obs\studio' --device 'Mic' --start 1700000000 --end 1700000010 --file "$AUDIT_FILE" &
p1=$!
bash "$SCRIPTS_DIR/runtime/privacy_audit_logger.sh" \
    --app 'firefox' --device 'Cam' --start 1700000020 --end 1700000035 --file "$AUDIT_FILE" &
p2=$!
wait "$p1" "$p2"

assert_contains "$AUDIT_FILE" 'App: obs\studio | Dispositivo: Mic' "privacy_audit_logger preserves backslash app name"
assert_contains "$AUDIT_FILE" 'App: firefox | Dispositivo: Cam' "privacy_audit_logger concurrent write intact"

echo "=== 6. SpringAnimation stability check (Qt6 Euler divergence guard) ==="
if python3 -B - "$SHELL_DIR" << 'PYEOF'
import os, re, sys
root = sys.argv[1]
bad = []
pat = re.compile(r'SpringAnimation\s*\{([^}]*)\}', re.S)
for dirpath, _, files in os.walk(root):
    for fn in files:
        if not fn.endswith(".qml"):
            continue
        p = os.path.join(dirpath, fn)
        txt = open(p, encoding="utf-8", errors="ignore").read()
        for m in pat.finditer(txt):
            body = m.group(1)
            mm = re.search(r'\bmass\s*:\s*([0-9.]+)', body)
            dm = re.search(r'\bdamping\s*:\s*([0-9.]+)', body)
            if mm and dm:
                mass = float(mm.group(1))
                damping = float(dm.group(1))
                if mass <= 0.55 and damping >= 0.75:
                    bad.append(f"{os.path.relpath(p, root)}: mass={mass}, damping={damping}")
if bad:
    print("\n".join(bad), file=sys.stderr)
    sys.exit(1)
PYEOF
then
    PASS=$((PASS + 1))
    printf '  ✓ [PASS] No divergent SpringAnimation (mass<=0.55 & damping>=0.75)\n'
else
    FAIL=$((FAIL + 1))
    printf '  ✗ [FAIL] Found divergent SpringAnimation parameters\n' >&2
fi

echo "------------------------------------------------------------"
echo "test-scripts.sh: $PASS passed, $FAIL failed"
echo "------------------------------------------------------------"
[[ "$FAIL" -eq 0 ]]
