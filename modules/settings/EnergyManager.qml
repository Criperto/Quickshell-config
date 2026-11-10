// EnergyManager.qml — Vista "Gestión de energía" para la Config App.
//
// Muestra:
//   • Porcentaje en tiempo real + píldora de estado (copiada del BatteryApplet).
//   • Texto de estado: cargando/descargando + watts + tiempo estimado.
//   • Selector de modo de energía (governor) con 3 botones segmentados.
//   • Gráfico de historial de porcentaje de batería (canvas, estilo StatsMenu).

import "."
import quickshell 1.0
import QtQuick
import QtQuick.Layouts
import QtQuick.Effects
import QtQuick.Controls
import Quickshell
import Quickshell.Io
import Quickshell.Widgets

Item {
    id: root

    // ── Governor ──────────────────────────────────────────────────────────────
    readonly property var modes: CpuPowerService.modes
    readonly property string currentGovernor: CpuPowerService.currentGovernor
    function modeForKey(k) { return CpuPowerService.modeForKey(k) }

    Component.onCompleted: {
        CpuPowerService.refresh()
    }

    component FormSwitch: Rectangle {
        id: sw
        property bool checked: false
        property bool enabled: true
        signal toggled()

        width: 38; height: 20; radius: 10
        color: sw.checked
            ? Qt.hsva(Theme.success.hsvHue, Theme.success.hsvSaturation, Theme.success.hsvValue, 0.75)
            : Qt.hsva(Theme.muted.hsvHue, Theme.muted.hsvSaturation, Theme.muted.hsvValue, 0.4)
        Behavior on color {
            enabled: Theme.animationsEnabled
             ColorAnimation { duration: 200 } }

        Rectangle {
            width: 14; height: 14; radius: 7; color: Theme.text
            anchors.verticalCenter: parent.verticalCenter
            x: sw.checked ? parent.width - width - 3 : 3
            Behavior on x {
                enabled: Theme.animationsEnabled
                 NumberAnimation { duration: 200; easing.type: Easing.OutCubic } }
        }

        MouseArea {
            anchors.fill: parent
            cursorShape: sw.enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
            enabled: sw.enabled
            onClicked: sw.toggled()
        }
    }

    // El historial vive en BatteryState (persiste aunque ConfigApp esté cerrado)
    // BatteryState.batteryHistory    → array de porcentajes
    // BatteryState.batteryTimestamps → array de timestamps (Date.now())

    // ── Helpers de texto (igual que BatteryApplet) ────────────────────────────
    function stateLabel() {
        var s = BatteryState.state
        if (s === 1) {
            var w = Math.round(BatteryState.changeRate * 10) / 10
            if (w > 0) return "Cargando a " + w + " W"
            return "Cargando"
        }
        if (s === 4) return "Carga completa"
        var wd = Math.abs(Math.round(BatteryState.changeRate * 10) / 10)
        if (wd > 0) return "Descargando a " + wd + " W"
        return "Descargando"
    }

    function timeLabel() {
        if (BatteryState.estimatedSeconds <= 0) return ""
        var h = Math.floor(BatteryState.estimatedSeconds / 3600)
        var m = Math.floor((BatteryState.estimatedSeconds % 3600) / 60)
        if (h > 0 && m > 0) return h + " h " + m + " min"
        if (h > 0)          return h + " h"
        return m + " min"
    }

    // ── UI ────────────────────────────────────────────────────────────────────
    Flickable {
        anchors.fill: parent
        contentHeight: mainCol.implicitHeight + 24
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        ScrollBar.vertical: CustomScrollBar { id: vbar }

        ColumnLayout {
            id: mainCol
            x: 10
            width: parent.width - 20 - vbar.reservedSpace
            spacing: 0

            // ── Título ────────────────────────────────────────────────────
            ColumnLayout {
                Layout.fillWidth: true
                Layout.topMargin: 2
                Layout.bottomMargin: 20
                spacing: 4

                Text {
                    text: I18n.t("config.energy.title")
                    color: Theme.text
                    font { pixelSize: 22; bold: true; family: Theme.fontFamilyDisplay }
                }
                Text {
                    text: I18n.t("config.energy.subtitle")
                    color: Theme.muted
                    font { pixelSize: 11; family: Theme.fontFamily }
                }
            }

            // ── Fila: porcentaje + píldora de estado ─────────────────────
            RowLayout {
                visible: BatteryState.hasBattery
                Layout.fillWidth: true
                Layout.bottomMargin: 6
                spacing: 12

                // Porcentaje grande
                Text {
                    text: BatteryState.hasBattery
                        ? Math.round(BatteryState.percentage) + "%"
                        : "—"
                    color: Theme.text
                    font { family: Theme.fontFamilyRounded; pixelSize: 42; bold: true }
                    Layout.alignment: Qt.AlignVCenter
                }

                Item { Layout.fillWidth: true }

                // Píldora (misma lógica que BatteryApplet)
                Item {
                    id: pillItem
                    width: 62; height: 30
                    visible: BatteryState.hasBattery
                    Layout.alignment: Qt.AlignVCenter

                    ClippingRectangle {
                        anchors.fill: parent
                        radius: height / 2

                        Rectangle {
                            anchors.fill: parent
                            color: BatteryState.state === 1
                                ? Qt.hsva(Theme.color1.hsvHue, Theme.color1.hsvSaturation, Theme.color1.hsvValue * 0.50, 1)
                                : Qt.hsva(Theme.color15.hsvHue, Theme.color15.hsvSaturation, Theme.color15.hsvValue * 0.40, 1)
                            Behavior on color {
                                enabled: Theme.animationsEnabled
                                 ColorAnimation { duration: 400 } }
                        }

                        Rectangle {
                            id: pillFill
                            width:  Math.max(0, Math.min(parent.width, parent.width * (BatteryState.percentage / 100)))
                            height: parent.height
                            anchors.left: parent.left
                            color: BatteryState.state === 1 ? Theme.color1 : Theme.color15
                            Behavior on width {
                                enabled: Theme.animationsEnabled
                                 NumberAnimation { duration: 600; easing.type: Easing.InOutQuad } }
                            Behavior on color {
                                enabled: Theme.animationsEnabled
                                 ColorAnimation { duration: 400 } }
                        }

                        // Split-zone: mismo patrón que BatteryApplet (splitZone)
                        Item {
                            id: pillSplitZone
                            anchors.fill: parent

                            readonly property color fillColor:  BatteryState.state === 1 ? Theme.color1 : Theme.color15
                            readonly property color emptyColor: Qt.hsva(fillColor.hsvHue, fillColor.hsvSaturation,
                                                                   fillColor.hsvValue * (BatteryState.state === 1 ? 0.50 : 0.40), 1)
                            readonly property color colOnFill:  (0.299*fillColor.r  + 0.587*fillColor.g  + 0.114*fillColor.b)  > 0.5 ? "#111111" : "#ffffff"
                            readonly property color colOnEmpty: (0.299*emptyColor.r + 0.587*emptyColor.g + 0.114*emptyColor.b) > 0.5 ? "#111111" : "#ffffff"

                            // Zona izquierda (sobre el relleno)
                            Item {
                                clip: true; x: 0; y: 0
                                width: pillFill.width; height: parent.height
                                Image {
                                    x: (pillItem.width - 16) / 2
                                    anchors.verticalCenter: parent.verticalCenter
                                    width: 16; height: 16; sourceSize: Qt.size(16, 16)
                                    source: Theme.iconsPath + "bolt.svg"
                                    opacity: BatteryState.state === 1 ? 1 : 0
                                    visible: opacity > 0
                                    Behavior on opacity {
                                        enabled: Theme.animationsEnabled
                                         NumberAnimation { duration: 300 } }
                                    layer.enabled: true
                                    layer.effect: MultiEffect {
                                        colorization: 1.0
                                        colorizationColor: pillSplitZone.colOnFill
                                    }
                                }
                            }
                            // Zona derecha (sobre el vacío)
                            Item {
                                clip: true
                                x: pillFill.width; y: 0
                                width: pillItem.width - pillFill.width; height: parent.height
                                Image {
                                    x: (pillItem.width - 16) / 2 - parent.x
                                    anchors.verticalCenter: parent.verticalCenter
                                    width: 16; height: 16; sourceSize: Qt.size(16, 16)
                                    source: Theme.iconsPath + "bolt.svg"
                                    opacity: BatteryState.state === 1 ? 1 : 0
                                    visible: opacity > 0
                                    Behavior on opacity {
                                        enabled: Theme.animationsEnabled
                                         NumberAnimation { duration: 300 } }
                                    layer.enabled: true
                                    layer.effect: MultiEffect {
                                        colorization: 1.0
                                        colorizationColor: pillSplitZone.colOnEmpty
                                    }
                                }
                            }
                        }
                    }
                }
            }

            // ── Texto de estado ───────────────────────────────────────────
            Text {
                visible: BatteryState.hasBattery
                Layout.fillWidth: true
                Layout.bottomMargin: 20
                text: {
                    var lbl = root.stateLabel()
                    var t   = root.timeLabel()
                    if (t === "") return lbl
                    if (BatteryState.state === 1) return lbl + " · " + t + " para completar"
                    return lbl + " · " + t + " restantes"
                }
                color: Theme.muted
                font { family: Theme.fontFamily; pixelSize: 12 }
                wrapMode: Text.WordWrap
            }

            // ── Separador ─────────────────────────────────────────────────
            Rectangle {
                visible: BatteryState.hasBattery
                Layout.fillWidth: true; height: 1
                Layout.bottomMargin: 20
                color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.10)
            }

            // ── Sección label MODO DE ENERGÍA ─────────────────────────────
            RowLayout {
                Layout.fillWidth: true
                Layout.bottomMargin: 10
                spacing: 6

                Image {
                    width: 13; height: 13; sourceSize: Qt.size(13, 13)
                    source: Theme.iconsPath + "power-saver.svg"
                    layer.enabled: true
                    layer.effect: MultiEffect { colorization: 1.0; colorizationColor: Theme.muted }
                }
                Text {
                    text: I18n.t("config.energy.power_mode")
                    color: Theme.muted
                    font {
                        pixelSize: 9; bold: true; family: Theme.fontFamily
                        capitalization: Font.AllUppercase; letterSpacing: 1.2
                    }
                }
                Item { Layout.fillWidth: true }
            }

            // ── Botones segmentados de modo ───────────────────────────────
            RowLayout {
                Layout.fillWidth: true
                Layout.bottomMargin: 24
                spacing: 8

                Repeater {
                    model: root.modes

                    delegate: Rectangle {
                        required property var modelData
                        required property int index

                        readonly property bool isCurrent: root.currentGovernor === modelData.key || root.currentGovernor === modelData.legacyKey

                        Layout.fillWidth: true
                        implicitHeight: 42
                        radius: 9

                        color: isCurrent
                            ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.18)
                            : (modeBtn.containsMouse
                                ? Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.07)
                                : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.04))

                        border.color: isCurrent
                            ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.60)
                            : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.10)
                        border.width: isCurrent ? 1.5 : 1

                        Behavior on color       {
                            enabled: Theme.animationsEnabled
                             ColorAnimation { duration: 150 } }
                        Behavior on border.color {
                            enabled: Theme.animationsEnabled
                             ColorAnimation { duration: 150 } }

                        HoverHandler { id: modeBtn }

                        ColumnLayout {
                            anchors.centerIn: parent
                            spacing: 4

                            Image {
                                Layout.alignment: Qt.AlignHCenter
                                width: 16; height: 16; sourceSize: Qt.size(16, 16)
                                source: Theme.iconsPath + modelData.icon
                                layer.enabled: true
                                layer.effect: MultiEffect {
                                    colorization: 1.0
                                    colorizationColor: isCurrent ? Theme.accent : Theme.muted
                                }
                            }

                            Text {
                                Layout.alignment: Qt.AlignHCenter
                                Layout.maximumWidth: parent.parent.width - 12
                                text: modelData.labelKey ? I18n.t(modelData.labelKey) : (modelData.label || modelData.key)
                                elide: Text.ElideRight
                                maximumLineCount: 1
                                color: isCurrent ? Theme.accent : Theme.text
                                font { family: Theme.fontFamily; pixelSize: 10; bold: isCurrent }
                                Behavior on color {
                                    enabled: Theme.animationsEnabled
                                     ColorAnimation { duration: 150 } }
                            }
                        }

                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                CpuPowerService.setGovernor(modelData.key)
                            }
                        }
                    }
                }
            }

            // ── Fila de Modo Rendimiento (Gamemode) ────────────────────────
            RowLayout {
                Layout.fillWidth: true
                Layout.bottomMargin: 24
                spacing: 12

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 4

                    Text {
                        text: I18n.t("config.energy.gamemode_title", "Modo Rendimiento (Optimización)")
                        color: Theme.text
                        font { pixelSize: 13; bold: true; family: Theme.fontFamily }
                    }
                    Text {
                        text: GamemodeService.isLocked
                            ? I18n.t("config.energy.gamemode_locked_desc", "Activado y bloqueado por el perfil Power-Save del sistema.")
                            : I18n.t("config.energy.gamemode_desc", "Desactiva blur, esquinas redondeadas, sombras, animaciones y gaps para optimizar rendimiento.")
                        color: Theme.muted
                        font { pixelSize: 10; family: Theme.fontFamily }
                        Layout.fillWidth: true
                        wrapMode: Text.WordWrap
                    }
                }

                FormSwitch {
                    id: gamemodeSw
                    checked: GamemodeService.gamemodeActive
                    enabled: !GamemodeService.isLocked
                    opacity: enabled ? 1.0 : 0.5
                    onToggled: GamemodeService.setGamemodeManual(Theme.animationsEnabled)
                }
            }

            // ── Separador ─────────────────────────────────────────────────
            Rectangle {
                visible: BatteryState.hasBattery
                Layout.fillWidth: true; height: 1
                Layout.bottomMargin: 20
                color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.10)
            }

            // ── Sección label HISTORIAL ────────────────────────────────────
            RowLayout {
                visible: BatteryState.hasBattery
                Layout.fillWidth: true
                Layout.bottomMargin: 10
                spacing: 6

                Image {
                    width: 13; height: 13; sourceSize: Qt.size(13, 13)
                    source: Theme.iconsPath + "chart-line.svg"
                    layer.enabled: true
                    layer.effect: MultiEffect { colorization: 1.0; colorizationColor: Theme.muted }
                }
                Text {
                    text: I18n.t("config.energy.battery_history")
                    color: Theme.muted
                    font {
                        pixelSize: 9; bold: true; family: Theme.fontFamily
                        capitalization: Font.AllUppercase; letterSpacing: 1.2
                    }
                }
                Item { Layout.fillWidth: true }
                Text {
                    text: I18n.t("config.energy.current_session")
                    color: Theme.muted
                    font { pixelSize: 9; family: Theme.fontFamily }
                    opacity: 0.55
                }
            }

            // ── Gráfico de historial ──────────────────────────────────────
            Rectangle {
                visible: BatteryState.hasBattery
                Layout.fillWidth: true
                Layout.bottomMargin: 8
                implicitHeight: 160
                radius: 12
                color: Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.07)
                border.color: Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.22)
                border.width: 1
                clip: true

                // Líneas guía horizontales
                Repeater {
                    model: [25, 50, 75, 100]
                    delegate: Item {
                        required property int modelData
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.bottom: parent.bottom
                        anchors.bottomMargin: (modelData / 100) * (parent.height - 24) + 12
                        height: 1

                        Rectangle {
                            anchors.fill: parent
                            color: Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.06)
                        }

                        Text {
                            anchors.left: parent.left
                            anchors.leftMargin: 6
                            anchors.verticalCenter: parent.verticalCenter
                            text: modelData + "%"
                            color: Theme.muted
                            opacity: 0.45
                            font { pixelSize: 8; family: Theme.fontFamily }
                        }
                    }
                }

                Canvas {
                    id: batteryChart
                    anchors {
                        fill: parent
                        leftMargin:   28
                        rightMargin:  8
                        topMargin:    8
                        bottomMargin: 24
                    }
                    renderStrategy: Canvas.Cooperative
                    renderTarget:   Canvas.FramebufferObject

                    onPaint: {
                        var ctx = getContext("2d")
                        ctx.reset()
                        var w    = width
                        var h    = height
                        var hist = BatteryState.batteryHistory
                        var N    = hist.length
                        if (!hist || N < 2 || w <= 0 || h <= 0) return

                        // Filtrar ceros del pre-llenado inicial
                        var firstReal = 0
                        for (var k = 0; k < N; k++) { if (hist[k] > 0) { firstReal = k; break } }

                        var step = w / (N - 1)

                        function pt(i) {
                            var v = hist[i]
                            if (v < 0)   v = 0
                            if (v > 100) v = 100
                            return [i * step, h - (v / 100) * h]
                        }

                        // Degradado de relleno
                        var grad = ctx.createLinearGradient(0, 0, 0, h)
                        grad.addColorStop(0,   Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.35))
                        grad.addColorStop(1,   Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.03))
                        ctx.fillStyle = grad
                        ctx.beginPath()
                        ctx.moveTo(0, h)
                        for (var i = 0; i < N; i++) {
                            var p = pt(i)
                            if (i === 0) ctx.lineTo(p[0], p[1])
                            else         ctx.lineTo(p[0], p[1])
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

                        // Punto al final (valor actual)
                        var last = pt(N - 1)
                        ctx.fillStyle = Theme.accent
                        ctx.beginPath()
                        ctx.arc(last[0], last[1], 4, 0, 2 * Math.PI)
                        ctx.fill()
                    }

                    Connections {
                        target: BatteryState
                        function onBatteryHistoryChanged() { batteryChart.requestPaint() }
                    }
                }

                // Eje X con etiquetas de tiempo
                Row {
                    anchors {
                        bottom: parent.bottom
                        left:   parent.left
                        right:  parent.right
                        leftMargin:  28
                        rightMargin: 8
                        bottomMargin: 4
                    }
                    spacing: 0

                    Repeater {
                        model: 5
                        delegate: Item {
                            required property int index
                            width: (batteryChart.width) / 4
                            height: 14

                            Text {
                                anchors.horizontalCenter: parent.horizontalCenter
                                text: {
                                    var tArr = BatteryState.batteryTimestamps
                                    if (tArr.length < 2) return ""
                                    var N    = tArr.length
                                    var idx  = Math.round(index * (N - 1) / 4)
                                    idx = Math.max(0, Math.min(N - 1, idx))
                                    var ms = tArr[idx]
                                    if (!ms) return ""
                                    var d = new Date(ms)
                                    var hh = d.getHours().toString().padStart(2, "0")
                                    var mm = d.getMinutes().toString().padStart(2, "0")
                                    return hh + ":" + mm
                                }
                                color: Theme.muted
                                opacity: 0.55
                                font { pixelSize: 8; family: Theme.fontFamily }
                                horizontalAlignment: Text.AlignHCenter
                            }
                        }
                    }
                }

                // Mensaje cuando no hay datos reales
                Text {
                    anchors.centerIn: parent
                    visible: {
                        var h = BatteryState.batteryHistory
                        if (!h || h.length === 0) return true
                        for (var i = 0; i < h.length; i++) if (h[i] > 0) return false
                        return true
                    }
                    text: I18n.t("config.energy.gathering_data")
                    color: Theme.muted
                    opacity: 0.55
                    font { pixelSize: 11; family: Theme.fontFamily }
                }
            }

        }
    }
}
