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
    property bool isParallaxPreviewEnabled: true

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
                layer.enabled: root.visible && dBtn.iconName !== "" && !GamemodeService.gamemodeActive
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
            label: "Guardar"
            iconName: "download.svg"
            accentFill: true
            dirtyDot: !!(root.stateRef && root.stateRef.hasUnsavedChanges)
            tooltipText: "Guardar cambios en el preset (Ctrl+S)"
            onTriggered: if (root.stateRef) root.stateRef.saveCurrentPreset()
        }

        DockBtn {
            iconName: "undo.svg"
            enabledBtn: !!(root.stateRef && root.stateRef.canUndo)
            tooltipText: (root.stateRef && root.stateRef.canUndo && root.stateRef.lastUndoActionName)
                ? ("Deshacer: " + root.stateRef.lastUndoActionName + " (Ctrl+Z)")
                : "Deshacer (Ctrl+Z)"
            onTriggered: if (root.stateRef) root.stateRef.undo()
        }

        DockBtn {
            iconName: "redo.svg"
            enabledBtn: !!(root.stateRef && root.stateRef.canRedo)
            tooltipText: (root.stateRef && root.stateRef.canRedo && root.stateRef.lastRedoActionName)
                ? ("Rehacer: " + root.stateRef.lastRedoActionName + " (Ctrl+Y)")
                : "Rehacer (Ctrl+Y)"
            onTriggered: if (root.stateRef) root.stateRef.redo()
        }

        DockSep {}

        // 2. Toggles de Workspace
        DockBtn {
            label: "Capas"
            iconName: "dock.svg"
            active: !!(root.stateRef && root.stateRef.layersPanelVisible)
            tooltipText: "Mostrar u ocultar panel Capas (F3 / L)"
            onTriggered: if (root.stateRef) root.stateRef.layersPanelVisible = !root.stateRef.layersPanelVisible
        }

        DockBtn {
            label: "Inspector"
            iconName: "settings.svg"
            active: !!(root.stateRef && root.stateRef.panelVisible)
            tooltipText: "Mostrar u ocultar Inspector (F4 / P)"
            onTriggered: if (root.stateRef) root.stateRef.panelVisible = !root.stateRef.panelVisible
        }

        DockBtn {
            iconName: "center-focus.svg"
            active: !!(root.stateRef && root.stateRef.guidelinesVisible)
            tooltipText: "Guías de composición (F5 / G)"
            onTriggered: if (root.stateRef) root.stateRef.guidelinesVisible = !root.stateRef.guidelinesVisible
        }

        DockBtn {
            iconName: "wallpaper.svg"
            active: root.isParallaxPreviewEnabled
            tooltipText: "Previsualizar Parallax en editor (F7 / X)"
            onTriggered: if (root.stateRef) root.stateRef.parallaxPreviewEnabled = !root.stateRef.parallaxPreviewEnabled
        }

        DockBtn {
            iconName: "visibility-off.svg"
            tooltipText: "Ocultar interfaz completa del editor (F2 / H)"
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
                        onHoveredChanged: hovered ? root.showTip("Alejar lienzo (Ctrl+Rueda)", this) : root.hideTip()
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
                        onHoveredChanged: hovered ? root.showTip("Restablecer Zoom 100%", this) : root.hideTip()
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
                        onHoveredChanged: hovered ? root.showTip("Acercar lienzo (Ctrl+Rueda)", this) : root.hideTip()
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

        // 4. Probar contraseña + Atajos (?)
        DockBtn {
            label: (root.stateRef && root.stateRef.passwordTestingActive) ? "Editando Libre" : "Probar"
            iconName: (root.stateRef && root.stateRef.passwordTestingActive) ? "edit.svg" : "play.svg"
            accentFill: true
            active: !!(root.stateRef && root.stateRef.passwordTestingActive)
            tooltipText: "Probar escribir contraseña e interactividad (F8 / Esc)"
            onTriggered: if (root.stateRef) root.stateRef.passwordTestingActive = !root.stateRef.passwordTestingActive
        }

        DockBtn {
            iconName: "help.svg"
            active: !!(root.stateRef && root.stateRef.shortcutsModalOpen)
            tooltipText: "Atajos de teclado y ratón (?)"
            onTriggered: if (root.stateRef) root.stateRef.shortcutsModalOpen = !root.stateRef.shortcutsModalOpen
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
