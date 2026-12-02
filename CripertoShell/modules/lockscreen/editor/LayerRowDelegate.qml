import QtQuick
import QtQuick.Layouts
import QtQuick.Effects
import CripertoShell 1.0
import ".."
import "../widgets"

Item {
    id: layerDelegate

    required property string rowId
    required property string treeType
    required property int treeIndent
    required property bool isCollapsed
    required property int childrenCount
    required property bool isInsideGroupLast
    required property string parentGroupId
    required property bool isLastMaskChild
    required property int continuationsMask
    required property int index
    required property var stateRef
    required property var layersRoot

    readonly property var itemObj: (layersRoot && typeof layersRoot.getLayerObj === "function") ? (layersRoot.getLayerObj(rowId) || ({ id: rowId })) : ({ id: rowId })
    readonly property bool isGroupHeader: treeType === "group_header"
    readonly property bool isGroupChild: treeType === "group_child"
    readonly property bool isMaskHeader: treeType === "mask_header"
    readonly property bool isMaskChild: treeType === "mask_child"
    readonly property bool isMask: isMaskHeader || treeType === "mask"
    readonly property bool isMaskedTarget: isMaskChild || treeType === "masked_target"
    readonly property bool isGroupMember: (parentGroupId !== "") || isGroupChild
    readonly property bool isBeingDragged: !!(layersRoot && layersRoot.isDraggingLayer && layersRoot.draggedLayerId === itemObj.id)

    readonly property bool isSelected: stateRef ? stateRef.isObjectSelected(itemObj.id) : false
    readonly property int realIndex: {
        var _mr = stateRef ? stateRef.metaRevision : 0
        if (!stateRef || !stateRef.objects) return index
        for (var i = 0; i < stateRef.objects.length; i++) {
            if (stateRef.objects[i].id === itemObj.id) return i
        }
        return index
    }
    readonly property bool isInsideGroup: itemObj.groupId !== null && itemObj.groupId !== undefined && itemObj.groupId !== ""
    readonly property var parentGroup: {
        var _mr = stateRef ? stateRef.metaRevision : 0
        if (!isInsideGroup || !stateRef) return null
        return stateRef.getObjectById ? stateRef.getObjectById(itemObj.groupId) : null
    }
    readonly property bool isParentGroupLocked: parentGroup ? !!parentGroup.locked : false
    readonly property bool isParentGroupHidden: parentGroup ? (parentGroup.visible === false) : false
    readonly property bool isHidden: (itemObj.visible === false) || isParentGroupHidden
    readonly property bool isLocked: !!(itemObj.locked) || isParentGroupLocked
    readonly property bool isGroupMenuOpen: !!(layersRoot && itemObj && itemObj.id && layersRoot.openGroupMenuId === itemObj.id)
    readonly property bool isMaskMenuOpen: !!(layersRoot && itemObj && itemObj.id && layersRoot.openMaskMenuId === itemObj.id)
    property bool isRenaming: false

    readonly property bool hasFxLogic: {
        if (!itemObj) return false
        if (itemObj.visibleCondition && String(itemObj.visibleCondition).trim() !== "") return true
        if (itemObj.expressions && Object.keys(itemObj.expressions).length > 0) return true
        if (itemObj.motion && Object.keys(itemObj.motion).length > 0) return true
        if (itemObj.actions && Object.keys(itemObj.actions).length > 0) return true
        return false
    }

    readonly property bool isTargetOfSelectedMask: {
        var sel = stateRef ? stateRef.selectedObject : null
        if (!sel || !sel.isMask) return false
        var targets = sel.maskTargetIds || (sel.maskTargetId ? [sel.maskTargetId] : [])
        return targets.indexOf(itemObj.id) !== -1
    }
    readonly property bool isMaskOfSelectedTarget: {
        var sel = stateRef ? stateRef.selectedObject : null
        if (!sel || (sel.isMask ?? false) || !(itemObj.isMask ?? false)) return false
        var targets = itemObj.maskTargetIds || (itemObj.maskTargetId ? [itemObj.maskTargetId] : [])
        return targets.indexOf(sel.id) !== -1
    }
    readonly property bool isLinkedToSelected: isTargetOfSelectedMask || isMaskOfSelectedTarget

    z: (isGroupMenuOpen || isMaskMenuOpen) ? 1000 : 0
    opacity: isBeingDragged ? 0.35 : 1.0
    Behavior on opacity {
        enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
        NumberAnimation { duration: 140; easing.type: Easing.OutCubic }
    }

    Layout.fillWidth: true
    height: cardRect.height

    function resolveItemIcon() {
        var t = itemObj ? itemObj.type : ""
        if (t === "clock") return "watch.svg"
        if (t === "date") return "calendar.svg"
        if (t === "weather_temp") return "weather/thermostat.svg"
        if (t === "weather_icon") return "weather/sunny.svg"
        if (t === "progress_widget") return "chart-line.svg"
        if (t === "media_lyrics") return "library-music.svg"
        if (t === "user_avatar") return "smile.svg"
        if (t === "notif_badge") return "notifications.svg"
        if (t === "notif_list") return "notifications.svg"
        if (t === "notif_icon") return "image.svg"
        if (t === "status_pill") return "activity.svg"
        if (t === "custom_text") return "edit.svg"
        if (t === "password_input") return "lock.svg"
        if (t === "password_submit") return "send.svg"
        if (t === "auth_feedback") return "alert.svg"
        if (WidgetRegistry.isPowerButton(t)) {
            var pa = itemObj.powerAction || ""
            if (pa === "reboot" || t === "power_reboot") return "reboot.svg"
            if (pa === "suspend" || t === "power_suspend") return "suspend.svg"
            if (pa === "logout" || t === "power_logout") return "logout.svg"
            return "shutdown.svg"
        }
        if (WidgetRegistry.isMediaArt(t)) return "image.svg"
        if (t === "media_title" || t === "media_artist" || t === "media_position" || t === "media_duration") return "music-note.svg"
        if (WidgetRegistry.isMediaButton(t)) {
            if (t === "media_prev") return "skip-back.svg"
            if (t === "media_next") return "skip-forward.svg"
            if (t === "media_shuffle") return "shuffle.svg"
            if (t === "media_loop") return "repeat.svg"
            return "play.svg"
        }
        if (t === "shape") return "crop.svg"
        if (t === "wallpaper_mask") return "wallpaper.svg"
        return "draft.svg"
    }

    Connections {
        target: layerDelegate.stateRef
        enabled: layerDelegate.stateRef !== null
        function onRequestRenameObject(objId) {
            if (objId === layerDelegate.itemObj.id) {
                renameInput.text = layerDelegate.itemObj.name || (layerDelegate.isGroupHeader ? ("Grupo " + (layerDelegate.realIndex + 1)) : ("Objeto " + (layerDelegate.realIndex + 1)))
                layerDelegate.isRenaming = true
                renameInput.forceActiveFocus()
                renameInput.selectAll()
            }
        }
    }

    RowLayout {
        anchors.fill: parent
        spacing: 0

        // Conector de árbol visual multinivel
        Row {
            visible: layerDelegate.treeIndent > 0
            Layout.preferredWidth: layerDelegate.treeIndent * 18
            Layout.fillHeight: true
            spacing: 0

            Repeater {
                model: layerDelegate.treeIndent
                delegate: Item {
                    id: colItem
                    required property int index
                    width: 18
                    height: layerDelegate.height
                    readonly property bool isConnectingLevel: (colItem.index === layerDelegate.treeIndent - 1)
                    readonly property bool hasContinuation: ((layerDelegate.continuationsMask >> colItem.index) & 1) === 1

                    Rectangle {
                        visible: !colItem.isConnectingLevel && colItem.hasContinuation
                        width: 2
                        x: 7
                        anchors { top: parent.top; bottom: parent.bottom }
                        color: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.30)
                    }

                    Rectangle {
                        visible: colItem.isConnectingLevel
                        width: 2
                        x: 7
                        anchors.top: parent.top
                        anchors.bottom: ((layerDelegate.isGroupMember && layerDelegate.isInsideGroupLast) || (layerDelegate.isMaskChild && layerDelegate.isLastMaskChild) || (!layerDelegate.isGroupMember && !layerDelegate.isMaskChild && layerDelegate.isInsideGroupLast))
                            ? parent.verticalCenter
                            : parent.bottom
                        color: (layerDelegate.isSelected && colItem.isConnectingLevel)
                            ? Theme.accent
                            : (layerDelegate.isMaskChild
                                ? Qt.hsva(Theme.warning.hsvHue, Theme.warning.hsvSaturation, Theme.warning.hsvValue, 0.65)
                                : Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.40))
                    }

                    Rectangle {
                        visible: colItem.isConnectingLevel
                        height: 2
                        x: 7
                        anchors.right: parent.right
                        anchors.rightMargin: 2
                        anchors.verticalCenter: parent.verticalCenter
                        color: layerDelegate.isSelected
                            ? Theme.accent
                            : (layerDelegate.isMaskChild
                                ? Qt.hsva(Theme.warning.hsvHue, Theme.warning.hsvSaturation, Theme.warning.hsvValue, 0.65)
                                : Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.40))
                    }
                }
            }
        }

        // Tarjeta de fila
        Rectangle {
            id: cardRect
            Layout.fillWidth: true
            height: 32
            radius: 7
            color: layerDelegate.isSelected
                ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.22)
                : (layerDelegate.isMask
                    ? Qt.hsva(Theme.warning.hsvHue, Theme.warning.hsvSaturation, Theme.warning.hsvValue, 0.13)
                    : (layerDelegate.isLinkedToSelected
                        ? Qt.hsva(Theme.warning.hsvHue, Theme.warning.hsvSaturation, Theme.warning.hsvValue, 0.10)
                        : (layerHover.hovered
                            ? Qt.hsva(Theme.surface.hsvHue, Theme.surface.hsvSaturation, Theme.surface.hsvValue + 0.08, 0.48)
                            : (layerDelegate.isGroupHeader
                                ? Qt.hsva(Theme.surface.hsvHue, Theme.surface.hsvSaturation, Theme.surface.hsvValue + 0.04, 0.36)
                                : Qt.hsva(Theme.surface.hsvHue, Theme.surface.hsvSaturation, Theme.surface.hsvValue + 0.02, 0.24)))))
            border.color: layerDelegate.isSelected
                ? Theme.accent
                : (layerDelegate.isMask
                    ? Qt.hsva(Theme.warning.hsvHue, Theme.warning.hsvSaturation, Theme.warning.hsvValue, 0.45)
                    : (layerDelegate.isLinkedToSelected
                        ? Theme.warning
                        : (layerDelegate.isGroupHeader
                            ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.26)
                            : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.08))))
            border.width: layerDelegate.isSelected ? 1.5 : 1

            HoverHandler { id: layerHover }

            // Arrastre y click principal de fila
            MouseArea {
                id: cardMouseArea
                anchors.fill: parent
                cursorShape: (layerDelegate.layersRoot && layerDelegate.layersRoot.isDraggingLayer) ? Qt.ClosedHandCursor : Qt.PointingHandCursor
                acceptedButtons: Qt.LeftButton | Qt.RightButton
                property real startX: 0
                property real startY: 0
                property bool moved: false

                onPressed: mouse => {
                    if (mouse.button === Qt.RightButton) {
                        if (layerDelegate.stateRef) {
                            if (!layerDelegate.stateRef.isObjectSelected(layerDelegate.itemObj.id)) {
                                layerDelegate.stateRef.selectObject(layerDelegate.itemObj.id, false)
                            }
                            var gPos = cardMouseArea.mapToItem(null, mouse.x, mouse.y)
                            layerDelegate.stateRef.showContextMenu(gPos.x, gPos.y, layerDelegate.itemObj.id)
                        }
                        mouse.accepted = true
                        return
                    }
                    startX = mouse.x
                    startY = mouse.y
                    moved = false
                }

                onPositionChanged: mouse => {
                    if (mouse.buttons & Qt.RightButton) return
                    if (!layerDelegate.layersRoot) return
                    if (!moved) {
                        var dx = mouse.x - startX
                        var dy = mouse.y - startY
                        if (Math.abs(dx) > 6 || Math.abs(dy) > 6) {
                            moved = true
                            var p = cardMouseArea.mapToItem(layerDelegate.layersRoot, mouse.x, mouse.y)
                            layerDelegate.layersRoot.startDrag(
                                layerDelegate.itemObj.id,
                                layerDelegate.itemObj.name || (layerDelegate.isGroupHeader ? ("Grupo " + (layerDelegate.realIndex + 1)) : ("Objeto " + (layerDelegate.realIndex + 1))),
                                p.x, p.y
                            )
                        }
                    }
                    if (layerDelegate.layersRoot.isDraggingLayer) {
                        var pt = cardMouseArea.mapToItem(layerDelegate.layersRoot, mouse.x, mouse.y)
                        layerDelegate.layersRoot.dragGhostX = pt.x
                        layerDelegate.layersRoot.dragGhostY = pt.y
                        layerDelegate.layersRoot.updateDropTarget(pt.x, pt.y)
                    }
                }

                onReleased: mouse => {
                    if (mouse.button === Qt.RightButton) return
                    if (layerDelegate.layersRoot && layerDelegate.layersRoot.isDraggingLayer) {
                        layerDelegate.layersRoot.completeDrop()
                    } else if (!moved && layerDelegate.stateRef) {
                        if (layerDelegate.layersRoot && (layerDelegate.layersRoot.openGroupMenuId !== "" || layerDelegate.layersRoot.openMaskMenuId !== "")) {
                            layerDelegate.layersRoot.openGroupMenuId = ""
                            layerDelegate.layersRoot.openMaskMenuId = ""
                            layerDelegate.layersRoot.activeTooltipVisible = false
                            return
                        }
                        layerDelegate.stateRef.selectObject(layerDelegate.itemObj.id, !!(mouse.modifiers & Qt.ShiftModifier))
                    }
                }

                onDoubleClicked: mouse => {
                    if (mouse.button === Qt.LeftButton) {
                        renameInput.text = layerDelegate.itemObj.name || (layerDelegate.isGroupHeader ? ("Grupo " + (layerDelegate.realIndex + 1)) : ("Objeto " + (layerDelegate.realIndex + 1)))
                        layerDelegate.isRenaming = true
                        renameInput.forceActiveFocus()
                        renameInput.selectAll()
                    }
                }

                onCanceled: {
                    if (layerDelegate.layersRoot && layerDelegate.layersRoot.isDraggingLayer) {
                        layerDelegate.layersRoot.cancelDrag()
                    }
                }
            }

            // Indicadores de Drop Intent
            Rectangle {
                visible: !!(layerDelegate.layersRoot && layerDelegate.layersRoot.isDraggingLayer && layerDelegate.layersRoot.dropTargetId === layerDelegate.itemObj.id && layerDelegate.layersRoot.dropIntent === "before")
                anchors { top: parent.top; topMargin: -3; left: parent.left; right: parent.right }
                height: 3; radius: 1.5; color: Theme.accent; z: 2500
            }
            Rectangle {
                visible: !!(layerDelegate.layersRoot && layerDelegate.layersRoot.isDraggingLayer && layerDelegate.layersRoot.dropTargetId === layerDelegate.itemObj.id && layerDelegate.layersRoot.dropIntent === "after")
                anchors { bottom: parent.bottom; bottomMargin: -3; left: parent.left; right: parent.right }
                height: 3; radius: 1.5; color: Theme.accent; z: 2500
            }
            Rectangle {
                visible: !!(layerDelegate.layersRoot && layerDelegate.layersRoot.isDraggingLayer && layerDelegate.layersRoot.dropTargetId === layerDelegate.itemObj.id && layerDelegate.layersRoot.dropIntent === "into_group")
                anchors.fill: parent; radius: cardRect.radius
                color: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.28)
                border.color: Theme.accent; border.width: 2; z: 2500
                Text {
                    anchors.centerIn: parent
                    text: I18n.t("lockscreen.editor.layers_panel.add_to_group", "Add to Group")
                    color: Theme.accent
                    font { family: Theme.fontFamily; pixelSize: 10; bold: true }
                }
            }
            Rectangle {
                visible: !!(layerDelegate.layersRoot && layerDelegate.layersRoot.isDraggingLayer && layerDelegate.layersRoot.dropTargetId === layerDelegate.itemObj.id && layerDelegate.layersRoot.dropIntent === "into_mask")
                anchors.fill: parent; radius: cardRect.radius
                color: Qt.hsva(Theme.warning.hsvHue, Theme.warning.hsvSaturation, Theme.warning.hsvValue, 0.28)
                border.color: Theme.warning; border.width: 2; z: 2500
                Text {
                    anchors.centerIn: parent
                    text: I18n.t("lockscreen.editor.layers_panel.clip_with_mask", "Clip with Mask")
                    color: Theme.warning
                    font { family: Theme.fontFamily; pixelSize: 10; bold: true }
                }
            }

            RowLayout {
                anchors { fill: parent; leftMargin: 6; rightMargin: 6 }
                spacing: 5
                z: 4

                // Agarre sutil
                Image {
                    width: 11; height: 11
                    source: Theme.iconsPath + "drag-indicator.svg"
                    sourceSize: Qt.size(11, 11)
                    opacity: (layerHover.hovered || layerDelegate.isBeingDragged) ? 0.70 : 0.20
                    layer.enabled: layerDelegate.visible
                    layer.effect: MultiEffect { colorization: 1.0; colorizationColor: layerDelegate.isSelected ? Theme.accent : Theme.text }
                }

                // Chevron grupo / máscara
                Rectangle {
                    visible: layerDelegate.isGroupHeader || layerDelegate.isMaskHeader
                    width: 16; height: 16; radius: 4
                    color: chvHov.hovered ? Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.16) : "transparent"
                    HoverHandler { id: chvHov }
                    Image {
                        anchors.centerIn: parent
                        width: 10; height: 10
                        source: Theme.iconsPath + "chevron-down.svg"
                        sourceSize: Qt.size(10, 10)
                        rotation: layerDelegate.isCollapsed ? -90 : 0
                        Behavior on rotation {
                            enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                            NumberAnimation { duration: 120; easing.type: Easing.OutCubic }
                        }
                        layer.enabled: (layerDelegate.isGroupHeader || layerDelegate.isMaskHeader) && layerDelegate.visible
                        layer.effect: MultiEffect {
                            colorization: 1.0
                            colorizationColor: layerDelegate.isMaskHeader ? Theme.warning : (layerDelegate.isSelected ? Theme.accent : Theme.text)
                        }
                    }
                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            if (!layerDelegate.stateRef) return
                            if (layerDelegate.isGroupHeader) {
                                layerDelegate.stateRef.toggleGroupCollapse(layerDelegate.itemObj.id)
                            } else if (layerDelegate.isMaskHeader) {
                                layerDelegate.stateRef.toggleMaskCollapse(layerDelegate.itemObj.id)
                            }
                        }
                    }
                }

                // Icono tipo widget hoja
                Image {
                    visible: !layerDelegate.isGroupHeader && !layerDelegate.isMaskHeader
                    width: 12; height: 12
                    source: Theme.iconsPath + layerDelegate.resolveItemIcon()
                    sourceSize: Qt.size(12, 12)
                    opacity: layerDelegate.isHidden ? 0.35 : (layerDelegate.isSelected ? 0.95 : 0.65)
                    layer.enabled: (!layerDelegate.isGroupHeader && !layerDelegate.isMaskHeader) && layerDelegate.visible
                    layer.effect: MultiEffect {
                        colorization: 1.0
                        colorizationColor: layerDelegate.isSelected ? Theme.accent : (layerDelegate.isMaskChild ? Theme.warning : Theme.text)
                    }
                }

                // Nombre / Renombrado inline
                Item {
                    Layout.fillWidth: true
                    height: 22
                    clip: true

                    Text {
                        visible: !layerDelegate.isRenaming
                        anchors { left: parent.left; right: parent.right; verticalCenter: parent.verticalCenter }
                        elide: Text.ElideRight
                        text: layerDelegate.itemObj.name || (layerDelegate.isGroupHeader ? ("Grupo " + (layerDelegate.realIndex + 1)) : ("Objeto " + (layerDelegate.realIndex + 1)))
                        color: layerDelegate.isSelected
                            ? Theme.accent
                            : (layerDelegate.isMask
                                ? Theme.warning
                                : (layerDelegate.isHidden ? Theme.muted : Theme.text))
                        font {
                            family: Theme.fontFamily
                            pixelSize: 10
                            bold: layerDelegate.isGroupHeader || layerDelegate.isSelected
                        }
                    }

                    Rectangle {
                        visible: layerDelegate.isRenaming
                        anchors.fill: parent
                        radius: 4
                        color: Qt.hsva(Theme.surface.hsvHue, Theme.surface.hsvSaturation, Theme.surface.hsvValue, 0.96)
                        border.color: Theme.accent
                        border.width: 1.5

                        TextInput {
                            id: renameInput
                            anchors { fill: parent; leftMargin: 5; rightMargin: 5 }
                            verticalAlignment: TextInput.AlignVCenter
                            color: Theme.text
                            font { family: Theme.fontFamily; pixelSize: 10; bold: true }
                            selectByMouse: true
                            clip: true
                            CustomTextCursor {}

                            function commitRename() {
                                if (layerDelegate.isRenaming) {
                                    if (text.trim().length > 0 && layerDelegate.stateRef) {
                                        layerDelegate.stateRef.renameObject(layerDelegate.itemObj.id, text.trim())
                                    }
                                    layerDelegate.isRenaming = false
                                }
                            }
                            onAccepted: commitRename()
                            onActiveFocusChanged: {
                                if (!activeFocus && layerDelegate.isRenaming) commitRename()
                            }
                            Keys.onEscapePressed: layerDelegate.isRenaming = false
                        }
                    }
                }

                // Badge compacto [fx] si tiene lógica dinámica
                Rectangle {
                    visible: layerDelegate.hasFxLogic && !layerDelegate.isRenaming
                    height: 15
                    implicitWidth: fxTinyTxt.implicitWidth + 6
                    radius: 3
                    color: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.16)
                    border.color: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.45)
                    border.width: 1
                    Text {
                        id: fxTinyTxt
                        anchors.centerIn: parent
                        text: "fx"
                        color: Theme.accent
                        font { family: Theme.fontFamily; pixelSize: 8; bold: true }
                    }
                }

                // Badge compacto de Ancla a Bordes
                Image {
                    visible: !layerDelegate.isRenaming && !layerDelegate.isGroupMember && (layerDelegate.itemObj.positionMode ?? "ratio") === "anchor"
                    width: 11; height: 11
                    source: Theme.iconsPath + "push-pin.svg"
                    sourceSize: Qt.size(11, 11)
                    opacity: 0.75
                    layer.enabled: visible && layerDelegate.visible
                    layer.effect: MultiEffect { colorization: 1.0; colorizationColor: Theme.accent }
                }

                // Punto warning si está duplicado
                Rectangle {
                    visible: !!(layerDelegate.stateRef && layerDelegate.stateRef.isDuplicateObject && layerDelegate.stateRef.isDuplicateObject(layerDelegate.itemObj.id))
                    width: 6; height: 6; radius: 3
                    color: Theme.warning
                }

                // Acciones rápidas inline (visibles en hover o si oculto/bloqueado)
                Rectangle {
                    visible: !layerDelegate.isRenaming && (layerHover.hovered || layerDelegate.isHidden)
                    width: 20; height: 20; radius: 4
                    color: eyeHov.hovered ? Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.14) : "transparent"
                    HoverHandler { id: eyeHov }
                    Image {
                        anchors.centerIn: parent
                        width: 11; height: 11
                        source: Theme.iconsPath + (layerDelegate.isHidden ? "visibility-off.svg" : "visibility.svg")
                        sourceSize: Qt.size(11, 11)
                        opacity: layerDelegate.isHidden ? 0.65 : (eyeHov.hovered ? 0.95 : 0.55)
                        layer.enabled: (!layerDelegate.isRenaming && (layerHover.hovered || layerDelegate.isHidden)) && layerDelegate.visible
                        layer.effect: MultiEffect { colorization: 1.0; colorizationColor: layerDelegate.isHidden ? Theme.warning : Theme.text }
                    }
                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            if (layerDelegate.stateRef) layerDelegate.stateRef.toggleObjectVisibility(layerDelegate.itemObj.id)
                        }
                    }
                }

                Rectangle {
                    visible: !layerDelegate.isRenaming && (layerHover.hovered || layerDelegate.isLocked)
                    width: 20; height: 20; radius: 4
                    color: lockHov.hovered ? Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.14) : "transparent"
                    HoverHandler { id: lockHov }
                    Image {
                        anchors.centerIn: parent
                        width: 11; height: 11
                        source: Theme.iconsPath + "lock.svg"
                        sourceSize: Qt.size(11, 11)
                        opacity: layerDelegate.isLocked ? 0.85 : (lockHov.hovered ? 0.95 : 0.45)
                        layer.enabled: (!layerDelegate.isRenaming && (layerHover.hovered || layerDelegate.isLocked)) && layerDelegate.visible
                        layer.effect: MultiEffect { colorization: 1.0; colorizationColor: layerDelegate.isLocked ? Theme.warning : Theme.text }
                    }
                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            if (layerDelegate.stateRef) layerDelegate.stateRef.toggleObjectLock(layerDelegate.itemObj.id)
                        }
                    }
                }
            }
        }
    }
}
