#!/usr/bin/env bash
set -euo pipefail

# Isolated backend tests for video wallpapers and qs-helper utilities.
# Never touches the user's real ~/.cache, ~/.config, or running Quickshell session.

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SHELL_ROOT="$(cd "$SCRIPT_DIR/../.." && pwd)"
THUMB_SH="$SHELL_ROOT/scripts/runtime/wallpaper-video-thumb.sh"
OPT_SH="$SHELL_ROOT/scripts/runtime/wallpaper-video-optimize.sh"
WALL_SH="$SHELL_ROOT/scripts/runtime/wallpaper.sh"
QS_HELPER="$SHELL_ROOT/bin/qs-helper"

fail() { echo "FAIL: $*" >&2; exit 1; }
pass() { echo "PASS: $*"; }

[[ -x "$QS_HELPER" ]] || fail "qs-helper missing or not executable: $QS_HELPER"
command -v ffmpeg >/dev/null 2>&1 || fail "ffmpeg required"
command -v jq >/dev/null 2>&1 || fail "jq required"

TMPD="$(mktemp -d -t qs-video-test.XXXXXX)"
trap 'rm -rf "$TMPD"' EXIT

mkdir -p "$TMPD/cache/qs-wallpaper/video_posters" \
         "$TMPD/cache/qs-wallpaper/video_optimized" \
         "$TMPD/cache/qs-wallpaper/video_optimized_map" \
         "$TMPD/cache/qs-wallpaper/masks" \
         "$TMPD/cfg/cripertoshell" \
         "$TMPD/run" \
         "$TMPD/media/Imágenes Test"

if [[ -n "${XDG_RUNTIME_DIR:-}" && -d "$XDG_RUNTIME_DIR/hypr" ]]; then
    ln -s "$XDG_RUNTIME_DIR/hypr" "$TMPD/run/hypr"
fi

ENV_BASE=(env XDG_CACHE_HOME="$TMPD/cache" XDG_CONFIG_HOME="$TMPD/cfg" XDG_RUNTIME_DIR="$TMPD/run")

# 1. conf-read
CONF_FILE="$TMPD/cfg/cripertoshell/sample.conf"
cat > "$CONF_FILE" <<'EOF'
# comment line
videoPosterPercent = 25
videoMaxHeight = 720
videoMaxHeight = 1080
emptyKey =
EOF
CONF_OUT="$("$QS_HELPER" conf-read --file "$CONF_FILE" --keys videoPosterPercent,videoMaxHeight,missingKey,emptyKey)"
EXPECTED_CONF=$'videoPosterPercent\t25\nvideoMaxHeight\t1080\nemptyKey\t'
[[ "$CONF_OUT" == "$EXPECTED_CONF" ]] || fail "conf-read mismatch: got $(printf '%q' "$CONF_OUT")"
[[ -z "$("$QS_HELPER" conf-read --file "$TMPD/does-not-exist.conf" --keys a,b)" ]] || fail "conf-read missing file should return empty"
pass "qs-helper conf-read"

# 2. wallpaper-conf --set-key --value
"$QS_HELPER" wallpaper-conf --conf "$CONF_FILE" --set-key "monitor.DP-1.enableParallax" --value "false"
grep -q '^monitor\.DP-1\.enableParallax = false$' "$CONF_FILE" || fail "wallpaper-conf --set-key insert failed"
"$QS_HELPER" wallpaper-conf --conf "$CONF_FILE" --set-key "monitor.DP-1.enableParallax" --value "true"
grep -q '^monitor\.DP-1\.enableParallax = true$' "$CONF_FILE" || fail "wallpaper-conf --set-key update failed"
[[ "$(grep -c '^monitor\.DP-1\.enableParallax' "$CONF_FILE")" -eq 1 ]] || fail "wallpaper-conf --set-key duplicated key"
pass "qs-helper wallpaper-conf --set-key"

# 3. video-prune (dead map, missing src, orphan mp4, recent tmp preserved, LRU eviction)
OPT_DIR="$TMPD/cache/qs-wallpaper/video_optimized"
MAP_DIR="$TMPD/cache/qs-wallpaper/video_optimized_map"
SRC_OK="$TMPD/media/src_ok.mp4"
printf 'ok' > "$SRC_OK"
printf '123456' > "$OPT_DIR/keep_new.mp4"
printf '123456' > "$OPT_DIR/evict_old.mp4"
printf '123456' > "$OPT_DIR/orphan.mp4"
printf '123456' > "$OPT_DIR/dead_src.mp4"
printf 'tmp' > "$OPT_DIR/encoding.tmp.123.mp4"
touch -d '2 hours ago' "$OPT_DIR/evict_old.mp4"
printf '%s\n' "$OPT_DIR/keep_new.mp4" > "$MAP_DIR/h_new"
printf '%s\n' "$SRC_OK" > "$MAP_DIR/h_new.src"
printf '%s\n' "$OPT_DIR/evict_old.mp4" > "$MAP_DIR/h_old"
printf '%s\n' "$SRC_OK" > "$MAP_DIR/h_old.src"
printf '%s\n' "$OPT_DIR/dead_src.mp4" > "$MAP_DIR/h_dead"
printf '%s\n' "$TMPD/media/missing.mp4" > "$MAP_DIR/h_dead.src"
printf '%s\n' "$OPT_DIR/nonexistent.mp4" > "$MAP_DIR/h_gone"

