#!/usr/bin/env bash
# charge_sim.sh — Simula carga o descarga de batería modificando battery_sim.txt
# Uso: ./charge_sim.sh -t <segundos> [-d] [-w <watts>] [-h <health%>] [-c <capacityWh>]
#   -t   Tiempo total en segundos (carga: 1→100%, descarga: 100→0%)
#   -d   Modo descarga (por defecto: carga)
#   -w   Watts de carga/descarga simulados (default: 45 cargando, 15 descargando)
#   -h   Porcentaje de salud de la batería (default: 92)
#   -c   Capacidad total en Wh (default: 55.0)

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SIM_FILE="$HOME/.config/quickshell/battery_sim.txt"

# ── Argumentos ────────────────────────────────────────────────────────────────
usage() {
    echo "Uso: $0 -t <segundos> [-d] [-w <watts>] [-h <health%>] [-c <capacityWh>]"
    echo "  -t   Tiempo total en segundos"
    echo "  -d   Simular descarga en lugar de carga"
    echo "  -w   Watts de carga/descarga (default: 45/15)"
    echo "  -h   Salud de batería en % (default: 92)"
    echo "  -c   Capacidad total en Wh (default: 55.0)"
    exit 1
}

TOTAL_SECS=""
DISCHARGE=false
WATTS=""
HEALTH="92"
CAPACITY="55.0"

while getopts ":t:dw:h:c:" opt; do
    case $opt in
        t) TOTAL_SECS="$OPTARG" ;;
        d) DISCHARGE=true ;;
        w) WATTS="$OPTARG" ;;
        h) HEALTH="$OPTARG" ;;
        c) CAPACITY="$OPTARG" ;;
        *) usage ;;
    esac
done

[[ -z "$TOTAL_SECS" ]] && usage
[[ ! "$TOTAL_SECS" =~ ^[0-9]+$ ]] && { echo "Error: -t debe ser un entero positivo"; exit 1; }
[[ "$TOTAL_SECS" -lt 1 ]] && { echo "Error: -t debe ser >= 1"; exit 1; }

# Defaults de watts según modo
if [[ -z "$WATTS" ]]; then
    if $DISCHARGE; then WATTS="15.2"; else WATTS="45.0"; fi
fi

# ── Limpieza al salir ─────────────────────────────────────────────────────────
cleanup() {
    echo ""
    echo "Simulación terminada. Eliminando $SIM_FILE..."
    rm -f "$SIM_FILE"
}
trap cleanup EXIT

# ── Config según modo ─────────────────────────────────────────────────────────
STEPS=99
INTERVAL_S="$(awk "BEGIN{printf \"%.6f\", $TOTAL_SECS/$STEPS}")"

if $DISCHARGE; then
    echo "⚡ Simulando descarga: 100% → 0% en ${TOTAL_SECS}s"
    echo "   Consumo: ${WATTS}W | Salud: ${HEALTH}% | Capacidad: ${CAPACITY}Wh"
else
    echo "🔌 Simulando carga:    1% → 100% en ${TOTAL_SECS}s"
    echo "   Potencia: ${WATTS}W | Salud: ${HEALTH}% | Capacidad: ${CAPACITY}Wh"
fi
echo "   Archivo: $SIM_FILE"
echo "   Presioná Ctrl+C para detener."
echo ""

START_TIME=$(date +%s)

write_bar() {
    local pct=$1
    local fill=$(( pct / 2 ))
    local empty=$(( 50 - fill ))
    local bar=""
    local i
    for (( i=0; i<fill;  i++ )); do bar="${bar}#"; done
    for (( i=0; i<empty; i++ )); do bar="${bar} "; done
    printf "%s" "$bar"
}

# Calcula la energía actual dado el porcentaje y la capacidad
calc_energy() {
    local pct=$1
    awk "BEGIN{printf \"%.1f\", $CAPACITY * $pct / 100}"
}

if $DISCHARGE; then
    for PCT in $(seq 100 -1 0); do
        TIME_TO_EMPTY=$(( PCT * TOTAL_SECS / STEPS ))
        ENERGY=$(calc_energy "$PCT")
        # change_rate negativo en descarga
        CHANGE_RATE="-${WATTS}"

        cat > "$SIM_FILE" <<EOF
percentage=$PCT
status=Discharging
time_to_empty=$TIME_TO_EMPTY
change_rate=$CHANGE_RATE
health=$HEALTH
energy=$ENERGY
energy_capacity=$CAPACITY
EOF

        ELAPSED=$(( $(date +%s) - START_TIME ))
        printf "\r  %3d%%  [%s]  %ds  %sW  %sWh" \
            "$PCT" "$(write_bar $PCT)" "$ELAPSED" "$CHANGE_RATE" "$ENERGY"

        [[ $PCT -gt 0 ]] && sleep "$INTERVAL_S"
    done
    echo ""
    echo "Batería agotada. Limpiando en 3 s..."
else
    for PCT in $(seq 1 1 100); do
        ENERGY=$(calc_energy "$PCT")

        if [[ $PCT -lt 100 ]]; then
            REMAINING=$(( 100 - PCT ))
            TIME_TO_FULL=$(( REMAINING * TOTAL_SECS / STEPS ))
            # change_rate positivo en carga
            CHANGE_RATE="${WATTS}"

            cat > "$SIM_FILE" <<EOF
percentage=$PCT
status=Charging
time_to_full=$TIME_TO_FULL
change_rate=$CHANGE_RATE
health=$HEALTH
energy=$ENERGY
energy_capacity=$CAPACITY
EOF
        else
            cat > "$SIM_FILE" <<EOF
percentage=100
status=Full
change_rate=0.0
health=$HEALTH
energy=$CAPACITY
energy_capacity=$CAPACITY
EOF
        fi

        ELAPSED=$(( $(date +%s) - START_TIME ))
        DISPLAY_RATE="${WATTS}"
        [[ $PCT -eq 100 ]] && DISPLAY_RATE="0.0"
        printf "\r  %3d%%  [%s]  %ds  +%sW  %sWh" \
            "$PCT" "$(write_bar $PCT)" "$ELAPSED" "$DISPLAY_RATE" "$ENERGY"

        [[ $PCT -lt 100 ]] && sleep "$INTERVAL_S"
    done
    echo ""
    echo "Carga completa. Limpiando en 3 s..."
fi

sleep 3
