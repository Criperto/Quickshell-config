// DisplaysManager.qml — vista de gestión de pantallas para la Config App.
// Replica funcionalidad de nwg-piotr/nwg-displays adaptada a la UI de
// Quickshell y al formato Lua de Hyprland 0.55 (require("monitors")).
//
// Secciones:
//   1. Header + botón recargar
//   2. Mini-canvas drag-drop con rectángulos de monitores a escala
//   3. Lista de monitores (selecciona el activo)
//   4. Form del monitor seleccionado (modo, escala, posición, transform,
//      mirror, VRR, 10-bit, DPMS, habilitado)
//   5. Workspaces (asignación workspace → monitor) — colapsable
//   6. Footer: Aplicar (live via hyprctl) + Guardar (escribe .lua)
//   7. Modal de confirmación 15s con revert (overlay)

import "."
import ".."
import QtQuick
import QtQuick.Controls
import QtQuick.Effects
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Widgets

Item {
    id: root

    // ── Estado UI ────────────────────────────────────────────────────────
    property string selectedName: ""
    property real   canvasViewScale: 0.10
    property bool   workspacesExpanded: false

    // Backup de los .lua antes de aplicar (para revert).
    property string _backupMonitorsLua:   ""
    property string _backupWorkspacesLua: ""

    // Confirm modal
    property bool confirmVisible:  false
    property int  confirmSeconds:  15

    // ── Helpers de modelo ────────────────────────────────────────────────
    function _findSelected() {
        for (var i = 0; i < DisplaysState.monitors.length; i++)
            if (DisplaysState.monitors[i].name === root.selectedName)
                return DisplaysState.monitors[i]
        return null
    }
    function _selectFirstIfNeeded() {
        if (!root.selectedName && DisplaysState.monitors.length > 0)
            root.selectedName = DisplaysState.monitors[0].name
    }

    Connections {
        target: DisplaysState
        function onMonitorsLoaded() { root._selectFirstIfNeeded() }
    }

    Component.onCompleted: {
        DisplaysState.refresh()
        Qt.callLater(_selectFirstIfNeeded)
    }

    // ── Aplicar / Guardar / Revertir ────────────────────────────────────
    function applyLive() {
        _backupMonitorsLua   = DisplaysState.readMonitorsLua()
        _backupWorkspacesLua = DisplaysState.readWorkspacesLua()
        DisplaysState.applyAll()
        confirmStart()
    }
    function saveAndApply() {
        _backupMonitorsLua   = DisplaysState.readMonitorsLua()
        _backupWorkspacesLua = DisplaysState.readWorkspacesLua()
        DisplaysState.writeMonitorsLua()
        DisplaysState.writeWorkspacesLua()
        DisplaysState.reload()
        confirmStart()
    }
    function confirmKeep() {
        confirmVisible = false
        confirmTimer.stop()
    }
    function confirmRevert() {
        if (_backupMonitorsLua)   DisplaysState.writeRawMonitorsLua(_backupMonitorsLua)
        if (_backupWorkspacesLua) DisplaysState.writeRawWorkspacesLua(_backupWorkspacesLua)
        DisplaysState.reload()
        Qt.callLater(DisplaysState.refresh)
        confirmVisible = false
        confirmTimer.stop()
    }
    function confirmStart() {
        confirmSeconds = 15
        confirmVisible = true
        confirmTimer.restart()
    }

    Timer {
        id: confirmTimer
        interval: 1000; repeat: true
        onTriggered: {
            root.confirmSeconds -= 1
            if (root.confirmSeconds <= 0) root.confirmRevert()
        }
    }

    // ──────────────────────────────────────────────────────────────────────
    // UI
    // ──────────────────────────────────────────────────────────────────────
    Flickable {
        id: scroll
        anchors.fill: parent
        contentHeight: mainCol.implicitHeight
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        layer.enabled: root.confirmVisible
        layer.effect: MultiEffect {
            blurEnabled: true
            blur: 0.65
            blurMax: 32
        }

        ScrollBar.vertical: ScrollBar {
            policy: ScrollBar.AsNeeded
            visible: size < 1.0
            contentItem: Rectangle {
                implicitWidth: 4
                radius: 2
                color: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.45)
            }
        }

        ColumnLayout {
            id: mainCol
            width: parent.width - 12
            spacing: 8

            // ── Header ────────────────────────────────────────────────────
            ColumnLayout {
                Layout.fillWidth: true
                Layout.topMargin: 2
                Layout.bottomMargin: 4
                spacing: 2
                Text {
                    text: I18n.t("config.displays.title", "Pantallas")
                    color: Theme.text
                    font.pixelSize: 22
                    font.bold: true
                    font.family: Theme.fontFamilyDisplay
                }
                Text {
                    text: I18n.t("config.displays.subtitle", "Resolución, escala, posición y workspaces")
                    color: Theme.muted
                    font.pixelSize: 12
                    font.family: Theme.fontFamily
                }
            }

            // ── Mini-canvas ───────────────────────────────────────────────
            SectionLabel { label: I18n.t("config.displays.layout", "DISPOSICIÓN") }

            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: 220
                radius: 12
                color: Qt.hsva(Theme.surface.hsvHue, Theme.surface.hsvSaturation, Math.min(1, Theme.surface.hsvValue + 0.02), 1)
                border.color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.10)
                border.width: 1
                clip: true

                Item {
                    id: canvasField
                    anchors.fill: parent
                    anchors.margins: 12

                    Repeater {
                        model: DisplaysState.monitors

                        delegate: Rectangle {
                            id: monRect
                            required property var modelData
                            required property int index

                            readonly property bool isSelected: modelData.name === root.selectedName

                            x: Math.round(modelData.x * root.canvasViewScale)
                            y: Math.round(modelData.y * root.canvasViewScale)
                            width:  Math.max(60, Math.round((modelData.width  / Math.max(modelData.scale, 0.1)) * root.canvasViewScale))
                            height: Math.max(40, Math.round((modelData.height / Math.max(modelData.scale, 0.1)) * root.canvasViewScale))

                            radius: 6
                            color: modelData.disabled
                                ? Qt.hsva(Theme.muted.hsvHue, Theme.muted.hsvSaturation, Theme.muted.hsvValue, 0.18)
                                : isSelected
                                    ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.45)
                                    : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.18)
                            border.color: isSelected
                                ? Theme.accent
                                : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.35)
                            border.width: isSelected ? 2 : 1
                            Behavior on color { ColorAnimation { duration: 150 } }

                            Column {
                                anchors.centerIn: parent
                                spacing: 2
                                Text {
                                    text: modelData.name
                                    color: Theme.text
                                    font.pixelSize: 11
                                    font.bold: true
                                    font.family: Theme.fontFamily
                                    anchors.horizontalCenter: parent.horizontalCenter
                                }
                                Text {
                                    text: modelData.disabled ? I18n.t("config.displays.disabled_status", "deshabilitada") : (modelData.width + "×" + modelData.height)
                                    color: Theme.muted
                                    font.pixelSize: 9
                                    font.family: Theme.fontFamily
                                    anchors.horizontalCenter: parent.horizontalCenter
                                }
                            }

                            // Drag handler — actualiza el modelo, no toca x/y del Rectangle
                            // (así el binding declarativo a modelData.x/y se mantiene intacto).
                            DragHandler {
                                id: dh
                                target: null
                                property int startLogicalX: 0
                                property int startLogicalY: 0
                                onActiveChanged: {
                                    if (active) {
                                        startLogicalX = monRect.modelData.x
                                        startLogicalY = monRect.modelData.y
                                        root.selectedName = monRect.modelData.name
                                    }
                                }
                                onTranslationChanged: {
                                    if (!active) return
                                    var lx = Math.round(startLogicalX + translation.x / root.canvasViewScale)
                                    var ly = Math.round(startLogicalY + translation.y / root.canvasViewScale)
                                    DisplaysState.setField(monRect.modelData.name, "x", lx)
                                    DisplaysState.setField(monRect.modelData.name, "y", ly)
                                }
                            }
                            TapHandler {
                                onTapped: root.selectedName = monRect.modelData.name
                            }
                        }
                    }
                }

                // Hint cuando no hay monitores
                Text {
                    anchors.centerIn: parent
                    visible: DisplaysState.monitors.length === 0
                    text: I18n.t("config.displays.no_monitors", "Sin monitores detectados")
                    color: Theme.muted
                    font.pixelSize: 12
                    font.family: Theme.fontFamily
                }
            }

            // Controles del canvas — zoom slider kitchen-sink style
            RowLayout {
                Layout.fillWidth: true
                spacing: 8
                Text {
                    text: I18n.t("config.displays.zoom", "Zoom") + ":"
                    color: Theme.muted
                    font.pixelSize: 10
                    font.family: Theme.fontFamily
                }
                Item {
                    id: zoomTrack
                    Layout.fillWidth: true
                    Layout.preferredHeight: 6
                    Layout.topMargin: 7; Layout.bottomMargin: 7

                    readonly property real zMin: 0.04
                    readonly property real zMax: 0.30
                    readonly property real zNorm: (root.canvasViewScale - zMin) / (zMax - zMin)

                    Rectangle {
                        anchors.fill: parent; radius: 3
                        color: Qt.hsva(Theme.muted.hsvHue, Theme.muted.hsvSaturation, Theme.muted.hsvValue, 0.20)
                    }
                    Rectangle {
                        width: Math.max(height, zoomTrack.zNorm * zoomTrack.width)
                        height: parent.height; radius: 3
                        color: Theme.accent
                    }
                    Rectangle {
                        id: zoomThumb
                        z: 1
                        width: 6; height: 20; radius: 3
                        anchors.verticalCenter: parent.verticalCenter
                        x: zoomTrack.zNorm * zoomTrack.width - 3
                        color: Theme.color2
                        scale: zoomDrag.active ? 1.25 : 1.0
                        Behavior on scale { NumberAnimation { duration: 100 } }

                        DragHandler {
                            id: zoomDrag
                            target: null
                            xAxis.enabled: true; yAxis.enabled: false
                            onCentroidChanged: {
                                if (!active) return
                                var nx = Math.max(0, Math.min(zoomTrack.width, centroid.position.x + zoomThumb.x + 3))
                                var raw = zoomTrack.zMin + (nx / zoomTrack.width) * (zoomTrack.zMax - zoomTrack.zMin)
                                root.canvasViewScale = Math.round(raw * 100) / 100
                            }
                        }
                        MouseArea {
                            anchors.fill: parent
                            acceptedButtons: Qt.NoButton
                            cursorShape: Qt.SizeHorCursor
                        }
                    }
                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: mouse => {
                            var raw = zoomTrack.zMin + (mouse.x / zoomTrack.width) * (zoomTrack.zMax - zoomTrack.zMin)
                            root.canvasViewScale = Math.round(raw * 100) / 100
                        }
                    }
                }
                Text {
                    text: (root.canvasViewScale * 100).toFixed(0) + "%"
                    color: Theme.text
                    font.pixelSize: 10
                    font.family: Theme.fontFamily
                }
            }

            // ── Lista de monitores ───────────────────────────────────────
            SectionLabel { label: I18n.t("config.displays.monitors", "MONITORES") }

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 6

                Repeater {
                    model: DisplaysState.monitors
                    delegate: Rectangle {
                        required property var modelData
                        readonly property bool isSelected: modelData.name === root.selectedName
                        Layout.fillWidth: true
                        implicitHeight: 50
                        radius: 10
                        color: isSelected
                            ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.18)
                            : itemMA.containsMouse
                                ? Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.08)
                                : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.04)
                        border.color: isSelected ? Theme.accent : "transparent"
                        border.width: isSelected ? 1 : 0
                        Behavior on color { ColorAnimation { duration: 150 } }

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 12
                            anchors.rightMargin: 12
                            spacing: 10

                            Image {
                                Layout.alignment: Qt.AlignVCenter
                                width: 20; height: 20
                                source: Theme.iconsPath + "monitor.svg"
                                sourceSize: Qt.size(20, 20)
                                layer.enabled: true
                                layer.effect: MultiEffect {
                                    colorization: 1.0
                                    colorizationColor: modelData.disabled
                                        ? Theme.muted
                                        : (modelData.focused ? Theme.success : Theme.text)
                                }
                            }

                            ColumnLayout {
                                Layout.fillWidth: true
                                spacing: 1
                                Text {
                                    text: modelData.name + (modelData.focused ? "  •  " + I18n.t("config.displays.focused", "focused") : "")
                                    color: modelData.disabled ? Theme.muted : Theme.text
                                    font.pixelSize: 13
                                    font.bold: true
                                    font.family: Theme.fontFamily
                                    elide: Text.ElideRight
                                    Layout.fillWidth: true
                                }
                                Text {
                                    text: modelData.description || (modelData.make + " " + modelData.model)
                                    color: Theme.muted
                                    font.pixelSize: 10
                                    font.family: Theme.fontFamily
                                    elide: Text.ElideRight
                                    Layout.fillWidth: true
                                }
                            }

                            Text {
                                text: modelData.disabled
                                    ? "off"
                                    : (modelData.width + "×" + modelData.height + " @ " + modelData.refresh + "Hz")
                                color: Theme.muted
                                font.pixelSize: 10
                                font.family: Theme.fontFamily
                            }
                        }

                        MouseArea {
                            id: itemMA
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.selectedName = modelData.name
                        }
                    }
                }
            }

            // ── Form del monitor seleccionado ────────────────────────────
            SectionLabel {
                label: root._findSelected()
                    ? (I18n.t("config.displays.settings", "AJUSTES") + " — " + root._findSelected().name)
                    : I18n.t("config.displays.settings", "AJUSTES")
            }

            Loader {
                Layout.fillWidth: true
                active: root._findSelected() !== null
                sourceComponent: monitorForm
            }

            // ── Workspaces ───────────────────────────────────────────────
            RowLayout {
                Layout.fillWidth: true
                Layout.topMargin: 6
                spacing: 8
                Rectangle { Layout.fillWidth: true; height: 1; color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.10) }
                Rectangle {
                    radius: 6
                    color: wsToggleMA.containsMouse
                        ? Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.12)
                        : "transparent"
                    implicitWidth: wsToggleRow.implicitWidth + 14
                    implicitHeight: 22
                    Behavior on color { ColorAnimation { duration: 120 } }
                    RowLayout {
                        id: wsToggleRow
                        anchors.centerIn: parent
                        spacing: 4
                        Text {
                            text: I18n.t("config.displays.workspaces", "WORKSPACES")
                            color: Theme.muted
                            font.pixelSize: 9
                            font.bold: true
                            font.capitalization: Font.AllUppercase
                            font.letterSpacing: 1.5
                            font.family: Theme.fontFamily
                        }
                        Image {
                            width: 12; height: 12
                            source: Theme.iconsPath + "chevron-down.svg"
                            sourceSize: Qt.size(12, 12)
                            rotation: root.workspacesExpanded ? 180 : 0
                            Behavior on rotation { NumberAnimation { duration: 280; easing.type: Easing.OutCubic } }
                            layer.enabled: true
                            layer.effect: MultiEffect {
                                colorization: 1.0
                                colorizationColor: Theme.muted
                            }
                        }
                    }
                    MouseArea {
                        id: wsToggleMA
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.workspacesExpanded = !root.workspacesExpanded
                    }
                }
                Rectangle { Layout.fillWidth: true; height: 1; color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.10) }
            }

            Item {
                id: wsWrapper
                Layout.fillWidth: true
                implicitHeight: root.workspacesExpanded ? wsContent.implicitHeight : 0
                clip: true
                Behavior on implicitHeight { NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }

                ColumnLayout {
                    id: wsContent
                    width: parent.width
                    spacing: 4

                Repeater {
                    model: DisplaysState.workspaceRules
                    delegate: RowLayout {
                        id: wsRow
                        required property var modelData
                        required property int index
                        readonly property int wsIndex: index
                        readonly property var wsRule: modelData
                        Layout.fillWidth: true
                        spacing: 8

                        Text {
                            text: "WS " + wsRow.wsRule.id
                            color: Theme.text
                            font.pixelSize: 12
                            font.bold: true
                            font.family: Theme.fontFamily
                            Layout.preferredWidth: 50
                        }

                        // Pills de monitor (cycle entre monitores disponibles + ninguno)
                        Flow {
                            Layout.fillWidth: true
                            spacing: 6
                            Repeater {
                                model: DisplaysState.monitors
                                delegate: Rectangle {
                                    id: wsMonBtn
                                    required property var modelData
                                    readonly property bool active: modelData.name === wsRow.wsRule.monitor
                                    implicitWidth: pillTxt.implicitWidth + 20
                                    implicitHeight: 30
                                    radius: 8
                                    color: wsMonMA.pressed
                                        ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Math.min(1, Theme.accent.hsvValue + 0.18), active ? 0.65 : 0.35)
                                        : wsMonHov.containsMouse
                                            ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, active ? 0.42 : 0.20)
                                            : Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, active ? 0.28 : 0.08)
                                    scale: wsMonMA.pressed ? 0.94 : 1.0
                                    Behavior on color { ColorAnimation { duration: 80 } }
                                    Behavior on scale { NumberAnimation { duration: 80; easing.type: Easing.OutCubic } }
                                    HoverHandler { id: wsMonHov }
                                    Text {
                                        id: pillTxt
                                        anchors.centerIn: parent
                                        text: modelData.name
                                        color: wsMonBtn.active ? Theme.accent : Theme.muted
                                        font.pixelSize: 10
                                        font.bold: wsMonBtn.active
                                        font.family: Theme.fontFamily
                                    }
                                    MouseArea {
                                        id: wsMonMA
                                        anchors.fill: parent
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: DisplaysState.setWorkspaceRule(wsRow.wsIndex, "monitor", modelData.name)
                                    }
                                }
                            }
                            // Pill "ninguno"
                            Rectangle {
                                id: wsNoneBtn
                                readonly property bool active: !wsRow.wsRule.monitor
                                implicitWidth: nonePillTxt.implicitWidth + 20
                                implicitHeight: 30
                                radius: 8
                                color: wsNoneMA.pressed
                                    ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Math.min(1, Theme.accent.hsvValue + 0.18), active ? 0.65 : 0.35)
                                    : wsNoneHov.containsMouse
                                        ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, active ? 0.42 : 0.20)
                                        : Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, active ? 0.28 : 0.08)
                                scale: wsNoneMA.pressed ? 0.94 : 1.0
                                Behavior on color { ColorAnimation { duration: 80 } }
                                Behavior on scale { NumberAnimation { duration: 80; easing.type: Easing.OutCubic } }
                                HoverHandler { id: wsNoneHov }
                                Text {
                                    id: nonePillTxt
                                    anchors.centerIn: parent
                                    text: I18n.t("config.displays.none", "ninguno")
                                    color: wsNoneBtn.active ? Theme.accent : Theme.muted
                                    font.pixelSize: 10
                                    font.bold: wsNoneBtn.active
                                    font.family: Theme.fontFamily
                                }
                                MouseArea {
                                    id: wsNoneMA
                                    anchors.fill: parent
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: DisplaysState.setWorkspaceRule(wsRow.wsIndex, "monitor", "")
                                }
                            }
                        }

                        // Default checkbox
                        RowLayout {
                            spacing: 4
                            Rectangle {
                                width: 16; height: 16; radius: 4
                                color: wsRow.wsRule.isDefault
                                    ? Theme.accent
                                    : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.10)
                                border.color: wsRow.wsRule.isDefault
                                    ? Theme.accent
                                    : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.30)
                                border.width: 1
                                MouseArea {
                                    anchors.fill: parent
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: DisplaysState.setWorkspaceRule(wsRow.wsIndex, "isDefault", !wsRow.wsRule.isDefault)
                                }
                                Text {
                                    visible: wsRow.wsRule.isDefault
                                    anchors.centerIn: parent
                                    text: "✓"
                                    color: Theme.surface
                                    font.pixelSize: 11
                                    font.bold: true
                                }
                            }
                            Text {
                                text: I18n.t("config.displays.default", "default")
                                color: Theme.muted
                                font.pixelSize: 10
                                font.family: Theme.fontFamily
                            }
                        }
                    }
                }
                }   // ColumnLayout wsContent
            }       // Item wsWrapper

            // ── Footer: botón Guardar ────────────────────────────────────
            RowLayout {
                Layout.fillWidth: true
                Layout.topMargin: 10
                Layout.bottomMargin: 8

                Item { Layout.fillWidth: true }

                Rectangle {
                    id: saveBtn
                    implicitWidth: saveTxt.implicitWidth + 28
                    implicitHeight: 32
                    radius: 8
                    color: saveMA.pressed
                        ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Math.min(1, Theme.accent.hsvValue + 0.18), 0.65)
                        : saveHov.containsMouse
                            ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.42)
                            : Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.28)
                    scale: saveMA.pressed ? 0.94 : 1.0
                    Behavior on color { ColorAnimation { duration: 80 } }
                    Behavior on scale { NumberAnimation { duration: 80; easing.type: Easing.OutCubic } }
                    HoverHandler { id: saveHov }
                    Text {
                        id: saveTxt
                        anchors.centerIn: parent
                        text: I18n.t("config.displays.apply", "Aplicar")
                        color: Theme.accent
                        font.pixelSize: 12
                        font.bold: true
                        font.family: Theme.fontFamily
                    }
                    MouseArea {
                        id: saveMA
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.saveAndApply()
                    }
                }
            }
        }
    }

    // ── Componentes auxiliares ───────────────────────────────────────────

    component SectionLabel: RowLayout {
        id: secLbl
        Layout.fillWidth: true
        Layout.topMargin: 4
        property string label: ""
        spacing: 8
        Rectangle { Layout.fillWidth: true; height: 1; color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.10) }
        Text {
            text: secLbl.label
            color: Theme.muted
            font.pixelSize: 9
            font.bold: true
            font.family: Theme.fontFamily
            font.capitalization: Font.AllUppercase
            font.letterSpacing: 1.5
        }
        Rectangle { Layout.fillWidth: true; height: 1; color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.10) }
    }

    // ── Form de monitor seleccionado ─────────────────────────────────────

    Component {
        id: monitorForm

        ColumnLayout {
            spacing: 8

            readonly property var sel: root._findSelected()

            // Helper local
            function _set(key, value) {
                if (sel) DisplaysState.setField(sel.name, key, value)
            }

            // ── Habilitado ────────────────────────────────────────────
            RowLayout {
                Layout.fillWidth: true
                spacing: 10
                Text {
                    text: I18n.t("config.displays.enabled", "Habilitada")
                    color: Theme.text
                    font.pixelSize: 13
                    font.family: Theme.fontFamily
                    Layout.fillWidth: true
                }
                Rectangle {
                    width: 38; height: 20; radius: 10
                    color: sel && !sel.disabled
                        ? Qt.hsva(Theme.success.hsvHue, Theme.success.hsvSaturation, Theme.success.hsvValue, 0.75)
                        : Qt.hsva(Theme.muted.hsvHue, Theme.muted.hsvSaturation, Theme.muted.hsvValue, 0.40)
                    Behavior on color { ColorAnimation { duration: 200 } }
                    Rectangle {
                        width: 14; height: 14; radius: 7
                        color: Theme.text
                        anchors.verticalCenter: parent.verticalCenter
                        x: (sel && !sel.disabled) ? parent.width - width - 3 : 3
                        Behavior on x { NumberAnimation { duration: 200; easing.type: Easing.OutCubic } }
                    }
                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: if (sel) _set("disabled", !sel.disabled)
                    }
                }
            }

            // ── Modo (resolución@refresh) — dropdown inline ───────────────
            ColumnLayout {
                id: modeSec
                Layout.fillWidth: true
                spacing: 4
                visible: sel && !sel.disabled
                property bool dropOpen: false

                Text {
                    text: I18n.t("config.displays.mode", "Modo")
                    color: Theme.muted
                    font.pixelSize: 10
                    font.family: Theme.fontFamily
                }

                // Trigger — muestra el modo activo, abre la lista al hacer click
                Rectangle {
                    Layout.fillWidth: true
                    implicitHeight: 32
                    radius: 8
                    color: Qt.hsva(Theme.surface.hsvHue,
                                   Math.min(1, Theme.surface.hsvSaturation),
                                   Math.min(1, Theme.surface.hsvValue + 0.06), 1)
                    border.color: modeSec.dropOpen
                        ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.55)
                        : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.10)
                    border.width: 1
                    Behavior on border.color { ColorAnimation { duration: 120 } }

                    RowLayout {
                        anchors { fill: parent; leftMargin: 10; rightMargin: 8 }
                        spacing: 6
                        Text {
                            Layout.fillWidth: true
                            text: sel ? (sel.width + "×" + sel.height + " @ " + sel.refresh.toFixed(2) + " Hz") : "—"
                            color: Theme.text
                            font.pixelSize: 12
                            font.family: Theme.fontFamily
                            elide: Text.ElideRight
                        }
                        Image {
                            width: 12; height: 12
                            source: Theme.iconsPath + "chevron-down.svg"
                            sourceSize: Qt.size(12, 12)
                            rotation: modeSec.dropOpen ? 180 : 0
                            Behavior on rotation { NumberAnimation { duration: 280; easing.type: Easing.OutCubic } }
                            layer.enabled: true
                            layer.effect: MultiEffect { colorization: 1.0; colorizationColor: Theme.muted }
                        }
                    }
                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: modeSec.dropOpen = !modeSec.dropOpen
                    }
                }

                // Lista desplegable inline (max 200px, scrollable) — altura animada
                Rectangle {
                    id: modeDropRect
                    Layout.fillWidth: true
                    implicitHeight: (modeSec.dropOpen && !!sel && (sel.availableModes || []).length > 0)
                                     ? Math.min(modeListCol.implicitHeight + 8, 200) : 0
                    clip: true
                    radius: 8
                    Behavior on implicitHeight { NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }
                    color: Qt.hsva(Theme.surface.hsvHue,
                                   Math.min(1, Theme.surface.hsvSaturation),
                                   Math.min(1, Theme.surface.hsvValue + 0.04), 1)
                    border.color: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.30)
                    border.width: 1

                    Flickable {
                        anchors { fill: parent; margins: 4 }
                        contentHeight: modeListCol.implicitHeight
                        clip: true
                        boundsBehavior: Flickable.StopAtBounds
                        ScrollBar.vertical: ScrollBar {
                            policy: ScrollBar.AsNeeded
                            visible: size < 1.0
                            contentItem: Rectangle {
                                implicitWidth: 3; radius: 1.5
                                color: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.40)
                            }
                        }
                        ColumnLayout {
                            id: modeListCol
                            width: parent.width - 8
                            spacing: 1
                            Repeater {
                                model: sel ? sel.availableModes : []
                                delegate: Rectangle {
                                    required property var modelData
                                    readonly property bool active: sel
                                        && modelData.w === sel.width
                                        && modelData.h === sel.height
                                        && Math.abs(modelData.r - sel.refresh) < 0.05
                                    Layout.fillWidth: true
                                    implicitHeight: 28
                                    radius: 6
                                    color: active
                                        ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.25)
                                        : modeItemHov.containsMouse
                                            ? Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.07)
                                            : "transparent"
                                    Behavior on color { ColorAnimation { duration: 80 } }
                                    HoverHandler { id: modeItemHov }
                                    Text {
                                        anchors { verticalCenter: parent.verticalCenter; left: parent.left; leftMargin: 8 }
                                        text: modelData.w + "×" + modelData.h + " @ " + modelData.r.toFixed(2) + " Hz"
                                        color: active ? Theme.accent : Theme.text
                                        font.pixelSize: 11
                                        font.bold: active
                                        font.family: Theme.fontFamily
                                    }
                                    MouseArea {
                                        anchors.fill: parent
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: {
                                            _set("width",   modelData.w)
                                            _set("height",  modelData.h)
                                            _set("refresh", modelData.r)
                                            modeSec.dropOpen = false
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }

            // ── Escala ─────────────────────────────────────────────────
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 6
                visible: sel && !sel.disabled

                RowLayout {
                    Layout.fillWidth: true
                    Text {
                        text: I18n.t("config.displays.scale", "Escala")
                        color: Theme.muted
                        font.pixelSize: 10
                        font.family: Theme.fontFamily
                        Layout.fillWidth: true
                    }
                    Text {
                        text: sel ? sel.scale.toFixed(2) : ""
                        color: Theme.accent
                        font.pixelSize: 11
                        font.bold: true
                        font.family: Theme.fontFamily
                    }
                }

                // Slider estilo kitchen-sink
                Item {
                    id: scaleTrack
                    Layout.fillWidth: true
                    Layout.preferredHeight: 6
                    Layout.topMargin: 7
                    Layout.bottomMargin: 7

                    readonly property real scaleMin: 0.5
                    readonly property real scaleMax: 3.0
                    readonly property real scaleVal: sel ? sel.scale : 1.0
                    readonly property real scaleNorm: (scaleVal - scaleMin) / (scaleMax - scaleMin)

                    Rectangle {
                        anchors.fill: parent; radius: 3
                        color: Qt.hsva(Theme.muted.hsvHue, Theme.muted.hsvSaturation, Theme.muted.hsvValue, 0.16)
                    }
                    Rectangle {
                        width: Math.max(height, scaleTrack.scaleNorm * scaleTrack.width)
                        height: parent.height; radius: 3
                        color: Theme.accent
                    }
                    Rectangle {
                        id: scaleThumb
                        z: 1
                        width: 8; height: 18; radius: 4
                        anchors.verticalCenter: parent.verticalCenter
                        x: scaleTrack.scaleNorm * scaleTrack.width - 4
                        color: Theme.color2
                        scale: scaleDrag.active ? 1.3 : (hScale.hovered ? 1.15 : 1.0)
                        Behavior on scale { NumberAnimation { duration: 120; easing.type: Easing.OutBack } }

                        HoverHandler { id: hScale }
                        DragHandler {
                            id: scaleDrag
                            target: null
                            xAxis.enabled: true; yAxis.enabled: false
                            onCentroidChanged: {
                                if (!active) return
                                var nx = Math.max(0, Math.min(scaleTrack.width, centroid.position.x + scaleThumb.x + 4))
                                var raw = scaleTrack.scaleMin + (nx / scaleTrack.width) * (scaleTrack.scaleMax - scaleTrack.scaleMin)
                                if (sel) _set("scale", Math.round(raw * 20) / 20)
                             }
                        }
                        MouseArea {
                            anchors.fill: parent
                            acceptedButtons: Qt.NoButton
                            cursorShape: Qt.SizeHorCursor
                        }
                    }
                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: mouse => {
                            var raw = scaleTrack.scaleMin + (mouse.x / scaleTrack.width) * (scaleTrack.scaleMax - scaleTrack.scaleMin)
                            if (sel) _set("scale", Math.round(raw * 20) / 20)
                        }
                    }
                }
            }

            // ── Posición ───────────────────────────────────────────────
            RowLayout {
                Layout.fillWidth: true
                spacing: 6
                visible: sel && !sel.disabled
                Text {
                    text: I18n.t("config.displays.position", "Posición")
                    color: Theme.muted
                    font.pixelSize: 10
                    font.family: Theme.fontFamily
                    Layout.preferredWidth: 70
                }
                Text { text: "X"; color: Theme.muted; font.pixelSize: 10 }
                Rectangle {
                    Layout.preferredWidth: 80
                    Layout.preferredHeight: 30
                    radius: 8
                    color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.06)
                    border.color: xInput.activeFocus
                        ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.55)
                        : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.10)
                    border.width: 1
                    Behavior on border.color { ColorAnimation { duration: 120 } }

                    TextField {
                        id: xInput
                        anchors.fill: parent
                        anchors.margins: 2
                        background: Item {}
                        horizontalAlignment: TextInput.AlignHCenter
                        verticalAlignment: TextInput.AlignVCenter
                        color: Theme.text
                        font.pixelSize: 12
                        font.family: Theme.fontFamily
                        text: sel ? sel.x : "0"
                        validator: IntValidator { bottom: -10000; top: 10000 }
                        onEditingFinished: if (sel) _set("x", parseInt(text, 10) || 0)
                        selectByMouse: true
                        selectionColor: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.38)
                        selectedTextColor: Theme.text
                        cursorDelegate: Component {
                            Rectangle {
                                width: 3
                                radius: 1.5
                                color: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.65)
                            }
                        }
                    }
                }
                Text { text: "Y"; color: Theme.muted; font.pixelSize: 10 }
                Rectangle {
                    Layout.preferredWidth: 80
                    Layout.preferredHeight: 30
                    radius: 8
                    color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.06)
                    border.color: yInput.activeFocus
                        ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.55)
                        : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.10)
                    border.width: 1
                    Behavior on border.color { ColorAnimation { duration: 120 } }

                    TextField {
                        id: yInput
                        anchors.fill: parent
                        anchors.margins: 2
                        background: Item {}
                        horizontalAlignment: TextInput.AlignHCenter
                        verticalAlignment: TextInput.AlignVCenter
                        color: Theme.text
                        font.pixelSize: 12
                        font.family: Theme.fontFamily
                        text: sel ? sel.y : "0"
                        validator: IntValidator { bottom: -10000; top: 10000 }
                        onEditingFinished: if (sel) _set("y", parseInt(text, 10) || 0)
                        selectByMouse: true
                        selectionColor: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.38)
                        selectedTextColor: Theme.text
                        cursorDelegate: Component {
                            Rectangle {
                                width: 3
                                radius: 1.5
                                color: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.65)
                            }
                        }
                    }
                }
            }

            // ── Transform ──────────────────────────────────────────────
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 4
                visible: sel && !sel.disabled
                Text {
                    text: I18n.t("config.displays.transform", "Transformación")
                    color: Theme.muted
                    font.pixelSize: 10
                    font.family: Theme.fontFamily
                }
                Flow {
                    Layout.fillWidth: true
                    spacing: 6
                    Repeater {
                        model: ["normal", "90", "180", "270", "flipped", "flipped-90", "flipped-180", "flipped-270"]
                        delegate: Rectangle {
                            id: tBtn
                            required property string modelData
                            readonly property bool active: sel && sel.transform === modelData
                            implicitWidth: tTxt.implicitWidth + 20
                            implicitHeight: 30
                            radius: 8
                            color: tMA.pressed
                                ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Math.min(1, Theme.accent.hsvValue + 0.18), active ? 0.65 : 0.35)
                                : tHov.containsMouse
                                    ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, active ? 0.42 : 0.20)
                                    : Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, active ? 0.28 : 0.08)
                            scale: tMA.pressed ? 0.94 : 1.0
                            Behavior on color { ColorAnimation { duration: 80 } }
                            Behavior on scale { NumberAnimation { duration: 80; easing.type: Easing.OutCubic } }
                            HoverHandler { id: tHov }
                            Text {
                                id: tTxt
                                anchors.centerIn: parent
                                text: modelData
                                color: tBtn.active ? Theme.accent : Theme.muted
                                font.pixelSize: 11
                                font.bold: tBtn.active
                                font.family: Theme.fontFamily
                                Behavior on color { ColorAnimation { duration: 80 } }
                            }
                            MouseArea {
                                id: tMA
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: _set("transform", modelData)
                            }
                        }
                    }
                }
            }

            // ── Mirror ─────────────────────────────────────────────────
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 4
                visible: sel && !sel.disabled && DisplaysState.monitors.length > 1
                Text {
                    text: I18n.t("config.displays.mirror", "Espejo de")
                    color: Theme.muted
                    font.pixelSize: 10
                    font.family: Theme.fontFamily
                }
                Flow {
                    Layout.fillWidth: true
                    spacing: 6
                    // Pill "ninguno"
                    Rectangle {
                        id: mNoneBtn
                        readonly property bool active: sel && !sel.mirror
                        implicitWidth: mNoneTxt.implicitWidth + 20
                        implicitHeight: 30
                        radius: 8
                        color: mNoneMA.pressed
                            ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Math.min(1, Theme.accent.hsvValue + 0.18), active ? 0.65 : 0.35)
                            : mNoneHov.containsMouse
                                ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, active ? 0.42 : 0.20)
                                : Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, active ? 0.28 : 0.08)
                        scale: mNoneMA.pressed ? 0.94 : 1.0
                        Behavior on color { ColorAnimation { duration: 80 } }
                        Behavior on scale { NumberAnimation { duration: 80; easing.type: Easing.OutCubic } }
                        HoverHandler { id: mNoneHov }
                        Text {
                            id: mNoneTxt
                            anchors.centerIn: parent
                            text: I18n.t("config.displays.none", "ninguno")
                            color: mNoneBtn.active ? Theme.accent : Theme.muted
                            font.pixelSize: 10
                            font.bold: mNoneBtn.active
                            font.family: Theme.fontFamily
                        }
                        MouseArea {
                            id: mNoneMA
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: _set("mirror", "")
                        }
                    }
                    Repeater {
                        model: DisplaysState.monitors.filter(m => m.name !== (sel ? sel.name : ""))
                        delegate: Rectangle {
                            id: mirrorMonBtn
                            required property var modelData
                            readonly property bool active: sel && sel.mirror === modelData.name
                            implicitWidth: mTxt.implicitWidth + 20
                            implicitHeight: 30
                            radius: 8
                            color: mirrorMonMA.pressed
                                ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Math.min(1, Theme.accent.hsvValue + 0.18), active ? 0.65 : 0.35)
                                : mirrorMonHov.containsMouse
                                    ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, active ? 0.42 : 0.20)
                                    : Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, active ? 0.28 : 0.08)
                            scale: mirrorMonMA.pressed ? 0.94 : 1.0
                            Behavior on color { ColorAnimation { duration: 80 } }
                            Behavior on scale { NumberAnimation { duration: 80; easing.type: Easing.OutCubic } }
                            HoverHandler { id: mirrorMonHov }
                            Text {
                                id: mTxt
                                anchors.centerIn: parent
                                text: modelData.name
                                color: mirrorMonBtn.active ? Theme.accent : Theme.muted
                                font.pixelSize: 10
                                font.bold: mirrorMonBtn.active
                                font.family: Theme.fontFamily
                            }
                            MouseArea {
                                id: mirrorMonMA
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: _set("mirror", modelData.name)
                            }
                        }
                    }
                }
            }

            // ── Toggles (VRR, 10-bit, DPMS) ───────────────────────────
            RowLayout {
                Layout.fillWidth: true
                Layout.topMargin: 6
                spacing: 16
                visible: sel && !sel.disabled

                TogglePill {
                    label: "VRR (adaptive sync)"
                    checked: sel ? sel.vrr : false
                    onToggled: _set("vrr", !checked)
                }
                TogglePill {
                    label: "10-bit (bitdepth)"
                    checked: sel ? sel.bitdepth : false
                    onToggled: _set("bitdepth", !checked)
                }
                TogglePill {
                    label: "DPMS"
                    checked: sel ? sel.dpms : true
                    onToggled: _set("dpms", !checked)
                }
            }
        }
    }

    // TogglePill auxiliar (label + mini-switch).
    component TogglePill: RowLayout {
        id: tp
        property string label: ""
        property bool   checked: false
        signal toggled()
        spacing: 6
        Text {
            text: tp.label
            color: Theme.text
            font.pixelSize: 11
            font.family: Theme.fontFamily
        }
        Rectangle {
            id: tpTrack
            width: 32; height: 18; radius: 9
            color: tp.checked
                ? Qt.hsva(Theme.success.hsvHue, Theme.success.hsvSaturation, Theme.success.hsvValue, 0.75)
                : Qt.hsva(Theme.muted.hsvHue, Theme.muted.hsvSaturation, Theme.muted.hsvValue, 0.40)
            Behavior on color { ColorAnimation { duration: 200 } }
            Rectangle {
                width: 12; height: 12; radius: 6
                color: Theme.text
                anchors.verticalCenter: parent.verticalCenter
                x: tp.checked ? tpTrack.width - width - 3 : 3
                Behavior on x { NumberAnimation { duration: 200; easing.type: Easing.OutCubic } }
            }
            MouseArea {
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                onClicked: tp.toggled()
            }
        }
    }

    // ──────────────────────────────────────────────────────────────────────
    // Confirm modal overlay (15s countdown)
    // ──────────────────────────────────────────────────────────────────────
    Rectangle {
        anchors.fill: parent
        visible: root.confirmVisible
        color: Qt.hsva(Theme.surface.hsvHue, Theme.surface.hsvSaturation, Theme.surface.hsvValue, 0.55)

        MouseArea { anchors.fill: parent }    // bloquea clicks subyacentes

        Rectangle {
            anchors.centerIn: parent
            implicitWidth: 360
            implicitHeight: confirmCol.implicitHeight + 32
            radius: 14
            color: Qt.hsva(Theme.surface.hsvHue, Theme.surface.hsvSaturation, Math.min(1, Theme.surface.hsvValue + 0.06), 1)
            border.color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.15)
            border.width: 1

            ColumnLayout {
                id: confirmCol
                anchors.centerIn: parent
                width: parent.width - 32
                spacing: 10

                Text {
                    text: I18n.t("config.displays.keep_changes", "¿Mantener los cambios?")
                    color: Theme.text
                    font.pixelSize: 16
                    font.bold: true
                    font.family: Theme.fontFamilyDisplay
                    Layout.alignment: Qt.AlignHCenter
                }
                Text {
                    text: I18n.t("config.displays.revert_countdown", "Se revertirán automáticamente en") + " " + root.confirmSeconds + " s"
                    color: Theme.muted
                    font.pixelSize: 12
                    font.family: Theme.fontFamily
                    Layout.alignment: Qt.AlignHCenter
                }

                RowLayout {
                    Layout.fillWidth: true
                    Layout.topMargin: 6
                    spacing: 8

                    Rectangle {
                        Layout.fillWidth: true
                        implicitHeight: 34
                        radius: 17
                        color: revertMA.pressed
                            ? Qt.hsva(Theme.warning.hsvHue, Theme.warning.hsvSaturation, Theme.warning.hsvValue, 0.55)
                            : revertMA.containsMouse
                                ? Qt.hsva(Theme.warning.hsvHue, Theme.warning.hsvSaturation, Theme.warning.hsvValue, 0.40)
                                : Qt.hsva(Theme.warning.hsvHue, Theme.warning.hsvSaturation, Theme.warning.hsvValue, 0.25)
                        Behavior on color { ColorAnimation { duration: 120 } }
                        Text {
                            anchors.centerIn: parent
                            text: I18n.t("config.displays.revert", "Revertir")
                            color: Theme.text
                            font.pixelSize: 12
                            font.bold: true
                            font.family: Theme.fontFamily
                        }
                        MouseArea {
                            id: revertMA
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.confirmRevert()
                        }
                    }
                    Rectangle {
                        Layout.fillWidth: true
                        implicitHeight: 34
                        radius: 17
                        color: keepMA.pressed
                            ? Qt.hsva(Theme.success.hsvHue, Theme.success.hsvSaturation, Theme.success.hsvValue, 0.75)
                            : keepMA.containsMouse
                                ? Qt.hsva(Theme.success.hsvHue, Theme.success.hsvSaturation, Theme.success.hsvValue, 0.60)
                                : Qt.hsva(Theme.success.hsvHue, Theme.success.hsvSaturation, Theme.success.hsvValue, 0.45)
                        Behavior on color { ColorAnimation { duration: 120 } }
                        Text {
                            anchors.centerIn: parent
                            text: I18n.t("config.displays.keep", "Mantener")
                            color: Theme.text
                            font.pixelSize: 12
                            font.bold: true
                            font.family: Theme.fontFamily
                        }
                        MouseArea {
                            id: keepMA
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.confirmKeep()
                        }
                    }
                }
            }
        }
    }
}
