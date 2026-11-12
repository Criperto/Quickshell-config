#!/usr/bin/env bash
set -euo pipefail
PID="$(pgrep -x quickshell | head -n1)"
if [[ -z "$PID" ]]; then
    echo "Error: quickshell not running" >&2
    exit 1
fi

sample_mem() {
    local label="$1"
    awk -v lbl="$label" '
        /^Rss:/           {rss=$2}
        /^Pss:/           {pss=$2}
        /^Pss_Anon:/      {pa=$2}
        /^Private_Dirty:/ {pd=$2}
        END {printf "[%-22s] Rss=%7d kB | Pss=%7d kB | Pss_Anon=%7d kB | Private_Dirty=%7d kB\n", lbl, rss, pss, pa, pd}
    ' "/proc/$PID/smaps_rollup"
}

run_cycle() {
    local name="$1"; shift
    sample_mem "BEFORE $name"
    for i in 1 2 3 4 5; do
        "$@" >/dev/null 2>&1 || true
        sleep 0.6
        "$@" >/dev/null 2>&1 || true
        sleep 0.6
    done
    sleep 2
    sample_mem "AFTER  $name"
    echo "--------------------------------------------------------------------------------"
}

echo "=== Quickshell Leak Test (PID $PID) ==="
run_cycle "SidePanel"    qs -c CripertoShell ipc call panel toggle
run_cycle "AppLauncher"  qs -c CripertoShell ipc call launcher toggle
run_cycle "Overview"     qs -c CripertoShell ipc call overview toggle
run_cycle "ConfigApp"    qs -c CripertoShell ipc call configApp toggle
