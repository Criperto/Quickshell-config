// EnergyManager.qml — Vista integral "Gestión de energía" para la Config App.
//
// Módulos integrados:
//   • Batería en tiempo real + píldora animada (en laptops) o banner AC (en desktop).
//   • Inactividad y Ahorro de Pantalla: Bloqueo (loginctl), Atenuación (hyprsunset gamma),
//     Apagado (DPMS Lua dispatchers) y Suspensión automática (systemctl suspend).
//   • Inhibidores inteligentes (Pantalla completa, MPRIS) y Modo Cafeína con temporizador.
//   • Perfiles de energía (powerprofilesctl) y optimización Gamemode.
//   • Salud de batería, notificaciones y límites de carga sysfs.
//   • Gráfico de historial de porcentaje de batería.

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

    // ── Servicios y Singletons ────────────────────────────────────────────────
    readonly property var modes: CpuPowerService.modes
    readonly property string currentGovernor: CpuPowerService.currentGovernor
    function modeForKey(k) { return CpuPowerService.modeForKey(k) }

    Component.onCompleted: {
        CpuPowerService.refresh()
    }

    // ── Componentes Reutilizables de Interfaz ──────────────────────────────────

    // 1. Switch Moderno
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
            enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
            ColorAnimation { duration: 180 }
        }

        Rectangle {
            width: 14; height: 14; radius: 7; color: Theme.text
            anchors.verticalCenter: parent.verticalCenter
            x: sw.checked ? parent.width - width - 3 : 3
            Behavior on x {
                enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                NumberAnimation { duration: 180; easing.type: Easing.OutCubic }
            }
        }

        MouseArea {
            anchors.fill: parent
            cursorShape: sw.enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
            enabled: sw.enabled
            onClicked: sw.toggled()
        }
    }

    // ── Helpers de texto de batería ───────────────────────────────────────────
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

    // ── UI Principal ──────────────────────────────────────────────────────────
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
            spacing: 0

            // ── Título ────────────────────────────────────────────────────────
            ColumnLayout {
                Layout.fillWidth: true
                Layout.topMargin: 2
                Layout.bottomMargin: 18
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

            // ── Banner Batería (Laptop) o AC Fijo (Desktop) ───────────────────
            // 1. Modo Laptop con batería
            RowLayout {
                visible: BatteryState.hasBattery
                Layout.fillWidth: true
                Layout.bottomMargin: 6
                spacing: 12

                Text {
                    text: BatteryState.hasBattery
                        ? Math.round(BatteryState.percentage) + "%"
                        : "—"
                    color: Theme.text
                    font { family: Theme.fontFamilyRounded; pixelSize: 42; bold: true }
                    Layout.alignment: Qt.AlignVCenter
                }

                Item { Layout.fillWidth: true }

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
                Layout.bottomMargin: 16
                text: {
                    var lbl = root.stateLabel()
                    var t   = root.timeLabel()
                    if (t === "") return lbl
                    if (BatteryState.state === 1) return lbl + " · " + t + " para completar"
                    return lbl + " · " + t + " restantes"
                }
                color: Theme.muted
                font { family: Theme.fontFamily; pixelSize: 12 }
            }

            // 2. Modo Torre / PC de escritorio (Sin batería física)
            Rectangle {
                visible: !BatteryState.hasBattery
                Layout.fillWidth: true
                Layout.bottomMargin: 16
                implicitHeight: 48
                radius: 10
                color: Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.08)
                border.color: Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.20)
                border.width: 1

                RowLayout {
                    anchors.fill: parent
                    anchors.margins: 12
                    spacing: 10

                    Image {
                        width: 18; height: 18; sourceSize: Qt.size(18, 18)
                        source: Theme.iconsPath + "computer.svg"
                        layer.enabled: true
                        layer.effect: MultiEffect { colorization: 1.0; colorizationColor: Theme.accent }
                    }

                    Text {
                        text: I18n.t("config.energy.desktop_ac_banner")
                        color: Theme.text
                        font { family: Theme.fontFamily; pixelSize: 12; bold: true }
                        Layout.fillWidth: true
                    }

                    Rectangle {
                        implicitWidth: 84; implicitHeight: 22; radius: 11
                        color: Qt.rgba(Theme.success.r, Theme.success.g, Theme.success.b, 0.16)
                        border.color: Qt.rgba(Theme.success.r, Theme.success.g, Theme.success.b, 0.40)
                        border.width: 1
                        Text {
                            anchors.centerIn: parent
                            text: "AC ONLINE"
                            color: Theme.success
                            font { family: Theme.fontFamily; pixelSize: 9; bold: true }
                        }
                    }
                }
            }

            // ── SECCIÓN 1: INACTIVIDAD Y AHORRO DE PANTALLA ────────────────────
            EnergySectionHeader {
                iconSource: Theme.iconsPath + "monitor.svg"
                title: I18n.t("config.energy.screen_and_idle")
            }

            Rectangle {
                Layout.fillWidth: true
                radius: 12
                color: Qt.rgba(Theme.surface.r, Theme.surface.g, Theme.surface.b, 0.35)
                border.color: Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.08)
                border.width: 1
                implicitHeight: idleCardCol.implicitHeight + 24
                Layout.bottomMargin: 14

                ColumnLayout {
                    id: idleCardCol
                    anchors {
                        left: parent.left; right: parent.right; top: parent.top
                        margins: 12
                    }
                    spacing: 14

                    // 1. Bloqueo de sesión tras inactividad
                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 12

                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 2
                            Text {
                                text: I18n.t("config.energy.lock_idle_title")
                                color: Theme.text
                                font { family: Theme.fontFamily; pixelSize: 12; bold: true }
                            }
                            Text {
                                text: I18n.t("config.energy.lock_idle_desc")
                                color: Theme.muted
                                font { family: Theme.fontFamily; pixelSize: 10 }
                                wrapMode: Text.WordWrap
                                Layout.fillWidth: true
                            }
                        }

                        RowLayout {
                            spacing: 8
                            visible: EnergyConfig.lockEnabled
                            Text {
                                text: EnergyConfig.lockTimeout + " " + I18n.t("config.energy.minutes_suffix")
                                color: Theme.accent
                                font { family: Theme.fontFamily; pixelSize: 11; bold: true }
                            }
                            EnergySlider {
                                value: EnergyConfig.lockTimeout
                                from: 5; to: 120; stepSize: 5
                                onMoved: (v) => EnergyConfig.lockTimeout = v
                            }
                        }

                        FormSwitch {
                            checked: EnergyConfig.lockEnabled
                            onToggled: EnergyConfig.lockEnabled = !EnergyConfig.lockEnabled
                        }
                    }

                    Rectangle { Layout.fillWidth: true; height: 1; color: Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.06) }

                    // 2. Atenuación de pantalla con hyprsunset
                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 12

                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 2
                            Text {
                                text: I18n.t("config.energy.dim_idle_title")
                                color: Theme.text
                                font { family: Theme.fontFamily; pixelSize: 12; bold: true }
                            }
                            Text {
                                text: I18n.t("config.energy.dim_idle_desc")
                                color: Theme.muted
                                font { family: Theme.fontFamily; pixelSize: 10 }
                                wrapMode: Text.WordWrap
                                Layout.fillWidth: true
                            }
                        }

                        RowLayout {
                            spacing: 8
                            visible: EnergyConfig.dimEnabled
                            Text {
                                text: (EnergyConfig.dimTimeout > 0 ? (EnergyConfig.dimTimeout + " " + I18n.t("config.energy.minutes_suffix")) : "Off")
                                color: Theme.accent
                                font { family: Theme.fontFamily; pixelSize: 11; bold: true }
                            }
                            EnergySlider {
                                value: EnergyConfig.dimTimeout
                                from: 1; to: 60; stepSize: 1
                                onMoved: (v) => EnergyConfig.setDimTimeout(v)
                            }
                        }

                        FormSwitch {
                            checked: EnergyConfig.dimEnabled
                            onToggled: {
                                EnergyConfig.dimEnabled = !EnergyConfig.dimEnabled
                                if (EnergyConfig.dimEnabled && EnergyConfig.dimTimeout === 0) {
                                    EnergyConfig.setDimTimeout(2)
                                }
                            }
                        }
                    }

                    // Sub-control: Gamma de atenuación
                    RowLayout {
                        visible: EnergyConfig.dimEnabled
                        Layout.fillWidth: true
                        Layout.leftMargin: 12
                        spacing: 12

                        Text {
                            text: I18n.t("config.energy.dim_gamma_title")
                            color: Theme.muted
                            font { family: Theme.fontFamily; pixelSize: 11 }
                            Layout.fillWidth: true
                        }

                        Text {
                            text: EnergyConfig.dimGamma + "%"
                            color: Theme.accent
                            font { family: Theme.fontFamily; pixelSize: 11; bold: true }
                        }

                        EnergySlider {
                            value: EnergyConfig.dimGamma
                            from: 15; to: 70; stepSize: 5
                            onMoved: (v) => EnergyConfig.dimGamma = v
                        }
                    }

                    Rectangle { Layout.fillWidth: true; height: 1; color: Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.06) }

                    // 3. Apagado de pantalla (DPMS)
                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 12

                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 2
                            Text {
                                text: I18n.t("config.energy.dpms_idle_title")
                                color: Theme.text
                                font { family: Theme.fontFamily; pixelSize: 12; bold: true }
                            }
                            Text {
                                text: I18n.t("config.energy.dpms_idle_desc")
                                color: Theme.muted
                                font { family: Theme.fontFamily; pixelSize: 10 }
                                wrapMode: Text.WordWrap
                                Layout.fillWidth: true
                            }
                        }

                        RowLayout {
                            spacing: 8
                            visible: EnergyConfig.dpmsEnabled
                            Text {
                                text: (EnergyConfig.dpmsTimeout > 0 ? (EnergyConfig.dpmsTimeout + " " + I18n.t("config.energy.minutes_suffix")) : "Off")
                                color: Theme.accent
                                font { family: Theme.fontFamily; pixelSize: 11; bold: true }
                            }
                            EnergySlider {
                                value: EnergyConfig.dpmsTimeout
                                from: 2; to: 120; stepSize: 2
                                onMoved: (v) => EnergyConfig.setDpmsTimeout(v)
                            }
                        }

                        FormSwitch {
                            checked: EnergyConfig.dpmsEnabled
                            onToggled: {
                                EnergyConfig.dpmsEnabled = !EnergyConfig.dpmsEnabled
                                if (EnergyConfig.dpmsEnabled && EnergyConfig.dpmsTimeout === 0) {
                                    EnergyConfig.setDpmsTimeout(EnergyConfig.dimEnabled ? (EnergyConfig.dimTimeout + 3) : 5)
                                }
                            }
                        }
                    }

                    Rectangle { Layout.fillWidth: true; height: 1; color: Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.06) }

                    // 4. Suspensión automática del sistema
                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 12

                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 2
                            Text {
                                text: I18n.t("config.energy.sleep_idle_title")
                                color: Theme.text
                                font { family: Theme.fontFamily; pixelSize: 12; bold: true }
                            }
                            Text {
                                text: I18n.t("config.energy.sleep_idle_desc")
                                color: Theme.muted
                                font { family: Theme.fontFamily; pixelSize: 10 }
                                wrapMode: Text.WordWrap
                                Layout.fillWidth: true
                            }
                        }

                        RowLayout {
                            spacing: 8
                            visible: EnergyConfig.sleepEnabled
                            Text {
                                text: (EnergyConfig.sleepTimeout > 0 ? (EnergyConfig.sleepTimeout + " " + I18n.t("config.energy.minutes_suffix")) : "Off")
                                color: Theme.accent
                                font { family: Theme.fontFamily; pixelSize: 11; bold: true }
                            }
                            EnergySlider {
                                value: EnergyConfig.sleepTimeout
                                from: 5; to: 180; stepSize: 5
                                onMoved: (v) => EnergyConfig.setSleepTimeout(v)
                            }
                        }

                        FormSwitch {
                            checked: EnergyConfig.sleepEnabled
                            onToggled: {
                                EnergyConfig.sleepEnabled = !EnergyConfig.sleepEnabled
                                if (EnergyConfig.sleepEnabled && EnergyConfig.sleepTimeout === 0) {
                                    EnergyConfig.setSleepTimeout(EnergyConfig.dpmsEnabled ? (EnergyConfig.dpmsTimeout + 5) : 15)
                                }
                            }
                        }
                    }

                    // Opción inline: Suspender directo sin apagar pantalla
                    RowLayout {
                        visible: EnergyConfig.sleepEnabled
                        Layout.fillWidth: true
                        Layout.leftMargin: 12
                        spacing: 10

                        Text {
                            text: I18n.t("config.energy.direct_suspend")
                            color: Theme.muted
                            font { family: Theme.fontFamily; pixelSize: 10 }
                            Layout.fillWidth: true
                        }

                        FormSwitch {
                            checked: EnergyConfig.directSuspend
                            onToggled: EnergyConfig.directSuspend = !EnergyConfig.directSuspend
                        }
                    }
                }
            }

            // ── SECCIÓN 2: INHIBIDORES Y MODO CAFEÍNA ─────────────────────────
            EnergySectionHeader {
                iconSource: Theme.iconsPath + "coffee.svg"
                title: I18n.t("config.energy.inhibitors_header")
            }

            Rectangle {
                Layout.fillWidth: true
                radius: 12
                color: Qt.rgba(Theme.surface.r, Theme.surface.g, Theme.surface.b, 0.35)
                border.color: Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.08)
                border.width: 1
                implicitHeight: inhibCardCol.implicitHeight + 24
                Layout.bottomMargin: 14

                ColumnLayout {
                    id: inhibCardCol
                    anchors {
                        left: parent.left; right: parent.right; top: parent.top
                        margins: 12
                    }
                    spacing: 14

                    // Modo Cafeína
                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 12

                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 2
                            Text {
                                text: I18n.t("config.energy.caffeine_title")
                                color: Theme.text
                                font { family: Theme.fontFamily; pixelSize: 12; bold: true }
                            }
                            Text {
                                text: I18n.t("config.energy.caffeine_desc")
                                color: Theme.muted
                                font { family: Theme.fontFamily; pixelSize: 10 }
                                wrapMode: Text.WordWrap
                                Layout.fillWidth: true
                            }
                        }

                        FormSwitch {
                            checked: EnergyConfig.caffeineEnabled
                            onToggled: EnergyConfig.caffeineEnabled = !EnergyConfig.caffeineEnabled
                        }
                    }

                    // Temporizador de Cafeína (Indefinido, 30m, 1h, 2h)
                    RowLayout {
                        visible: EnergyConfig.caffeineEnabled
                        Layout.fillWidth: true
                        Layout.leftMargin: 12
                        spacing: 8

                        Text {
                            text: I18n.t("config.energy.caffeine_timer_label")
                            color: Theme.muted
                            font { family: Theme.fontFamily; pixelSize: 10 }
                            Layout.fillWidth: true
                        }

                        Repeater {
                            model: [
                                { label: I18n.t("config.energy.caffeine_indefinite"), val: 0 },
                                { label: "30 " + I18n.t("config.energy.minutes_suffix"), val: 30 },
                                { label: "1 h", val: 60 },
                                { label: "2 h", val: 120 }
                            ]
                            delegate: Rectangle {
                                required property var modelData
                                implicitWidth: 64; implicitHeight: 24; radius: 6
                                color: EnergyConfig.caffeineTimer === modelData.val
                                    ? Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.22)
                                    : Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.05)
                                border.color: EnergyConfig.caffeineTimer === modelData.val
                                    ? Theme.accent
                                    : Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.12)
                                border.width: 1

                                Text {
                                    anchors.centerIn: parent
                                    text: modelData.label
                                    color: EnergyConfig.caffeineTimer === modelData.val ? Theme.accent : Theme.muted
                                    font { family: Theme.fontFamily; pixelSize: 9; bold: EnergyConfig.caffeineTimer === modelData.val }
                                }

                                MouseArea {
                                    anchors.fill: parent
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: EnergyConfig.caffeineTimer = modelData.val
                                }
                            }
                        }
                    }

                    Rectangle { Layout.fillWidth: true; height: 1; color: Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.06) }

                    // Inhibición por Multimedia
                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 12

                        Image {
                            width: 14; height: 14; sourceSize: Qt.size(14, 14)
                            source: Theme.iconsPath + "music-note.svg"
                            layer.enabled: true
                            layer.effect: MultiEffect { colorization: 1.0; colorizationColor: Theme.muted }
                        }

                        Text {
                            text: I18n.t("config.energy.inhibit_media")
                            color: Theme.text
                            font { family: Theme.fontFamily; pixelSize: 11 }
                            Layout.fillWidth: true
                        }

                        FormSwitch {
                            checked: EnergyConfig.inhibitOnMedia
                            onToggled: EnergyConfig.inhibitOnMedia = !EnergyConfig.inhibitOnMedia
                        }
                    }

                    // Inhibición por Pantalla Completa
                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 12

                        Image {
                            width: 14; height: 14; sourceSize: Qt.size(14, 14)
                            source: Theme.iconsPath + "movie.svg"
                            layer.enabled: true
                            layer.effect: MultiEffect { colorization: 1.0; colorizationColor: Theme.muted }
                        }

                        Text {
                            text: I18n.t("config.energy.inhibit_fullscreen")
                            color: Theme.text
                            font { family: Theme.fontFamily; pixelSize: 11 }
                            Layout.fillWidth: true
                        }

                        FormSwitch {
                            checked: EnergyConfig.inhibitOnFullscreen
                            onToggled: EnergyConfig.inhibitOnFullscreen = !EnergyConfig.inhibitOnFullscreen
                        }
                    }
                }
            }

            // ── SECCIÓN 3: PERFILES DE ENERGÍA Y RENDIMIENTO ──────────────────
            EnergySectionHeader {
                iconSource: Theme.iconsPath + "power-saver.svg"
                title: I18n.t("config.energy.power_mode")
            }

            // Botones segmentados de perfil CPU
            RowLayout {
                Layout.fillWidth: true
                Layout.bottomMargin: 14
                spacing: 8

                Repeater {
                    model: root.modes
                    delegate: Rectangle {
                        required property var modelData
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

                        Behavior on color {
                            enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                            ColorAnimation { duration: 150 }
                        }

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
                            }
                        }

                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: CpuPowerService.setGovernor(modelData.key)
                        }
                    }
                }
            }

            // Modo Rendimiento (Gamemode)
            RowLayout {
                Layout.fillWidth: true
                Layout.bottomMargin: 14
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
                    checked: GamemodeService.gamemodeActive
                    enabled: !GamemodeService.isLocked
                    opacity: enabled ? 1.0 : 0.5
                    onToggled: GamemodeService.setGamemodeManual(Theme.animationsEnabled)
                }
            }

            // Conmutación automática según fuente (solo en Laptops)
            Rectangle {
                visible: BatteryState.hasBattery
                Layout.fillWidth: true
                radius: 12
                color: Qt.rgba(Theme.surface.r, Theme.surface.g, Theme.surface.b, 0.35)
                border.color: Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.08)
                border.width: 1
                implicitHeight: autoProfCol.implicitHeight + 20
                Layout.bottomMargin: 14

                ColumnLayout {
                    id: autoProfCol
                    anchors {
                        left: parent.left; right: parent.right; top: parent.top
                        margins: 12
                    }
                    spacing: 12

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 12

                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 2
                            Text {
                                text: I18n.t("config.energy.auto_profile_title")
                                color: Theme.text
                                font { family: Theme.fontFamily; pixelSize: 12; bold: true }
                            }
                            Text {
                                text: I18n.t("config.energy.auto_profile_desc")
                                color: Theme.muted
                                font { family: Theme.fontFamily; pixelSize: 10 }
                                wrapMode: Text.WordWrap
                                Layout.fillWidth: true
                            }
                        }

                        FormSwitch {
                            checked: EnergyConfig.autoSwitchProfiles
                            onToggled: EnergyConfig.autoSwitchProfiles = !EnergyConfig.autoSwitchProfiles
                        }
                    }

                    RowLayout {
                        visible: EnergyConfig.autoSwitchProfiles
                        Layout.fillWidth: true
                        Layout.leftMargin: 10
                        spacing: 12

                        Text {
                            text: I18n.t("config.energy.low_battery_profile_label")
                            color: Theme.muted
                            font { family: Theme.fontFamily; pixelSize: 10 }
                            Layout.fillWidth: true
                        }

                        Text {
                            text: EnergyConfig.lowBatteryProfileThreshold + "%"
                            color: Theme.accent
                            font { family: Theme.fontFamily; pixelSize: 11; bold: true }
                        }

                        EnergySlider {
                            value: EnergyConfig.lowBatteryProfileThreshold
                            from: 10; to: 40; stepSize: 5
                            onMoved: (v) => EnergyConfig.lowBatteryProfileThreshold = v
                        }
                    }
                }
            }

            // ── SECCIÓN 4: BATERÍA, SALUD Y ALERTAS (Sólo Laptops) ─────────────
            EnergySectionHeader {
                visible: BatteryState.hasBattery
                iconSource: Theme.iconsPath + "health-and-safety.svg"
                title: I18n.t("config.energy.battery_header")
            }

            Rectangle {
                visible: BatteryState.hasBattery
                Layout.fillWidth: true
                radius: 12
                color: Qt.rgba(Theme.surface.r, Theme.surface.g, Theme.surface.b, 0.35)
                border.color: Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.08)
                border.width: 1
                implicitHeight: healthCol.implicitHeight + 20
                Layout.bottomMargin: 14

                ColumnLayout {
                    id: healthCol
                    anchors {
                        left: parent.left; right: parent.right; top: parent.top
                        margins: 12
                    }
                    spacing: 14

                    // Atenuación por baja batería
                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 12

                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 2
                            Text {
                                text: I18n.t("config.energy.dim_low_battery_title")
                                color: Theme.text
                                font { family: Theme.fontFamily; pixelSize: 12; bold: true }
                            }
                            Text {
                                text: I18n.t("config.energy.dim_low_battery_desc")
                                color: Theme.muted
                                font { family: Theme.fontFamily; pixelSize: 10 }
                                wrapMode: Text.WordWrap
                                Layout.fillWidth: true
                            }
                        }

                        RowLayout {
                            spacing: 8
                            visible: EnergyConfig.dimOnLowBattery
                            Text {
                                text: EnergyConfig.lowBatteryDimThreshold + "%"
                                color: Theme.accent
                                font { family: Theme.fontFamily; pixelSize: 11; bold: true }
                            }
                            EnergySlider {
                                value: EnergyConfig.lowBatteryDimThreshold
                                from: 10; to: 35; stepSize: 5
                                onMoved: (v) => EnergyConfig.lowBatteryDimThreshold = v
                            }
                        }

                        FormSwitch {
                            checked: EnergyConfig.dimOnLowBattery
                            onToggled: EnergyConfig.dimOnLowBattery = !EnergyConfig.dimOnLowBattery
                        }
                    }

                    Rectangle { Layout.fillWidth: true; height: 1; color: Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.06) }

                    // Notificación de batería baja
                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 12

                        Text {
                            text: I18n.t("config.energy.low_battery_threshold")
                            color: Theme.text
                            font { family: Theme.fontFamily; pixelSize: 11 }
                            Layout.fillWidth: true
                        }

                        Text {
                            text: EnergyConfig.lowBatteryNotifyThreshold + "%"
                            color: Theme.accent
                            font { family: Theme.fontFamily; pixelSize: 11; bold: true }
                        }

                        EnergySlider {
                            value: EnergyConfig.lowBatteryNotifyThreshold
                            from: 10; to: 35; stepSize: 5
                            onMoved: (v) => EnergyConfig.lowBatteryNotifyThreshold = v
                        }
                    }

                    Rectangle { Layout.fillWidth: true; height: 1; color: Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.06) }

                    // Acción en batería crítica
                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 12

                        Text {
                            text: I18n.t("config.energy.critical_battery_threshold")
                            color: Theme.text
                            font { family: Theme.fontFamily; pixelSize: 11 }
                            Layout.fillWidth: true
                        }

                        Text {
                            text: EnergyConfig.criticalBatteryThreshold + "% (" + EnergyConfig.criticalBatteryAction + ")"
                            color: Theme.color15 // Alerta rojo/naranja
                            font { family: Theme.fontFamily; pixelSize: 11; bold: true }
                        }

                        EnergySlider {
                            value: EnergyConfig.criticalBatteryThreshold
                            from: 3; to: 12; stepSize: 1
                            onMoved: (v) => EnergyConfig.criticalBatteryThreshold = v
                        }
                    }

                    Rectangle { Layout.fillWidth: true; height: 1; color: Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.06) }

                    // Límite de carga de batería
                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 12

                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 2
                            Text {
                                text: I18n.t("config.energy.charge_limit_title")
                                color: Theme.text
                                font { family: Theme.fontFamily; pixelSize: 12; bold: true }
                            }
                            Text {
                                text: PowerManagementService.hasChargeLimitSupport
                                    ? I18n.t("config.energy.charge_limit_desc")
                                    : I18n.t("config.energy.charge_limit_unsupported")
                                color: Theme.muted
                                font { family: Theme.fontFamily; pixelSize: 10 }
                                wrapMode: Text.WordWrap
                                Layout.fillWidth: true
                            }
                        }

                        RowLayout {
                            spacing: 8
                            visible: EnergyConfig.chargeLimitEnabled && PowerManagementService.hasChargeLimitSupport
                            Text {
                                text: EnergyConfig.chargeLimitValue + "%"
                                color: Theme.accent
                                font { family: Theme.fontFamily; pixelSize: 11; bold: true }
                            }
                            EnergySlider {
                                value: EnergyConfig.chargeLimitValue
                                from: 60; to: 100; stepSize: 5
                                onMoved: (v) => EnergyConfig.chargeLimitValue = v
                            }
                        }

                        FormSwitch {
                            checked: EnergyConfig.chargeLimitEnabled
                            enabled: PowerManagementService.hasChargeLimitSupport
                            opacity: enabled ? 1.0 : 0.4
                            onToggled: EnergyConfig.chargeLimitEnabled = !EnergyConfig.chargeLimitEnabled
                        }
                    }
                }
            }

            // ── SECCIÓN 5: HISTORIAL DE BATERÍA (Sólo Laptops) ────────────────
            EnergySectionHeader {
                visible: BatteryState.hasBattery
                iconSource: Theme.iconsPath + "chart-line.svg"
                title: I18n.t("config.energy.battery_history")
                extraText: I18n.t("config.energy.current_session")
            }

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
