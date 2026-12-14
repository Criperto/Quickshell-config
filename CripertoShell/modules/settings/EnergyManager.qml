// EnergyManager.qml — Vista integral "Gestión de energía" para la Config App.
//
// Estructura y patrones de diseño alineados con WallpaperManager y AppLauncherManager:
//   • Componentes estándar: SectionLabel, FormRow, FormSwitch, FormSlider, SegmentedPicker.
//   • Fondo único translúcido de ventana, sin subfondos oscuros intermedios (SettingCard).
//   • Módulos integrados:
//       1. Batería en tiempo real (laptop) o Banner de Corriente Alterna AC (desktop).
//       2. Inactividad y Ahorro de Pantalla: Bloqueo de sesión (loginctl),
//          Atenuación gamma (hyprsunset), Apagado de pantalla (DPMS Lua dispatchers)
//          y Suspensión automática del sistema.
//       3. Inhibidores inteligentes (Multimedia MPRIS, Pantalla completa) y Modo Cafeína.
//       4. Perfiles de energía (powerprofilesctl / CPU governor) y Gamemode.
//       5. Batería, salud y alertas (sólo laptops).
//       6. Historial de porcentaje de batería (sólo laptops).

import "."
import CripertoShell 1.0
import QtQuick
import QtQuick.Layouts
import QtQuick.Effects
import QtQuick.Controls
import Quickshell
import Quickshell.Io
import Quickshell.Widgets