PRUNE_JSON="$("$QS_HELPER" video-prune --cache-dir "$TMPD/cache/qs-wallpaper" --max-bytes 6)"
[[ "$(printf '%s' "$PRUNE_JSON" | jq -r '.prunedFiles')" -eq 3 ]] || fail "video-prune prunedFiles mismatch: $PRUNE_JSON"
[[ "$(printf '%s' "$PRUNE_JSON" | jq -r '.totalBytes')" -eq 6 ]] || fail "video-prune totalBytes mismatch: $PRUNE_JSON"
[[ -f "$OPT_DIR/keep_new.mp4" && -f "$OPT_DIR/encoding.tmp.123.mp4" ]] || fail "video-prune removed valid or active tmp file"
[[ ! -e "$OPT_DIR/orphan.mp4" && ! -e "$OPT_DIR/dead_src.mp4" && ! -e "$OPT_DIR/evict_old.mp4" ]] || fail "video-prune left stale mp4"
[[ ! -e "$MAP_DIR/h_gone" && ! -e "$MAP_DIR/h_dead" && ! -e "$MAP_DIR/h_dead.src" ]] || fail "video-prune left dead map/sidecar"
pass "qs-helper video-prune"

# 4. UTF-8 poster extraction + fast path + metadata JSON
TEST_VID="$TMPD/media/Imágenes Test/demo \"clip\".mp4"
ffmpeg -y -nostdin -loglevel error -f lavfi -i testsrc=duration=1:size=320x240:rate=15 -c:v libx264 -pix_fmt yuv420p "$TEST_VID"
HASH="$(printf '%s' "$TEST_VID" | md5sum | awk '{print $1}')"
POSTER="$("${ENV_BASE[@]}" bash "$THUMB_SH" "$TEST_VID" --pct 15)"
[[ "$POSTER" == "$TMPD/cache/qs-wallpaper/video_posters/${HASH}.jpg" && -s "$POSTER" ]] || fail "thumb UTF-8 MD5 mismatch: $POSTER"
META="$("${ENV_BASE[@]}" bash "$THUMB_SH" "$TEST_VID" --pct 15 --print-meta)"
[[ "$(printf '%s' "$META" | jq -r '.codec')" == "h264" ]] || fail "thumb --print-meta invalid: $META"
# Test non-jq JSON escaping fallback by hiding jq in PATH
NO_JQ_BIN="$TMPD/no_jq_bin"
mkdir -p "$NO_JQ_BIN"
for cmd in bash realpath md5sum awk dirname mkdir printf rm mv cat stat tr grep ffmpeg ffprobe; do
    if command -v "$cmd" >/dev/null 2>&1; then
        ln -sf "$(command -v "$cmd")" "$NO_JQ_BIN/$cmd"
    fi
done
ESC_JSON="$("${ENV_BASE[@]}" PATH="$NO_JQ_BIN" bash "$THUMB_SH" "$TEST_VID" --pct 15 --print-meta)"
[[ "$(printf '%s' "$ESC_JSON" | jq -r '.path')" == "$TEST_VID" ]] || fail "thumb non-jq JSON escape failed: $ESC_JSON"
pass "wallpaper-video-thumb.sh UTF-8 MD5, meta & non-jq JSON escape"

# 5. optimize 1 GiB cap + stale map cleanup + flock contention
BIG_VID="$TMPD/media/big_movie.mp4"
truncate -s 1073741825 "$BIG_VID"
BIG_HASH="$(printf '%s' "$BIG_VID" | md5sum | awk '{print $1}')"
touch "$MAP_DIR/$BIG_HASH" "$MAP_DIR/${BIG_HASH}.src"
set +e
BIG_ERR="$("${ENV_BASE[@]}" bash "$OPT_SH" "$BIG_VID" 2>&1)"
BIG_RC=$?
set -e
[[ "$BIG_RC" -eq 2 ]] || fail "optimize >1GiB expected rc=2, got $BIG_RC ($BIG_ERR)"
[[ ! -e "$MAP_DIR/$BIG_HASH" && ! -e "$MAP_DIR/${BIG_HASH}.src" ]] || fail "optimize >1GiB left stale map/sidecar"
if command -v flock >/dev/null 2>&1; then
    (
        flock -x 9
        set +e
        LOCK_ERR="$("${ENV_BASE[@]}" bash "$OPT_SH" "$TEST_VID" 2>&1)"
        LOCK_RC=$?
        set -e
        [[ "$LOCK_RC" -eq 2 ]] || fail "optimize flock contention expected rc=2, got $LOCK_RC ($LOCK_ERR)"
    ) 9>"$TMPD/run/qs_wallpaper_opt.lock"
