#!/usr/bin/env bash
set -euo pipefail
PID="${1:-$(pgrep -x quickshell | head -n1)}"
if [[ -z "$PID" ]]; then
    echo "Error: quickshell process not found" >&2
    exit 1
fi
echo "timestamp,pid,VmRSS_kB,VmSize_kB,Pss_kB,Pss_Anon_kB,Pss_File_kB,Pss_Shmem_kB,Private_Dirty_kB,Shared_Clean_kB,Threads,FDs,VRAM_MB,GTT_MB"
while kill -0 "$PID" 2>/dev/null; do
    TS="$(date +%H:%M:%S)"
    RSS=$(awk '/^VmRSS:/ {print $2}' "/proc/$PID/status" 2>/dev/null || echo 0)
    VSZ=$(awk '/^VmSize:/ {print $2}' "/proc/$PID/status" 2>/dev/null || echo 0)
    THR=$(awk '/^Threads:/ {print $2}' "/proc/$PID/status" 2>/dev/null || echo 0)
    FDS=$(ls -1 "/proc/$PID/fd" 2>/dev/null | wc -l || echo 0)
    read -r PSS P_ANON P_FILE P_SHM P_DIRTY S_CLEAN < <(awk '
        /^Pss:/           {pss=$2}
        /^Pss_Anon:/      {pa=$2}
        /^Pss_File:/      {pf=$2}
        /^Pss_Shmem:/     {ps=$2}
        /^Private_Dirty:/ {pd=$2}
        /^Shared_Clean:/  {sc=$2}
        END {printf "%d %d %d %d %d %d\n", pss, pa, pf, ps, pd, sc}
    ' "/proc/$PID/smaps_rollup" 2>/dev/null || echo "0 0 0 0 0 0")
    VRAM=0; GTT=0
    for d in /sys/class/drm/card*/device; do
        if [[ -f "$d/mem_info_vram_used" ]]; then
            VRAM=$(( $(cat "$d/mem_info_vram_used") / 1048576 ))
            GTT=$(( $(cat "$d/mem_info_gtt_used" 2>/dev/null || echo 0) / 1048576 ))
            break
        fi
    done
    echo "$TS,$PID,$RSS,$VSZ,$PSS,$P_ANON,$P_FILE,$P_SHM,$P_DIRTY,$S_CLEAN,$THR,$FDS,$VRAM,$GTT"
    sleep "${INTERVAL:-2}"
done
