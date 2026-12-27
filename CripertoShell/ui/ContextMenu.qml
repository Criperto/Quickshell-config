import QtQuick
import Quickshell
import Quickshell.Wayland
import Quickshell.Io
import QtQuick.Layouts
import QtQuick.Effects
import CripertoShell 1.0

Scope {
    id: menuWindow
    property bool visible: false
    property bool _preparing: false
    property bool closeOnOverlayOpen: true

    Connections {
        target: OverlayManager
        enabled: menuWindow.closeOnOverlayOpen
        function onEphemeralsCloseRequested() {
            if (menuWindow.visible || menuWindow._preparing) {
                menuWindow.close()
            }
        }
    }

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
    readonly property real targetMenuHeight: (winLoader.item && winLoader.item.menuLayoutHeight > 0) ? (winLoader.item.menuLayoutHeight + 12) : 12
    readonly property int windowRadius: (typeof HyprlandConfig !== "undefined" && HyprlandConfig.rounding >= 0) ? HyprlandConfig.rounding : 12
    property int highlightRadius: 6
    readonly property real edgeMargin: Math.max(8, (typeof HyprlandConfig !== "undefined" && HyprlandConfig.gapsOut > 0) ? HyprlandConfig.gapsOut : 10)

    function resolveFocusedScreen(): ShellScreen {
        return HyprlandEvents.resolveFocusedScreen();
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
        _preparing = true
        highlightedNavIndex = -1
        target = targetInput
        extraItems = (customItems && Array.isArray(customItems)) ? customItems : []
        cursorposProc.running = false
        cursorposProc.running = true
    }

    property var _cursorTextRelativePt: null
    property int highlightedNavIndex: -1

    function getActionableItems() {
        var list = [];
        if (extraItems && Array.isArray(extraItems)) {
            for (var i = 0; i < extraItems.length; i++) {
                var it = extraItems[i];
                if (!it || it.kind === "separator" || it.kind === "header") continue;
                if (it.enabled === false) continue;
                (function(itemObj, itemIndex) {
                    list.push({
                        type: "extra",
                        index: itemIndex,
                        trigger: function() {
                            if (typeof itemObj.onTriggered === "function") {
                                itemObj.onTriggered();
                            }
                            menuWindow.extraItemTriggered(itemObj);
                            menuWindow.close();
                        }
                    });
                })(it, i);
            }
        }
        if (target && !target.readOnly && target.canUndo) {
            list.push({ type: "standard", id: "undo", trigger: function() { if (target) target.undo(); menuWindow.close(); } });
        }
        if (target && !target.readOnly && target.canRedo) {
            list.push({ type: "standard", id: "redo", trigger: function() { if (target) target.redo(); menuWindow.close(); } });
        }
        if (target && !target.readOnly && target.selectedText !== "") {
            list.push({ type: "standard", id: "cut", trigger: function() { if (target) target.cut(); menuWindow.close(); } });
        }
        if (target && target.selectedText !== "") {
            list.push({ type: "standard", id: "copy", trigger: function() { if (target) target.copy(); menuWindow.close(); } });
        }
        if (target && !target.readOnly && target.canPaste) {
            list.push({ type: "standard", id: "paste", trigger: function() { if (target) target.paste(); menuWindow.close(); } });
        }
        if (target && !target.readOnly && target.selectedText !== "") {
            list.push({ type: "standard", id: "delete", trigger: function() { if (target) target.remove(target.selectionStart, target.selectionEnd); menuWindow.close(); } });
        }
        if (target && target.text !== "") {
            list.push({ type: "standard", id: "selectAll", trigger: function() { if (target) target.selectAll(); menuWindow.close(); } });
        }
        return list;
    }

    function isItemHighlighted(type, idOrIndex) {
        if (highlightedNavIndex < 0) return false;
        var items = getActionableItems();
        if (highlightedNavIndex >= items.length) return false;
        var cur = items[highlightedNavIndex];
        if (!cur) return false;
        if (cur.type !== type) return false;
        if (type === "extra") return cur.index === idOrIndex;
        return cur.id === idOrIndex;
    }

    function selectNextItem() {
        var items = getActionableItems();
        if (items.length === 0) {
            highlightedNavIndex = -1;
            return;
        }
        if (highlightedNavIndex < 0) {
            highlightedNavIndex = 0;
        } else {
            highlightedNavIndex = (highlightedNavIndex + 1) % items.length;
        }
    }

    function selectPreviousItem() {
        var items = getActionableItems();
        if (items.length === 0) {
            highlightedNavIndex = -1;
            return;
        }
        if (highlightedNavIndex <= 0) {
            highlightedNavIndex = items.length - 1;
        } else {
            highlightedNavIndex = (highlightedNavIndex - 1) % items.length;
        }
    }

    function triggerSelectedItem() {
        var items = getActionableItems();
        if (highlightedNavIndex >= 0 && highlightedNavIndex < items.length) {
            items[highlightedNavIndex].trigger();
            return true;
        }
        return false;
    }

    function toggleAtTextCursor(targetInput, customItems) {
        if (visible && !isClosing) {
            close();
        } else {
            openAtTextCursor(targetInput, customItems);
            highlightedNavIndex = 0;
        }
    }

    function openAtTextCursor(targetInput, customItems) {
        if (!targetInput) return;
        closeTimer.stop();
        isClosing = false;
        _preparing = true;
        highlightedNavIndex = -1;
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
        highlightedNavIndex = -1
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
        _preparing = false
        isClosing = false
        isExpanded = false
        visible = false
        target = null
        targetScreen = null
        extraItems = []
        highlightedNavIndex = -1
    }

    Timer {
        id: closeTimer
        interval: 280
        repeat: false
        onTriggered: {
            menuWindow._preparing = false
            menuWindow.visible = false
            menuWindow.target = null
            menuWindow.targetScreen = null
            menuWindow.isClosing = false
            menuWindow.extraItems = []
            menuWindow.highlightedNavIndex = -1
        }
    }

    Connections {
        target: (menuWindow.target && menuWindow.target.Window && menuWindow.target.Window.window) ? menuWindow.target.Window.window : null
        enabled: menuWindow.target !== null && menuWindow.target.Window !== undefined && menuWindow.target.Window.window !== null
        ignoreUnknownSignals: true

        function onActiveChanged() {
            if (menuWindow.target && menuWindow.target.Window && menuWindow.target.Window.window && !menuWindow.target.Window.window.active) {
                menuWindow.forceClose()
            }
        }
        function onVisibleChanged() {
            if (menuWindow.target && menuWindow.target.Window && menuWindow.target.Window.window && !menuWindow.target.Window.window.visible) {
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

    Component.onDestruction: {
        closeTimer.stop()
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
            menuWindow._preparing = false
        } else {
            menuWindow.isExpanded = false
            menuWindow.visible = true
            menuWindow._preparing = false
            Qt.callLater(function() {
                if (menuWindow.visible && !menuWindow.isClosing) {
                    menuWindow.isExpanded = true
                }
            })
        }
    }

    Process {
        id: cursorposProc
        command: ["hyprctl", "cursorpos"]
        running: false
        stdout: StdioCollector {
            onStreamFinished: {
                if (!menuWindow.target) {
                    menuWindow._preparing = false
                    return
                }
                var output = text.trim()
                var parts = output.split(",")
                if (parts.length === 2) {
                    var gx = parseInt(parts[0].trim())
                    var gy = parseInt(parts[1].trim())
                    menuWindow._applyCoordinates(gx, gy)
                } else {
                    menuWindow._preparing = false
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
                if (!menuWindow.target) {
                    menuWindow._preparing = false
                    return
                }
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

    LazyLoader {
        id: winLoader
        active: menuWindow.visible || menuWindow.isClosing || menuWindow._preparing

        PanelWindow {
            id: panelWin
            readonly property real menuLayoutHeight: menuLayout.implicitHeight

            screen: menuWindow.targetScreen ?? menuWindow.resolveFocusedScreen()
            visible: menuWindow.visible
            color: "transparent"

            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

            WlrLayershell.namespace: {
                var isTransparent = false
                if (menuWindow.target && menuWindow.target.Window && menuWindow.target.Window.window && typeof menuWindow.target.Window.window.exclusionMode !== 'undefined') {
                    isTransparent = AppService.effectiveBgOpacity < 0.49
                }
                return isTransparent ? "qsf-contextmenu" : "qs-contextmenu"
            }

            anchors.top: true
            anchors.bottom: true
            anchors.left: true
            anchors.right: true
            exclusionMode: ExclusionMode.Ignore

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
            if (menuWindow.target && menuWindow.target.Window && menuWindow.target.Window.window && typeof menuWindow.target.Window.window.exclusionMode !== 'undefined') {
                opacityVal = AppService.effectiveBgOpacity
            }
            if (GamemodeService.gamemodeActive) {
                opacityVal = 1.0
            }
            return Theme.surface ? Theme.elevatedSurface(Theme.surface, 0.05, -0.05, opacityVal) : Qt.hsva(0, 0, 0.2, opacityVal)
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
                    readonly property bool isItemActive: (extraMA.containsMouse || menuWindow.isItemHighlighted("extra", index)) && isEnabled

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
                        font.pixelSize: Theme.fontSizeBodySecondary
                        font.bold: true
                        color: Theme.muted
                        elide: Text.ElideRight
                        visible: extraDelegate.isHeader
                    }

                    // Ítem de acción
                    Rectangle {
                        readonly property real baseRadius: menuWindow.highlightRadius
                        readonly property bool isAtTop: parent.y <= 2 && menuLayout.height > 0
                        readonly property bool isAtBottom: menuLayout.height > 0 && (parent.y + parent.height) >= (menuLayout.height - 2)

                        topLeftRadius: isAtTop ? menuWindow.windowRadius : baseRadius
                        topRightRadius: isAtTop ? menuWindow.windowRadius : baseRadius
                        bottomLeftRadius: isAtBottom ? menuWindow.windowRadius : baseRadius
                        bottomRightRadius: isAtBottom ? menuWindow.windowRadius : baseRadius

                        color: extraDelegate.isItemActive ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.12) : "transparent"
                        visible: extraDelegate.isAction

                        anchors {
                            fill: parent
                            leftMargin: 4
                            rightMargin: 4
                            topMargin: 2
                            bottomMargin: 2
                        }

                        Behavior on color {
                            enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                            ColorAnimation { duration: 80 }
                        }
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
                            font.pixelSize: Theme.fontSizeSubheading
                            font.bold: !!(itemData && itemData.bold)
                            color: extraDelegate.isItemActive ? Theme.accent : Theme.text
                            elide: Text.ElideRight
                            opacity: extraDelegate.isEnabled ? 1.0 : 0.4
                        }

                        Text {
                            text: (itemData && itemData.shortcut) ? itemData.shortcut : ""
                            color: extraDelegate.isItemActive ? Theme.accent : Theme.muted
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.fontSizeBodySecondary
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

            MenuRowItem {
                id: undoItem
                menuWindow: menuWindow
                menuLayout: menuLayout
                actionId: "undo"
                visible: menuWindow.target ? !menuWindow.target.readOnly : false
                enabled: menuWindow.target ? menuWindow.target.canUndo : false
                iconSource: Theme.iconsPath + "undo.svg"
                labelText: I18n.t("common.actions.undo", "Deshacer")
                shortcutText: "Ctrl+Z"
                onTriggered: if (menuWindow.target) menuWindow.target.undo()
            }

            MenuRowItem {
                id: redoItem
                menuWindow: menuWindow
                menuLayout: menuLayout
                actionId: "redo"
                visible: menuWindow.target ? !menuWindow.target.readOnly : false
                enabled: menuWindow.target ? menuWindow.target.canRedo : false
                iconSource: Theme.iconsPath + "redo.svg"
                labelText: I18n.t("common.actions.redo", "Rehacer")
                shortcutText: "Ctrl+Shift+Z"
                onTriggered: if (menuWindow.target) menuWindow.target.redo()
            }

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

            MenuRowItem {
                id: cutItem
                menuWindow: menuWindow
                menuLayout: menuLayout
                actionId: "cut"
                visible: menuWindow.target ? !menuWindow.target.readOnly : false
                enabled: menuWindow.target ? menuWindow.target.selectedText !== "" : false
                iconSource: Theme.iconsPath + "content-cut.svg"
                labelText: I18n.t("common.actions.cut", "Cortar")
                shortcutText: "Ctrl+X"
                onTriggered: if (menuWindow.target) menuWindow.target.cut()
            }

            MenuRowItem {
                id: copyItem
                menuWindow: menuWindow
                menuLayout: menuLayout
                actionId: "copy"
                enabled: menuWindow.target ? menuWindow.target.selectedText !== "" : false
                iconSource: Theme.iconsPath + "content-copy.svg"
                labelText: I18n.t("common.actions.copy", "Copiar")
                shortcutText: "Ctrl+C"
                onTriggered: if (menuWindow.target) menuWindow.target.copy()
            }

            MenuRowItem {
                id: pasteItem
                menuWindow: menuWindow
                menuLayout: menuLayout
                actionId: "paste"
                visible: menuWindow.target ? !menuWindow.target.readOnly : false
                enabled: menuWindow.target ? menuWindow.target.canPaste : false
                iconSource: Theme.iconsPath + "content-paste.svg"
                labelText: I18n.t("common.actions.paste", "Pegar")
                shortcutText: "Ctrl+V"
                onTriggered: if (menuWindow.target) menuWindow.target.paste()
            }

            MenuRowItem {
                id: deleteItem
                menuWindow: menuWindow
                menuLayout: menuLayout
                actionId: "delete"
                visible: menuWindow.target ? !menuWindow.target.readOnly : false
                enabled: menuWindow.target ? menuWindow.target.selectedText !== "" : false
                iconSource: Theme.iconsPath + "delete-red.svg"
                iconBaseColor: Theme.danger
                labelText: I18n.t("common.actions.delete", "Borrar")
                shortcutText: "Supr"
                onTriggered: if (menuWindow.target) menuWindow.target.remove(menuWindow.target.selectionStart, menuWindow.target.selectionEnd)
            }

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

            MenuRowItem {
                id: selectAllItem
                menuWindow: menuWindow
                menuLayout: menuLayout
                actionId: "selectAll"
                enabled: menuWindow.target ? menuWindow.target.text !== "" : false
                iconSource: Theme.iconsPath + "select-all.svg"
                labelText: I18n.t("common.actions.select_all", "Seleccionar todo")
                shortcutText: "Ctrl+A"
                onTriggered: if (menuWindow.target) menuWindow.target.selectAll()
            }
        }
    }
}
    }
        }
    }
}
