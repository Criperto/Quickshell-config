import QtQuick
import QtQuick.Layouts
import QtQuick.Effects
import QtQuick.Shapes
import Quickshell
import CripertoShell 1.0
import ".."
import "../widgets"
import "./controls"
import "./LayerTreeBuilder.js" as LayerTreeBuilder

Item {
    id: root

    required property var stateRef
    property Item underLayer: null
    property var wallpaperItem: null
    property string wallpaperPath: ""
    property real screenWidth: 1920
    property real screenHeight: 1080
    property string screenName: ""

    property string searchQuery: ""
    property bool fxOnlyFilter: false

    width: Math.min(282, Math.max(210, Math.round(root.screenWidth * 0.20)))
    height: Math.min(560, Math.max(220, Math.round((root.screenHeight - 96) * 0.78)))

    visible: root.stateRef ? (root.stateRef.layersPanelVisible && root.stateRef.hudVisible) : false

    // Tooltip flotante global del panel de capas (fuera del Flickable para evitar cortes)
    property string activeTooltipText: ""
    property real activeTooltipGlobalX: 0
    property real activeTooltipGlobalY: 0
    property bool activeTooltipVisible: false
    property string openGroupMenuId: ""
    property string openMaskMenuId: ""
    onOpenGroupMenuIdChanged: {
        if (openGroupMenuId !== "") {
            activeTooltipVisible = false
            openMaskMenuId = ""
        }
    }
    onOpenMaskMenuIdChanged: {
        if (openMaskMenuId !== "") {
            activeTooltipVisible = false
            openGroupMenuId = ""
        }
    }
    onVisibleChanged: {
        if (!visible) {
            cancelDrag()
            activeTooltipVisible = false
            openGroupMenuId = ""
            openMaskMenuId = ""
            if (stateRef) stateRef.addWidgetPopoverOpen = false
        }
    }

    // Drag & Drop de Capas
    property bool isDraggingLayer: false
    property string draggedLayerId: ""
    property string draggedLayerName: ""
    property real dragGhostX: 0
    property real dragGhostY: 0
    property string dropTargetId: ""
    property string dropIntent: "" // "before" | "after" | "into_group" | "into_mask" | "extract" | ""

    function startDrag(id, name, gx, gy) {
        if (!id) return
        isDraggingLayer = true
        draggedLayerId = id
        draggedLayerName = name
        dragGhostX = gx
        dragGhostY = gy
        dropTargetId = ""
        dropIntent = ""
        activeTooltipVisible = false
        openGroupMenuId = ""
        openMaskMenuId = ""
        if (root.stateRef) {
            root.stateRef.isInteracting = true
            root.stateRef.activeInteractionType = "drag_layer"
        }
    }

    function cancelDrag() {
        isDraggingLayer = false
        draggedLayerId = ""
        draggedLayerName = ""
        dropTargetId = ""
        dropIntent = ""
        if (root.stateRef && root.stateRef.activeInteractionType === "drag_layer") {
            root.stateRef.isInteracting = false
            root.stateRef.activeInteractionType = ""
        }
    }

    function isTargetOfAnyMask(objId) {
        if (!objId || !root.stateRef || !root.stateRef.objects) return false
        for (var i = 0; i < root.stateRef.objects.length; i++) {
            var o = root.stateRef.objects[i]
            if (o.isMask) {
                var targets = o.maskTargetIds || (o.maskTargetId ? [o.maskTargetId] : [])
                if (targets.indexOf(objId) !== -1) return true
            }
        }
        return false
    }

    function updateDropTarget(globalX, globalY) {
        if (!root.isDraggingLayer) return

        var draggedObj = root.stateRef.getObjectById(root.draggedLayerId)
        if (!draggedObj) return
        var isInsideContainer = (!!draggedObj.groupId || root.isTargetOfAnyMask(draggedObj.id))

        // Si se arrastra hacia el margen izquierdo (x < 45) y estaba contenido en grupo o máscara:
        if (isInsideContainer && globalX < 45) {
            root.dropTargetId = ""
            root.dropIntent = "extract"
            return
        }

        // Auto-scroll del ListView si se acerca a los extremos superior o inferior
        if (layersListView) {
            var flickPos = layersListView.mapFromItem(root, globalX, globalY)
            if (flickPos.y < 40 && layersListView.contentY > 0) {
                layersListView.contentY = Math.max(0, layersListView.contentY - 8)
            } else if (flickPos.y > (layersListView.height - 40) && layersListView.contentY < (layersListView.contentHeight - layersListView.height)) {
                layersListView.contentY = Math.min(layersListView.contentHeight - layersListView.height, layersListView.contentY + 8)
            }
        }

        var bestTargetId = ""
        var bestIntent = ""

        if (layersListView) {
            for (var i = 0; i < layersListView.count; i++) {
                var item = layersListView.itemAtIndex(i)
                if (!item || !item.itemObj) continue
                if (item.itemObj.id === root.draggedLayerId) continue

                var pos = item.mapFromItem(root, globalX, globalY)
                if (pos.y >= 0 && pos.y <= item.height) {
                    bestTargetId = item.itemObj.id
                    var ratio = item.height > 0 ? (pos.y / item.height) : 0.5

                    if (item.isGroupHeader) {
                        var canDropIntoGroup = true
                        if (draggedObj.type === "group") {
                            if (item.itemObj.id === draggedObj.id) {
                                canDropIntoGroup = false
                            } else {
                                var checkG = item.itemObj
                                var guardG = 0
                                while (checkG && guardG++ < 64) {
                                    if (checkG.id === draggedObj.id) {
                                        canDropIntoGroup = false
                                        break
                                    }
                                    checkG = checkG.groupId ? root.stateRef.getObjectById(checkG.groupId) : null
                                }
                            }
                        }
                        if (canDropIntoGroup && ratio >= 0.25 && ratio <= 0.75) {
                            bestIntent = "into_group"
                        } else if (ratio < 0.5) {
                            bestIntent = "before"
                        } else {
                            bestIntent = "after"
                        }
                    } else if (item.isMaskHeader) {
                        if (draggedObj.type !== "group" && ratio >= 0.25 && ratio <= 0.75) {
                            bestIntent = "into_mask"
                        } else if (ratio < 0.5) {
                            bestIntent = "before"
                        } else {
                            bestIntent = "after"
                        }
                    } else {
                        bestIntent = (ratio < 0.5) ? "before" : "after"
                    }
                    break
                }
            }
        }

        root.dropTargetId = bestTargetId
        root.dropIntent = bestIntent
    }

    function completeDrop() {
        if (!root.isDraggingLayer) return

        var draggedId = root.draggedLayerId
        var targetId = root.dropTargetId
        var intent = root.dropIntent

        cancelDrag()

        if (!draggedId) return
        var draggedObj = root.stateRef.getObjectById(draggedId)
        if (!draggedObj) return

        if (intent === "extract") {
            var fromMaskId = null
            for (var i = 0; i < root.stateRef.objects.length; i++) {
                var o = root.stateRef.objects[i]
                if (o.isMask) {
                    var targets = o.maskTargetIds || (o.maskTargetId ? [o.maskTargetId] : [])
                    if (targets.indexOf(draggedId) !== -1) {
                        fromMaskId = o.id
                        break
                    }
                }
            }
            root.stateRef.extractLayer(draggedId, draggedObj.groupId, fromMaskId)
            return
        }

        if (!targetId || targetId === draggedId) return

        if (intent === "into_group") {
            root.stateRef.moveObjectToGroup(draggedId, targetId)
        } else if (intent === "into_mask") {
            root.stateRef.addMaskTarget(targetId, draggedId)
            var maskObj = root.stateRef.getObjectById(targetId)
            if (maskObj && maskObj.groupId && draggedObj.groupId !== maskObj.groupId) {
                root.stateRef.moveObjectToGroup(draggedId, maskObj.groupId)
            }
        } else if (intent === "before" || intent === "after") {
            var targetObj = root.stateRef.getObjectById(targetId)
            if (targetObj) {
                if (targetObj.groupId && draggedObj.groupId !== targetObj.groupId) {
                    root.stateRef.moveObjectToGroup(draggedId, targetObj.groupId)
                } else if (!targetObj.groupId && draggedObj.groupId) {
                    root.stateRef.removeFromGroup(draggedId)
                }
            }
            root.stateRef.reorderLayer(draggedId, targetId, (intent === "before"))
        }
    }

    readonly property real wallpaperX: root.wallpaperItem ? root.wallpaperItem.x : 0
    readonly property real wallpaperY: root.wallpaperItem ? root.wallpaperItem.y : 0
    readonly property real wallpaperW: root.wallpaperItem ? root.wallpaperItem.width : root.screenWidth
    // Clave de firma estructural para evitar reconstruir el árbol visual cuando solo cambian coordenadas/sliders
    readonly property string _layerTreeSignature: {
        var _mr = root.stateRef ? root.stateRef.metaRevision : 0
        var raw = (root.stateRef && root.stateRef.objects) ? root.stateRef.objects : []
        var filter = root.stateRef ? (root.stateRef.layersFilterScreen ?? "all") : "all"
        var sig = _mr + "|" + filter + ":" + raw.length
        for (var i = 0; i < raw.length; i++) {
            var o = raw[i]
            if (!o) continue
            sig += "|" + o.id + "," + (o.groupId || "") + "," + (o.isMask ? 1 : 0) + "," + (o.maskCollapsed ? 1 : 0) + "," + (o.collapsed ? 1 : 0) + "," + (o.zIndex || 0) + "," + (o.targetScreen || "") + "," + (o.name || "")
        }
        return sig
    }

    property var cachedTreeList: []
    property var _rowObjMap: ({})

    ListModel {
        id: layersListModel
    }

    function getLayerObj(oid) {
        var _mr = root.stateRef ? root.stateRef.metaRevision : 0
        if (!oid) return null
        if (root.stateRef && typeof root.stateRef.getObjectById === "function") {
            var live = root.stateRef.getObjectById(oid)
            if (live) return live
        }
        return root._rowObjMap[oid] || null
    }

    function _encodeContinuationsMask(arr) {
        if (!Array.isArray(arr) || arr.length === 0) return 0
        var m = 0
        var n = Math.min(30, arr.length)
        for (var i = 0; i < n; i++) {
            if (arr[i]) m |= (1 << i)
        }
        return m
    }

    function _syncLayersListModel() {
        var list = root.filteredTreeList || []
        var objMap = {}
        var desired = new Array(list.length)
        for (var i = 0; i < list.length; i++) {
            var row = list[i]
            var o = (row && row.data) ? row.data : row
            var rid = (o && o.id) ? String(o.id) : ""
            if (rid !== "" && o) objMap[rid] = o
            desired[i] = {
                rowId: rid,
                treeType: String((row && row.treeType) ? row.treeType : "root"),
                treeIndent: Number((row && row.treeIndent) ? row.treeIndent : 0),
                isCollapsed: Boolean(row && row.isCollapsed),
                childrenCount: Number((row && row.childrenCount) ? row.childrenCount : 0),
                isInsideGroupLast: Boolean(row && row.isInsideGroupLast),
                parentGroupId: String((row && row.parentGroupId) ? row.parentGroupId : ""),
                isLastMaskChild: Boolean(row && row.isLastMaskChild),
                continuationsMask: _encodeContinuationsMask(row ? row.ancestorContinuations : null)
            }
        }
        root._rowObjMap = objMap

        while (layersListModel.count > desired.length) {
            layersListModel.remove(layersListModel.count - 1)
        }
        for (var idx = 0; idx < desired.length; idx++) {
            var d = desired[idx]
            if (idx < layersListModel.count) {
                var cur = layersListModel.get(idx)
                if (cur.rowId === d.rowId) {
                    if (cur.treeType !== d.treeType) layersListModel.setProperty(idx, "treeType", d.treeType)
                    if (cur.treeIndent !== d.treeIndent) layersListModel.setProperty(idx, "treeIndent", d.treeIndent)
                    if (cur.isCollapsed !== d.isCollapsed) layersListModel.setProperty(idx, "isCollapsed", d.isCollapsed)
                    if (cur.childrenCount !== d.childrenCount) layersListModel.setProperty(idx, "childrenCount", d.childrenCount)
                    if (cur.isInsideGroupLast !== d.isInsideGroupLast) layersListModel.setProperty(idx, "isInsideGroupLast", d.isInsideGroupLast)
                    if (cur.parentGroupId !== d.parentGroupId) layersListModel.setProperty(idx, "parentGroupId", d.parentGroupId)
                    if (cur.isLastMaskChild !== d.isLastMaskChild) layersListModel.setProperty(idx, "isLastMaskChild", d.isLastMaskChild)
                    if (cur.continuationsMask !== d.continuationsMask) layersListModel.setProperty(idx, "continuationsMask", d.continuationsMask)
                } else {
                    layersListModel.set(idx, d)
                }
            } else {
                layersListModel.append(d)
            }
        }
    }

    on_LayerTreeSignatureChanged: {
        cachedTreeList = buildLayerTree()
    }
    onFilteredTreeListChanged: {
        _syncLayersListModel()
    }
    Component.onCompleted: {
        cachedTreeList = buildLayerTree()
        _syncLayersListModel()
    }

    function buildLayerTree() {
        var raw = (root.stateRef && root.stateRef.objects) ? root.stateRef.objects : []
        var filter = root.stateRef ? (root.stateRef.layersFilterScreen ?? "all") : "all"
        var screenMeta = null
        if (filter !== "all" && typeof Quickshell !== "undefined" && Quickshell.screens) {
            for (var i = 0; i < Quickshell.screens.length; i++) {
                var scr = Quickshell.screens[i]
                if (scr && scr.name === filter) {
                    screenMeta = {
                        isPrimary: (i === 0),
                        isSecondary: (i > 0),
                        isPortrait: (scr.height > scr.width),
                        isLandscape: (scr.width >= scr.height)
                    }
                    break
                }
            }
        }
        return LayerTreeBuilder.buildLayerTree(raw, filter, I18n, screenMeta)
    }
    readonly property var filteredTreeList: {
        var list = cachedTreeList || []
        var q = (root.searchQuery || "").trim().toLowerCase()
        var fxOnly = root.fxOnlyFilter
        if (q === "" && !fxOnly) return list
        return list.filter(function(row) {
            var o = (row && row.data) ? row.data : row
            if (!o) return false
            if (q !== "" && String(o.name || o.type || "").toLowerCase().indexOf(q) === -1) return false
            if (fxOnly) {
                var hasFx = (o.visibleCondition && String(o.visibleCondition).trim() !== "")
                    || (o.expressions && Object.keys(o.expressions).length > 0)
                    || (o.motion && Object.keys(o.motion).length > 0)
                    || (o.actions && Object.keys(o.actions).length > 0)
                if (!hasFx) return false
            }
            return true
        })
    }

    // 2. Fondo con sombra desacoplada para no re-rasterizar al hacer scroll/hover
    Rectangle {
        id: panelShadowBg
        anchors.fill: parent
        z: -1
        radius: 14
        color: Qt.hsva(Theme.surface.hsvHue,
                       Math.min(1, Theme.surface.hsvSaturation),
                       Math.min(1, Theme.surface.hsvValue + 0.05),
                       1.0)
        border.color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.12)
        border.width: 1

        layer.enabled: root.visible && !GamemodeService.gamemodeActive
        layer.effect: MultiEffect {
            shadowEnabled: !GamemodeService.gamemodeActive
            shadowColor: "#80000000"
            shadowBlur: 0.7
            shadowVerticalOffset: 8
        }
    }

    // Contenedor interactivo sin layer.enabled sobre el ListView
    Item {
        id: panelCard
        anchors.fill: parent

        MouseArea {
            anchors.fill: parent
            acceptedButtons: Qt.LeftButton | Qt.RightButton
            onClicked: mouse => mouse.accepted = true
        }

        ColumnLayout {
            anchors { fill: parent; margins: 10 }
            spacing: 7

            // Cabecera del Panel
            RowLayout {
                Layout.fillWidth: true
                spacing: 6

                Rectangle {
                    width: 7; height: 7; radius: 3.5
                    color: Theme.accent
                }

                Text {
                    text: I18n.t("lockscreen.editor.layers_panel.title", "Layers")
                    color: Theme.text
                    font { family: Theme.fontFamily; pixelSize: 12; bold: true }
                }

                Rectangle {
                    height: 17
                    implicitWidth: cntTxt.implicitWidth + 10
                    radius: 5
                    color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.07)
                    Text {
                        id: cntTxt
                        anchors.centerIn: parent
                        text: (root.stateRef && root.stateRef.objects) ? String(root.stateRef.objects.length) : "0"
                        color: Theme.muted
                        font { family: Theme.fontFamily; pixelSize: 9; bold: true }
                    }
                }

                Item { Layout.fillWidth: true }

                // Botón "+ Grupo"
                Rectangle {
                    height: 24
                    implicitWidth: grpBtnRow.implicitWidth + 10
                    radius: 6
                    color: grpHov.hovered
                        ? Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.14)
                        : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.07)
                    border.color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.14)
                    border.width: 1
                    HoverHandler { id: grpHov }

                    RowLayout {
                        id: grpBtnRow
                        anchors.centerIn: parent
                        spacing: 4
                        Image {
                            width: 11; height: 11
                            source: Theme.iconsPath + "folder.svg"
                            sourceSize: Qt.size(11, 11)
                            layer.enabled: root.visible
                            layer.effect: MultiEffect { colorization: 1.0; colorizationColor: Theme.text }
                        }
                        Text {
                            text: I18n.t("lockscreen.editor.layers_panel.group_btn", "Group")
                            color: Theme.text
                            font { family: Theme.fontFamily; pixelSize: 9; bold: true }
                        }
                    }

                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            root.openGroupMenuId = ""
                            root.openMaskMenuId = ""
                            root.activeTooltipVisible = false
                            if (root.stateRef) {
                                root.stateRef.createNewGroup("Grupo " + (root.stateRef.objects.length + 1))
                            }
                        }
                    }
                }

                // Botón "+ Agregar" -> Abre AddWidgetPopover flotante
                Rectangle {
                    id: addBtnContainer
                    readonly property bool isPopoverOpen: !!(root.stateRef && root.stateRef.addWidgetPopoverOpen)
                    height: 24
                    implicitWidth: addBtnRow.implicitWidth + 12
                    radius: 6
                    color: isPopoverOpen
                        ? Theme.accent
                        : (addHov.hovered
                            ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.30)
                            : Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.20))
                    border.color: Theme.accent
                    border.width: 1
                    HoverHandler { id: addHov }

                    RowLayout {
                        id: addBtnRow
                        anchors.centerIn: parent
                        spacing: 4
                        Image {
                            width: 11; height: 11
                            source: Theme.iconsPath + "add.svg"
                            sourceSize: Qt.size(11, 11)
                            layer.enabled: root.visible
                            layer.effect: MultiEffect { colorization: 1.0; colorizationColor: addBtnContainer.isPopoverOpen ? Theme.surface : Theme.accent }
                        }
                        Text {
                            text: I18n.t("lockscreen.editor.layers_panel.add_btn", "Add")
                            color: addBtnContainer.isPopoverOpen ? Theme.surface : Theme.accent
                            font { family: Theme.fontFamily; pixelSize: 9; bold: true }
                        }
                    }

                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            root.openGroupMenuId = ""
                            root.openMaskMenuId = ""
                            root.activeTooltipVisible = false
                            if (root.stateRef) {
                                root.stateRef.addWidgetPopoverOpen = !root.stateRef.addWidgetPopoverOpen
                            }
                        }
                    }
                }
            }

            // Buscador compacto
            Rule9TextInput {
                text: root.searchQuery
                placeholder: I18n.t("lockscreen.editor.search_layers", "Filtrar capas…")
                showClearBtn: true
                onTextModified: txt => root.searchQuery = txt
            }

            // Tira de Filtros: Pantallas + [fx]
            Flow {
                Layout.fillWidth: true
                spacing: 4

                component FilterTabBtn: Rectangle {
                    id: ftb
                    required property string filterId
                    required property string label
                    readonly property bool isCur: (root.stateRef ? (root.stateRef.layersFilterScreen ?? "all") : "all") === filterId
                    height: 20
                    implicitWidth: ftbTxt.implicitWidth + 10
                    radius: 5
                    color: isCur ? Theme.accent : (ftbHov.hovered ? Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.12) : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.05))
                    border.color: isCur ? Theme.accent : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.10)
                    border.width: 1

                    HoverHandler { id: ftbHov }
                    Text {
                        id: ftbTxt
                        anchors.centerIn: parent
                        text: ftb.label
                        color: ftb.isCur ? Theme.surface : Theme.text
                        font { family: Theme.fontFamily; pixelSize: 9; bold: ftb.isCur }
                    }
                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: if (root.stateRef) root.stateRef.layersFilterScreen = ftb.filterId
                    }
                }

                FilterTabBtn { filterId: "all"; label: I18n.t("lockscreen.editor.layers_panel.all_tab", "All") }
                Repeater {
                    model: Quickshell.screens ?? []
                    delegate: FilterTabBtn {
                        required property var modelData
                        filterId: modelData ? modelData.name : ""
                        label: modelData ? modelData.name : ""
                    }
                }

                Rectangle {
                    height: 20
                    implicitWidth: fxFilterTxt.implicitWidth + 10
                    radius: 5
                    color: root.fxOnlyFilter
                        ? Theme.accent
                        : (fxFHov.hovered ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.18) : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.05))
                    border.color: root.fxOnlyFilter ? Theme.accent : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.12)
                    border.width: 1
                    HoverHandler { id: fxFHov }
                    Text {
                        id: fxFilterTxt
                        anchors.centerIn: parent
                        text: "fx"
                        color: root.fxOnlyFilter ? Theme.surface : Theme.accent
                        font { family: Theme.fontFamily; pixelSize: 9; bold: true }
                    }
                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.fxOnlyFilter = !root.fxOnlyFilter
                    }
                }
            }

            // Banner de Selección Múltiple (sin emojis)
            Rectangle {
                visible: root.stateRef && root.stateRef.selectedObjectIds && root.stateRef.selectedObjectIds.length > 1
                Layout.fillWidth: true
                height: 30
                radius: 8
                color: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.16)
                border.color: Theme.accent
                border.width: 1

                RowLayout {
                    anchors { fill: parent; leftMargin: 8; rightMargin: 6 }
                    spacing: 5

                    Text {
                        text: (root.stateRef && root.stateRef.selectedObjectIds ? root.stateRef.selectedObjectIds.length : 0) + " sel."
                        color: Theme.accent
                        font { family: Theme.fontFamily; pixelSize: 9; bold: true }
                        Layout.fillWidth: true
                    }

                    Rectangle {
                        height: 20
                        implicitWidth: grpSelRow.implicitWidth + 10
                        radius: 5
                        color: Theme.accent
                        RowLayout {
                            id: grpSelRow
                            anchors.centerIn: parent
                            spacing: 4
                            Image {
                                width: 10; height: 10
                                source: Theme.iconsPath + "folder.svg"
                                sourceSize: Qt.size(10, 10)
                                layer.enabled: root.visible
                                layer.effect: MultiEffect { colorization: 1.0; colorizationColor: Theme.surface }
                            }
                            Text {
                                text: I18n.t("lockscreen.editor.layers_panel.group_sel", "Group")
                                color: Theme.surface
                                font { family: Theme.fontFamily; pixelSize: 9; bold: true }
                            }
                        }
                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: if (root.stateRef) root.stateRef.groupSelectedObjects()
                        }
                    }

                    Rectangle {
                        height: 20
                        implicitWidth: mskSelRow.implicitWidth + 10
                        radius: 5
                        color: Qt.hsva(Theme.warning.hsvHue, Theme.warning.hsvSaturation, Theme.warning.hsvValue, 0.24)
                        border.color: Theme.warning
                        border.width: 1
                        RowLayout {
                            id: mskSelRow
                            anchors.centerIn: parent
                            spacing: 4
                            Image {
                                width: 10; height: 10
                                source: Theme.iconsPath + "crop.svg"
                                sourceSize: Qt.size(10, 10)
                                layer.enabled: root.visible
                                layer.effect: MultiEffect { colorization: 1.0; colorizationColor: Theme.warning }
                            }
                            Text {
                                text: I18n.t("lockscreen.editor.layers_panel.clip_btn", "Clip")
                                color: Theme.warning
                                font { family: Theme.fontFamily; pixelSize: 9; bold: true }
                            }
                        }
                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: if (root.stateRef) root.stateRef.maskSelectedWithTop()
                        }
                    }
                }
            }

            // Separador
            Rectangle {
                Layout.fillWidth: true
                height: 1
                color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.08)
            }

            // Lista de Capas con CustomScrollBar
            Item {
                Layout.fillWidth: true
                Layout.fillHeight: true

                // Vista Vacía
                ColumnLayout {
                    anchors.centerIn: parent
                    visible: !root.stateRef || !root.stateRef.objects || root.stateRef.objects.length === 0
                    spacing: 10

                    Image {
                        Layout.alignment: Qt.AlignHCenter
                        width: 28; height: 28
                        source: Theme.iconsPath + "draft.svg"
                        sourceSize: Qt.size(28, 28)
                        layer.enabled: root.visible
                        layer.effect: MultiEffect { colorization: 1.0; colorizationColor: Theme.muted }
                    }

                    Text {
                        text: I18n.t("lockscreen.editor.layers_panel.empty_canvas", "Empty canvas")
                        color: Theme.muted
                        font { family: Theme.fontFamily; pixelSize: 11; bold: true }
                        Layout.alignment: Qt.AlignHCenter
                    }

                    Rectangle {
                        Layout.alignment: Qt.AlignHCenter
                        height: 28
                        implicitWidth: emptyAddRow.implicitWidth + 18
                        radius: 8
                        color: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.22)
                        border.color: Theme.accent
                        border.width: 1

                        RowLayout {
                            id: emptyAddRow
                            anchors.centerIn: parent
                            spacing: 5
                            Image {
                                width: 12; height: 12
                                source: Theme.iconsPath + "add.svg"
                                sourceSize: Qt.size(12, 12)
                                layer.enabled: root.visible
                                layer.effect: MultiEffect { colorization: 1.0; colorizationColor: Theme.accent }
                            }
                            Text {
                                text: I18n.t("lockscreen.editor.layers_panel.add_widget_btn", "Add Widget")
                                color: Theme.accent
                                font { family: Theme.fontFamily; pixelSize: 10; bold: true }
                            }
                        }
                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: if (root.stateRef) root.stateRef.addWidgetPopoverOpen = true
                        }
                    }
                }

                // Sin coincidencias tras filtrar
                Text {
                    anchors.centerIn: parent
                    width: parent.width - 24
                    horizontalAlignment: Text.AlignHCenter
                    wrapMode: Text.WordWrap
                    visible: root.stateRef && root.stateRef.objects && root.stateRef.objects.length > 0 && root.filteredTreeList.length === 0
                    text: I18n.t("lockscreen.editor.layers_panel.no_match", "No layer matches the filter.")
                    color: Theme.muted
                    font { family: Theme.fontFamily; pixelSize: 10 }
                }

                ListView {
                    id: layersListView
                    anchors.fill: parent
                    interactive: !root.isDraggingLayer
                    visible: root.filteredTreeList.length > 0
                    spacing: 4
                    cacheBuffer: 144
                    clip: true
                    boundsBehavior: Flickable.StopAtBounds
                    model: layersListModel
                    onFlickingChanged: if (flicking) {
                        root.openGroupMenuId = ""
                        root.openMaskMenuId = ""
                        root.activeTooltipVisible = false
                    }

                    CustomScrollBar {
                        id: layersVbar
                        flickable: layersListView
                    }

                    delegate: LayerRowDelegate {
                        width: layersListView.width - layersVbar.reservedSpace
                        stateRef: root.stateRef
                        layersRoot: root
                    }
                }
            }
        }
    }

    // ZONA DE EXTRACCIÓN (Soltar para desvincular de Grupo o Máscara)
    Rectangle {
        id: extractDropZone
        visible: root.isDraggingLayer && root.dropIntent === "extract"
        z: 99998
        x: 8
        y: Math.max(60, Math.min(root.height - 70, root.dragGhostY - 20))
        width: root.width - 16
        height: 38
        radius: 8
        color: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.35)
        border.color: Theme.accent
        border.width: 2

        layer.enabled: root.visible && root.isDraggingLayer && !GamemodeService.gamemodeActive
        layer.effect: MultiEffect {
            shadowEnabled: !GamemodeService.gamemodeActive
            shadowColor: "#80000000"
            shadowBlur: 0.4
            shadowVerticalOffset: 2
        }

        RowLayout {
            anchors.centerIn: parent
            spacing: 7
            Image {
                width: 13; height: 13
                source: Theme.iconsPath + "undo.svg"
                sourceSize: Qt.size(13, 13)
                layer.enabled: root.visible && root.isDraggingLayer
                layer.effect: MultiEffect { colorization: 1.0; colorizationColor: Theme.accent }
            }
            Text {
                text: I18n.t("lockscreen.editor.layers_panel.drop_extract", "Drop to extract to root")
                color: Theme.text
                font { family: Theme.fontFamily; pixelSize: 10; bold: true }
            }
        }
    }

    // FANTASMA FLOTANTE DE ARRASTRE (Drag Ghost)
    Rectangle {
        id: dragGhostItem
        visible: root.isDraggingLayer
        z: 99999
        width: 200
        height: 40
        radius: 9
        x: Math.max(4, Math.min(root.width - width - 4, root.dragGhostX - width / 2))
        y: Math.max(4, Math.min(root.height - height - 4, root.dragGhostY - height / 2))
        color: Qt.hsva(Theme.surface.hsvHue, Theme.surface.hsvSaturation, Theme.surface.hsvValue + 0.12, 0.94)
        border.color: root.dropIntent === "into_mask" ? Theme.warning : Theme.accent
        border.width: 1.5

        layer.enabled: root.visible && root.isDraggingLayer && !GamemodeService.gamemodeActive
        layer.effect: MultiEffect {
            shadowEnabled: !GamemodeService.gamemodeActive
            shadowColor: "#b0000000"
            shadowBlur: 0.6
            shadowVerticalOffset: 4
        }

        RowLayout {
            anchors { fill: parent; margins: 8 }
            spacing: 7

            Image {
                width: 13; height: 13
                source: Theme.iconsPath + (root.dropIntent === "into_group" ? "folder.svg" : (root.dropIntent === "into_mask" ? "crop.svg" : (root.dropIntent === "extract" ? "undo.svg" : "drag-indicator.svg")))
                sourceSize: Qt.size(13, 13)
                layer.enabled: root.visible && root.isDraggingLayer
                layer.effect: MultiEffect {
                    colorization: 1.0
                    colorizationColor: root.dropIntent === "into_mask" ? Theme.warning : Theme.accent
                }
            }

            Text {
                text: root.draggedLayerName
                color: Theme.text
                font { family: Theme.fontFamily; pixelSize: 10; bold: true }
                elide: Text.ElideRight
                Layout.fillWidth: true
            }

            Rectangle {
                visible: root.dropIntent !== ""
                height: 18
                implicitWidth: ghostIntentTxt.implicitWidth + 8
                radius: 4
                color: root.dropIntent === "into_mask"
                    ? Qt.hsva(Theme.warning.hsvHue, Theme.warning.hsvSaturation, Theme.warning.hsvValue, 0.30)
                    : Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.30)
                border.color: root.dropIntent === "into_mask" ? Theme.warning : Theme.accent
                border.width: 1

                Text {
                    id: ghostIntentTxt
                    anchors.centerIn: parent
                    text: root.dropIntent === "into_group" ? I18n.t("lockscreen.editor.layers_panel.drag_group", "Group") : (root.dropIntent === "into_mask" ? I18n.t("lockscreen.editor.layers_panel.drag_mask", "Mask") : (root.dropIntent === "extract" ? I18n.t("lockscreen.editor.layers_panel.drag_extract", "Extract") : I18n.t("lockscreen.editor.layers_panel.drag_move", "Move")))
                    color: root.dropIntent === "into_mask" ? Theme.warning : Theme.accent
                    font { family: Theme.fontFamily; pixelSize: 9; bold: true }
                }
            }
        }
    }

    // TOOLTIP FLOTANTE GLOBAL
    Rectangle {
        id: globalLayerTooltip
        visible: root.activeTooltipVisible && root.activeTooltipText !== "" && !(root.stateRef && root.stateRef.addWidgetPopoverOpen)
        z: 99999
        x: Math.max(8, Math.min(root.width - width - 8, root.activeTooltipGlobalX - width / 2))
        y: Math.max(8, root.activeTooltipGlobalY - height - 6)
        implicitWidth: gTipTxt.implicitWidth + 16
        height: 24
        radius: 6
        color: Qt.hsva(Theme.surface.hsvHue, Theme.surface.hsvSaturation, Math.max(0, Theme.surface.hsvValue - 0.08), 0.98)
        border.color: Theme.accent
        border.width: 1

        Text {
            id: gTipTxt
            anchors.centerIn: parent
            text: root.activeTooltipText
            color: Theme.text
            font { family: Theme.fontFamily; pixelSize: 10; bold: true }
        }
    }
}
