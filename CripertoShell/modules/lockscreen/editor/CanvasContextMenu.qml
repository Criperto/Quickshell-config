import QtQuick
import QtQuick.Layouts
import QtQuick.Effects
import CripertoShell 1.0

Item {
    id: root

    required property var stateRef
    property real screenWidth: 1920
    property real screenHeight: 1080

    anchors.fill: parent
    visible: (root.stateRef && root.stateRef.contextMenuVisible) || root.isClosing || root.isExpanded
    z: 9999

    property bool isExpanded: false
    property bool isClosing: false
    readonly property int windowRadius: (typeof HyprlandConfig !== "undefined" && HyprlandConfig.rounding >= 0) ? HyprlandConfig.rounding : 12

    function closeMenu() {
        if (!visible || isClosing) return
        if (!Theme.animationsEnabled || (typeof GamemodeService !== "undefined" && GamemodeService.gamemodeActive)) {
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
        if (root.stateRef && root.stateRef.contextMenuVisible) {
            root.stateRef.hideContextMenu()
        }
    }

    Timer {
        id: closeTimer
        interval: 280
        repeat: false
        onTriggered: {
            root.isClosing = false
            root.isExpanded = false
            if (root.stateRef && root.stateRef.contextMenuVisible) {
                root.stateRef.hideContextMenu()
            }
        }
    }

    Connections {
        target: root.stateRef
        enabled: root.stateRef !== null
        function onContextMenuVisibleChanged() {
            if (root.stateRef.contextMenuVisible) {
                closeTimer.stop()
                root.isClosing = false
                if (!Theme.animationsEnabled || (typeof GamemodeService !== "undefined" && GamemodeService.gamemodeActive)) {
                    root.isExpanded = true
                } else {
                    root.isExpanded = false
                    Qt.callLater(function() {
                        root.isExpanded = true
                    })
                }
            } else {
                if (!root.isClosing && root.isExpanded) {
                    root.closeMenu()
                }
            }
        }
    }

    readonly property string targetId: root.stateRef ? (root.stateRef.contextMenuTargetId || root.stateRef.selectedObjectId || "") : ""
    readonly property var targetObj: root.stateRef ? root.stateRef.getObjectById(root.targetId) : null
    readonly property bool hasTarget: targetObj !== null
    readonly property bool isGroup: targetObj ? (targetObj.type === "group") : false
    readonly property bool isInGroup: targetObj ? (targetObj.groupId !== null && targetObj.groupId !== undefined && targetObj.groupId !== "") : false
    readonly property bool isLocked: targetObj ? (targetObj.locked === true) : false
    readonly property bool isVisible: targetObj ? (targetObj.visible !== false) : true
    readonly property bool canGroup: root.stateRef ? (root.stateRef.selectedObjectIds && root.stateRef.selectedObjectIds.length > 1) : false

    // Backdrop invisible para cerrar el menú al hacer click en cualquier lugar exterior
    MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
        onClicked: root.closeMenu()
    }

    readonly property real menuWidth: 230
    readonly property real menuHeight: menuLayout.implicitHeight + 12

    readonly property real clampedX: {
        var rawX = root.stateRef ? root.stateRef.contextMenuX : 0
        if (rawX + menuWidth > root.width) {
            rawX = rawX - menuWidth
        }
        return Math.max(12, Math.min(root.width - menuWidth - 12, rawX))
    }

    readonly property real clampedY: {
        var rawY = root.stateRef ? root.stateRef.contextMenuY : 0
        if (rawY + menuHeight > root.height) {
            rawY = rawY - menuHeight
        }
        return Math.max(12, Math.min(root.height - menuHeight - 12, rawY))
    }

    // Contenedor Visual (Idéntico a Services/ContextMenu.qml)
    Rectangle {
        id: menuRect
        x: root.clampedX
        y: root.clampedY
        transformOrigin: Item.TopLeft
        width: root.isExpanded ? root.menuWidth : 1
        height: root.isExpanded ? root.menuHeight : 1
        radius: root.windowRadius
        opacity: root.isExpanded ? 1.0 : 0.0

        Behavior on width {
            enabled: Theme.animationsEnabled && !(typeof GamemodeService !== "undefined" && GamemodeService.gamemodeActive)
            SpringAnimation {
                spring:  10.00
                damping: 0.65
                mass:    1.00
                epsilon: 1.00
            }
        }
        Behavior on height {
            enabled: Theme.animationsEnabled && !(typeof GamemodeService !== "undefined" && GamemodeService.gamemodeActive)
            SpringAnimation {
                spring:  10.00
                damping: 0.65
                mass:    1.00
                epsilon: 1.00
            }
        }
        Behavior on radius {
            enabled: Theme.animationsEnabled && !(typeof GamemodeService !== "undefined" && GamemodeService.gamemodeActive)
            SpringAnimation {
                spring:  10.00
                damping: 0.65
                mass:    1.00
                epsilon: 1.00
            }
        }
        Behavior on opacity {
            enabled: Theme.animationsEnabled && !(typeof GamemodeService !== "undefined" && GamemodeService.gamemodeActive)
            NumberAnimation {
                duration: root.isExpanded ? 160 : 120
                easing.type: Easing.OutCubic
            }
        }

        color: {
            var hue = Theme.surface ? Theme.surface.hsvHue : 0
            var sat = Theme.surface ? Theme.surface.hsvSaturation : 0
            var val = Theme.surface ? Math.min(1, Theme.surface.hsvValue + 0.05) : 0.2
            return Qt.hsva(hue, sat, val, 1.0)
        }
        border.color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.1)
        border.width: 1

        layer.enabled: root.visible && !GamemodeService.gamemodeActive
        layer.effect: MultiEffect {
            shadowEnabled: !GamemodeService.gamemodeActive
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
                width: root.menuWidth
                height: root.menuHeight
                opacity: root.isExpanded ? 1.0 : 0.0
                Behavior on opacity {
                    enabled: Theme.animationsEnabled && !(typeof GamemodeService !== "undefined" && GamemodeService.gamemodeActive)
                    NumberAnimation { duration: 150; easing.type: Easing.OutCubic }
                }

        // Componente Reutilizable: Ítem de Menú
        component ContextMenuItem: Item {
            id: itemRoot
            property string label: ""
            property string iconSource: ""
            property string shortcutText: ""
            property bool itemEnabled: true
            property bool isDestructive: false
            signal triggered()

            Layout.fillWidth: true
            Layout.preferredHeight: 34
            enabled: itemEnabled
            opacity: itemEnabled ? 1.0 : 0.4

            Rectangle {
                id: hoverBg
                radius: 6
                color: itemMA.containsMouse && itemRoot.enabled 
                    ? (itemRoot.isDestructive ? Qt.hsva(Theme.danger.hsvHue, Theme.danger.hsvSaturation, Theme.danger.hsvValue, 0.15) : Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.12))
                    : "transparent"
                border.color: itemMA.containsMouse && itemRoot.enabled 
                    ? (itemRoot.isDestructive ? Qt.hsva(Theme.danger.hsvHue, Theme.danger.hsvSaturation, Theme.danger.hsvValue, 0.45) : Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.40))
                    : "transparent"
                border.width: 1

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
                Behavior on border.color {
                    enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                    ColorAnimation { duration: 80 }
                }
            }

            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 16
                anchors.rightMargin: 16
                spacing: 12

                Image {
                    source: itemRoot.iconSource
                    sourceSize: Qt.size(16, 16)
                    Layout.preferredWidth: 16
                    Layout.preferredHeight: 16
                    fillMode: Image.PreserveAspectFit
                    visible: itemRoot.iconSource !== ""
                    layer.enabled: root.visible && itemRoot.iconSource !== ""
                    layer.effect: MultiEffect {
                        colorization: 1.0
                        colorizationColor: itemMA.containsMouse && itemRoot.enabled 
                            ? (itemRoot.isDestructive ? Theme.danger : Theme.accent)
                            : (itemRoot.isDestructive ? Theme.danger : Theme.text)
                    }
                }

                Item {
                    id: menuLabelClip
                    Layout.fillWidth: true
                    height: menuLabelA.implicitHeight
                    clip: true

                    readonly property bool overflows: menuLabelA.implicitWidth > menuLabelClip.width
                    readonly property real gap: 24
                    readonly property real stride: menuLabelA.implicitWidth + gap
                    property real offset: 0

                    SequentialAnimation on offset {
                        running: menuLabelClip.overflows && itemMA.containsMouse && Theme.animationsEnabled && !(typeof GamemodeService !== "undefined" && GamemodeService.gamemodeActive)
                        loops: Animation.Infinite
                        PauseAnimation { duration: 800 }
                        NumberAnimation {
                            from: 0; to: -menuLabelClip.stride
                            duration: Math.max(1000, menuLabelClip.stride * 16)
                            easing.type: Easing.Linear
                        }
                    }

                    Connections {
                        target: itemMA
                        function onContainsMouseChanged() {
                            if (!itemMA.containsMouse)
                                menuLabelClip.offset = 0
                        }
                    }

                    Text {
                        id: menuLabelA
                        x: menuLabelClip.overflows ? menuLabelClip.offset : 0
                        anchors.verticalCenter: parent.verticalCenter
                        text: itemRoot.label
                        color: itemMA.containsMouse && itemRoot.enabled 
                            ? (itemRoot.isDestructive ? Theme.danger : Theme.accent)
                            : Theme.text
                        font { family: Theme.fontFamily; pixelSize: 13 }
                        onTextChanged: menuLabelClip.offset = 0
                    }

                    Text {
                        x: menuLabelClip.offset + menuLabelClip.stride
                        anchors.verticalCenter: parent.verticalCenter
                        visible: menuLabelClip.overflows
                        text: menuLabelA.text
                        color: menuLabelA.color
                        font: menuLabelA.font
                    }
                }

                Text {
                    visible: itemRoot.shortcutText !== ""
                    text: itemRoot.shortcutText
                    color: itemMA.containsMouse && itemRoot.enabled ? Theme.accent : Theme.muted
                    font { family: Theme.fontFamily; pixelSize: 11 }
                }
            }

            MouseArea {
                id: itemMA
                anchors.fill: parent
                hoverEnabled: itemRoot.enabled
                cursorShape: itemRoot.enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                acceptedButtons: Qt.LeftButton
                onClicked: {
                    itemRoot.triggered()
                    root.closeMenu()
                }
            }
        }

        // Componente Reutilizable: Separador
        component MenuSeparator: Rectangle {
            Layout.fillWidth: true
            height: 1
            color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.08)
            Layout.topMargin: 4
            Layout.bottomMargin: 4
            Layout.leftMargin: 12
            Layout.rightMargin: 12
        }

        ColumnLayout {
            id: menuLayout
            anchors.top: parent.top
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.margins: 6
            spacing: 0

            // Acciones sobre elemento o grupo seleccionado
            ContextMenuItem {
                visible: root.hasTarget
                label: I18n.t("common.actions.copy", "Copiar")
                iconSource: Theme.iconsPath + "content-copy.svg"
                shortcutText: "Ctrl+C"
                onTriggered: root.stateRef.copySelectedObjects()
            }

            ContextMenuItem {
                visible: root.hasTarget
                label: (root.stateRef && root.stateRef.selectedObjectIds && root.stateRef.selectedObjectIds.length > 1)
                    ? I18n.t("lockscreen.editor.duplicate_selected", "Duplicar selección")
                    : I18n.t("lockscreen.editor.duplicate", "Duplicar")
                iconSource: Theme.iconsPath + "content-copy.svg"
                shortcutText: "Ctrl+D"
                onTriggered: {
                    if (root.stateRef && root.stateRef.selectedObjectIds && root.stateRef.selectedObjectIds.length > 1 && typeof root.stateRef.duplicateSelectedObjects === "function") {
                        root.stateRef.duplicateSelectedObjects()
                    } else if (root.stateRef) {
                        root.stateRef.duplicateObject(root.targetId)
                    }
                }
            }

            ContextMenuItem {
                visible: root.hasTarget && !root.isInGroup
                readonly property bool isAnchored: Boolean(root.targetObj && (root.targetObj.positionMode ?? "ratio") === "anchor")
                label: isAnchored
                    ? I18n.t("lockscreen.editor.ctx.switch_ratio", "Switch to Ratio %")
                    : I18n.t("lockscreen.editor.ctx.pin_nearest_edge", "Pin to Nearest Edge")
                iconSource: Theme.iconsPath + "push-pin.svg"
                onTriggered: {
                    if (root.stateRef) {
                        root.stateRef.setObjectPositionMode("", isAnchored ? "ratio" : "anchor")
                    }
                }
            }

            ContextMenuItem {
                visible: root.hasTarget
                label: I18n.t("lockscreen.editor.rename", "Renombrar")
                iconSource: Theme.iconsPath + "edit.svg"
                shortcutText: "F2"
                onTriggered: {
                    if (root.stateRef && root.stateRef.requestRenameObject) {
                        root.stateRef.requestRenameObject(root.targetId)
                    }
                }
            }

            ContextMenuItem {
                visible: root.hasTarget
                label: I18n.t("common.actions.paste", "Pegar")
                iconSource: Theme.iconsPath + "content-paste.svg"
                shortcutText: "Ctrl+V"
                itemEnabled: root.stateRef && root.stateRef.clipboardObjects && root.stateRef.clipboardObjects.length > 0
                onTriggered: root.stateRef.pasteObjects()
            }

            ContextMenuItem {
                visible: root.hasTarget && (root.canGroup || (!root.isGroup && !root.isInGroup))
                itemEnabled: root.canGroup
                label: I18n.t("lockscreen.editor.group", "Group")
                iconSource: Theme.iconsPath + "folder.svg"
                shortcutText: "Ctrl+G"
                onTriggered: root.stateRef.groupSelectedObjects()
            }

            ContextMenuItem {
                visible: root.hasTarget && (root.isGroup || root.isInGroup)
                label: I18n.t("lockscreen.editor.ungroup", "Desagrupar")
                iconSource: Theme.iconsPath + "folder-zip.svg"
                shortcutText: "Ctrl+Shift+G"
                onTriggered: root.stateRef.ungroupSelectedObjects()
            }

            MenuSeparator { visible: root.hasTarget }

            ContextMenuItem {
                visible: root.hasTarget
                label: I18n.t("lockscreen.editor.bring_to_front", "Traer al frente")
                iconSource: Theme.iconsPath + "align-vertical-top.svg"
                shortcutText: "Ctrl+]"
                onTriggered: root.stateRef.bringToFront(root.targetId)
            }

            ContextMenuItem {
                visible: root.hasTarget
                label: I18n.t("lockscreen.editor.layer_up", "Subir un nivel")
                iconSource: Theme.iconsPath + "chevron-right.svg"
                shortcutText: "]"
                onTriggered: root.stateRef.moveLayerUp(root.targetId)
            }

            ContextMenuItem {
                visible: root.hasTarget
                label: I18n.t("lockscreen.editor.layer_down", "Bajar un nivel")
                iconSource: Theme.iconsPath + "chevron-left.svg"
                shortcutText: "["
                onTriggered: root.stateRef.moveLayerDown(root.targetId)
            }

            ContextMenuItem {
                visible: root.hasTarget
                label: I18n.t("lockscreen.editor.send_to_back", "Enviar al fondo")
                iconSource: Theme.iconsPath + "align-vertical-bottom.svg"
                shortcutText: "Ctrl+["
                onTriggered: root.stateRef.sendToBack(root.targetId)
            }

            MenuSeparator { visible: root.hasTarget }

            ContextMenuItem {
                visible: root.hasTarget
                label: root.isLocked ? I18n.t("lockscreen.editor.unlock_layer", "Desbloquear capa") : I18n.t("lockscreen.editor.lock_layer", "Bloquear capa")
                iconSource: Theme.iconsPath + "lock.svg"
                shortcutText: "Ctrl+L"
                onTriggered: root.stateRef.toggleObjectLock(root.targetId)
            }

            ContextMenuItem {
                visible: root.hasTarget
                label: root.isVisible ? I18n.t("lockscreen.editor.hide_layer", "Ocultar capa") : I18n.t("lockscreen.editor.show_layer", "Mostrar capa")
                iconSource: Theme.iconsPath + "adjust.svg"
                shortcutText: "H"
                onTriggered: root.stateRef.toggleObjectVisibility(root.targetId)
            }

            ContextMenuItem {
                readonly property string parentMaskId: {
                    if (!root.targetId || !root.stateRef || !root.stateRef.objects) return ""
                    for (var i = 0; i < root.stateRef.objects.length; i++) {
                        var o = root.stateRef.objects[i]
                        if (o.isMask) {
                            var targets = o.maskTargetIds || (o.maskTargetId ? [o.maskTargetId] : [])
                            if (targets.indexOf(root.targetId) !== -1) return o.id
                        }
                    }
                    return ""
                }
                visible: root.hasTarget && (parentMaskId !== "")
                label: I18n.t("lockscreen.editor.unlink_mask", "Unlink from mask")
                iconSource: Theme.iconsPath + "close.svg"
                isDestructive: true
                onTriggered: {
                    if (parentMaskId !== "") {
                        root.stateRef.removeMaskTarget(parentMaskId, root.targetId)
                    }
                }
            }

            ContextMenuItem {
                readonly property bool isMaskObj: root.hasTarget && !!(root.targetObj && (root.targetObj.isMask ?? false))
                visible: root.hasTarget && !root.isGroup && !isMaskObj
                label: I18n.t("lockscreen.editor.make_clipping_mask", "Create Clipping Mask")
                iconSource: Theme.iconsPath + "crop.svg"
                shortcutText: "Ctrl+Alt+M"
                onTriggered: {
                    if (root.stateRef && root.stateRef.makeClippingMask) {
                        root.stateRef.makeClippingMask(root.targetId)
                    }
                }
            }

            ContextMenuItem {
                readonly property bool isMaskObj: root.hasTarget && !!(root.targetObj && (root.targetObj.isMask ?? false))
                visible: root.hasTarget && isMaskObj
                label: I18n.t("lockscreen.editor.release_clipping_mask", "Release Clipping Mask")
                iconSource: Theme.iconsPath + "crop.svg"
                shortcutText: "Ctrl+Alt+M"
                onTriggered: {
                    if (root.stateRef && root.stateRef.releaseClippingMask) {
                        root.stateRef.releaseClippingMask(root.targetId)
                    }
                }
            }

            MenuSeparator { visible: root.hasTarget }

            ContextMenuItem {
                visible: root.hasTarget
                label: I18n.t("common.actions.delete", "Eliminar")
                iconSource: Theme.iconsPath + "delete-red.svg"
                shortcutText: I18n.t("lockscreen.editor.shortcuts.key_del", "Del")
                isDestructive: true
                onTriggered: {
                    if (root.stateRef && root.stateRef.selectedObjectIds && root.stateRef.selectedObjectIds.length > 1) {
                        root.stateRef.removeSelectedObjects()
                    } else if (root.targetObj && root.targetObj.type === "group") {
                        root.stateRef.deleteGroupAndChildren(root.targetId)
                    } else if (root.stateRef) {
                        root.stateRef.removeSelectedObjects()
                    }
                }
            }

            // Acciones de historial y lienzo general
            ContextMenuItem {
                visible: !root.hasTarget
                label: I18n.t("lockscreen.editor.paste_object", "Pegar objeto")
                iconSource: Theme.iconsPath + "content-paste.svg"
                shortcutText: "Ctrl+V"
                itemEnabled: root.stateRef && root.stateRef.clipboardObjects && root.stateRef.clipboardObjects.length > 0
                onTriggered: root.stateRef.pasteObjects()
            }

            MenuSeparator { visible: root.hasTarget }

            ContextMenuItem {
                label: (root.stateRef && root.stateRef.canUndo && root.stateRef.lastUndoActionName)
                    ? (I18n.t("common.actions.undo", "Deshacer") + " (" + root.stateRef.lastUndoActionName + ")")
                    : I18n.t("common.actions.undo", "Deshacer")
                iconSource: Theme.iconsPath + "undo.svg"
                shortcutText: "Ctrl+Z"
                itemEnabled: root.stateRef && root.stateRef.canUndo
                onTriggered: root.stateRef.undo()
            }

            ContextMenuItem {
                label: (root.stateRef && root.stateRef.canRedo && root.stateRef.lastRedoActionName)
                    ? (I18n.t("common.actions.redo", "Rehacer") + " (" + root.stateRef.lastRedoActionName + ")")
                    : I18n.t("common.actions.redo", "Rehacer")
                iconSource: Theme.iconsPath + "redo.svg"
                shortcutText: "Ctrl+Y"
                itemEnabled: root.stateRef && root.stateRef.canRedo
                onTriggered: root.stateRef.redo()
            }

            MenuSeparator { visible: !root.hasTarget }

            ContextMenuItem {
                visible: !root.hasTarget
                label: I18n.t("lockscreen.editor.new_clock", "Nuevo Reloj")
                iconSource: Theme.iconsPath + "activity.svg"
                onTriggered: root.stateRef.addNewObject("clock")
            }

            ContextMenuItem {
                visible: !root.hasTarget
                label: I18n.t("lockscreen.editor.new_shape", "Nueva Forma")
                iconSource: Theme.iconsPath + "crop.svg"
                onTriggered: root.stateRef.addNewObject("shape")
            }

            ContextMenuItem {
                visible: !root.hasTarget
                label: I18n.t("lockscreen.editor.new_text", "Nuevo Texto")
                iconSource: Theme.iconsPath + "edit.svg"
                onTriggered: root.stateRef.addNewObject("custom_text")
            }

            ContextMenuItem {
                visible: !root.hasTarget
                label: I18n.t("lockscreen.editor.new_media_art", "Media Cover")
                iconSource: Theme.iconsPath + "music-note.svg"
                onTriggered: root.stateRef.addNewObject("media_art")
            }

            ContextMenuItem {
                visible: !root.hasTarget
                label: I18n.t("lockscreen.editor.new_media_title", "Song Title")
                iconSource: Theme.iconsPath + "edit.svg"
                onTriggered: root.stateRef.addNewObject("media_title")
            }

            ContextMenuItem {
                visible: !root.hasTarget
                label: I18n.t("lockscreen.editor.new_media_play_pause", "Play / Pause Button")
                iconSource: Theme.iconsPath + "play.svg"
                onTriggered: root.stateRef.addNewObject("media_play_pause")
            }

            ContextMenuItem {
                visible: !root.hasTarget && (root.stateRef ? root.stateRef.canAddObjectType("auth_feedback") : true)
                label: I18n.t("lockscreen.editor.actions.add_auth_feedback", "Add Authentication Message")
                iconSource: Theme.iconsPath + "alert.svg"
                onTriggered: root.stateRef.addNewObject("auth_feedback")
            }

            ContextMenuItem {
                visible: !root.hasTarget
                label: I18n.t("lockscreen.editor.new_weather_temp", "Temperatura")
                iconSource: Theme.iconsPath + "weather/thermostat.svg"
                onTriggered: root.stateRef.addNewObject("weather_temp")
            }

            ContextMenuItem {
                visible: !root.hasTarget
                label: I18n.t("lockscreen.editor.new_weather_icon", "Icono de Clima")
                iconSource: Theme.iconsPath + "weather/sunny.svg"
                onTriggered: root.stateRef.addNewObject("weather_icon")
            }
        }
            }
        }
    }
}