fi
pass "wallpaper-video-optimize.sh 1 GiB limit & flock"

# 6. wallpaper.sh skips rembg on video and preserves other monitor + focused fallback mask
printf 'KEEP_MAIN' > "$TMPD/cache/qs-wallpaper/current_mask"
printf 'KEEP_HDMI' > "$TMPD/cache/qs-wallpaper/current_mask_HDMI-A-1"
printf 'KEEP_SEC' > "$TMPD/cache/qs-wallpaper/current_mask_FAKE-SEC"
printf 'videoPosterPercent = 15\nvideoOptimizeMode = off\n' > "$TMPD/cfg/cripertoshell/wallpaper.conf"
"${ENV_BASE[@]}" bash "$WALL_SH" -m "FAKE-SEC" "$TEST_VID" >/dev/null 2>&1
[[ "$(cat "$TMPD/cache/qs-wallpaper/current_mask_FAKE-SEC")" == "" ]] || fail "wallpaper.sh did not clear target video monitor mask"
[[ "$(cat "$TMPD/cache/qs-wallpaper/current_mask_HDMI-A-1")" == "KEEP_HDMI" ]] || fail "wallpaper.sh clobbered other monitor mask"
[[ "$(cat "$TMPD/cache/qs-wallpaper/current_mask")" == "KEEP_MAIN" ]] || fail "wallpaper.sh clobbered global fallback mask for non-focused monitor"
pass "wallpaper.sh rembg skip & per-monitor mask isolation"

# 7. wallpaper-vault deduplication across monitors, video frame.png only, 1 GiB cap & delete survival
VAULT_DIR="$TMPD/data/cripertoshell/wallpapers"
IMG_A="$TMPD/media/wall_a.png"
IMG_A_COPY="$TMPD/media/wall_a_copy.png"
ffmpeg -y -nostdin -loglevel error -f lavfi -i color=c=blue:s=64x64 -frames:v 1 "$IMG_A"
cp "$IMG_A" "$IMG_A_COPY"
V1="$("$QS_HELPER" wallpaper-vault save --vault-dir "$VAULT_DIR" --file "$IMG_A" --original "$IMG_A" --monitor "M1" --set-global --max-bytes 1048576)"
[[ "$(printf '%s' "$V1" | jq -r '.saved')" == "true" && "$(printf '%s' "$V1" | jq -r '.deduped')" == "false" ]] || fail "vault save 1 failed: $V1"
V2="$("$QS_HELPER" wallpaper-vault save --vault-dir "$VAULT_DIR" --file "$IMG_A_COPY" --original "$IMG_A_COPY" --monitors "M2,M3" --max-bytes 1048576)"
[[ "$(printf '%s' "$V2" | jq -r '.deduped')" == "true" ]] || fail "vault did not deduplicate identical image across monitors: $V2"
[[ "$(find "$VAULT_DIR/objects" -maxdepth 1 -type f | wc -l)" -eq 1 ]] || fail "vault stored duplicate objects"
B1="$(printf '%s' "$V1" | jq -r '.backup')"
rm -f "$IMG_A" "$IMG_A_COPY"
[[ -s "$B1" && "$(cat "$VAULT_DIR/fallback_M2")" == "$B1" ]] || fail "vault backup did not survive deleting originals"

# Video via wallpaper.sh stores frame.png only (never .mp4) in XDG_DATA_HOME vault
mkdir -p "$TMPD/data"
env XDG_CACHE_HOME="$TMPD/cache" XDG_CONFIG_HOME="$TMPD/cfg" XDG_DATA_HOME="$TMPD/data" XDG_RUNTIME_DIR="$TMPD/run" \
    bash "$WALL_SH" -m "FAKE-SEC" "$TEST_VID" >/dev/null 2>&1
VFB="$(cat "$VAULT_DIR/fallback_FAKE-SEC" 2>/dev/null || echo "")"
[[ "$VFB" == *.png && -s "$VFB" ]] || fail "wallpaper.sh did not store video frame.png fallback: '$VFB'"
[[ -z "$(find "$VAULT_DIR/objects" -name '*.mp4')" ]] || fail "wallpaper.sh copied full mp4 into vault"
pass "qs-helper wallpaper-vault dedup, delete survival & video frame.png fallback"

echo "ALL VIDEO WALLPAPER BACKEND TESTS PASSED"
