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
    property real menuX: 0
    property real menuY: 0
    property bool isExpanded: false
    property bool isClosing: false
    readonly property real targetMenuWidth: 272
    readonly property real targetMenuHeight: menuLayout.implicitHeight + 12
    readonly property int windowRadius: (typeof HyprlandConfig !== "undefined" && HyprlandConfig.rounding >= 0) ? HyprlandConfig.rounding : 12

    function open(targetInput) {
        closeTimer.stop()
        isClosing = false
        target = targetInput
        cursorposProc.running = false
        cursorposProc.running = true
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
    }

    Timer {
        id: closeTimer
        interval: 280
        repeat: false
        onTriggered: {
            menuWindow.visible = false
            menuWindow.target = null
            menuWindow.isClosing = false
        }
    }

    screen: (target && target.Window && target.Window.window && target.Window.window.screen) ? target.Window.window.screen : null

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
                    var cx = parseInt(parts[0].trim())
                    var cy = parseInt(parts[1].trim())

                    var screenWidth = 1920
                    var screenHeight = 1080
                    if (target.Window.window && target.Window.window.screen) {
                        screenWidth = target.Window.window.screen.geometry.width
                        screenHeight = target.Window.window.screen.geometry.height
                    }

                    var px = cx
                    var py = cy
                    var menuWidth = menuWindow.targetMenuWidth
                    var menuHeight = menuWindow.targetMenuHeight

                    if (px + menuWidth > screenWidth) {
                        px = cx - menuWidth
                    }
                    if (py + menuHeight > screenHeight) {
                        py = cy - menuHeight
                    }

                    px = Math.max(6, Math.min(screenWidth - menuWidth - 6, px))
                    py = Math.max(6, Math.min(screenHeight - menuHeight - 6, py))

                    menuWindow.menuX = px
                    menuWindow.menuY = py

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
        x: menuWindow.menuX
        y: menuWindow.menuY
        width: menuWindow.isExpanded ? menuWindow.targetMenuWidth : 1
        height: menuWindow.isExpanded ? menuWindow.targetMenuHeight : 1
        radius: menuWindow.windowRadius
        opacity: menuWindow.isExpanded ? 1.0 : 0.0

        Behavior on x {
            enabled: menuWindow.visible && Theme.animationsEnabled && !GamemodeService.gamemodeActive
            SpringAnimation {
                spring:  10.00
                damping: 0.65
                mass:    1.00
                epsilon: 1.00
            }
        }
        Behavior on y {
            enabled: menuWindow.visible && Theme.animationsEnabled && !GamemodeService.gamemodeActive
            SpringAnimation {
                spring:  10.00
                damping: 0.65
                mass:    1.00
                epsilon: 1.00
            }
        }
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

        layer.enabled: true
        layer.effect: MultiEffect {
            shadowEnabled: {
                var shadow = true
                if (target && target.Window.window && typeof target.Window.window.exclusionMode !== 'undefined') {
                    shadow = AppService.effectiveBgOpacity > 0.49
                }
                return shadow
            }
            shadowColor: "#C0000000"
            shadowBlur: 0.75
            shadowVerticalOffset: 10
            shadowHorizontalOffset: 0
        }

        Item {
            id: menuContentClipper
            anchors.fill: parent
            clip: true

            Item {
                id: menuContentWrapper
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
                        layer.enabled: true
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
                        layer.enabled: true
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
                        layer.enabled: true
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
                        layer.enabled: true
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
                        layer.enabled: true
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
                        layer.enabled: true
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
                        layer.enabled: true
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
