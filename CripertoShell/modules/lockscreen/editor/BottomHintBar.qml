import QtQuick
import QtQuick.Layouts
import QtQuick.Effects
import CripertoShell 1.0

Item {
    id: root

    required property var stateRef
    property Item underLayer: null
    property var wallpaperItem: null
    property string wallpaperPath: ""
    property real screenWidth: 1920
    property real screenHeight: 1080
    property real hudWidth: screenWidth
    property real hudHeight: screenHeight
    property bool isParallaxPreviewEnabled: true
    property bool historyPopupOpen: false
    property bool resolutionPopupOpen: false

    visible: stateRef ? (stateRef.hudVisible && (stateRef.hintBarVisible !== false)) : false
    opacity: visible ? 1.0 : 0.0
    Behavior on opacity {
        enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
        NumberAnimation { duration: 150; easing.type: Easing.OutCubic }
    }

    width: Math.min(root.screenWidth - 28, Math.max(320, dockRow.implicitWidth + 20))
    height: 40

    property string hoverTip: ""
    property real hoverTipX: 0
    property bool hoverTipVisible: false

    function showTip(txt, item) {
        if (!txt || !item) return
        var pt = item.mapToItem(root, item.width / 2, 0)
        hoverTip = txt
        hoverTipX = pt.x
        hoverTipVisible = true
    }

    function hideTip() {
        hoverTipVisible = false
    }

    // Fondo pill flotante con Glassmorphism
    Rectangle {
        id: dockBg
        anchors.fill: parent
        radius: 13
        color: (GamemodeService.gamemodeActive || !HyprlandConfig.blurEnabled)
            ? Qt.hsva(Theme.surface.hsvHue, Theme.surface.hsvSaturation, Math.min(1, Theme.surface.hsvValue + 0.04), 0.94)
            : Qt.hsva(Theme.surface.hsvHue, Theme.surface.hsvSaturation, Theme.surface.hsvValue + 0.03, 0.80)
        border.color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.14)
        border.width: 1

        layer.enabled: root.visible && !GamemodeService.gamemodeActive
        layer.effect: MultiEffect {
            shadowEnabled: true
            shadowColor: "#88000000"
            shadowBlur: 0.65
            shadowVerticalOffset: 6
        }
    }

    component DockSep: Rectangle {
        width: 1
        height: 20
        Layout.alignment: Qt.AlignVCenter
        color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.12)
    }

    component DockBtn: Rectangle {
        id: dBtn
        property string label: ""
        property string iconName: ""
        property bool active: false
        property bool enabledBtn: true
        property bool accentFill: false
        property bool dirtyDot: false
        property string tooltipText: ""
        signal triggered()

        height: 28
        implicitWidth: dBtnRow.implicitWidth + (label !== "" ? 16 : 12)
        radius: 8
        opacity: enabledBtn ? 1.0 : 0.35
        color: accentFill
            ? (active ? Theme.accent : (dBtnHov.hovered ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.28) : Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.16)))
            : (active
                ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.22)
                : (dBtnHov.hovered && enabledBtn ? Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.10) : "transparent"))
        border.color: active || accentFill
            ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, accentFill && !active ? 0.45 : 0.65)
            : (dBtnHov.hovered && enabledBtn ? Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.12) : "transparent")
        border.width: 1

        HoverHandler {
            id: dBtnHov
            enabled: dBtn.tooltipText !== ""
            onHoveredChanged: hovered ? root.showTip(dBtn.tooltipText, dBtn) : root.hideTip()
        }

        Row {
            id: dBtnRow
            anchors.centerIn: parent
            spacing: 5

            Rectangle {
                visible: dBtn.dirtyDot
                anchors.verticalCenter: parent.verticalCenter
                width: 6; height: 6; radius: 3
                color: Theme.warning
            }

            Image {
                visible: dBtn.iconName !== ""
                anchors.verticalCenter: parent.verticalCenter
                width: 12; height: 12
                source: dBtn.iconName !== "" ? (Theme.iconsPath + dBtn.iconName) : ""
                sourceSize: Qt.size(12, 12)
                layer.enabled: root.visible && dBtn.iconName !== ""
                layer.effect: MultiEffect {
                    colorization: 1.0
                    colorizationColor: (dBtn.accentFill && dBtn.active) ? Theme.surface : (dBtn.active || dBtn.accentFill ? Theme.accent : Theme.text)
                }
            }

            Text {
                visible: dBtn.label !== ""
                anchors.verticalCenter: parent.verticalCenter
                text: dBtn.label
                color: (dBtn.accentFill && dBtn.active) ? Theme.surface : (dBtn.active || dBtn.accentFill ? Theme.accent : Theme.text)
                font { family: Theme.fontFamily; pixelSize: 10; bold: dBtn.active || dBtn.accentFill || dBtn.dirtyDot }
            }
        }

        MouseArea {
            anchors.fill: parent
            enabled: dBtn.enabledBtn
            cursorShape: dBtn.enabledBtn ? Qt.PointingHandCursor : Qt.ArrowCursor
            onClicked: dBtn.triggered()
        }
    }

    RowLayout {
        id: dockRow
        anchors.centerIn: parent
        spacing: 6

        // 1. Guardar + Historial
        DockBtn {
            label: I18n.t("lockscreen.editor.save", "Save")
            iconName: "download.svg"
            accentFill: true
            dirtyDot: !!(root.stateRef && root.stateRef.hasUnsavedChanges)
            tooltipText: I18n.t("lockscreen.editor.hints.save_tt", "Save preset changes (Ctrl+S)")
            onTriggered: if (root.stateRef) root.stateRef.saveCurrentPreset()
        }

        DockBtn {
            iconName: "undo.svg"
            enabledBtn: !!(root.stateRef && root.stateRef.canUndo)
            tooltipText: (root.stateRef && root.stateRef.canUndo && root.stateRef.lastUndoActionName)
                ? (I18n.t("common.actions.undo", "Undo") + ": " + root.stateRef.lastUndoActionName + " (Ctrl+Z)")
                : I18n.t("lockscreen.editor.hints.undo_tt", "Undo (Ctrl+Z)")
            onTriggered: if (root.stateRef) root.stateRef.undo()
        }

        DockBtn {
            iconName: "redo.svg"
            enabledBtn: !!(root.stateRef && root.stateRef.canRedo)
            tooltipText: (root.stateRef && root.stateRef.canRedo && root.stateRef.lastRedoActionName)
                ? (I18n.t("common.actions.redo", "Redo") + ": " + root.stateRef.lastRedoActionName + " (Ctrl+Y)")
                : I18n.t("lockscreen.editor.hints.redo_tt", "Redo (Ctrl+Y)")
            onTriggered: if (root.stateRef) root.stateRef.redo()
        }

        DockBtn {
            iconName: "recent.svg"
            active: root.historyPopupOpen
            enabledBtn: !!(root.stateRef && root.stateRef.historyTimeline && root.stateRef.historyTimeline.length > 0)
            tooltipText: I18n.t("lockscreen.editor.hints.history_tt", "Edit History Timeline")
            onTriggered: {
                root.resolutionPopupOpen = false
                root.historyPopupOpen = !root.historyPopupOpen
            }
        }

        DockSep {}

        // 2. Toggles de Workspace
        DockBtn {
            label: I18n.t("lockscreen.editor.layers", "Layers")
            iconName: "dock.svg"
            active: !!(root.stateRef && root.stateRef.layersPanelVisible)
            tooltipText: I18n.t("lockscreen.editor.hints.layers_tt", "Show or hide Layers panel (F3 / L)")
            onTriggered: if (root.stateRef) root.stateRef.layersPanelVisible = !root.stateRef.layersPanelVisible
        }

        DockBtn {
            label: I18n.t("lockscreen.editor.inspector", "Inspector")
            iconName: "settings.svg"
            active: !!(root.stateRef && root.stateRef.panelVisible)
            tooltipText: I18n.t("lockscreen.editor.hints.inspector_tt", "Show or hide Inspector (F4 / P)")
            onTriggered: if (root.stateRef) root.stateRef.panelVisible = !root.stateRef.panelVisible
        }

        DockBtn {
            iconName: "center-focus.svg"
            active: !!(root.stateRef && root.stateRef.guidelinesVisible)
            tooltipText: I18n.t("lockscreen.editor.hints.guides_tt", "Composition guides (F5 / G)")
            onTriggered: if (root.stateRef) root.stateRef.guidelinesVisible = !root.stateRef.guidelinesVisible
        }

        DockBtn {
            iconName: "wallpaper.svg"
            active: root.isParallaxPreviewEnabled
            tooltipText: I18n.t("lockscreen.editor.hints.parallax_tt", "Preview Parallax in editor (F7 / X)")
            onTriggered: if (root.stateRef) root.stateRef.parallaxPreviewEnabled = !root.stateRef.parallaxPreviewEnabled
        }

        DockBtn {
            iconName: "visibility-off.svg"
            tooltipText: I18n.t("lockscreen.editor.hints.hide_ui_tt", "Hide full editor interface (F2 / H)")
            onTriggered: {
                if (root.stateRef) {
                    root.stateRef.hudVisible = false
                    root.stateRef.passwordTestingActive = true
                }
            }
        }

        DockSep {}

        // 3. Control de Zoom
        Rectangle {
            height: 28
            implicitWidth: zoomRow.implicitWidth + 8
            radius: 8
            color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.05)
            border.color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.10)
            border.width: 1

            WheelHandler {
                target: null
                onWheel: event => {
                    if (!root.stateRef) { event.accepted = false; return }
                    var dy = event.angleDelta ? event.angleDelta.y : 0
                    if (dy > 0) root.stateRef.zoomIn(root.screenWidth, root.screenHeight)
                    else if (dy < 0) root.stateRef.zoomOut(root.screenWidth, root.screenHeight)
                    event.accepted = true
                }
            }

            RowLayout {
                id: zoomRow
                anchors.centerIn: parent
                spacing: 2

                Rectangle {
                    width: 20; height: 22; radius: 5
                    color: zmHov.hovered ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.20) : "transparent"
                    HoverHandler {
                        id: zmHov
                        onHoveredChanged: hovered ? root.showTip(I18n.t("lockscreen.editor.hints.zoom_out_tt", "Zoom out canvas (Ctrl+Wheel)"), this) : root.hideTip()
                    }
                    Text { anchors.centerIn: parent; text: "-"; color: Theme.text; font { family: Theme.fontFamily; pixelSize: 12; bold: true } }
                    MouseArea {
                        anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                        onClicked: if (root.stateRef) root.stateRef.zoomOut(root.screenWidth, root.screenHeight)
                    }
                }

                Rectangle {
                    height: 22; radius: 5
                    implicitWidth: zoomPctTxt.implicitWidth + 10
                    color: zResetHov.hovered ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.18) : "transparent"
                    HoverHandler {
                        id: zResetHov
                        onHoveredChanged: hovered ? root.showTip(I18n.t("lockscreen.editor.hints.zoom_reset_tt", "Reset Zoom 100%"), this) : root.hideTip()
                    }
                    Text {
                        id: zoomPctTxt
                        anchors.centerIn: parent
                        text: Math.round((root.stateRef ? root.stateRef.canvasZoom : 1.0) * 100) + "%"
                        color: (root.stateRef && Math.abs(root.stateRef.canvasZoom - 1.0) > 0.01) ? Theme.accent : Theme.text
                        font { family: Theme.fontFamily; pixelSize: 10; bold: true }
                    }
                    MouseArea {
                        anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                        onClicked: if (root.stateRef) root.stateRef.resetZoom()
                    }
                }

                Rectangle {
                    width: 20; height: 22; radius: 5
                    color: zpHov.hovered ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.20) : "transparent"
                    HoverHandler {
                        id: zpHov
                        onHoveredChanged: hovered ? root.showTip(I18n.t("lockscreen.editor.hints.zoom_in_tt", "Zoom in canvas (Ctrl+Wheel)"), this) : root.hideTip()
                    }
                    Text { anchors.centerIn: parent; text: "+"; color: Theme.text; font { family: Theme.fontFamily; pixelSize: 11; bold: true } }
                    MouseArea {
                        anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                        onClicked: if (root.stateRef) root.stateRef.zoomIn(root.screenWidth, root.screenHeight)
                    }
                }
            }
        }

        DockSep {}

        // 3b. Simulador de Resoluciones
        DockBtn {
            label: (root.stateRef && root.stateRef.previewResolutionId && root.stateRef.previewResolutionId !== "native")
                ? root.stateRef.previewResolutionId.toUpperCase()
                : I18n.t("lockscreen.editor.res.native_short", "Native")
            iconName: "monitor.svg"
            active: root.resolutionPopupOpen || Boolean(root.stateRef && root.stateRef.previewResolutionId && root.stateRef.previewResolutionId !== "native")
            tooltipText: I18n.t("lockscreen.editor.hints.res_sim_tt", "Simulate Monitor Resolution")
            onTriggered: {
                root.historyPopupOpen = false
                root.resolutionPopupOpen = !root.resolutionPopupOpen
            }
        }

        DockSep {}

        // 4. Probar contraseña + Atajos (?)
        DockBtn {
            label: (root.stateRef && root.stateRef.passwordTestingActive) ? I18n.t("lockscreen.editor.hints.free_edit", "Free Editing") : I18n.t("lockscreen.editor.hints.test_btn", "Test")
            iconName: (root.stateRef && root.stateRef.passwordTestingActive) ? "edit.svg" : "play.svg"
            accentFill: true
            active: !!(root.stateRef && root.stateRef.passwordTestingActive)
            tooltipText: I18n.t("lockscreen.editor.hints.test_tt", "Test typing password and interactivity (F8 / Esc)")
            onTriggered: if (root.stateRef) root.stateRef.passwordTestingActive = !root.stateRef.passwordTestingActive
        }

        DockBtn {
            iconName: "help.svg"
            active: !!(root.stateRef && root.stateRef.shortcutsModalOpen)
            tooltipText: I18n.t("lockscreen.editor.hints.shortcuts_tt", "Keyboard and mouse shortcuts (?)")
            onTriggered: if (root.stateRef) root.stateRef.shortcutsModalOpen = !root.stateRef.shortcutsModalOpen
        }
    }

    // Popup de Línea de Tiempo de Historial
    Rectangle {
        visible: root.visible && root.historyPopupOpen && root.stateRef && root.stateRef.historyTimeline && root.stateRef.historyTimeline.length > 0
        z: 99998
        anchors.left: parent.left
        anchors.bottom: parent.top
        anchors.bottomMargin: 10
        width: 240
        height: Math.min(260, histCol.implicitHeight + 16)
        radius: 12
        color: Qt.hsva(Theme.surface.hsvHue, Theme.surface.hsvSaturation, Math.min(1, Theme.surface.hsvValue + 0.04), 0.96)
        border.color: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.35)
        border.width: 1

        ColumnLayout {
            id: histCol
            anchors { fill: parent; margins: 8 }
            spacing: 4

            Text {
                text: I18n.t("lockscreen.editor.history_title", "Undo / Redo Timeline")
                color: Theme.accent
                font { family: Theme.fontFamily; pixelSize: 10; bold: true }
            }

            Flickable {
                id: histFlick
                Layout.fillWidth: true
                Layout.preferredHeight: Math.min(210, histListCol.implicitHeight)
                contentWidth: width - histVbar.reservedSpace
                contentHeight: histListCol.implicitHeight
                clip: true
                boundsBehavior: Flickable.StopAtBounds

                CustomScrollBar {
                    id: histVbar
                    flickable: histFlick
                }

                ColumnLayout {
                    id: histListCol
                    width: histFlick.contentWidth
                    spacing: 3

                    Repeater {
                        model: root.stateRef ? root.stateRef.historyTimeline : []
                        delegate: Rectangle {
                            required property var modelData
                            Layout.fillWidth: true
                            height: 24
                            radius: 6
                            color: modelData.isCurrent
                                ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.22)
                                : (hHov.hovered ? Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.08) : "transparent")
                            border.color: modelData.isCurrent ? Theme.accent : "transparent"
                            border.width: 1
                            opacity: modelData.isFuture ? 0.50 : 1.0
                            HoverHandler { id: hHov }

                            Text {
                                anchors { left: parent.left; right: parent.right; leftMargin: 8; rightMargin: 8; verticalCenter: parent.verticalCenter }
                                text: (modelData.isCurrent ? "● " : (modelData.isFuture ? "○ " : "• ")) + (modelData.actionName || "")
                                color: modelData.isCurrent ? Theme.accent : Theme.text
                                font { family: Theme.fontFamily; pixelSize: 10; bold: modelData.isCurrent }
                                elide: Text.ElideRight
                            }

                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    if (root.stateRef && typeof root.stateRef.jumpToHistoryStep === "function") {
                                        root.stateRef.jumpToHistoryStep(modelData.stackPos)
                                    }
                                    root.historyPopupOpen = false
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    // Popup de Selector de Resolución Simulada
    Rectangle {
        visible: root.visible && root.resolutionPopupOpen && root.stateRef
        z: 99998
        anchors.right: parent.right
        anchors.rightMargin: 60
        anchors.bottom: parent.top
        anchors.bottomMargin: 10
        width: 230
        height: resCol.implicitHeight + 16
        radius: 12
        color: Qt.hsva(Theme.surface.hsvHue, Theme.surface.hsvSaturation, Math.min(1, Theme.surface.hsvValue + 0.04), 0.96)
        border.color: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.35)
        border.width: 1

        ColumnLayout {
            id: resCol
            anchors { fill: parent; margins: 8 }
            spacing: 3

            Text {
                text: I18n.t("lockscreen.editor.res.title", "Preview Viewport Resolution")
                color: Theme.accent
                font { family: Theme.fontFamily; pixelSize: 10; bold: true }
            }

            Repeater {
                model: root.stateRef ? root.stateRef.resolutionPresets : []
                delegate: Rectangle {
                    required property var modelData
                    readonly property bool isCur: root.stateRef && root.stateRef.previewResolutionId === modelData.id
                    Layout.fillWidth: true
                    height: 24
                    radius: 6
                    color: isCur
                        ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.22)
                        : (rHov.hovered ? Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.08) : "transparent")
                    border.color: isCur ? Theme.accent : "transparent"
                    border.width: 1
                    HoverHandler { id: rHov }

                    Text {
                        anchors { left: parent.left; right: parent.right; leftMargin: 8; rightMargin: 8; verticalCenter: parent.verticalCenter }
                        text: modelData.label
                        color: isCur ? Theme.accent : Theme.text
                        font { family: Theme.fontFamily; pixelSize: 10; bold: isCur }
                        elide: Text.ElideRight
                    }

                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            if (root.stateRef && typeof root.stateRef.setPreviewResolution === "function") {
                                root.stateRef.setPreviewResolution(modelData.id, root.hudWidth, root.hudHeight)
                            }
                            root.resolutionPopupOpen = false
                        }
                    }
                }
            }
        }
    }

    // Tooltip flotante sobre el dock inferior
    Rectangle {
        visible: root.hoverTipVisible && root.hoverTip !== ""
        z: 99999
        x: Math.max(-40, Math.min(root.width - width + 40, root.hoverTipX - width / 2))
        anchors.bottom: parent.top
        anchors.bottomMargin: 8
        implicitWidth: dockTipTxt.implicitWidth + 16
        height: 24
        radius: 6
        color: Qt.hsva(Theme.surface.hsvHue, Theme.surface.hsvSaturation, Math.max(0, Theme.surface.hsvValue - 0.08), 0.98)
        border.color: Theme.accent
        border.width: 1

        Text {
            id: dockTipTxt
            anchors.centerIn: parent
            text: root.hoverTip
            color: Theme.text
            font { family: Theme.fontFamily; pixelSize: 10; bold: true }
        }
    }
}
