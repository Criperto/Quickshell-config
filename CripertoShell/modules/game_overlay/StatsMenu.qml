import QtQuick
import QtQuick.Effects
import Quickshell.Io
import CripertoShell 1.0

Item {
    id: statsMenu
    visible: parent ? parent.visible : false
    readonly property int currentInterval: 1
    readonly property bool _isTargetScreen: {
        var win = statsMenu.Window.window
        if (!win) return false
        return (win["isTargetScreen"] !== undefined) ? Boolean(win["isTargetScreen"]) : true
    }

    // Metadata
    readonly property string menuIcon:  "chart-line"
    readonly property string menuLabel: I18n.t("gameoverlay.stats.menu_label", "Estadísticas")

    // Estado actual
    property real cpuPct:      0
    property real gpuPct:      0
    property real ramPct:      0
    property real zramPct:     0
    property real diskSwapPct: 0

    property bool hasGpu:      false
    property bool hasZram:     false
    property bool hasDiskSwap: false

    // Totales en MiB para mostrar "used / total"
    property real ramUsedMB:       0
    property real ramTotalMB:      0
    property real zramUsedMB:      0
    property real zramTotalMB:     0
    property real diskSwapUsedMB:  0
    property real diskSwapTotalMB: 0

    // Temperaturas
    property real cpuTemp: 0
    property real gpuTemp: 0

    // Red
    property real netRxMbps:  0
    property real netTxMbps:  0
    property real netPct:     0
    property real netMaxMbps: 1.0   // auto-escala al pico de descarga

    // Historial de valores (últimos N, 0..100)
    readonly property int historySize: 60
    property var cpuHistory:      []
    property var gpuHistory:      []
    property var ramHistory:      []
    property var zramHistory:     []
    property var diskSwapHistory: []
    property var netHistory:      []

    // Foco teclado (el padre lo bindea; no consumimos nada)
    property bool inputFocused: true
    property int  keyIndex:     0

    // No aceptamos ninguna tecla → todas suben al padre
    // (navegación del sidebar, ESC para cerrar overlay, etc. siguen funcionando)
    Keys.onPressed: event => { /* no-op: el padre maneja todo */ }

    // Pre-llenar con ceros para que los gráficos no arranquen vacíos
    Component.onCompleted: {
        var zeros = []
        for (var i = 0; i < historySize; i++) zeros.push(0)
        cpuHistory      = zeros.slice()
        gpuHistory      = zeros.slice()
        ramHistory      = zeros.slice()
        zramHistory     = zeros.slice()
        diskSwapHistory = zeros.slice()
        netHistory      = zeros.slice()
    }

    function pushHistory(name, val) {
        var arr = statsMenu[name + "History"].slice()
        arr.push(val)
        if (arr.length > historySize) arr.shift()
        statsMenu[name + "History"] = arr
    }

    function parseLine(line) {
        var parts = line.trim().split(" ")
        for (var i = 0; i < parts.length; i++) {
            var kv = parts[i].split("=")
            if (kv.length !== 2) continue
            var val = parseFloat(kv[1])
            if (isNaN(val)) continue
            switch (kv[0]) {
                case "CPU":  statsMenu.cpuPct      = val; statsMenu.pushHistory("cpu",      val); break
                case "GPU":  statsMenu.gpuPct      = val; statsMenu.pushHistory("gpu",      val); break
                case "RAM":  statsMenu.ramPct      = val; statsMenu.pushHistory("ram",      val); break
                case "ZRAM": statsMenu.zramPct     = val; statsMenu.pushHistory("zram",     val); break
                case "DSK":  statsMenu.diskSwapPct = val; statsMenu.pushHistory("diskSwap", val); break
                case "GA":   statsMenu.hasGpu      = (val === 1); break
                case "ZA":   statsMenu.hasZram     = (val === 1); break
                case "DA":   statsMenu.hasDiskSwap = (val === 1); break
                case "RU":   statsMenu.ramUsedMB       = val; break
                case "RT":   statsMenu.ramTotalMB      = val; break
                case "ZU":   statsMenu.zramUsedMB      = val; break
                case "ZT":   statsMenu.zramTotalMB     = val; break
                case "DSU":  statsMenu.diskSwapUsedMB  = val; break
                case "DST":  statsMenu.diskSwapTotalMB = val; break
                case "RX":      statsMenu.netRxMbps = val; break
                case "CPUTEMP": statsMenu.cpuTemp   = val; break
                case "GPUTEMP": statsMenu.gpuTemp   = val; break
                case "TX": {
                    statsMenu.netTxMbps = val
                    var rx = statsMenu.netRxMbps
                    if (rx > statsMenu.netMaxMbps)
                        statsMenu.netMaxMbps = rx
                    else if (rx < statsMenu.netMaxMbps * 0.08 && statsMenu.netMaxMbps > 1)
                        statsMenu.netMaxMbps = Math.max(1, statsMenu.netMaxMbps * 0.96)
                    var pct = Math.min(100, (rx / statsMenu.netMaxMbps) * 100)
                    statsMenu.netPct = pct
                    statsMenu.pushHistory("net", pct)
                    break
                }
            }
        }
    }

    // Script base: $1 = intervalo en segundos
    readonly property var statsCommand: ["bash", "-c", `
        CONF_FILE="\${XDG_CONFIG_HOME:-$HOME/.config}/cripertoshell/gpu_type.conf"
        mkdir -p "$(dirname "$CONF_FILE")"
        if [ ! -f "$CONF_FILE" ]; then
            if command -v nvidia-smi >/dev/null 2>&1 && nvidia-smi >/dev/null 2>&1; then
                echo "nvidia" > "$CONF_FILE"
            elif ls /sys/class/hwmon/hwmon*/name 2>/dev/null | xargs grep -q "amdgpu" 2>/dev/null; then
                echo "amd" > "$CONF_FILE"
            else
                echo "other" > "$CONF_FILE"
            fi
        fi
        GPU_TYPE=$(cat "$CONF_FILE")

        read_cpu() { awk '/^cpu /{t=$2+$3+$4+$5+$6+$7+$8+$9; print t, $5; exit}' /proc/stat; }
        read_swaps() {
            zu=0; zt=0; dsu=0; dst=0
            while read -r name type size used prio; do
                case "$name" in
                    /dev/zram*) zt=$((zt+size)); zu=$((zu+used));;
                    Filename) ;;
                    *) dst=$((dst+size)); dsu=$((dsu+used));;
                esac
            done < /proc/swaps
            if [ "$zt" -gt 0 ]; then
                zram_pct=$(awk "BEGIN{printf \\"%.1f\\", $zu*100/$zt}")
                zu_mb=$(awk "BEGIN{printf \\"%.0f\\", $zu/1024}")
                zt_mb=$(awk "BEGIN{printf \\"%.0f\\", $zt/1024}")
                za=1
            else
                zram_pct=0; zu_mb=0; zt_mb=0; za=0
            fi
            if [ "$dst" -gt 0 ]; then
                dsk_pct=$(awk "BEGIN{printf \\"%.1f\\", $dsu*100/$dst}")
                dsu_mb=$(awk "BEGIN{printf \\"%.0f\\", $dsu/1024}")
                dst_mb=$(awk "BEGIN{printf \\"%.0f\\", $dst/1024}")
                da=1
            else
                dsk_pct=0; dsu_mb=0; dst_mb=0; da=0
            fi
        }
        read_temps() {
            ct=0
            for hwmon in /sys/class/hwmon/hwmon*; do
                n=$(cat "$hwmon/name" 2>/dev/null)
                if [ "$n" = "k10temp" ] || [ "$n" = "coretemp" ] || [ "$n" = "zenpower" ] || [ "$n" = "acpitz" ]; then
                    t=$(cat "$hwmon/temp1_input" 2>/dev/null)
                    if [ -n "$t" ] && [ "$t" -gt 0 ]; then
                        ct=$(awk "BEGIN{printf \\"%.0f\\", $t/1000}")
                        break
                    fi
                fi
            done
            if [ "$GPU_TYPE" = "amd" ]; then
                gt=0
                for hwmon in /sys/class/hwmon/hwmon*; do
                    n=$(cat "$hwmon/name" 2>/dev/null)
                    if [ "$n" = "amdgpu" ]; then
                        t=$(cat "$hwmon/temp1_input" 2>/dev/null)
                        if [ -n "$t" ] && [ "$t" -gt 0 ]; then
                            gt=$(awk "BEGIN{printf \\"%.0f\\", $t/1000}")
                            break
                        fi
                    fi
                done
            fi
        }
        read_gpu() {
            gpu=0; ga=0; gt=0
            if [ "$GPU_TYPE" = "nvidia" ]; then
                nv=$(nvidia-smi --query-gpu=utilization.gpu,temperature.gpu --format=csv,noheader,nounits 2>/dev/null | head -n1)
                if [ -n "$nv" ]; then
                    ga=1
                    IFS=',' read -r g_util g_temp <<< "$nv"
                    g_util=\${g_util// /}
                    g_temp=\${g_temp// /}
                    [[ "$g_util" =~ ^[0-9]+([.][0-9]+)?$ ]] && gpu=$g_util
                    [[ "$g_temp" =~ ^[0-9]+([.][0-9]+)?$ ]] && gt=$g_temp
                fi
            else
                for f in /sys/class/drm/card*/device/gpu_busy_percent; do
                    [ -r "$f" ] || continue
                    gpu=$(cat "$f" 2>/dev/null)
                    ga=1
                    break
                done
            fi
        }
        prev=$(read_cpu)

        # Interfaz de red: primer iface no-loopback con tráfico
        net_init=$(awk 'NR>2{gsub(/:/," "); if($1!="lo" && ($2+$10)>0){print $1,$2,$10; exit}}' /proc/net/dev)
        if [ -n "$net_init" ]; then
            net_iface=\${net_init%% *}
            net_rest=\${net_init#* }
            prev_rx=\${net_rest% *}
            prev_tx=\${net_rest#* }
        else
            net_iface=""
            prev_rx=0
            prev_tx=0
        fi

        # Lectura inmediata: RAM/ZRAM/GPU sin esperar el sleep inicial
        mt=$(awk '/^MemTotal:/{print $2;exit}' /proc/meminfo)
        ma=$(awk '/^MemAvailable:/{print $2;exit}' /proc/meminfo)
        ram=$(awk "BEGIN{printf \\"%.1f\\", ($mt-$ma)*100/$mt}")
        ru=$(awk "BEGIN{printf \\"%.0f\\", ($mt-$ma)/1024}")
        rt=$(awk "BEGIN{printf \\"%.0f\\", $mt/1024}")
        read_swaps
        read_gpu
        read_temps
        echo "CPU=0 GPU=$gpu RAM=$ram ZRAM=$zram_pct DSK=$dsk_pct GA=$ga ZA=$za DA=$da RU=$ru RT=$rt ZU=$zu_mb ZT=$zt_mb DSU=$dsu_mb DST=$dst_mb RX=0 TX=0 CPUTEMP=$ct GPUTEMP=$gt"

        exec {sleep_fd}<> <(:)
        while :; do
            read -t "$1" -u "$sleep_fd" || :
            cur=$(read_cpu)
            t1=\${prev% *}; i1=\${prev#* }
            t2=\${cur% *};  i2=\${cur#* }
            dt=$((t2-t1)); di=$((i2-i1))
            if [ "$dt" -gt 0 ]; then
                cpu=$(awk "BEGIN{printf \\"%.1f\\", (1-$di/$dt)*100}")
            else
                cpu=0
            fi
            prev=$cur

            # RAM
            mt=$(awk '/^MemTotal:/{print $2;exit}' /proc/meminfo)
            ma=$(awk '/^MemAvailable:/{print $2;exit}' /proc/meminfo)
            ram=$(awk "BEGIN{printf \\"%.1f\\", ($mt-$ma)*100/$mt}")
            ru=$(awk "BEGIN{printf \\"%.0f\\", ($mt-$ma)/1024}")
            rt=$(awk "BEGIN{printf \\"%.0f\\", $mt/1024}")

            # ZRAM y swap en disco separados desde /proc/swaps
            read_swaps

            # GPU
            read_gpu

            # Red
            if [ -n "$net_iface" ]; then
                net_cur=$(awk -v iface="$net_iface" 'NR>2{gsub(/:/," "); if($1==iface){print $2,$10; exit}}' /proc/net/dev)
                if [ -n "$net_cur" ]; then
                    cur_rx=\${net_cur% *}; cur_tx=\${net_cur#* }
                    rx_mbps=$(awk "BEGIN{printf \\"%.2f\\", ($cur_rx-$prev_rx)*8/1048576}")
                    tx_mbps=$(awk "BEGIN{printf \\"%.2f\\", ($cur_tx-$prev_tx)*8/1048576}")
                    prev_rx=$cur_rx; prev_tx=$cur_tx
                else
                    rx_mbps=0; tx_mbps=0
                fi
            else
                rx_mbps=0; tx_mbps=0
            fi

            read_temps
            echo "CPU=$cpu GPU=$gpu RAM=$ram ZRAM=$zram_pct DSK=$dsk_pct GA=$ga ZA=$za DA=$da RU=$ru RT=$rt ZU=$zu_mb ZT=$zt_mb DSU=$dsu_mb DST=$dst_mb RX=$rx_mbps TX=$tx_mbps CPUTEMP=$ct GPUTEMP=$gt"
        done
    `, "--"]

    // Proceso único: corre de fondo continuamente con intervalo dinámico
    Process {
        id: statsProc
        running: statsMenu.visible && (statsMenu.Window.window ? statsMenu.Window.window.visible : false) && statsMenu._isTargetScreen
        Component.onDestruction: running = false
        command: statsMenu.statsCommand.concat([statsMenu.currentInterval.toString()])
        stdout: SplitParser {
            onRead: line => statsMenu.parseLine(line)
        }
    }

    Component.onDestruction: {
        if (statsProc.running) statsProc.running = false
    }

    // Helper para formatear "used / total"
    function fmtMem(usedMB, totalMB) {
        if (totalMB <= 0) return ""
        if (totalMB >= 1024)
            return (usedMB / 1024).toFixed(1) + " / " + (totalMB / 1024).toFixed(1) + " GB"
        return usedMB.toFixed(0) + " / " + totalMB.toFixed(0) + " MB"
    }

    // Componente reutilizable: tarjeta de stat con sparkline
    component StatCard: Item {
        id: card
        property string statName:    ""
        property real   statPct:     0
        property var    statHistory: []
        property bool   available:   true
        property string subtitle:    ""
        property string valueText:   ""

        width:   parent ? parent.width : 0
        height:  available ? 116 : 0
        visible: available

        // Fila superior: nombre + porcentaje
        Text {
            id: nameT
            anchors.left: parent.left
            anchors.top:  parent.top
            text:           card.statName
            color:          Theme.foreground
            font.family:    Theme.fontFamily
            font.pixelSize: Math.round(15 * Theme.fontSizeScale)
            font.weight:    Font.Medium
        }

        Text {
            id: pctT
            anchors.right:    parent.right
            anchors.baseline: nameT.baseline
            text:           card.valueText.length > 0 ? card.valueText : card.statPct.toFixed(0) + "%"
            color:          Theme.foreground
            font.family:    Theme.fontFamily
            font.pixelSize: card.valueText.length > 0 ? Theme.fontSizeBody : Math.round(15 * Theme.fontSizeScale)
            font.weight:    Font.DemiBold
            Behavior on color {
                enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                 ColorAnimation { duration: 180 } }
        }

        // Subtítulo opcional (ej: "4.2 / 16 GB")
        Text {
            id: subT
            anchors.right:     parent.right
            anchors.top:       pctT.bottom
            anchors.topMargin: 1
            visible:        card.subtitle.length > 0
            text:           card.subtitle
            color:          Theme.muted
            font.family:    Theme.fontFamily
            font.pixelSize: Theme.fontSizeBodySecondary
        }

        // Contenedor del gráfico
        Rectangle {
            id: chartBg
            anchors {
                left:   parent.left
                right:  parent.right
                bottom: parent.bottom
            }
            height: 80
            radius: 12
            color:        Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.14)
            border.color: Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.35)
            border.width: 1.5
            clip: true

            Canvas {
                id: chart
                anchors.fill:    parent
                anchors.margins: 6
                renderStrategy:  Canvas.Cooperative
                renderTarget:    Canvas.FramebufferObject

                onPaint: {
                    var ctx = getContext("2d")
                    ctx.reset()
                    var w = width, h = height
                    var hist = card.statHistory
                    var N = statsMenu.historySize
                    if (!hist || hist.length < 2 || w <= 0 || h <= 0) return

                    // Línea guía al 50%
                    ctx.strokeStyle = Qt.rgba(Theme.foreground.r, Theme.foreground.g, Theme.foreground.b, 0.08)
                    ctx.lineWidth   = 1
                    ctx.beginPath()
                    ctx.moveTo(0,   h / 2)
                    ctx.lineTo(w,   h / 2)
                    ctx.stroke()

                    // El historial siempre tiene N valores (pre-llenado con ceros)
                    var step = w / (N - 1)

                    function pt(i) {
                        var v = hist[i]
                        if (v < 0)   v = 0
                        if (v > 100) v = 100
                        var x = i * step
                        var y = h - (v / 100) * h
                        if (y < 1)     y = 1
                        if (y > h - 1) y = h - 1
                        return [x, y]
                    }

                    // Área rellena bajo la curva
                    ctx.fillStyle = Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.28)
                    ctx.beginPath()
                    ctx.moveTo(0, h)
                    for (var i = 0; i < N; i++) {
                        var p = pt(i)
                        ctx.lineTo(p[0], p[1])
                    }
                    ctx.lineTo((N - 1) * step, h)
                    ctx.closePath()
                    ctx.fill()

                    // Línea principal
                    ctx.strokeStyle = Theme.accent
                    ctx.lineWidth   = 2
                    ctx.lineJoin    = "round"
                    ctx.lineCap     = "round"
                    ctx.beginPath()
                    for (var j = 0; j < N; j++) {
                        var q = pt(j)
                        if (j === 0) ctx.moveTo(q[0], q[1])
                        else         ctx.lineTo(q[0], q[1])
                    }
                    ctx.stroke()
                }

                Connections {
                    target: card
                    function onStatHistoryChanged() { chart.requestPaint() }
                }
            }
        }
    }

    // UI
    Column {
        id: content
        anchors {
            top:         parent.top
            left:        parent.left
            right:       parent.right
            topMargin:   32
            leftMargin:  20
            rightMargin: 20
        }
        spacing: 16

        // Header (mismo patrón que RecordingMenu)
        Column {
            width: parent.width
            spacing: 0

            Text {
                width:          parent.width
                text:           I18n.t("gameoverlay.stats.title", "Estadísticas de uso")
                color:          Theme.foreground
                font.family:    Theme.fontFamily
                font.pixelSize: Math.round(19 * Theme.fontSizeScale)
                font.weight:    Font.DemiBold
                bottomPadding:  4
            }
        }

        StatCard {
            statName:    I18n.t("gameoverlay.stats.cpu", "CPU")
            statPct:     statsMenu.cpuPct
            statHistory: statsMenu.cpuHistory
            subtitle:    statsMenu.cpuTemp > 0 ? statsMenu.cpuTemp.toFixed(0) + " °C" : ""
        }

        StatCard {
            statName:    I18n.t("gameoverlay.stats.gpu", "GPU")
            statPct:     statsMenu.gpuPct
            statHistory: statsMenu.gpuHistory
            available:   true
            subtitle:    statsMenu.gpuTemp > 0 ? statsMenu.gpuTemp.toFixed(0) + " °C" : ""
        }

        StatCard {
            statName:    I18n.t("gameoverlay.stats.ram", "RAM")
            statPct:     statsMenu.ramPct
            statHistory: statsMenu.ramHistory
            subtitle:    statsMenu.fmtMem(statsMenu.ramUsedMB, statsMenu.ramTotalMB)
        }

        StatCard {
            statName:    I18n.t("gameoverlay.stats.zram", "ZRAM")
            statPct:     statsMenu.zramPct
            statHistory: statsMenu.zramHistory
            available:   statsMenu.hasZram
            subtitle:    statsMenu.fmtMem(statsMenu.zramUsedMB, statsMenu.zramTotalMB)
        }

        StatCard {
            statName:    I18n.t("gameoverlay.stats.swap", "Swap")
            statPct:     statsMenu.diskSwapPct
            statHistory: statsMenu.diskSwapHistory
            available:   statsMenu.hasDiskSwap
            subtitle:    statsMenu.fmtMem(statsMenu.diskSwapUsedMB, statsMenu.diskSwapTotalMB)
        }

        StatCard {
            statName:    I18n.t("gameoverlay.stats.net", "RED")
            statPct:     statsMenu.netPct
            statHistory: statsMenu.netHistory
            valueText:   "↓ " + statsMenu.netRxMbps.toFixed(2) + "  ↑ " + statsMenu.netTxMbps.toFixed(2) + " Mbps"
        }
    }
}
