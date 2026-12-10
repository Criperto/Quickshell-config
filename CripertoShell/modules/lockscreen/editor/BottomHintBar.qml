import QtQuick
import QtQuick.Layouts
import QtQuick.Effects
import CripertoShell 1.0
import "../LockGeometry.js" as LockGeometry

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

    width: Math.min(root.hudWidth - 28, Math.max(320, dockRow.implicitWidth + 20))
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
            shadowEnabled: !GamemodeService.gamemodeActive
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
            label: {
                if (!root.stateRef || !root.stateRef.isSimulatedViewport) {
                    return I18n.t("lockscreen.editor.res.native_short", "Native")
                }
                var idTxt = (root.stateRef.previewResolutionId === "custom")
                    ? (Math.round(root.stateRef.basePreviewWidth) + "×" + Math.round(root.stateRef.basePreviewHeight))
                    : ((root.stateRef.previewResolutionId && root.stateRef.previewResolutionId !== "native")
                        ? root.stateRef.previewResolutionId.toUpperCase()
                        : I18n.t("lockscreen.editor.res.native_short", "Native"))
                var sc = root.stateRef.previewScale ?? 1.0
                var scTxt = Math.abs(sc - 1.0) > 0.005 ? (" @" + Number(sc).toFixed(2).replace(/\.?0+$/, "") + "×") : ""
                var rotTxt = root.stateRef.previewRotated ? " ↕" : ""
                return idTxt + rotTxt + scTxt
            }
            iconName: "monitor.svg"
            active: root.resolutionPopupOpen || Boolean(root.stateRef && root.stateRef.isSimulatedViewport)
            tooltipText: I18n.t("lockscreen.editor.hints.res_sim_tt", "Simulate Monitor Resolution & Scale")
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

    // Popup de Selector de Resolución Simulada, Escala y Orientación
    Rectangle {
        id: resPopup
        visible: root.visible && root.resolutionPopupOpen && root.stateRef
        z: 99998
        anchors.right: parent.right
        anchors.rightMargin: 60
        anchors.bottom: parent.top
        anchors.bottomMargin: 10
        width: 286
        height: resCol.implicitHeight + 18
        radius: 12
        color: Qt.hsva(Theme.surface.hsvHue, Theme.surface.hsvSaturation, Math.min(1, Theme.surface.hsvValue + 0.04), 0.96)
        border.color: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.35)
        border.width: 1

        function syncInputsFromState() {
            if (!root.stateRef) return
            customWInput.text = String(Math.round(root.stateRef.basePreviewWidth || root.stateRef.customPreviewWidth || 1920))
            customHInput.text = String(Math.round(root.stateRef.basePreviewHeight || root.stateRef.customPreviewHeight || 1080))
            customScaleInput.text = Number(root.stateRef.previewScale ?? 1.0).toFixed(2).replace(/\.?0+$/, "")
        }

        onVisibleChanged: {
            if (visible) syncInputsFromState()
        }

        Connections {
            target: root.stateRef
            enabled: resPopup.visible
            ignoreUnknownSignals: true
            function onScreenWidthChanged() { if (!customWInput.activeFocus && !customHInput.activeFocus) resPopup.syncInputsFromState() }
            function onScreenHeightChanged() { if (!customWInput.activeFocus && !customHInput.activeFocus) resPopup.syncInputsFromState() }
            function onPreviewScaleChanged() { if (!customScaleInput.activeFocus) resPopup.syncInputsFromState() }
        }

        function applyCustomScaleInput() {
            if (!root.stateRef || typeof root.stateRef.setPreviewScale !== "function") return
            var sv = parseFloat(customScaleInput.text.replace(",", "."))
            if (!isNaN(sv)) {
                root.stateRef.setPreviewScale(sv, root.hudWidth, root.hudHeight)
            }
            customScaleInput.text = Number(root.stateRef.previewScale ?? 1.0).toFixed(2).replace(/\.?0+$/, "")
        }

        function applyCustomInputs() {
            if (!root.stateRef) return
            var cw = parseInt(customWInput.text, 10)
            var ch = parseInt(customHInput.text, 10)
            var cs = parseFloat(customScaleInput.text.replace(",", "."))
            var curW = Math.round(root.stateRef.basePreviewWidth || 1920)
            var curH = Math.round(root.stateRef.basePreviewHeight || 1080)
            if (isNaN(cw) || cw < 320) cw = curW
            if (isNaN(ch) || ch < 320) ch = curH
            if (isNaN(cs) || cs < 0.5) cs = root.stateRef.previewScale || 1.0

            if (cw === curW && ch === curH && root.stateRef.previewResolutionId !== "custom") {
                root.stateRef.setPreviewScale(cs, root.hudWidth, root.hudHeight)
            } else {
                root.stateRef.setCustomPreviewResolution(cw, ch, cs, root.hudWidth, root.hudHeight)
            }
            resPopup.syncInputsFromState()
            root.stateRef.requestEditorFocus()
        }

        ColumnLayout {
            id: resCol
            anchors { fill: parent; margins: 9 }
            spacing: 6

            RowLayout {
                Layout.fillWidth: true
                spacing: 6

                Text {
                    Layout.fillWidth: true
                    text: I18n.t("lockscreen.editor.res.title", "Preview Viewport & Scale")
                    color: Theme.accent
                    font { family: Theme.fontFamily; pixelSize: 10; bold: true }
                    elide: Text.ElideRight
                }

                // Botón rápido Vertical / Horizontal (⇄ W↔H)
                Rectangle {
                    id: orientBtn
                    readonly property bool isVert: root.stateRef ? (root.stateRef.screenHeight > root.stateRef.screenWidth) : false
                    implicitWidth: orientRow.implicitWidth + 12
                    height: 22
                    radius: 6
                    color: isVert
                        ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.24)
                        : (orientHov.hovered ? Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.10) : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.05))
                    border.color: isVert ? Theme.accent : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.16)
                    border.width: 1
                    HoverHandler { id: orientHov }

                    RowLayout {
                        id: orientRow
                        anchors.centerIn: parent
                        spacing: 4

                        Image {
                            width: 11; height: 11
                            sourceSize: Qt.size(11, 11)
                            source: Theme.iconsPath + "phone.svg"
                            layer.enabled: true
                            layer.effect: MultiEffect {
                                colorization: 1.0
                                colorizationColor: orientBtn.isVert ? Theme.accent : Theme.text
                            }
                        }
                        Text {
                            text: orientBtn.isVert
                                ? I18n.t("lockscreen.editor.res.portrait_short", "Vertical")
                                : I18n.t("lockscreen.editor.res.swap_axis", "Rotate W↔H")
                            color: orientBtn.isVert ? Theme.accent : Theme.text
                            font { family: Theme.fontFamily; pixelSize: 9; bold: true }
                        }
                    }

                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            if (root.stateRef && typeof root.stateRef.togglePreviewOrientation === "function") {
                                root.stateRef.togglePreviewOrientation(root.hudWidth, root.hudHeight)
                                customWInput.text = String(Math.round(root.stateRef.basePreviewWidth))
                                customHInput.text = String(Math.round(root.stateRef.basePreviewHeight))
                            }
                        }
                    }
                }
            }

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 2

                Repeater {
                    model: root.stateRef ? root.stateRef.resolutionPresets : []
                    delegate: Rectangle {
                        required property var modelData
                        readonly property bool isCur: root.stateRef && root.stateRef.previewResolutionId === modelData.id
                        Layout.fillWidth: true
                        height: 22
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
                                    customWInput.text = String(Math.round(root.stateRef.basePreviewWidth))
                                    customHInput.text = String(Math.round(root.stateRef.basePreviewHeight))
                                    customScaleInput.text = Number(root.stateRef.previewScale ?? 1.0).toFixed(2).replace(/\.?0+$/, "")
                                }
                            }
                        }
                    }
                }
            }

            Rectangle { Layout.fillWidth: true; height: 1; color: Qt.rgba(1, 1, 1, 0.08) }

            // Escala simulada (HiDPI)
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 4

                Text {
                    text: I18n.t("lockscreen.editor.res.scale_title", "Display Scale (HiDPI)")
                    color: Theme.muted
                    font { family: Theme.fontFamily; pixelSize: 9; bold: true }
                }

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 4

                    Repeater {
                        model: [1.0, 1.25, 1.5, 1.75, 2.0]
                        delegate: Rectangle {
                            required property real modelData
                            readonly property bool isCurSc: root.stateRef && Math.abs((root.stateRef.previewScale ?? 1.0) - modelData) < 0.01
                            Layout.fillWidth: true
                            height: 22
                            radius: 6
                            color: isCurSc
                                ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.24)
                                : (scHov.hovered ? Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.09) : Qt.rgba(1, 1, 1, 0.05))
                            border.color: isCurSc ? Theme.accent : Qt.rgba(1, 1, 1, 0.10)
                            border.width: 1
                            HoverHandler { id: scHov }

                            Text {
                                anchors.centerIn: parent
                                text: modelData + "×"
                                color: isCurSc ? Theme.accent : Theme.text
                                font { family: Theme.fontFamily; pixelSize: 9; bold: isCurSc }
                            }

                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    if (root.stateRef && typeof root.stateRef.setPreviewScale === "function") {
                                        root.stateRef.setPreviewScale(modelData, root.hudWidth, root.hudHeight)
                                        customScaleInput.text = String(modelData)
                                    }
                                }
                            }
                        }
                    }

                    Rectangle {
                        Layout.preferredWidth: 46
                        height: 22
                        radius: 6
                        color: Qt.rgba(0, 0, 0, 0.28)
                        border.color: customScaleInput.activeFocus ? Theme.accent : Qt.rgba(1, 1, 1, 0.14)
                        border.width: 1

                        TextInput {
                            id: customScaleInput
                            anchors { fill: parent; leftMargin: 4; rightMargin: 4 }
                            verticalAlignment: TextInput.AlignVCenter
                            horizontalAlignment: TextInput.AlignHCenter
                            color: Theme.text
                            font { family: Theme.fontFamily; pixelSize: 9; bold: true }
                            selectByMouse: true
                            clip: true
                            validator: DoubleValidator { bottom: 0.5; top: 3.0; decimals: 2; notation: DoubleValidator.StandardNotation }
                            CustomTextCursor {}
                            onAccepted: {
                                resPopup.applyCustomScaleInput()
                                if (root.stateRef) root.stateRef.requestEditorFocus()
                            }
                            onEditingFinished: resPopup.applyCustomScaleInput()
                        }
                    }
                }
            }

            // Resolución personalizada (W × H)
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 4

                Text {
                    text: I18n.t("lockscreen.editor.res.custom_title", "Custom Resolution (W × H)")
                    color: Theme.muted
                    font { family: Theme.fontFamily; pixelSize: 9; bold: true }
                }

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 4

                    Rectangle {
                        Layout.fillWidth: true
                        height: 24
                        radius: 6
                        color: Qt.rgba(0, 0, 0, 0.28)
                        border.color: customWInput.activeFocus ? Theme.accent : Qt.rgba(1, 1, 1, 0.14)
                        border.width: 1

                        TextInput {
                            id: customWInput
                            anchors { fill: parent; leftMargin: 6; rightMargin: 6 }
                            verticalAlignment: TextInput.AlignVCenter
                            horizontalAlignment: TextInput.AlignHCenter
                            color: Theme.text
                            font { family: Theme.fontFamily; pixelSize: 10 }
                            selectByMouse: true
                            clip: true
                            validator: IntValidator { bottom: 320; top: 7680 }
                            CustomTextCursor {}
                            onAccepted: resPopup.applyCustomInputs()
                        }
                    }

                    Text { text: "×"; color: Theme.muted; font { family: Theme.fontFamily; pixelSize: 10; bold: true } }

                    Rectangle {
                        Layout.fillWidth: true
                        height: 24
                        radius: 6
                        color: Qt.rgba(0, 0, 0, 0.28)
                        border.color: customHInput.activeFocus ? Theme.accent : Qt.rgba(1, 1, 1, 0.14)
                        border.width: 1

                        TextInput {
                            id: customHInput
                            anchors { fill: parent; leftMargin: 6; rightMargin: 6 }
                            verticalAlignment: TextInput.AlignVCenter
                            horizontalAlignment: TextInput.AlignHCenter
                            color: Theme.text
                            font { family: Theme.fontFamily; pixelSize: 10 }
                            selectByMouse: true
                            clip: true
                            validator: IntValidator { bottom: 320; top: 7680 }
                            CustomTextCursor {}
                            onAccepted: resPopup.applyCustomInputs()
                        }
                    }

                    Rectangle {
                        width: 28; height: 24; radius: 6
                        color: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.24)
                        border.color: Theme.accent
                        border.width: 1

                        Image {
                            anchors.centerIn: parent
                            width: 13; height: 13
                            sourceSize: Qt.size(13, 13)
                            source: Theme.iconsPath + "check.svg"
                            layer.enabled: true
                            layer.effect: MultiEffect { colorization: 1.0; colorizationColor: Theme.accent }
                        }

                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: resPopup.applyCustomInputs()
                        }
                    }
                }
            }

            // Resumen de viewport lógico y factor de escala proporcional activo
            Text {
                Layout.fillWidth: true
                text: {
                    if (!root.stateRef) return ""
                    var lw = Math.round(root.stateRef.screenWidth)
                    var lh = Math.round(root.stateRef.screenHeight)
                    var sc = Math.max(0.5, Math.min(3.0, Number(root.stateRef.previewScale) || 1.0))
                    var fit = LockGeometry.getScreenScaleFactors(lw, lh, root.stateRef.refWidth, root.stateRef.refHeight, sc).fitMin
                    var fitTxt = Number(fit).toFixed(2).replace(/\.?0+$/, "")
                    var visTxt = (Math.abs(sc - 1.0) > 0.005) ? (" (" + Number(fit * sc).toFixed(2).replace(/\.?0+$/, "") + "×)") : ""
                    return I18n.t("lockscreen.editor.res.effective_fit_fmt", "Logical: %1 × %2 px · Fit: %3×")
                        .replace("%1", String(lw))
                        .replace("%2", String(lh))
                        .replace("%3", fitTxt + visTxt)
                }
                color: Theme.muted
                font { family: Theme.fontFamily; pixelSize: 9 }
                elide: Text.ElideRight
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
