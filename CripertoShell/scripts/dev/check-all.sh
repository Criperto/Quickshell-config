#!/usr/bin/env bash
# check-all.sh — Unified read-only verification runner for CripertoShell
set -euo pipefail

DEV_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SCRIPTS_DIR="$(cd "$DEV_DIR/.." && pwd)"
SHELL_DIR="$(cd "$SCRIPTS_DIR/.." && pwd)"
REPO_DIR="$(cd "$SHELL_DIR/.." && pwd)"

echo "============================================================"
echo "1/8 bash -n syntax check on CripertoShell/scripts/"
echo "============================================================"
mapfile -t SH_FILES < <(
    {
        find "$SCRIPTS_DIR" -type f -name '*.sh'
        if [[ -f "$SCRIPTS_DIR/cli/qs-reload" ]]; then
            printf '%s\n' "$SCRIPTS_DIR/cli/qs-reload"
        fi
    } | sort -u
)
for f in "${SH_FILES[@]}"; do
    bash -n "$f"
done
echo "Checked ${#SH_FILES[@]} shell scripts: OK"

echo ""
echo "============================================================"
echo "2/8 qmllint (CripertoShell/scripts/dev/lint.sh)"
echo "============================================================"
bash "$DEV_DIR/lint.sh"

echo ""
echo "============================================================"
echo "3/8 Translation check (check_translations.py)"
echo "============================================================"
python3 -B "$SHELL_DIR/languages/check_translations.py"

echo ""
echo "============================================================"
echo "4/8 Rust unit tests (qs-helper cargo test)"
echo "============================================================"
CARGO_TARGET_DIR="${CARGO_TARGET_DIR:-$HOME/.cache/cripertoshell/cargo-target}" \
    cargo test --manifest-path "$SHELL_DIR/tools/qs-helper/Cargo.toml"

echo ""
echo "============================================================"
echo "5/8 Isolated shell script tests (test-scripts.sh)"
echo "============================================================"
bash "$DEV_DIR/test-scripts.sh"

echo ""
echo "============================================================"
echo "6/8 Display profiles JS test (if test/ exists)"
echo "============================================================"
if [[ -f "$REPO_DIR/test/displays_profiles.test.js" ]]; then
    node --test "$REPO_DIR/test/displays_profiles.test.js"
else
    echo "Skipped (test/displays_profiles.test.js not present)"
fi

echo ""
echo "============================================================"
echo "7/8 Lockscreen expression tests (if test/ exists)"
echo "============================================================"
if [[ -f "$REPO_DIR/test/lockscreen_tools/run_expr_tests.mjs" ]]; then
    node "$REPO_DIR/test/lockscreen_tools/run_expr_tests.mjs"
else
    echo "Skipped (test/lockscreen_tools/run_expr_tests.mjs not present)"
fi

echo ""
echo "============================================================"
echo "8/8 libpam pam_start_confdir check (password.conf)"
echo "============================================================"
PAM_CONFDIR="$SHELL_DIR/modules/lockscreen/pam"
python3 -B - "$PAM_CONFDIR" <<'PY'
import ctypes
import getpass
import sys

confdir = sys.argv[1].encode("utf-8")

class PamMessage(ctypes.Structure):
    _fields_ = [("msg_style", ctypes.c_int), ("msg", ctypes.c_char_p)]

class PamResponse(ctypes.Structure):
    _fields_ = [("resp", ctypes.c_char_p), ("resp_retcode", ctypes.c_int)]

CONV_FUNC = ctypes.CFUNCTYPE(
    ctypes.c_int,
    ctypes.c_int,
    ctypes.POINTER(ctypes.POINTER(PamMessage)),
    ctypes.POINTER(ctypes.POINTER(PamResponse)),
    ctypes.c_void_p,
)

class PamConv(ctypes.Structure):
    _fields_ = [("conv", CONV_FUNC), ("appdata_ptr", ctypes.c_void_p)]

libpam = ctypes.CDLL("libpam.so.0")
libpam.pam_start_confdir.argtypes = [
    ctypes.c_char_p,
    ctypes.c_char_p,
    ctypes.POINTER(PamConv),
    ctypes.c_char_p,
    ctypes.POINTER(ctypes.c_void_p),
]
libpam.pam_start_confdir.restype = ctypes.c_int
libpam.pam_authenticate.argtypes = [ctypes.c_void_p, ctypes.c_int]
libpam.pam_authenticate.restype = ctypes.c_int
libpam.pam_end.argtypes = [ctypes.c_void_p, ctypes.c_int]
libpam.pam_end.restype = ctypes.c_int

prompts = []
def py_conv(num_msg, msg_ptr, resp_ptr, appdata):
    for i in range(num_msg):
        m = msg_ptr[i].contents
        prompts.append((m.msg_style, m.msg.decode("utf-8", "replace") if m.msg else ""))
    return 19  # PAM_CONV_ERR (no interactive password needed)

conv = PamConv(CONV_FUNC(py_conv), None)
pamh = ctypes.c_void_p()
rc_start = libpam.pam_start_confdir(
    b"password.conf",
    getpass.getuser().encode("utf-8"),
    ctypes.byref(conv),
    confdir,
    ctypes.byref(pamh),
)
assert rc_start == 0, f"pam_start_confdir failed with rc={rc_start}"
rc_auth = libpam.pam_authenticate(pamh, 0)
libpam.pam_end(pamh, rc_auth)

assert any(style == 1 for style, _ in prompts), f"Expected password prompt (style=1), got {prompts}"
assert rc_auth != 6, f"Unexpected PAM_PERM_DENIED (rc=6)"
print(f"PAM check passed: prompts={prompts}, rc_auth={rc_auth}")
PY

echo ""
echo "============================================================"
echo "ALL CHECKS PASSED"
echo "============================================================"
