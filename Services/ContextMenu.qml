import QtQuick
import Quickshell
import Quickshell.Wayland
import Quickshell.Io
import QtQuick.Layouts
import QtQuick.Effects
import quickshell 1.0

PanelWindow {
    id: menuWindow
    visible: false
    color: "transparent"

    property var target: null
    property var extraItems: []
    signal extraItemTriggered(var item)
    property real menuX: 0
    property real menuY: 0
    property real anchorX: 0
    property real anchorY: 0
    property bool flipH: false
    property bool flipV: false
    property bool isExpanded: false
    property bool isClosing: false
    property ShellScreen targetScreen: null
    readonly property real targetMenuWidth: 272
    readonly property real targetMenuHeight: menuLayout.implicitHeight + 12
    readonly property int windowRadius: (typeof HyprlandConfig !== "undefined" && HyprlandConfig.rounding >= 0) ? HyprlandConfig.rounding : 12
    readonly property real edgeMargin: Math.max(8, (typeof HyprlandConfig !== "undefined" && HyprlandConfig.gapsOut > 0) ? HyprlandConfig.gapsOut : 10)

    function resolveFocusedScreen(): ShellScreen {
        var scrs = Quickshell.screens;
        if (!scrs || scrs.length === 0) return null;
        if (scrs.length === 1) return scrs[0];
        if (typeof Hyprland !== "undefined" && Hyprland.focusedMonitor && Hyprland.focusedMonitor.name) {
            var found = scrs.find(s => s.name === Hyprland.focusedMonitor.name);
            if (found) return found;
        }
        return scrs[0];
    }

    function resolveScreenForPoint(x, y): ShellScreen {
        var scrs = Quickshell.screens;
        if (!scrs || scrs.length === 0) return null;
        for (var i = 0; i < scrs.length; i++) {
            var s = scrs[i];
            if (x >= s.x && x < s.x + s.width && y >= s.y && y < s.y + s.height) {
                return s;
            }
        }
        return resolveFocusedScreen();
    }

    function open(targetInput, customItems) {
        closeTimer.stop()
        isClosing = false
        target = targetInput
        extraItems = (customItems && Array.isArray(customItems)) ? customItems : []
        cursorposProc.running = false
        cursorposProc.running = true
    }

    property var _cursorTextRelativePt: null

    function openAtTextCursor(targetInput, customItems) {
        if (!targetInput) return;
        closeTimer.stop();
        isClosing = false;
        target = targetInput;
        extraItems = (customItems && Array.isArray(customItems)) ? customItems : [];

        var curPos = (typeof targetInput.cursorPosition === "number") ? targetInput.cursorPosition : 0;
        var rect = (typeof targetInput.positionToRectangle === "function") ? targetInput.positionToRectangle(curPos) : Qt.rect(0, 0, 0, 20);
        var pt = targetInput.mapToItem(null, rect.x, rect.y + rect.height);
        _cursorTextRelativePt = pt;

        // Si es un PanelWindow en capa layer-shell, sus coordenadas son relativas a la pantalla
        if (targetInput.Window && targetInput.Window.window && typeof targetInput.Window.window.exclusionMode !== "undefined") {
            var scr = targetInput.Window.window.screen || resolveFocusedScreen();
            var screenX = scr ? scr.x : 0;
            var screenY = scr ? scr.y : 0;
            _applyCoordinates(screenX + pt.x, screenY + pt.y);
            return;
        }

        // Para ventanas flotantes XDG Toplevel, consultar posición de la ventana activa en Hyprland
        activeWinPosProc.running = false;
        activeWinPosProc.running = true;
    }

    function close() {
        if (!visible || isClosing) return
        if (!Theme.animationsEnabled || GamemodeService.gamemodeActive) {
            forceClose()
            return
        }
        isClosing = true
        isExpanded = false
        closeTimer.restart()
    }

    function forceClose() {
        closeTimer.stop()
        isClosing = false
        isExpanded = false
        visible = false
        target = null
        targetScreen = null
        extraItems = []
    }

    Timer {
        id: closeTimer
        interval: 280
        repeat: false
        onTriggered: {
            menuWindow.visible = false
            menuWindow.target = null
            menuWindow.targetScreen = null
            menuWindow.isClosing = false
            menuWindow.extraItems = []
        }
    }

    screen: targetScreen ?? resolveFocusedScreen()

    Connections {
        target: menuWindow.target && menuWindow.target.Window.window ? menuWindow.target.Window.window : null
        enabled: menuWindow.target !== null && menuWindow.target.Window.window !== null
        ignoreUnknownSignals: true

        function onActiveChanged() {
            if (menuWindow.target && menuWindow.target.Window.window && !menuWindow.target.Window.window.active) {
                menuWindow.forceClose()
            }
        }
        function onVisibleChanged() {
            if (menuWindow.target && menuWindow.target.Window.window && !menuWindow.target.Window.window.visible) {
                menuWindow.forceClose()
            }
        }
        function onXChanged() {
            menuWindow.forceClose()
        }
        function onYChanged() {
            menuWindow.forceClose()
        }
    }

    Connections {
        target: menuWindow.target
        enabled: menuWindow.target !== null
        ignoreUnknownSignals: true

        function onVisibleChanged() {
            if (menuWindow.target && !menuWindow.target.visible) {
                menuWindow.forceClose()
            }
        }
    }

    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

    WlrLayershell.namespace: {
        var isTransparent = false
        if (target && target.Window.window && typeof target.Window.window.exclusionMode !== 'undefined') {
            isTransparent = AppService.effectiveBgOpacity < 0.49
        }
        return isTransparent ? "qsf-contextmenu" : "qs-contextmenu"
    }

    anchors.top: true
    anchors.bottom: true
    anchors.left: true
    anchors.right: true
    exclusionMode: ExclusionMode.Ignore

    Component.onDestruction: {
        cursorposProc.running = false
        activeWinPosProc.running = false
    }

    function _applyCoordinates(gx, gy) {
        var scr = menuWindow.resolveScreenForPoint(gx, gy)
        menuWindow.targetScreen = scr

        var screenWidth = scr ? scr.width : 1920
        var screenHeight = scr ? scr.height : 1080
        var screenX = scr ? scr.x : 0
        var screenY = scr ? scr.y : 0

        // Convertir de coordenadas globales del compositor a locales de la pantalla
        var cx = gx - screenX
        var cy = gy - screenY

        var menuWidth = menuWindow.targetMenuWidth
        var menuHeight = menuWindow.targetMenuHeight
        var margin = menuWindow.edgeMargin

        // Detección horizontal adaptativa:
        // ¿Hay espacio hacia la derecha?
        var canRight = (cx + menuWidth + margin <= screenWidth)
        var canLeft = (cx - menuWidth - margin >= 0)
        var shouldFlipH = false

        if (!canRight) {
            if (canLeft) {
                shouldFlipH = true
            } else {
                // Si en ningún lado cabe completo, elegir el lado que tenga mayor espacio disponible
                shouldFlipH = (cx > (screenWidth - cx))
            }
        } else {
            shouldFlipH = false
        }

        // Detección vertical adaptativa:
        // ¿Hay espacio hacia abajo?
        var canDown = (cy + menuHeight + margin <= screenHeight)
        var canUp = (cy - menuHeight - margin >= 0)
        var shouldFlipV = false

        if (!canDown) {
            if (canUp) {
                shouldFlipV = true
            } else {
                // Si en ningún lado cabe completo, elegir el lado que tenga mayor espacio disponible
                shouldFlipV = (cy > (screenHeight - cy))
            }
        } else {
            shouldFlipV = false
        }

        menuWindow.flipH = shouldFlipH
        menuWindow.flipV = shouldFlipV

        // Cálculo del punto de anclaje (en coordenadas locales de pantalla):
        if (!shouldFlipH) {
            menuWindow.anchorX = Math.max(margin, Math.min(screenWidth - menuWidth - margin, cx))
        } else {
            menuWindow.anchorX = Math.max(margin + menuWidth, Math.min(screenWidth - margin, cx))
        }

        if (!shouldFlipV) {
            menuWindow.anchorY = Math.max(margin, Math.min(screenHeight - menuHeight - margin, cy))
        } else {
            menuWindow.anchorY = Math.max(margin + menuHeight, Math.min(screenHeight - margin, cy))
        }

        menuWindow.menuX = shouldFlipH ? (menuWindow.anchorX - menuWidth) : menuWindow.anchorX
        menuWindow.menuY = shouldFlipV ? (menuWindow.anchorY - menuHeight) : menuWindow.anchorY

        if (!Theme.animationsEnabled || GamemodeService.gamemodeActive) {
            menuWindow.isExpanded = true
            menuWindow.visible = true
        } else {
            menuWindow.isExpanded = false
            menuWindow.visible = true
            Qt.callLater(function() {
                menuWindow.isExpanded = true
            })
        }
    }

    Process {
        id: cursorposProc
        command: ["hyprctl", "cursorpos"]
        running: false
        stdout: StdioCollector {
            onStreamFinished: {
                if (!target) return
                var output = text.trim()
                var parts = output.split(",")
                if (parts.length === 2) {
                    var gx = parseInt(parts[0].trim())
                    var gy = parseInt(parts[1].trim())
                    menuWindow._applyCoordinates(gx, gy)
                }
            }
        }
    }

    Process {
        id: activeWinPosProc
        command: ["hyprctl", "activewindow", "-j"]
        running: false
        stdout: StdioCollector {
            onStreamFinished: {
                if (!target) return
                try {
                    var info = JSON.parse(text)
                    var winX = (info.at && info.at.length > 0) ? info.at[0] : 0
                    var winY = (info.at && info.at.length > 1) ? info.at[1] : 0
                    var rel = menuWindow._cursorTextRelativePt || { x: 0, y: 0 }
                    var gx = winX + rel.x
                    var gy = winY + rel.y
                    menuWindow._applyCoordinates(gx, gy)
                } catch (err) {
                    cursorposProc.running = false
                    cursorposProc.running = true
                }
            }
        }
    }

    MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
        onClicked: menuWindow.close()
    }

    Rectangle {
        id: menuBox
        x: menuWindow.flipH ? (menuWindow.anchorX - width) : menuWindow.anchorX
        y: menuWindow.flipV ? (menuWindow.anchorY - height) : menuWindow.anchorY
        width: menuWindow.isExpanded ? menuWindow.targetMenuWidth : 1
        height: menuWindow.isExpanded ? menuWindow.targetMenuHeight : 1
        radius: menuWindow.windowRadius
        opacity: menuWindow.isExpanded ? 1.0 : 0.0

        Behavior on width {
            enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
            SpringAnimation {
                spring:  10.00
                damping: 0.65
                mass:    1.00
                epsilon: 1.00
            }
        }
        Behavior on height {
            enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
            SpringAnimation {
                spring:  10.00
                damping: 0.65
                mass:    1.00
                epsilon: 1.00
            }
        }
        Behavior on radius {
            enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
            SpringAnimation {
                spring:  10.00
                damping: 0.65
                mass:    1.00
                epsilon: 1.00
            }
        }
        Behavior on opacity {
            enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
            NumberAnimation {
                duration: menuWindow.isExpanded ? 160 : 120
                easing.type: Easing.OutCubic
            }
        }

        color: {
            var opacityVal = 0.90
            if (target && target.Window.window && typeof target.Window.window.exclusionMode !== 'undefined') {
                opacityVal = AppService.effectiveBgOpacity
            }
            if (GamemodeService.gamemodeActive) {
                opacityVal = 1.0
            }
            var hue = Theme.surface ? Theme.surface.hsvHue : 0
            var sat = Theme.surface ? Theme.surface.hsvSaturation : 0
            var val = Theme.surface ? Math.min(1, Theme.surface.hsvValue + 0.05) : 0.2
            return Qt.hsva(hue, sat, val, opacityVal)
        }
        border.color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.1)
        border.width: 1

        Item {
            id: menuContentClipper
            anchors.fill: parent
            clip: true

            Item {
                id: menuContentWrapper
                x: menuWindow.flipH ? (menuBox.width - menuWindow.targetMenuWidth) : 0
                y: menuWindow.flipV ? (menuBox.height - menuWindow.targetMenuHeight) : 0
                width: menuWindow.targetMenuWidth
                height: menuWindow.targetMenuHeight
                opacity: menuWindow.isExpanded ? 1.0 : 0.0
                Behavior on opacity {
                    enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                    NumberAnimation { duration: 150; easing.type: Easing.OutCubic }
                }

                ColumnLayout {
                    id: menuLayout
                    anchors.top: parent.top
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.margins: 6
                    spacing: 0

            // Elementos adicionales dinámicos (sin iconos, sugerencias, etc.)
            Repeater {
                model: menuWindow.extraItems
                delegate: Item {
                    id: extraDelegate
                    readonly property var itemData: modelData
                    readonly property bool isSeparator: itemData && itemData.kind === "separator"
                    readonly property bool isHeader: itemData && itemData.kind === "header"
                    readonly property bool isAction: !isSeparator && !isHeader
                    readonly property bool isEnabled: itemData && itemData.enabled !== false

                    Layout.fillWidth: true
                    Layout.preferredHeight: isSeparator ? 9 : (isHeader ? 26 : 34)
                    visible: true

                    // Separador
                    Rectangle {
                        anchors.fill: parent
                        anchors.topMargin: 4
                        anchors.bottomMargin: 4
                        anchors.leftMargin: 12
                        anchors.rightMargin: 12
                        color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.08)
                        visible: extraDelegate.isSeparator
                    }

                    // Encabezado
                    Text {
                        anchors.fill: parent
                        anchors.leftMargin: 16
                        anchors.rightMargin: 16
                        verticalAlignment: Text.AlignVCenter
                        text: (itemData && itemData.text) ? itemData.text : ""
                        font.family: Theme.fontFamily
                        font.pixelSize: 11
                        font.bold: true
                        color: Theme.muted
                        elide: Text.ElideRight
                        visible: extraDelegate.isHeader
                    }

                    // Ítem de acción
                    Rectangle {
                        radius: 6
                        color: extraMA.containsMouse && extraDelegate.isEnabled ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.12) : "transparent"
                        border.color: extraMA.containsMouse && extraDelegate.isEnabled ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.4) : "transparent"
                        border.width: 1
                        visible: extraDelegate.isAction

                        anchors {
                            fill: parent
                            leftMargin: 4
                            rightMargin: 4
                            topMargin: 2
                            bottomMargin: 2
                        }

                        Behavior on color { ColorAnimation { duration: 80 } }
                        Behavior on border.color { ColorAnimation { duration: 80 } }
                    }

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 16
                        anchors.rightMargin: 16
                        spacing: 8
                        visible: extraDelegate.isAction

                        Text {
                            Layout.fillWidth: true
                            text: (itemData && itemData.text) ? itemData.text : (typeof itemData === "string" ? itemData : "")
                            font.family: Theme.fontFamily
                            font.pixelSize: 13
                            font.bold: !!(itemData && itemData.bold)
                            color: extraMA.containsMouse && extraDelegate.isEnabled ? Theme.accent : Theme.text
                            elide: Text.ElideRight
                            opacity: extraDelegate.isEnabled ? 1.0 : 0.4
                        }

                        Text {
                            text: (itemData && itemData.shortcut) ? itemData.shortcut : ""
                            color: extraMA.containsMouse && extraDelegate.isEnabled ? Theme.accent : Theme.muted
                            font.family: Theme.fontFamily
                            font.pixelSize: 11
                            visible: text !== ""
                        }
                    }

                    MouseArea {
                        id: extraMA
                        anchors.fill: parent
                        hoverEnabled: extraDelegate.isAction && extraDelegate.isEnabled
                        cursorShape: (extraDelegate.isAction && extraDelegate.isEnabled) ? Qt.PointingHandCursor : Qt.ArrowCursor
                        enabled: extraDelegate.isAction && extraDelegate.isEnabled
                        onClicked: {
                            if (typeof itemData.onTriggered === "function") {
                                itemData.onTriggered();
                            }
                            menuWindow.extraItemTriggered(itemData);
                            menuWindow.close();
                        }
                    }
                }
            }

            // Separador divisorio entre extras y opciones estándar
            Rectangle {
                Layout.fillWidth: true
                height: 1
                color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.08)
                visible: menuWindow.extraItems && menuWindow.extraItems.length > 0
                Layout.topMargin: 4
                Layout.bottomMargin: 4
                Layout.leftMargin: 12
                Layout.rightMargin: 12
            }

            // Deshacer
            Item {
                id: undoItem
                visible: target ? !target.readOnly : false
                enabled: target ? target.canUndo : false
                opacity: enabled ? 1.0 : 0.4
                Layout.fillWidth: true
                Layout.preferredHeight: 34

                Rectangle {
                    radius: 6
                    color: undoMA.containsMouse && undoItem.enabled ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.12) : "transparent"
                    border.color: undoMA.containsMouse && undoItem.enabled ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.4) : "transparent"
                    border.width: 1

                    anchors {
                        fill: parent
                        leftMargin: 4
                        rightMargin: 4
                        topMargin: 2
                        bottomMargin: 2
                    }

                    Behavior on color { ColorAnimation { duration: 80 } }
                    Behavior on border.color { ColorAnimation { duration: 80 } }
                }

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 16
                    anchors.rightMargin: 16
                    spacing: 12

                    Image {
                        source: Theme.iconsPath + "undo.svg"
                        sourceSize: Qt.size(16, 16)
                        Layout.preferredWidth: 16
                        Layout.preferredHeight: 16
                        fillMode: Image.PreserveAspectFit
                        layer.enabled: menuWindow.visible
                        layer.effect: MultiEffect {
                            colorization: 1.0
                            colorizationColor: undoMA.containsMouse && undoItem.enabled ? Theme.accent : Theme.text
                        }
                    }

                    Item {
                        id: undoTextClip
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        clip: true

                        readonly property bool overflows: undoTextA.implicitWidth > undoTextClip.width
                        readonly property real gap: 24
                        readonly property real stride: undoTextA.implicitWidth + gap
                        property real offset: 0

                        SequentialAnimation on offset {
                            running: undoTextClip.overflows && undoMA.containsMouse
                            loops: GamemodeService.gamemodeActive ? 0 : Animation.Infinite
                            PauseAnimation { duration: 1000 }
                            NumberAnimation {
                                from: 0; to: -undoTextClip.stride
                                duration: undoTextClip.stride * 18
                                easing.type: Easing.Linear
                            }
                        }

                        Connections {
                            target: undoMA
                            function onContainsMouseChanged() {
                                if (!undoMA.containsMouse)
                                    undoTextClip.offset = 0
                            }
                        }

                        Text {
                            id: undoTextA
                            x: undoTextClip.offset
                            anchors.verticalCenter: parent.verticalCenter
                            text: I18n.t("common.actions.undo", "Deshacer")
                            color: undoMA.containsMouse && undoItem.enabled ? Theme.accent : Theme.text
                            font { family: Theme.fontFamily; pixelSize: 13 }
                        }

                        Text {
                            x: undoTextClip.offset + undoTextClip.stride
                            anchors.verticalCenter: parent.verticalCenter
                            visible: undoTextClip.overflows
                            text: undoTextA.text
                            color: undoTextA.color
                            font: undoTextA.font
                        }
                    }

                    Text {
                        text: "Ctrl+Z"
                        color: undoMA.containsMouse && undoItem.enabled ? Theme.accent : Theme.muted
                        font { family: Theme.fontFamily; pixelSize: 11 }
                    }
                }

                MouseArea {
                    id: undoMA
                    anchors.fill: parent
                    hoverEnabled: parent.enabled
                    cursorShape: parent.enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                    onClicked: {
                        if (target) target.undo()
                        menuWindow.close()
                    }
                }
            }

            // Rehacer
            Item {
                id: redoItem
                visible: target ? !target.readOnly : false
                enabled: target ? target.canRedo : false
                opacity: enabled ? 1.0 : 0.4
                Layout.fillWidth: true
                Layout.preferredHeight: 34

                Rectangle {
                    radius: 6
                    color: redoMA.containsMouse && redoItem.enabled ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.12) : "transparent"
                    border.color: redoMA.containsMouse && redoItem.enabled ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.4) : "transparent"
                    border.width: 1

                    anchors {
                        fill: parent
                        leftMargin: 4
                        rightMargin: 4
                        topMargin: 2
                        bottomMargin: 2
                    }

                    Behavior on color { ColorAnimation { duration: 80 } }
                    Behavior on border.color { ColorAnimation { duration: 80 } }
                }

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 16
                    anchors.rightMargin: 16
                    spacing: 12

                    Image {
                        source: Theme.iconsPath + "redo.svg"
                        sourceSize: Qt.size(16, 16)
                        Layout.preferredWidth: 16
                        Layout.preferredHeight: 16
                        fillMode: Image.PreserveAspectFit
                        layer.enabled: menuWindow.visible
                        layer.effect: MultiEffect {
                            colorization: 1.0
                            colorizationColor: redoMA.containsMouse && redoItem.enabled ? Theme.accent : Theme.text
                        }
                    }

                    Item {
                        id: redoTextClip
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        clip: true

                        readonly property bool overflows: redoTextA.implicitWidth > redoTextClip.width
                        readonly property real gap: 24
                        readonly property real stride: redoTextA.implicitWidth + gap
                        property real offset: 0

                        SequentialAnimation on offset {
                            running: redoTextClip.overflows && redoMA.containsMouse
                            loops: GamemodeService.gamemodeActive ? 0 : Animation.Infinite
                            PauseAnimation { duration: 1000 }
                            NumberAnimation {
                                from: 0; to: -redoTextClip.stride
                                duration: redoTextClip.stride * 18
                                easing.type: Easing.Linear
                            }
                        }

                        Connections {
                            target: redoMA
                            function onContainsMouseChanged() {
                                if (!redoMA.containsMouse)
                                    redoTextClip.offset = 0
                            }
                        }

                        Text {
                            id: redoTextA
                            x: redoTextClip.offset
                            anchors.verticalCenter: parent.verticalCenter
                            text: I18n.t("common.actions.redo", "Rehacer")
                            color: redoMA.containsMouse && redoItem.enabled ? Theme.accent : Theme.text
                            font { family: Theme.fontFamily; pixelSize: 13 }
                        }

                        Text {
                            x: redoTextClip.offset + redoTextClip.stride
                            anchors.verticalCenter: parent.verticalCenter
                            visible: redoTextClip.overflows
                            text: redoTextA.text
                            color: redoTextA.color
                            font: redoTextA.font
                        }
                    }

                    Text {
                        text: "Ctrl+Shift+Z"
                        color: redoMA.containsMouse && redoItem.enabled ? Theme.accent : Theme.muted
                        font { family: Theme.fontFamily; pixelSize: 11 }
                    }
                }

                MouseArea {
                    id: redoMA
                    anchors.fill: parent
                    hoverEnabled: parent.enabled
                    cursorShape: parent.enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                    onClicked: {
                        if (target) target.redo()
                        menuWindow.close()
                    }
                }
            }

            // Separador 1
            Rectangle {
                Layout.fillWidth: true
                height: 1
                color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.08)
                visible: undoItem.visible || redoItem.visible
                Layout.topMargin: 4
                Layout.bottomMargin: 4
                Layout.leftMargin: 12
                Layout.rightMargin: 12
            }

            // Cortar
            Item {
                id: cutItem
                visible: target ? !target.readOnly : false
                enabled: target ? target.selectedText !== "" : false
                opacity: enabled ? 1.0 : 0.4
                Layout.fillWidth: true
                Layout.preferredHeight: 34

                Rectangle {
                    radius: 6
                    color: cutMA.containsMouse && cutItem.enabled ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.12) : "transparent"
                    border.color: cutMA.containsMouse && cutItem.enabled ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.4) : "transparent"
                    border.width: 1

                    anchors {
                        fill: parent
                        leftMargin: 4
                        rightMargin: 4
                        topMargin: 2
                        bottomMargin: 2
                    }

                    Behavior on color { ColorAnimation { duration: 80 } }
                    Behavior on border.color { ColorAnimation { duration: 80 } }
                }

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 16
                    anchors.rightMargin: 16
                    spacing: 12

                    Image {
                        source: Theme.iconsPath + "content-cut.svg"
                        sourceSize: Qt.size(16, 16)
                        Layout.preferredWidth: 16
                        Layout.preferredHeight: 16
                        fillMode: Image.PreserveAspectFit
                        layer.enabled: menuWindow.visible
                        layer.effect: MultiEffect {
                            colorization: 1.0
                            colorizationColor: cutMA.containsMouse && cutItem.enabled ? Theme.accent : Theme.text
                        }
                    }

                    Item {
                        id: cutTextClip
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        clip: true

                        readonly property bool overflows: cutTextA.implicitWidth > cutTextClip.width
                        readonly property real gap: 24
                        readonly property real stride: cutTextA.implicitWidth + gap
                        property real offset: 0

                        SequentialAnimation on offset {
                            running: cutTextClip.overflows && cutMA.containsMouse
                            loops: GamemodeService.gamemodeActive ? 0 : Animation.Infinite
                            PauseAnimation { duration: 1000 }
                            NumberAnimation {
                                from: 0; to: -cutTextClip.stride
                                duration: cutTextClip.stride * 18
                                easing.type: Easing.Linear
                            }
                        }

                        Connections {
                            target: cutMA
                            function onContainsMouseChanged() {
                                if (!cutMA.containsMouse)
                                    cutTextClip.offset = 0
                            }
                        }

                        Text {
                            id: cutTextA
                            x: cutTextClip.offset
                            anchors.verticalCenter: parent.verticalCenter
                            text: I18n.t("common.actions.cut", "Cortar")
                            color: cutMA.containsMouse && cutItem.enabled ? Theme.accent : Theme.text
                            font { family: Theme.fontFamily; pixelSize: 13 }
                        }

                        Text {
                            x: cutTextClip.offset + cutTextClip.stride
                            anchors.verticalCenter: parent.verticalCenter
                            visible: cutTextClip.overflows
                            text: cutTextA.text
                            color: cutTextA.color
                            font: cutTextA.font
                        }
                    }

                    Text {
                        text: "Ctrl+X"
                        color: cutMA.containsMouse && cutItem.enabled ? Theme.accent : Theme.muted
                        font { family: Theme.fontFamily; pixelSize: 11 }
                    }
                }

                MouseArea {
                    id: cutMA
                    anchors.fill: parent
                    hoverEnabled: parent.enabled
                    cursorShape: parent.enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                    onClicked: {
                        if (target) target.cut()
                        menuWindow.close()
                    }
                }
            }

            // Copiar
            Item {
                id: copyItem
                enabled: target ? target.selectedText !== "" : false
                opacity: enabled ? 1.0 : 0.4
                Layout.fillWidth: true
                Layout.preferredHeight: 34

                Rectangle {
                    radius: 6
                    color: copyMA.containsMouse && copyItem.enabled ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.12) : "transparent"
                    border.color: copyMA.containsMouse && copyItem.enabled ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.4) : "transparent"
                    border.width: 1

                    anchors {
                        fill: parent
                        leftMargin: 4
                        rightMargin: 4
                        topMargin: 2
                        bottomMargin: 2
                    }

                    Behavior on color { ColorAnimation { duration: 80 } }
                    Behavior on border.color { ColorAnimation { duration: 80 } }
                }

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 16
                    anchors.rightMargin: 16
                    spacing: 12

                    Image {
                        source: Theme.iconsPath + "content-copy.svg"
                        sourceSize: Qt.size(16, 16)
                        Layout.preferredWidth: 16
                        Layout.preferredHeight: 16
                        fillMode: Image.PreserveAspectFit
                        layer.enabled: menuWindow.visible
                        layer.effect: MultiEffect {
                            colorization: 1.0
                            colorizationColor: copyMA.containsMouse && copyItem.enabled ? Theme.accent : Theme.text
                        }
                    }

                    Item {
                        id: copyTextClip
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        clip: true

                        readonly property bool overflows: copyTextA.implicitWidth > copyTextClip.width
                        readonly property real gap: 24
                        readonly property real stride: copyTextA.implicitWidth + gap
                        property real offset: 0

                        SequentialAnimation on offset {
                            running: copyTextClip.overflows && copyMA.containsMouse
                            loops: GamemodeService.gamemodeActive ? 0 : Animation.Infinite
                            PauseAnimation { duration: 1000 }
                            NumberAnimation {
                                from: 0; to: -copyTextClip.stride
                                duration: copyTextClip.stride * 18
                                easing.type: Easing.Linear
                            }
                        }

                        Connections {
                            target: copyMA
                            function onContainsMouseChanged() {
                                if (!copyMA.containsMouse)
                                    copyTextClip.offset = 0
                            }
                        }

                        Text {
                            id: copyTextA
                            x: copyTextClip.offset
                            anchors.verticalCenter: parent.verticalCenter
                            text: I18n.t("common.actions.copy", "Copiar")
                            color: copyMA.containsMouse && copyItem.enabled ? Theme.accent : Theme.text
                            font { family: Theme.fontFamily; pixelSize: 13 }
                        }

                        Text {
                            x: copyTextClip.offset + copyTextClip.stride
                            anchors.verticalCenter: parent.verticalCenter
                            visible: copyTextClip.overflows
                            text: copyTextA.text
                            color: copyTextA.color
                            font: copyTextA.font
                        }
                    }

                    Text {
                        text: "Ctrl+C"
                        color: copyMA.containsMouse && copyItem.enabled ? Theme.accent : Theme.muted
                        font { family: Theme.fontFamily; pixelSize: 11 }
                    }
                }

                MouseArea {
                    id: copyMA
                    anchors.fill: parent
                    hoverEnabled: parent.enabled
                    cursorShape: parent.enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                    onClicked: {
                        if (target) target.copy()
                        menuWindow.close()
                    }
                }
            }

            // Pegar
            Item {
                id: pasteItem
                visible: target ? !target.readOnly : false
                enabled: target ? target.canPaste : false
                opacity: enabled ? 1.0 : 0.4
                Layout.fillWidth: true
                Layout.preferredHeight: 34

                Rectangle {
                    radius: 6
                    color: pasteMA.containsMouse && pasteItem.enabled ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.12) : "transparent"
                    border.color: pasteMA.containsMouse && pasteItem.enabled ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.4) : "transparent"
                    border.width: 1

                    anchors {
                        fill: parent
                        leftMargin: 4
                        rightMargin: 4
                        topMargin: 2
                        bottomMargin: 2
                    }

                    Behavior on color { ColorAnimation { duration: 80 } }
                    Behavior on border.color { ColorAnimation { duration: 80 } }
                }

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 16
                    anchors.rightMargin: 16
                    spacing: 12

                    Image {
                        source: Theme.iconsPath + "content-paste.svg"
                        sourceSize: Qt.size(16, 16)
                        Layout.preferredWidth: 16
                        Layout.preferredHeight: 16
                        fillMode: Image.PreserveAspectFit
                        layer.enabled: menuWindow.visible
                        layer.effect: MultiEffect {
                            colorization: 1.0
                            colorizationColor: pasteMA.containsMouse && pasteItem.enabled ? Theme.accent : Theme.text
                        }
                    }

                    Item {
                        id: pasteTextClip
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        clip: true

                        readonly property bool overflows: pasteTextA.implicitWidth > pasteTextClip.width
                        readonly property real gap: 24
                        readonly property real stride: pasteTextA.implicitWidth + gap
                        property real offset: 0

                        SequentialAnimation on offset {
                            running: pasteTextClip.overflows && pasteMA.containsMouse
                            loops: GamemodeService.gamemodeActive ? 0 : Animation.Infinite
                            PauseAnimation { duration: 1000 }
                            NumberAnimation {
                                from: 0; to: -pasteTextClip.stride
                                duration: pasteTextClip.stride * 18
                                easing.type: Easing.Linear
                            }
                        }

                        Connections {
                            target: pasteMA
                            function onContainsMouseChanged() {
                                if (!pasteMA.containsMouse)
                                    pasteTextClip.offset = 0
                            }
                        }

                        Text {
                            id: pasteTextA
                            x: pasteTextClip.offset
                            anchors.verticalCenter: parent.verticalCenter
                            text: I18n.t("common.actions.paste", "Pegar")
                            color: pasteMA.containsMouse && pasteItem.enabled ? Theme.accent : Theme.text
                            font { family: Theme.fontFamily; pixelSize: 13 }
                        }

                        Text {
                            x: pasteTextClip.offset + pasteTextClip.stride
                            anchors.verticalCenter: parent.verticalCenter
                            visible: pasteTextClip.overflows
                            text: pasteTextA.text
                            color: pasteTextA.color
                            font: pasteTextA.font
                        }
                    }

                    Text {
                        text: "Ctrl+V"
                        color: pasteMA.containsMouse && pasteItem.enabled ? Theme.accent : Theme.muted
                        font { family: Theme.fontFamily; pixelSize: 11 }
                    }
                }

                MouseArea {
                    id: pasteMA
                    anchors.fill: parent
                    hoverEnabled: parent.enabled
                    cursorShape: parent.enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                    onClicked: {
                        if (target) target.paste()
                        menuWindow.close()
                    }
                }
            }

            // Borrar (Delete)
            Item {
                id: deleteItem
                visible: target ? !target.readOnly : false
                enabled: target ? target.selectedText !== "" : false
                opacity: enabled ? 1.0 : 0.4
                Layout.fillWidth: true
                Layout.preferredHeight: 34

                Rectangle {
                    radius: 6
                    color: deleteMA.containsMouse && deleteItem.enabled ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.12) : "transparent"
                    border.color: deleteMA.containsMouse && deleteItem.enabled ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.4) : "transparent"
                    border.width: 1

                    anchors {
                        fill: parent
                        leftMargin: 4
                        rightMargin: 4
                        topMargin: 2
                        bottomMargin: 2
                    }

                    Behavior on color { ColorAnimation { duration: 80 } }
                    Behavior on border.color { ColorAnimation { duration: 80 } }
                }

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 16
                    anchors.rightMargin: 16
                    spacing: 12

                    Image {
                        source: Theme.iconsPath + "delete-red.svg"
                        sourceSize: Qt.size(16, 16)
                        Layout.preferredWidth: 16
                        Layout.preferredHeight: 16
                        fillMode: Image.PreserveAspectFit
                        layer.enabled: menuWindow.visible
                        layer.effect: MultiEffect {
                            colorization: 1.0
                            colorizationColor: deleteMA.containsMouse && deleteItem.enabled ? Theme.accent : "#ff6b6b"
                        }
                    }

                    Item {
                        id: deleteTextClip
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        clip: true

                        readonly property bool overflows: deleteTextA.implicitWidth > deleteTextClip.width
                        readonly property real gap: 24
                        readonly property real stride: deleteTextA.implicitWidth + gap
                        property real offset: 0

                        SequentialAnimation on offset {
                            running: deleteTextClip.overflows && deleteMA.containsMouse
                            loops: GamemodeService.gamemodeActive ? 0 : Animation.Infinite
                            PauseAnimation { duration: 1000 }
                            NumberAnimation {
                                from: 0; to: -deleteTextClip.stride
                                duration: deleteTextClip.stride * 18
                                easing.type: Easing.Linear
                            }
                        }

                        Connections {
                            target: deleteMA
                            function onContainsMouseChanged() {
                                if (!deleteMA.containsMouse)
                                    deleteTextClip.offset = 0
                            }
                        }

                        Text {
                            id: deleteTextA
                            x: deleteTextClip.offset
                            anchors.verticalCenter: parent.verticalCenter
                            text: I18n.t("common.actions.delete", "Borrar")
                            color: deleteMA.containsMouse && deleteItem.enabled ? Theme.accent : Theme.text
                            font { family: Theme.fontFamily; pixelSize: 13 }
                        }

                        Text {
                            x: deleteTextClip.offset + deleteTextClip.stride
                            anchors.verticalCenter: parent.verticalCenter
                            visible: deleteTextClip.overflows
                            text: deleteTextA.text
                            color: deleteTextA.color
                            font: deleteTextA.font
                        }
                    }

                    Text {
                        text: "Supr"
                        color: deleteMA.containsMouse && deleteItem.enabled ? Theme.accent : Theme.muted
                        font { family: Theme.fontFamily; pixelSize: 11 }
                    }
                }

                MouseArea {
                    id: deleteMA
                    anchors.fill: parent
                    hoverEnabled: parent.enabled
                    cursorShape: parent.enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                    onClicked: {
                        if (target) target.remove(target.selectionStart, target.selectionEnd)
                        menuWindow.close()
                    }
                }
            }

            // Separador 2
            Rectangle {
                Layout.fillWidth: true
                height: 1
                color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.08)
                visible: selectAllItem.visible
                Layout.topMargin: 4
                Layout.bottomMargin: 4
                Layout.leftMargin: 12
                Layout.rightMargin: 12
            }

            // Seleccionar todo
            Item {
                id: selectAllItem
                enabled: target ? target.text !== "" : false
                opacity: enabled ? 1.0 : 0.4
                Layout.fillWidth: true
                Layout.preferredHeight: 34

                Rectangle {
                    radius: 6
                    color: selectAllMA.containsMouse && selectAllItem.enabled ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.12) : "transparent"
                    border.color: selectAllMA.containsMouse && selectAllItem.enabled ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.4) : "transparent"
                    border.width: 1

                    anchors {
                        fill: parent
                        leftMargin: 4
                        rightMargin: 4
                        topMargin: 2
                        bottomMargin: 2
                    }

                    Behavior on color { ColorAnimation { duration: 80 } }
                    Behavior on border.color { ColorAnimation { duration: 80 } }
                }

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 16
                    anchors.rightMargin: 16
                    spacing: 12

                    Image {
                        source: Theme.iconsPath + "select-all.svg"
                        sourceSize: Qt.size(16, 16)
                        Layout.preferredWidth: 16
                        Layout.preferredHeight: 16
                        fillMode: Image.PreserveAspectFit
                        layer.enabled: menuWindow.visible
                        layer.effect: MultiEffect {
                            colorization: 1.0
                            colorizationColor: selectAllMA.containsMouse && selectAllItem.enabled ? Theme.accent : Theme.text
                        }
                    }

                    Item {
                        id: selectAllTextClip
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        clip: true

                        readonly property bool overflows: selectAllTextA.implicitWidth > selectAllTextClip.width
                        readonly property real gap: 24
                        readonly property real stride: selectAllTextA.implicitWidth + gap
                        property real offset: 0

                        SequentialAnimation on offset {
                            running: selectAllTextClip.overflows && selectAllMA.containsMouse
                            loops: GamemodeService.gamemodeActive ? 0 : Animation.Infinite
                            PauseAnimation { duration: 1000 }
                            NumberAnimation {
                                from: 0; to: -selectAllTextClip.stride
                                duration: selectAllTextClip.stride * 18
                                easing.type: Easing.Linear
                            }
                        }

                        Connections {
                            target: selectAllMA
                            function onContainsMouseChanged() {
                                if (!selectAllMA.containsMouse)
                                    selectAllTextClip.offset = 0
                            }
                        }

                        Text {
                            id: selectAllTextA
                            x: selectAllTextClip.offset
                            anchors.verticalCenter: parent.verticalCenter
                            text: I18n.t("common.actions.select_all", "Seleccionar todo")
                            color: selectAllMA.containsMouse && selectAllItem.enabled ? Theme.accent : Theme.text
                            font { family: Theme.fontFamily; pixelSize: 13 }
                        }

                        Text {
                            x: selectAllTextClip.offset + selectAllTextClip.stride
                            anchors.verticalCenter: parent.verticalCenter
                            visible: selectAllTextClip.overflows
                            text: selectAllTextA.text
                            color: selectAllTextA.color
                            font: selectAllTextA.font
                        }
                    }

                    Text {
                        text: "Ctrl+A"
                        color: selectAllMA.containsMouse && selectAllItem.enabled ? Theme.accent : Theme.muted
                        font { family: Theme.fontFamily; pixelSize: 11 }
                    }
                }

                MouseArea {
                    id: selectAllMA
                    anchors.fill: parent
                    hoverEnabled: parent.enabled
                    cursorShape: parent.enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                    onClicked: {
                        if (target) target.selectAll()
                        menuWindow.close()
                    }
                }
            }
        }
    }
}
    }
}
