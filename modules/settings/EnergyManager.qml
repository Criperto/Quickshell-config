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

    // ── Componentes de Formulario Reutilizables (Estándar Config App) ─────────

    // 1. Etiqueta de Sección con separador sutil
    component SectionLabel: ColumnLayout {
        id: secLbl
        property string label: ""
        Layout.fillWidth: true
        spacing: 0

        Item { Layout.fillWidth: true; height: 12 }

        Text {
            text: secLbl.label
            color: Theme.accent
            font {
                pixelSize: 11
                bold: true
                family: Theme.fontFamily
                capitalization: Font.AllUppercase
                letterSpacing: 1.2
            }
        }

        Item { Layout.fillWidth: true; height: 4 }

        Rectangle {
            Layout.fillWidth: true
            height: 1
            color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.08)
        }

        Item { Layout.fillWidth: true; height: 6 }
    }

    // 2. Fila de formulario con fondo transparente y borde sutil
    component FormRow: Rectangle {
        id: row
        property string title: ""
        property string comment: ""
        property bool active: true
        Layout.fillWidth: true
        implicitHeight: comment !== "" ? 54 : 44
        radius: 8
        color: "transparent"
        border.color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.06)
        border.width: 1
        opacity: active ? 1.0 : 0.45

        default property alias content: rowContent.data

        RowLayout {
            anchors.fill: parent
            anchors.leftMargin: 12
            anchors.rightMargin: 12
            spacing: 10

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 2
                Text {
                    text: row.title
                    color: Theme.text
                    font { pixelSize: 13; family: Theme.fontFamily }
                }
                Text {
                    visible: row.comment !== ""
                    text: row.comment
                    color: Theme.muted
                    elide: Text.ElideRight
                    Layout.fillWidth: true
                    font { pixelSize: 11; family: Theme.fontFamily }
                }
            }

            RowLayout {
                id: rowContent
                Layout.alignment: Qt.AlignRight | Qt.AlignVCenter
                spacing: 8
            }
        }
    }

    // 3. Switch estilo píldora estándar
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
            ColorAnimation { duration: 200 }
        }

        Rectangle {
            width: 14; height: 14; radius: 7; color: Theme.text
            anchors.verticalCenter: parent.verticalCenter
            x: sw.checked ? parent.width - width - 3 : 3
            Behavior on x {
                enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                NumberAnimation { duration: 200; easing.type: Easing.OutCubic }
            }
        }

        MouseArea {
            anchors.fill: parent
            cursorShape: sw.enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
            enabled: sw.enabled
            onClicked: sw.toggled()
        }
    }

    // 4. Slider estándar (ancho completo con DragHandler + click-to-seek y stepSize)
    component FormSlider: ColumnLayout {
        id: sl
        property string title: ""
        property string comment: ""
        property int value: 0
        property int minVal: 0
        property int maxVal: 100
        property int stepSize: 1
        property bool active: true
        property string suffix: ""
        property string customValueText: ""
        signal valChanged(int newVal)

        width: parent ? parent.width : implicitWidth
        Layout.fillWidth: true
        spacing: 6
        opacity: active ? 1.0 : 0.45

        RowLayout {
            Layout.fillWidth: true
            Text {
                Layout.fillWidth: true
                text: sl.title
                color: Theme.text
                font { pixelSize: 13; family: Theme.fontFamily }
            }
            Text {
                text: sl.customValueText !== "" ? sl.customValueText : (sl.value + sl.suffix)
                color: Theme.accent
                font { pixelSize: 12; bold: true; family: Theme.fontFamily }
            }
        }

        Item {
            id: track
            readonly property real frac: (sl.value - sl.minVal) / Math.max(1, (sl.maxVal - sl.minVal))
            Layout.fillWidth: true
            Layout.preferredHeight: 6
            Layout.topMargin: 4
            Layout.leftMargin: 3
            Layout.rightMargin: 3

            Rectangle {
                anchors.fill: parent; radius: 3
                color: Qt.hsva(Theme.muted.hsvHue, Theme.muted.hsvSaturation, Theme.muted.hsvValue, 0.16)
            }
            Rectangle {
                width: Math.max(height, track.frac * track.width)
                height: parent.height; radius: 3
                color: Theme.accent
            }
            Rectangle {
                id: knob
                z: 1
                width: 8; height: 18; radius: 4
                anchors.verticalCenter: parent.verticalCenter
                x: track.frac * track.width - 4
                color: Theme.color2
                scale: kDrag.active ? 1.3 : (hKnob.hovered ? 1.15 : 1.0)
                Behavior on scale {
                    enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                    NumberAnimation { duration: 120; easing.type: Easing.OutBack }
                }

                HoverHandler { id: hKnob }
                DragHandler {
                    id: kDrag
                    target: null
                    xAxis.enabled: true
                    yAxis.enabled: false
                    enabled: sl.active
                    onCentroidChanged: {
                        if (active) {
                            var nx = Math.max(0, Math.min(track.width, centroid.position.x + knob.x + 4))
                            var frac = nx / track.width
                            var rawVal = sl.minVal + frac * (sl.maxVal - sl.minVal)
                            var steps = Math.round((rawVal - sl.minVal) / Math.max(1, sl.stepSize))
                            var newVal = sl.minVal + steps * sl.stepSize
                            newVal = Math.max(sl.minVal, Math.min(sl.maxVal, newVal))
                            sl.valChanged(newVal)
                        }
                    }
                }
                MouseArea {
                    anchors.fill: parent
                    acceptedButtons: Qt.NoButton
                    cursorShape: sl.active ? Qt.SizeHorCursor : Qt.ArrowCursor
                }
            }

            MouseArea {
                anchors.fill: parent
                cursorShape: sl.active ? Qt.PointingHandCursor : Qt.ArrowCursor
                enabled: sl.active
                onClicked: mouse => {
                    var frac = Math.max(0, Math.min(1, mouse.x / track.width))
                    var rawVal = sl.minVal + frac * (sl.maxVal - sl.minVal)
                    var steps = Math.round((rawVal - sl.minVal) / Math.max(1, sl.stepSize))
                    var newVal = sl.minVal + steps * sl.stepSize
                    newVal = Math.max(sl.minVal, Math.min(sl.maxVal, newVal))
                    sl.valChanged(newVal)
                }
            }
        }

        Text {
            visible: sl.comment !== ""
            text: sl.comment
            color: Theme.muted
            Layout.fillWidth: true
            wrapMode: Text.WordWrap
            font { pixelSize: 11; family: Theme.fontFamily }
        }
    }

    // 5. Selector segmentado fluido (SpringAnimation)
    component SegmentedPicker: Rectangle {
        id: picker
        property var options: []
        property string currentValue: ""
        property bool active: true
        signal selected(string value)

        Layout.fillWidth: true
        implicitHeight: 32
        radius: 10
        color: Qt.hsva(Theme.surface.hsvHue, Theme.surface.hsvSaturation, Theme.surface.hsvValue + 0.04, 0.35)
        border.color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.08)
        border.width: 1
        clip: true

        property var segmentRefs: []

        readonly property int activeIndex: {
            for (var i = 0; i < options.length; i++) {
                if (options[i].value === currentValue) return i
            }
            return -1
        }

        property bool isLoaded: false

        Component.onCompleted: {
            Qt.callLater(function() {
                picker.isLoaded = true
            })
        }

        Rectangle {
            id: activeIndicator
            z: 1
            height: parent.height - 4
            radius: 8
            anchors.verticalCenter: parent.verticalCenter
            color: picker.active
                ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.14)
                : Qt.hsva(Theme.muted.hsvHue, Theme.muted.hsvSaturation, Theme.muted.hsvValue, 0.08)
            border.color: picker.active
                ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.25)
                : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.10)
            border.width: 1

            readonly property var activeRef: picker.segmentRefs[picker.activeIndex] ?? null

            property real idealX: activeRef ? activeRef.x + enumRow.x : 2
            property real idealWidth: activeRef ? activeRef.width : 0

            Behavior on idealX {
                enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive && picker.isLoaded
                SpringAnimation {
                    spring: 4.5
                    damping: 0.35
                    mass: 0.65
                    epsilon: 0.25
                }
            }
            Behavior on idealWidth {
                enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive && picker.isLoaded
                SpringAnimation {
                    spring: 4.5
                    damping: 0.35
                    mass: 0.65
                    epsilon: 0.25
                }
            }

            readonly property real leftBound: 2
            readonly property real rightBound: Math.max(leftBound, parent ? parent.width - 2 : 2)
            readonly property real visualLeft: Math.max(leftBound, idealX)
            readonly property real visualRight: Math.min(rightBound, idealX + idealWidth)

            x: visualLeft
            width: Math.max(0, visualRight - visualLeft)
        }

        RowLayout {
            id: enumRow
            anchors.fill: parent
            anchors.margins: 2
            spacing: 4

            Repeater {
                model: picker.options
                delegate: Rectangle {
                    id: segmentBtn
                    required property var modelData
                    required property int index
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    color: "transparent"

                    readonly property bool selected: modelData.value === picker.currentValue

                    Component.onCompleted: {
                        var refs = picker.segmentRefs.slice()
                        refs[index] = segmentBtn
                        picker.segmentRefs = refs
                    }

                    Item {
                        id: segmentTextClip
                        anchors {
                            left: parent.left
                            right: parent.right
                            verticalCenter: parent.verticalCenter
                            leftMargin: 6
                            rightMargin: 6
                        }
                        height: parent.height
                        clip: true

                        readonly property bool overflows: segmentLbl.implicitWidth > width
                        readonly property real gap: 24
                        readonly property real stride: segmentLbl.implicitWidth + gap
                        property real offset: 0

                        SequentialAnimation on offset {
                            running: segmentTextClip.overflows
                            loops: GamemodeService.gamemodeActive ? 0 : Animation.Infinite
                            PauseAnimation { duration: 1500 }
                            NumberAnimation {
                                from: 0; to: -segmentTextClip.stride
                                duration: segmentTextClip.stride * 16
                                easing.type: Easing.Linear
                            }
                        }

                        Text {
                            id: segmentLbl
                            x: segmentTextClip.overflows ? segmentTextClip.offset : (parent.width - implicitWidth) / 2
                            anchors.verticalCenter: parent.verticalCenter
                            text: modelData.label
                            color: segmentBtn.selected
                                ? Theme.accent
                                : Theme.muted
                            font { pixelSize: 11; bold: segmentBtn.selected; family: Theme.fontFamily }
                            Behavior on color {
                                enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                                ColorAnimation { duration: 120 }
                            }
                            onTextChanged: segmentTextClip.offset = 0
                        }

                        Text {
                            x: segmentTextClip.offset + segmentTextClip.stride
                            anchors.verticalCenter: parent.verticalCenter
                            visible: segmentTextClip.overflows
                            text: segmentLbl.text
                            color: segmentLbl.color
                            font: segmentLbl.font
                        }
                    }

                    MouseArea {
                        anchors.fill: parent
                        cursorShape: picker.active ? Qt.PointingHandCursor : Qt.ArrowCursor
                        enabled: picker.active
                        onClicked: {
                            picker.selected(modelData.value)
                        }
                    }
                }
            }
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
            spacing: 10

            // ── Título ────────────────────────────────────────────────────────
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

            // ── Banner Batería (Laptop) o AC Fijo (Desktop) ───────────────────
            // 1. Modo Laptop con batería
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
                    if (BatteryState.state === 1) return lbl + " · " + t + " para completar"
                    return lbl + " · " + t + " restantes"
                }
                color: Theme.muted
                font { family: Theme.fontFamily; pixelSize: 12 }
            }

            // 2. Modo Torre / PC de escritorio (Sin batería física)
            FormRow {
                visible: !BatteryState.hasBattery
                title: I18n.t("config.energy.desktop_ac_banner")
                comment: "Fuente continua conectada · Optimizado para estaciones de trabajo fijas"

                Rectangle {
                    implicitWidth: 84
                    implicitHeight: 22
                    radius: 11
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

            // ── SECCIÓN 1: INACTIVIDAD Y AHORRO DE PANTALLA ────────────────────
            SectionLabel {
                label: I18n.t("config.energy.screen_and_idle")
            }

            // 1. Bloqueo de sesión
            FormRow {
                title: I18n.t("config.energy.lock_idle_title")
                comment: I18n.t("config.energy.lock_idle_desc")
                FormSwitch {
                    checked: EnergyConfig.lockEnabled
                    onToggled: EnergyConfig.lockEnabled = !EnergyConfig.lockEnabled
                }
            }

            FormSlider {
                visible: EnergyConfig.lockEnabled
                Layout.leftMargin: 12
                title: I18n.t("config.energy.lock_idle_title")
                value: EnergyConfig.lockTimeout
                minVal: 5
                maxVal: 120
                stepSize: 5
                suffix: " " + I18n.t("config.energy.minutes_suffix")
                onValChanged: newVal => EnergyConfig.lockTimeout = newVal
            }

            // 2. Atenuación de pantalla con hyprsunset
            FormRow {
                title: I18n.t("config.energy.dim_idle_title")
                comment: I18n.t("config.energy.dim_idle_desc")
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

            FormSlider {
                visible: EnergyConfig.dimEnabled
                Layout.leftMargin: 12
                title: I18n.t("config.energy.dim_idle_title")
                value: EnergyConfig.dimTimeout
                minVal: 1
                maxVal: 60
                stepSize: 1
                suffix: " " + I18n.t("config.energy.minutes_suffix")
                onValChanged: newVal => EnergyConfig.setDimTimeout(newVal)
            }

            FormSlider {
                visible: EnergyConfig.dimEnabled
                Layout.leftMargin: 12
                title: I18n.t("config.energy.dim_gamma_title")
                value: EnergyConfig.dimGamma
                minVal: 15
                maxVal: 70
                stepSize: 5
                suffix: "%"
                onValChanged: newVal => EnergyConfig.dimGamma = newVal
            }

            // 3. Apagado de pantalla (DPMS Lua dispatchers)
            FormRow {
                title: I18n.t("config.energy.dpms_idle_title")
                comment: I18n.t("config.energy.dpms_idle_desc")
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

            FormSlider {
                visible: EnergyConfig.dpmsEnabled
                Layout.leftMargin: 12
                title: I18n.t("config.energy.dpms_idle_title")
                value: EnergyConfig.dpmsTimeout
                minVal: 2
                maxVal: 120
                stepSize: 2
                suffix: " " + I18n.t("config.energy.minutes_suffix")
                onValChanged: newVal => EnergyConfig.setDpmsTimeout(newVal)
            }

            // 4. Suspensión automática del sistema
            FormRow {
                title: I18n.t("config.energy.sleep_idle_title")
                comment: I18n.t("config.energy.sleep_idle_desc")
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

            FormRow {
                visible: EnergyConfig.sleepEnabled
                Layout.leftMargin: 12
                title: I18n.t("config.energy.direct_suspend")
                comment: "Pasa a reposo directamente sin apagar antes la pantalla por separado"
                FormSwitch {
                    checked: EnergyConfig.directSuspend
                    onToggled: EnergyConfig.directSuspend = !EnergyConfig.directSuspend
                }
            }

            FormSlider {
                visible: EnergyConfig.sleepEnabled
                Layout.leftMargin: 12
                title: I18n.t("config.energy.sleep_idle_title")
                value: EnergyConfig.sleepTimeout
                minVal: 5
                maxVal: 180
                stepSize: 5
                suffix: " " + I18n.t("config.energy.minutes_suffix")
                onValChanged: newVal => EnergyConfig.setSleepTimeout(newVal)
            }

            // ── SECCIÓN 2: INHIBIDORES Y MODO CAFEÍNA ─────────────────────────
            SectionLabel {
                label: I18n.t("config.energy.inhibitors_header")
            }

            // Modo Cafeína
            FormRow {
                title: I18n.t("config.energy.caffeine_title")
                comment: I18n.t("config.energy.caffeine_desc")
                FormSwitch {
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

                SegmentedPicker {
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
            FormRow {
                title: I18n.t("config.energy.inhibit_media")
                comment: "Evita reposo o atenuación si hay música o videos reproduciéndose"
                FormSwitch {
                    checked: EnergyConfig.inhibitOnMedia
                    onToggled: EnergyConfig.inhibitOnMedia = !EnergyConfig.inhibitOnMedia
                }
            }

            // Inhibición por Pantalla Completa
            FormRow {
                title: I18n.t("config.energy.inhibit_fullscreen")
                comment: "Evita que la pantalla se apague si una app o juego está a pantalla completa"
                FormSwitch {
                    checked: EnergyConfig.inhibitOnFullscreen
                    onToggled: EnergyConfig.inhibitOnFullscreen = !EnergyConfig.inhibitOnFullscreen
                }
            }

            // ── SECCIÓN 3: PERFILES DE ENERGÍA Y RENDIMIENTO ──────────────────
            SectionLabel {
                label: I18n.t("config.energy.power_mode")
            }

            // Segmented Picker para modos de CPU
            SegmentedPicker {
                options: root.governorOptions
                currentValue: root.currentGovernor
                onSelected: val => CpuPowerService.setGovernor(val)
            }

            // Modo Rendimiento (Gamemode)
            FormRow {
                title: I18n.t("config.energy.gamemode_title", "Modo Rendimiento (Optimización)")
                comment: GamemodeService.isLocked
                    ? I18n.t("config.energy.gamemode_locked_desc", "Activado y bloqueado por el perfil Power-Save del sistema.")
                    : I18n.t("config.energy.gamemode_desc", "Desactiva blur, esquinas redondeadas, sombras, animaciones y gaps para optimizar rendimiento.")
                FormSwitch {
                    checked: GamemodeService.gamemodeActive
                    enabled: !GamemodeService.isLocked
                    opacity: enabled ? 1.0 : 0.5
                    onToggled: GamemodeService.setGamemodeManual(Theme.animationsEnabled)
                }
            }

            // Conmutación automática según fuente (solo en Laptops)
            FormRow {
                visible: BatteryState.hasBattery
                title: I18n.t("config.energy.auto_profile_title")
                comment: I18n.t("config.energy.auto_profile_desc")
                FormSwitch {
                    checked: EnergyConfig.autoSwitchProfiles
                    onToggled: EnergyConfig.autoSwitchProfiles = !EnergyConfig.autoSwitchProfiles
                }
            }

            FormSlider {
                visible: BatteryState.hasBattery && EnergyConfig.autoSwitchProfiles
                Layout.leftMargin: 12
                title: I18n.t("config.energy.low_battery_profile_label")
                value: EnergyConfig.lowBatteryProfileThreshold
                minVal: 10
                maxVal: 40
                stepSize: 5
                suffix: "%"
                onValChanged: newVal => EnergyConfig.lowBatteryProfileThreshold = newVal
            }

            // ── SECCIÓN 4: BATERÍA, SALUD Y ALERTAS (Sólo Laptops) ─────────────
            SectionLabel {
                visible: BatteryState.hasBattery
                label: I18n.t("config.energy.battery_header")
            }

            // Atenuación por baja batería
            FormRow {
                visible: BatteryState.hasBattery
                title: I18n.t("config.energy.dim_low_battery_title")
                comment: I18n.t("config.energy.dim_low_battery_desc")
                FormSwitch {
                    checked: EnergyConfig.dimOnLowBattery
                    onToggled: EnergyConfig.dimOnLowBattery = !EnergyConfig.dimOnLowBattery
                }
            }

            FormSlider {
                visible: BatteryState.hasBattery && EnergyConfig.dimOnLowBattery
                Layout.leftMargin: 12
                title: I18n.t("config.energy.dim_low_battery_title")
                value: EnergyConfig.lowBatteryDimThreshold
                minVal: 10
                maxVal: 35
                stepSize: 5
                suffix: "%"
                onValChanged: newVal => EnergyConfig.lowBatteryDimThreshold = newVal
            }

            // Notificación de batería baja
            FormSlider {
                visible: BatteryState.hasBattery
                title: I18n.t("config.energy.low_battery_threshold")
                value: EnergyConfig.lowBatteryNotifyThreshold
                minVal: 10
                maxVal: 35
                stepSize: 5
                suffix: "%"
                onValChanged: newVal => EnergyConfig.lowBatteryNotifyThreshold = newVal
            }

            // Acción en batería crítica
            FormSlider {
                visible: BatteryState.hasBattery
                title: I18n.t("config.energy.critical_battery_threshold")
                value: EnergyConfig.criticalBatteryThreshold
                minVal: 3
                maxVal: 12
                stepSize: 1
                suffix: "% (" + EnergyConfig.criticalBatteryAction + ")"
                onValChanged: newVal => EnergyConfig.criticalBatteryThreshold = newVal
            }

            // Límite de carga de batería
            FormRow {
                visible: BatteryState.hasBattery
                title: I18n.t("config.energy.charge_limit_title")
                comment: PowerManagementService.hasChargeLimitSupport
                    ? I18n.t("config.energy.charge_limit_desc")
                    : I18n.t("config.energy.charge_limit_unsupported")
                FormSwitch {
                    checked: EnergyConfig.chargeLimitEnabled
                    enabled: PowerManagementService.hasChargeLimitSupport
                    opacity: enabled ? 1.0 : 0.4
                    onToggled: EnergyConfig.chargeLimitEnabled = !EnergyConfig.chargeLimitEnabled
                }
            }

            FormSlider {
                visible: BatteryState.hasBattery && EnergyConfig.chargeLimitEnabled && PowerManagementService.hasChargeLimitSupport
                Layout.leftMargin: 12
                title: I18n.t("config.energy.charge_limit_title")
                value: EnergyConfig.chargeLimitValue
                minVal: 60
                maxVal: 100
                stepSize: 5
                suffix: "%"
                onValChanged: newVal => EnergyConfig.chargeLimitValue = newVal
            }

            // ── SECCIÓN 5: HISTORIAL DE BATERÍA (Sólo Laptops) ────────────────
            SectionLabel {
                visible: BatteryState.hasBattery
                label: I18n.t("config.energy.battery_history") + " · " + I18n.t("config.energy.current_session")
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
