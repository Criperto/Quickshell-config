// IconThemeManager.qml — vista del módulo "Iconos" en Config App.
//
// Tab 0 (Apps): lista temas de iconos, grid preview con 12 apps.
// Tab 1 (Cursor): lista temas de cursor, grid con cursors extraídos X11,
//                 control de tamaño +/-.

import "."

import QtQuick
import QtQuick.Controls
import QtQuick.Effects
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Widgets
import quickshell 1.0

Item {
    id: root

    // 0 = apps, 1 = cursor
    property int activeTab: 0
    property string selected: ""
    property int    pendingSize: IconThemeState.cursorSize || 24
    property bool   _userInteracted: false

    readonly property var currentList:
        activeTab === 0 ? IconThemeState.appThemes : IconThemeState.cursorThemes
    readonly property string currentSystemSelection:
        activeTab === 0 ? IconThemeState.appTheme : IconThemeState.cursorTheme

    // Modelo e íconos resueltos para el grid según tab activo.
    readonly property var previewModel:
        activeTab === 0 ? IconThemeState.previewApps : IconThemeState.previewCursors
    readonly property var resolvedMap:
        activeTab === 0 ? IconThemeState.resolvedIcons : IconThemeState.resolvedCursors

    function _initSelectionForTab() {
        var list = currentList
        if (list.length === 0) { selected = ""; return }
        var cur = currentSystemSelection
        var found = ""
        for (var i = 0; i < list.length; i++)
            if (list[i].name === cur) { found = cur; break }
        selected = found !== "" ? found : list[0].name
        _loadPreview(selected)
    }

    function _loadPreview(name) {
        if (!name) return
        if (activeTab === 0)
            IconThemeState.loadPreviewFor(name)
        else
            IconThemeState.loadCursorPreviewFor(name)
    }

    onActiveTabChanged: {
        _userInteracted = false
        _initSelectionForTab()
    }
    onSelectedChanged:  _loadPreview(selected)

    Connections {
        target: IconThemeState
        function onAppThemesChanged()    { if (root.activeTab === 0 && !root._userInteracted) root._initSelectionForTab() }
        function onCursorThemesChanged() { if (root.activeTab === 1 && !root._userInteracted) root._initSelectionForTab() }
        function onAppThemeChanged()     { if (root.activeTab === 0 && !root._userInteracted) root._initSelectionForTab() }
        function onCursorThemeChanged()  { if (root.activeTab === 1 && !root._userInteracted) root._initSelectionForTab() }
        function onCursorSizeChanged()   { root.pendingSize = IconThemeState.cursorSize }
    }

    Component.onCompleted: {
        pendingSize = IconThemeState.cursorSize || 24
        _initSelectionForTab()
    }

    // ── Layout ─────────────────────────────────────────────────────────
    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 4
        spacing: 10

        // ── Título ────────────────────────────────────────────────────
        ColumnLayout {
            Layout.fillWidth: true
            Layout.topMargin: 2
            Layout.bottomMargin: 6
            spacing: 4
            Text {
                text: I18n.t("config.icontheme.title", "Iconos")
                color: Theme.text
                font { pixelSize: 22; bold: true; family: Theme.fontFamilyDisplay }
            }
            Text {
                text: I18n.t("config.icontheme.subtitle", "Temas de iconos del sistema y cursor")
                color: Theme.muted
                font { pixelSize: 11; family: Theme.fontFamily }
            }
        }

        // Pestañas
        RowLayout {
            Layout.fillWidth: true
            spacing: 8
            TabPill {
                Layout.fillWidth: true
                label: I18n.t("config.icontheme.tab_app", "Iconos de temas")
                active: root.activeTab === 0
                onClicked: root.activeTab = 0
            }
            TabPill {
                Layout.fillWidth: true
                label: I18n.t("config.icontheme.tab_cursor", "Iconos de cursor")
                active: root.activeTab === 1
                onClicked: root.activeTab = 1
            }
        }

        // Separador horizontal
        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: 1
            Layout.topMargin: 2
            Layout.bottomMargin: 2
            color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.12)
        }

        // Cuerpo: lista + preview
        RowLayout {
            Layout.fillWidth: true
            Layout.fillHeight: true
            spacing: 12

            // ── Lista de temas (suelto) ─────────────────────────────────
            Item {
                Layout.preferredWidth: 260
                Layout.fillHeight: true
                clip: true

                ColumnLayout {
                    anchors.fill: parent
                    spacing: 6

                    Text {
                        text: root.activeTab === 0 ? I18n.t("config.icontheme.list_app", "Temas de iconos") : I18n.t("config.icontheme.list_cursor", "Temas de cursor")
                        color: Theme.muted
                        font.pixelSize: 10
                        font.bold: true
                        font.family: Theme.fontFamily
                        font.capitalization: Font.AllUppercase
                        font.letterSpacing: 1.2
                        Layout.bottomMargin: 4
                    }

                    ListView {
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        clip: true
                        model: root.currentList
                        spacing: 2
                        boundsBehavior: Flickable.StopAtBounds
        ScrollBar.vertical: ScrollBar {
                            policy: ScrollBar.AsNeeded
                            visible: !Theme.hideScrollbars && (size < 1.0)
                            contentItem: Rectangle {
                                implicitWidth: 4
                                radius: 2
                                color: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.45)
                            }
                        }

                        delegate: Rectangle {
                            id: rowItem
                            required property var modelData
                            required property int index
                            readonly property bool isSelected: modelData.name === root.selected
                            readonly property bool isApplied:  modelData.name === root.currentSystemSelection

                            anchors.left: parent ? parent.left : undefined
                            width: ListView.view.width - 10
                            height: 32
                            radius: 8
                            color: (isSelected && root._userInteracted)
                                ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.30)
                                : rowHov.hovered
                                    ? Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.08)
                                    : "transparent"
                            Behavior on color {
                                enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                                ColorAnimation { duration: 100 }
                            }

                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: 10
                                anchors.rightMargin: 8
                                spacing: 6

                                Text {
                                    Layout.fillWidth: true
                                    text: rowItem.modelData.displayName
                                    color: Theme.text
                                    font.pixelSize: 12
                                    font.family: Theme.fontFamily
                                    elide: Text.ElideRight
                                }

                                // Punto indicador (tema activo)
                                Rectangle {
                                    visible: rowItem.isApplied
                                    implicitWidth: 8
                                    implicitHeight: 8
                                    radius: 4
                                    color: Theme.accent
                                }
                            }

                            HoverHandler { id: rowHov }
                            MouseArea {
                                id: rowMA
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    root._userInteracted = true
                                    root.selected = rowItem.modelData.name
                                }
                            }
                        }
                    }
                }
            }

            // Separador vertical
            Rectangle {
                Layout.fillHeight: true
                Layout.topMargin: 4
                Layout.bottomMargin: 4
                implicitWidth: 1
                color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.08)
            }

            // ── Preview (suelto) ───────────────────────────────────────
            Item {
                Layout.fillWidth: true
                Layout.fillHeight: true
                clip: true

                ColumnLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 8
                    anchors.rightMargin: 4
                    spacing: 10

                    Text {
                        text: root.selected !== ""
                            ? I18n.t("config.icontheme.preview_with_name", "Preview — {name}").replace("{name}", root.selected)
                            : I18n.t("config.icontheme.preview", "Preview")
                        color: Theme.text
                        font.pixelSize: 13
                        font.bold: true
                        font.family: Theme.fontFamily
                    }

                    // Spinner mientras resuelve
                    Text {
                        visible: IconThemeState.busyResolving
                        text: I18n.t("config.icontheme.loading", "Cargando…")
                        color: Theme.muted
                        font.pixelSize: 11
                        font.family: Theme.fontFamily
                    }

                    Flickable {
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        contentHeight: previewGrid.implicitHeight
                        clip: true
                        boundsBehavior: Flickable.StopAtBounds

                        GridLayout {
                            id: previewGrid
                            width: parent.width
                            columns: 4
                            rowSpacing: 14
                            columnSpacing: 12

                            Repeater {
                                model: root.previewModel
                                delegate: Item {
                                    required property string modelData
                                    Layout.preferredWidth: 88
                                    Layout.preferredHeight: 88
                                    Layout.fillWidth: true

                                    ColumnLayout {
                                        anchors.centerIn: parent
                                        spacing: 5

                                        Image {
                                            id: iconImg
                                            Layout.alignment: Qt.AlignHCenter
                                            Layout.preferredWidth: 52
                                            Layout.preferredHeight: 52
                                            asynchronous: true
                                            fillMode: Image.PreserveAspectFit
                                            source: {
                                                var p = root.resolvedMap[modelData]
                                                return (p && p !== "") ? ("file://" + p) : ""
                                            }
                                            visible: source !== "" && status !== Image.Error
                                        }

                                        // Fallback placeholder
                                        Rectangle {
                                            Layout.alignment: Qt.AlignHCenter
                                            Layout.preferredWidth: 52
                                            Layout.preferredHeight: 52
                                            radius: 10
                                            visible: !iconImg.visible
                                            color: Qt.hsva(Theme.muted.hsvHue, Theme.muted.hsvSaturation, Theme.muted.hsvValue, 0.14)
                                            Text {
                                                font.family: Theme.fontFamilyDisplay
                                                anchors.centerIn: parent
                                                text: "?"
                                                color: Theme.muted
                                                font.pixelSize: 20
                                                font.bold: true
                                            }
                                        }

                                        Text {
                                            Layout.alignment: Qt.AlignHCenter
                                            text: modelData
                                            color: Theme.muted
                                            font.pixelSize: 9
                                            font.family: Theme.fontFamily
                                            elide: Text.ElideRight
                                            Layout.maximumWidth: 86
                                            horizontalAlignment: Text.AlignHCenter
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }

        // Separador horizontal antes del control de tamaño
        Rectangle {
            visible: root.activeTab === 1
            Layout.fillWidth: true
            Layout.preferredHeight: 1
            Layout.topMargin: 2
            Layout.bottomMargin: 2
            color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.08)
        }

        // ── Control de tamaño (solo cursor, suelto) ──────────────────────
        RowLayout {
            visible: root.activeTab === 1
            Layout.fillWidth: true
            Layout.preferredHeight: 38
            spacing: 10

            Text {
                text: I18n.t("config.icontheme.cursor_size_label")
                color: Theme.text
                font.pixelSize: 13
                font.family: Theme.fontFamily
                Layout.fillWidth: true
            }

            StepBtn {
                label: "−"
                onClicked: root.pendingSize = Math.max(8, root.pendingSize - 1)
            }

            Rectangle {
                Layout.preferredWidth: 80
                Layout.preferredHeight: 30
                radius: 8
                color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.06)
                border.color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.10)
                border.width: 1

                TextField {
                    MouseArea {
                        anchors.fill: parent
                        acceptedButtons: Qt.RightButton
                        onClicked: (mouse) => {
                            if (mouse.button === Qt.RightButton) {
                                sharedContextMenu.open(parent)
                            }
                        }
                    }
                    id: sizeInput
                    anchors.fill: parent
                    anchors.margins: 2
                    background: Item {}
                    horizontalAlignment: TextInput.AlignHCenter
                    verticalAlignment: TextInput.AlignVCenter
                    color: Theme.text
                    font.pixelSize: 13
                    font.family: Theme.fontFamily
                    validator: IntValidator { bottom: 8; top: 96 }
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
                    text: String(root.pendingSize)
                    onEditingFinished: {
                        var v = parseInt(text, 10)
                        if (isNaN(v)) v = root.pendingSize
                        v = Math.max(8, Math.min(96, v))
                        root.pendingSize = v
                        text = String(v)
                    }
                }
            }

            StepBtn {
                label: "+"
                onClicked: root.pendingSize = Math.min(96, root.pendingSize + 1)
            }

            Text {
                text: "px"
                color: Theme.muted
                font.pixelSize: 12
                font.family: Theme.fontFamily
            }
        }

        // ── Footer ──────────────────────────────────────────────────────
        RowLayout {
            Layout.fillWidth: true
            Layout.topMargin: 4
            Layout.bottomMargin: 4

            Text {
                visible: IconThemeState.busyApplying
                text: I18n.t("config.icontheme.applying", "Aplicando…")
                color: Theme.muted
                font.pixelSize: 11
                font.family: Theme.fontFamily
                Layout.alignment: Qt.AlignVCenter
            }

            Item { Layout.fillWidth: true }

            Rectangle {
                id: applyBtn
                readonly property bool enabledNow: root.selected !== "" && !IconThemeState.busyApplying
                implicitWidth: applyTxt.implicitWidth + 32
                implicitHeight: 34
                radius: 8
                opacity: enabledNow ? 1.0 : 0.5
                color: applyMA.pressed
                    ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Math.min(1, Theme.accent.hsvValue + 0.18), 0.65)
                    : applyHov.hovered && enabledNow
                        ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.42)
                        : Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.28)
                scale: applyMA.pressed ? 0.94 : (applyHov.hovered && enabledNow ? 1.02 : 1.0)
                Behavior on color {
                    enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                    ColorAnimation { duration: 80 }
                }
                Behavior on scale {
                    enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                    NumberAnimation { duration: 80; easing.type: Easing.OutCubic }
                }
                HoverHandler { id: applyHov }
                Text {
                    id: applyTxt
                    anchors.centerIn: parent
                    text: I18n.t("config.icontheme.apply", "Aplicar")
                    color: Theme.accent
                    font.pixelSize: 13
                    font.bold: true
                    font.family: Theme.fontFamily
                }
                MouseArea {
                    id: applyMA
                    anchors.fill: parent
                    enabled: applyBtn.enabledNow
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        // Flash cursorShape → fuerza actualización inmediata del cursor en Wayland
                        applyMA.cursorShape = Qt.BusyCursor
                        cursorFlashTimer.restart()
                        if (root.activeTab === 0) {
                            IconThemeState.appTheme = root.selected
                            IconThemeState.applyApp(root.selected)
                        } else {
                            IconThemeState.cursorTheme = root.selected
                            IconThemeState.cursorSize   = root.pendingSize
                            IconThemeState.applyCursor(root.selected, root.pendingSize)
                        }
                    }
                }
                Timer {
                    id: cursorFlashTimer
                    interval: 150
                    repeat: false
                    onTriggered: applyMA.cursorShape = Qt.PointingHandCursor
                }
            }
        }
    }

    // ── Componentes auxiliares ──────────────────────────────────────────
    component TabPill: Rectangle {
        id: tab
        property string label: ""
        property bool active: false
        signal clicked()

        implicitHeight: 36
        radius: 10
        color: active
            ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.32)
            : tabMA.containsMouse
                ? Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.08)
                : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.04)
        border.color: active
            ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.55)
            : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.08)
        border.width: 1
        scale: tabMA.pressed ? 0.96 : (tabMA.containsMouse ? 1.02 : 1.0)
        Behavior on scale {
            enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
            NumberAnimation { duration: 120; easing.type: Easing.OutQuad }
        }
        Behavior on color {
            enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
            ColorAnimation { duration: 100 }
        }

        Text {
            anchors.centerIn: parent
            text: tab.label
            color: tab.active ? Theme.text : Theme.muted
            font.pixelSize: 12
            font.family: Theme.fontFamily
            font.bold: tab.active
        }
        MouseArea {
            id: tabMA
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: tab.clicked()
        }
    }

    component StepBtn: Rectangle {
        id: stp
        property string label: ""
        signal clicked()

        implicitWidth: 30
        implicitHeight: 30
        radius: 8
        color: stpMA.pressed
            ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.40)
            : stpHov.hovered
                ? Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.10)
                : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.06)
        border.color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.10)
        border.width: 1
        scale: stpMA.pressed ? 0.92 : (stpHov.hovered ? 1.08 : 1.0)
        Behavior on scale {
            enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
            NumberAnimation { duration: 120; easing.type: Easing.OutQuad }
        }
        HoverHandler { id: stpHov }
        Behavior on color {
            enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
            ColorAnimation { duration: 80 }
        }

        // Hold-repeat: 400ms pausa inicial → dispara cada 80ms mientras se mantiene
        Timer {
            id: holdDelayTimer
            interval: 400
            repeat: false
            onTriggered: holdRepeatTimer.start()
        }
        Timer {
            id: holdRepeatTimer
            interval: 80
            repeat: true
            onTriggered: stp.clicked()
        }

        Text {
            anchors.centerIn: parent
            text: stp.label
            color: Theme.text
            font.pixelSize: 16
            font.bold: true
            font.family: Theme.fontFamily
        }
        MouseArea {
            id: stpMA
            anchors.fill: parent
            cursorShape: Qt.PointingHandCursor
            onPressed: {
                stp.clicked()          // disparo inmediato
                holdDelayTimer.restart()
            }
            onReleased: { holdDelayTimer.stop(); holdRepeatTimer.stop() }
            onCanceled: { holdDelayTimer.stop(); holdRepeatTimer.stop() }
        }
    }

    ContextMenu {
        id: sharedContextMenu
    }
}