Item {
    id: root

    // Servicios y Singletons
    readonly property var modes: CpuPowerService.modes
    readonly property string currentGovernor: CpuPowerService.currentGovernor
    function modeForKey(k) { return CpuPowerService.modeForKey(k) }

    readonly property var governorOptions: {
        var res = []
        var mList = root.modes || []
        for (var i = 0; i < mList.length; i++) {
            var m = mList[i]
            res.push({
                label: m.labelKey ? I18n.t(m.labelKey) : (m.label || m.key),
                value: m.key
            })
        }
        return res
    }

    Component.onCompleted: {
        CpuPowerService.refresh()
    }

    // Helpers de texto de batería
    function stateLabel() {
        var s = BatteryState.state
        if (s === 1) {
            var w = Math.round(BatteryState.changeRate * 10) / 10
            if (w > 0) return I18n.t("config.energy.charging_watts", "Cargando a %1 W").replace("%1", w)
            return I18n.t("config.energy.charging", "Cargando")
        }
        if (s === 4) return I18n.t("config.energy.full_charge", "Carga completa")
        var wd = Math.abs(Math.round(BatteryState.changeRate * 10) / 10)
        if (wd > 0) return I18n.t("config.energy.discharging_watts", "Descargando a %1 W").replace("%1", wd)
        return I18n.t("config.energy.discharging", "Descargando")
    }

    function timeLabel() {
        if (BatteryState.estimatedSeconds <= 0) return ""
        var h = Math.floor(BatteryState.estimatedSeconds / 3600)
        var m = Math.floor((BatteryState.estimatedSeconds % 3600) / 60)
        if (h > 0 && m > 0) return h + " h " + m + " min"
        if (h > 0)          return h + " h"
        return m + " min"
    }

    // UI Principal
    Flickable {
        anchors.fill: parent
        contentHeight: mainCol.implicitHeight + 36
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        ScrollBar.vertical: CustomScrollBar { id: vbar }

        ColumnLayout {
            id: mainCol
            x: 10
            width: parent.width - 20 - vbar.reservedSpace
            spacing: 10

            // Título
            ColumnLayout {
                Layout.fillWidth: true
                Layout.topMargin: 2
                Layout.bottomMargin: 8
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

            // Sección 1: perfiles de energía y rendimiento
            SettingsHeader {
                topSpacing: 12; bottomSpacing: 6
                title: I18n.t("config.energy.power_mode")
            }

            // Segmented Picker para modos de CPU
            SettingsSegmentedPicker {
                options: root.governorOptions
                currentValue: root.currentGovernor
                onSelected: val => CpuPowerService.setGovernor(val)
            }

            // Modo Rendimiento (Gamemode)
            SettingsRow {
                title: I18n.t("config.energy.gamemode_title", "Modo Rendimiento (Optimización)")
                comment: GamemodeService.isLocked
                    ? I18n.t("config.energy.gamemode_locked_desc", "Activado y bloqueado por el perfil Power-Save del sistema.")
                    : I18n.t("config.energy.gamemode_desc", "Desactiva blur, sombras, animaciones y gaps para optimizar rendimiento.")
                SettingsSwitch {
                    checked: GamemodeService.gamemodeActive
                    enabled: !GamemodeService.isLocked
                    onToggled: if (!GamemodeService.isLocked) GamemodeService.setGamemodeManual(!GamemodeService.gamemodeManual)
                }
            }

            // Conmutación automática según fuente (solo en Laptops)
            SettingsRow {
                visible: BatteryState.hasBattery
                title: I18n.t("config.energy.auto_profile_title")
                comment: I18n.t("config.energy.auto_profile_desc")
                SettingsSwitch {
                    checked: EnergyConfig.autoSwitchProfiles
                    onToggled: EnergyConfig.autoSwitchProfiles = !EnergyConfig.autoSwitchProfiles
                }
            }

            SettingsSlider {
                visible: BatteryState.hasBattery && EnergyConfig.autoSwitchProfiles
                Layout.leftMargin: 12
                title: I18n.t("config.energy.low_battery_profile_label")
                value: EnergyConfig.lowBatteryProfileThreshold
                minVal: 10
                maxVal: 40
                stepSize: 5
                suffix: "%"
                onMoved: newVal => EnergyConfig.lowBatteryProfileThreshold = Math.round(newVal)
            }

            // Sección 2: inactividad y ahorro de pantalla
            SettingsHeader {
                topSpacing: 12; bottomSpacing: 6
                title: I18n.t("config.energy.screen_and_idle")
            }

            // 1. Bloqueo de sesión
            SettingsRow {
                title: I18n.t("config.energy.lock_idle_title")
                comment: I18n.t("config.energy.lock_idle_desc")
                SettingsSwitch {
                    checked: EnergyConfig.lockEnabled
                    onToggled: EnergyConfig.lockEnabled = !EnergyConfig.lockEnabled
                }
            }

            SettingsSlider {
                visible: EnergyConfig.lockEnabled
                Layout.leftMargin: 12
                title: I18n.t("config.energy.lock_idle_title")
                value: EnergyConfig.lockTimeout
                minVal: 5
                maxVal: 120
                stepSize: 5
                suffix: " " + I18n.t("config.energy.minutes_suffix")
                onMoved: newVal => EnergyConfig.lockTimeout = Math.round(newVal)
            }

            // 2. Atenuación de pantalla con hyprsunset
            SettingsRow {
                title: I18n.t("config.energy.dim_idle_title")
                comment: I18n.t("config.energy.dim_idle_desc")
                SettingsSwitch {
                    checked: EnergyConfig.dimEnabled
                    onToggled: {
                        EnergyConfig.dimEnabled = !EnergyConfig.dimEnabled
                        if (EnergyConfig.dimEnabled && EnergyConfig.dimTimeout === 0) {
                            EnergyConfig.setDimTimeout(2)
                        }
                    }
                }
            }

            SettingsSlider {
                visible: EnergyConfig.dimEnabled
                Layout.leftMargin: 12
                title: I18n.t("config.energy.dim_idle_title")
                value: EnergyConfig.dimTimeout
                minVal: 1
                maxVal: 60
                stepSize: 1
                suffix: " " + I18n.t("config.energy.minutes_suffix")
                onMoved: newVal => EnergyConfig.setDimTimeout(Math.round(newVal))
            }

            SettingsSlider {
                visible: EnergyConfig.dimEnabled
                Layout.leftMargin: 12
                title: I18n.t("config.energy.dim_gamma_title")
                value: EnergyConfig.dimGamma
                minVal: 15
                maxVal: 70
                stepSize: 5
                suffix: "%"
                onMoved: newVal => EnergyConfig.dimGamma = Math.round(newVal)
            }

            // 3. Apagado de pantalla (DPMS Lua dispatchers)
            SettingsRow {
                title: I18n.t("config.energy.dpms_idle_title")
                comment: I18n.t("config.energy.dpms_idle_desc")
                SettingsSwitch {
                    checked: EnergyConfig.dpmsEnabled
                    onToggled: {
                        EnergyConfig.dpmsEnabled = !EnergyConfig.dpmsEnabled
                        if (EnergyConfig.dpmsEnabled && EnergyConfig.dpmsTimeout === 0) {
                            EnergyConfig.setDpmsTimeout(EnergyConfig.dimEnabled ? (EnergyConfig.dimTimeout + 3) : 5)
                        }
                    }
                }
            }

            SettingsSlider {
                visible: EnergyConfig.dpmsEnabled
                Layout.leftMargin: 12
                title: I18n.t("config.energy.dpms_idle_title")
                value: EnergyConfig.dpmsTimeout
                minVal: 2
                maxVal: 120
                stepSize: 2
                suffix: " " + I18n.t("config.energy.minutes_suffix")
                onMoved: newVal => EnergyConfig.setDpmsTimeout(Math.round(newVal))
            }

            // 4. Suspensión automática del sistema
            SettingsRow {
                title: I18n.t("config.energy.sleep_idle_title")
                comment: I18n.t("config.energy.sleep_idle_desc")
                SettingsSwitch {
                    checked: EnergyConfig.sleepEnabled
                    onToggled: {
                        EnergyConfig.sleepEnabled = !EnergyConfig.sleepEnabled
                        if (EnergyConfig.sleepEnabled && EnergyConfig.sleepTimeout === 0) {
                            EnergyConfig.setSleepTimeout(EnergyConfig.dpmsEnabled ? (EnergyConfig.dpmsTimeout + 5) : 15)
                        }
                    }
                }
            }

            SettingsRow {
                visible: EnergyConfig.sleepEnabled
                Layout.leftMargin: 12
                title: I18n.t("config.energy.direct_suspend")
                comment: I18n.t("config.energy.direct_suspend_comment", "Pasa a reposo directamente sin apagar antes la pantalla por separado")
                SettingsSwitch {
                    checked: EnergyConfig.directSuspend
                    onToggled: EnergyConfig.directSuspend = !EnergyConfig.directSuspend
                }
            }

            SettingsSlider {
                visible: EnergyConfig.sleepEnabled
                Layout.leftMargin: 12
                title: I18n.t("config.energy.sleep_idle_title")
                value: EnergyConfig.sleepTimeout
                minVal: 5
                maxVal: 180
                stepSize: 5
                suffix: " " + I18n.t("config.energy.minutes_suffix")
                onMoved: newVal => EnergyConfig.setSleepTimeout(Math.round(newVal))
            }

            // Sección 2: inhibidores y modo cafeína
            SettingsHeader {
                topSpacing: 12; bottomSpacing: 6
                title: I18n.t("config.energy.inhibitors_header")
            }

            // Modo Cafeína
            SettingsRow {
                title: I18n.t("config.energy.caffeine_title")
                comment: I18n.t("config.energy.caffeine_desc")
                SettingsSwitch {
                    checked: EnergyConfig.caffeineEnabled
                    onToggled: EnergyConfig.caffeineEnabled = !EnergyConfig.caffeineEnabled
                }
            }

            ColumnLayout {
                visible: EnergyConfig.caffeineEnabled
                Layout.fillWidth: true
                Layout.leftMargin: 12
                spacing: 6

                Text {
                    text: I18n.t("config.energy.caffeine_timer_label")
                    color: Theme.muted
                    font { pixelSize: 11; family: Theme.fontFamily }
                }

                SettingsSegmentedPicker {
                    options: [
                        { label: I18n.t("config.energy.caffeine_indefinite"), value: "0" },
                        { label: "30 " + I18n.t("config.energy.minutes_suffix"), value: "30" },
                        { label: "1 h", value: "60" },
                        { label: "2 h", value: "120" }
                    ]
                    currentValue: EnergyConfig.caffeineTimer.toString()
                    onSelected: val => EnergyConfig.caffeineTimer = parseInt(val)
                }
            }

            // Inhibición por Multimedia (MPRIS)
            SettingsRow {
                title: I18n.t("config.energy.inhibit_media")
                comment: I18n.t("config.energy.inhibit_media_comment", "Prevent sleep or dimming while music or videos are playing")
                SettingsSwitch {
                    checked: EnergyConfig.inhibitOnMedia
                    onToggled: EnergyConfig.inhibitOnMedia = !EnergyConfig.inhibitOnMedia
                }
            }

            // Inhibición por Pantalla Completa
            SettingsRow {
                title: I18n.t("config.energy.inhibit_fullscreen")
                comment: I18n.t("config.energy.inhibit_fullscreen_comment", "Prevent the screen from turning off when an app or game is fullscreen")
                SettingsSwitch {
                    checked: EnergyConfig.inhibitOnFullscreen
                    onToggled: EnergyConfig.inhibitOnFullscreen = !EnergyConfig.inhibitOnFullscreen
                }
            }

            // SECCIÓN 4: BATERÍA, SALUD Y ALERTAS (Sólo Laptops)
            SettingsHeader {
                topSpacing: 12; bottomSpacing: 6
                visible: BatteryState.hasBattery
                title: I18n.t("config.energy.battery_header")
            }

            // Estado de Batería en tiempo real
            RowLayout {
                visible: BatteryState.hasBattery
                Layout.fillWidth: true
                Layout.bottomMargin: 4
                spacing: 12

                Text {
                    text: BatteryState.hasBattery
                        ? Math.round(BatteryState.percentage) + "%"
                        : "—"
                    color: Theme.text
                    font { family: Theme.fontFamilyRounded; pixelSize: 36; bold: true }
                    Layout.alignment: Qt.AlignVCenter
                }

                Item { Layout.fillWidth: true }

                Item {
                    id: pillItem
                    width: 54; height: 26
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
                                enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                                ColorAnimation { duration: 400 }
                            }
                        }

                        Rectangle {
                            id: pillFill
                            width: Math.max(0, Math.min(parent.width, parent.width * (BatteryState.percentage / 100)))
                            height: parent.height
                            anchors.left: parent.left
                            color: BatteryState.state === 1 ? Theme.color1 : Theme.color15
                            Behavior on width {
                                enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                                NumberAnimation { duration: 600; easing.type: Easing.InOutQuad }
                            }
                        }
                    }
                }
            }

            Text {
                visible: BatteryState.hasBattery
                Layout.fillWidth: true
                Layout.bottomMargin: 8
                text: {
                    var lbl = root.stateLabel()
                    var t   = root.timeLabel()
                    if (t === "") return lbl
                    if (BatteryState.state === 1) return I18n.t("config.energy.time_to_full", "%1 · %2 para completar").replace("%1", lbl).replace("%2", t)
                    return I18n.t("config.energy.time_remaining", "%1 · %2 restantes").replace("%1", lbl).replace("%2", t)
                }
                color: Theme.muted
                font { family: Theme.fontFamily; pixelSize: 12 }
            }

            // Atenuación por baja batería
            SettingsRow {
                visible: BatteryState.hasBattery
                title: I18n.t("config.energy.dim_low_battery_title")
                comment: I18n.t("config.energy.dim_low_battery_desc")
                SettingsSwitch {
                    checked: EnergyConfig.dimOnLowBattery
                    onToggled: EnergyConfig.dimOnLowBattery = !EnergyConfig.dimOnLowBattery
                }
            }

            SettingsSlider {
                visible: BatteryState.hasBattery && EnergyConfig.dimOnLowBattery
                Layout.leftMargin: 12
                title: I18n.t("config.energy.dim_low_battery_title")
                value: EnergyConfig.lowBatteryDimThreshold
                minVal: 10
                maxVal: 35
                stepSize: 5
                suffix: "%"
                onMoved: newVal => EnergyConfig.lowBatteryDimThreshold = Math.round(newVal)
            }

            // Notificación de batería baja
            SettingsSlider {
                visible: BatteryState.hasBattery
                title: I18n.t("config.energy.low_battery_threshold")
                value: EnergyConfig.lowBatteryNotifyThreshold
                minVal: 10
                maxVal: 35
                stepSize: 5
                suffix: "%"
                onMoved: newVal => EnergyConfig.lowBatteryNotifyThreshold = Math.round(newVal)
            }

            // Acción en batería crítica
            SettingsSlider {
                visible: BatteryState.hasBattery
                title: I18n.t("config.energy.critical_battery_threshold")
                value: EnergyConfig.criticalBatteryThreshold
                minVal: 3
                maxVal: 12
                stepSize: 1
                suffix: "% (" + EnergyConfig.criticalBatteryAction + ")"
                onMoved: newVal => EnergyConfig.criticalBatteryThreshold = Math.round(newVal)
            }

            // Límite de carga de batería
            SettingsRow {
                visible: BatteryState.hasBattery
                title: I18n.t("config.energy.charge_limit_title")
                comment: PowerManagementService.hasChargeLimitSupport
                    ? I18n.t("config.energy.charge_limit_desc")
                    : I18n.t("config.energy.charge_limit_unsupported")
                SettingsSwitch {
                    checked: EnergyConfig.chargeLimitEnabled
                    enabled: PowerManagementService.hasChargeLimitSupport
                    onToggled: EnergyConfig.chargeLimitEnabled = !EnergyConfig.chargeLimitEnabled
                }
            }

            SettingsSlider {
                visible: BatteryState.hasBattery && EnergyConfig.chargeLimitEnabled && PowerManagementService.hasChargeLimitSupport
                Layout.leftMargin: 12
                title: I18n.t("config.energy.charge_limit_title")
                value: EnergyConfig.chargeLimitValue
                minVal: 60
                maxVal: 100
                stepSize: 5
                suffix: "%"
                onMoved: newVal => EnergyConfig.chargeLimitValue = Math.round(newVal)
            }

            // SECCIÓN 5: HISTORIAL DE BATERÍA (Sólo Laptops)
            SettingsHeader {
                topSpacing: 12; bottomSpacing: 6
                visible: BatteryState.hasBattery
                title: I18n.t("config.energy.battery_history") + " · " + I18n.t("config.energy.current_session")
            }

            Rectangle {
                visible: BatteryState.hasBattery
                Layout.fillWidth: true
                Layout.bottomMargin: 8
                implicitHeight: 160
                radius: 10
                color: "transparent"
                border.color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.08)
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
                            color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.05)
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
                        leftMargin: 28; rightMargin: 8; topMargin: 8; bottomMargin: 24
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

                        var step = w / (N - 1)

                        function pt(i) {
                            var v = hist[i]
                            if (v < 0)   v = 0
                            if (v > 100) v = 100
                            return [i * step, h - (v / 100) * h]
                        }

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

                Row {
                    anchors {
                        bottom: parent.bottom; left: parent.left; right: parent.right
                        leftMargin: 28; rightMargin: 8; bottomMargin: 4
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
