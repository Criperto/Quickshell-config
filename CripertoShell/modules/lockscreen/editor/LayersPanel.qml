import QtQuick
import QtQuick.Layouts
import QtQuick.Effects
import QtQuick.Shapes
import Quickshell
import CripertoShell 1.0
import ".."
import "../widgets"
import "./controls"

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

        // Auto-scroll del Flickable si se acerca a los extremos superior o inferior
        if (layersFlickable) {
            var flickPos = layersFlickable.mapFromItem(root, globalX, globalY)
            if (flickPos.y < 40 && layersFlickable.contentY > 0) {
                layersFlickable.contentY = Math.max(0, layersFlickable.contentY - 8)
            } else if (flickPos.y > (layersFlickable.height - 40) && layersFlickable.contentY < (layersFlickable.contentHeight - layersFlickable.height)) {
                layersFlickable.contentY = Math.min(layersFlickable.contentHeight - layersFlickable.height, layersFlickable.contentY + 8)
            }
        }

        var bestTargetId = ""
        var bestIntent = ""

        if (layersRepeater) {
            for (var i = 0; i < layersRepeater.count; i++) {
                var item = layersRepeater.itemAt(i)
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
        var raw = (root.stateRef && root.stateRef.objects) ? root.stateRef.objects : []
        var filter = root.stateRef ? (root.stateRef.layersFilterScreen ?? "all") : "all"
        var sig = filter + ":" + raw.length
        for (var i = 0; i < raw.length; i++) {
            var o = raw[i]
            if (!o) continue
            sig += "|" + o.id + "," + (o.groupId || "") + "," + (o.isMask ? 1 : 0) + "," + (o.maskCollapsed ? 1 : 0) + "," + (o.collapsed ? 1 : 0) + "," + (o.zIndex || 0) + "," + (o.targetScreen || "") + "," + (o.name || "")
        }
        return sig
    }

    property var cachedTreeList: []

    on_LayerTreeSignatureChanged: {
        cachedTreeList = buildLayerTree()
    }
    Component.onCompleted: {
        cachedTreeList = buildLayerTree()
    }

    function buildLayerTree() {
        var raw = (root.stateRef && root.stateRef.objects) ? root.stateRef.objects.slice() : []
        var filter = root.stateRef ? (root.stateRef.layersFilterScreen ?? "all") : "all"

        var groupChildrenMap = {}
        var isChildOfGroup = {}
        var maskChildrenMap = {}
        var isTargetOfMask = {}
        var idToObj = {}

        for (var i = 0; i < raw.length; i++) {
            var o = raw[i]
            if (!o || !o.id) continue
            idToObj[o.id] = o
            if (o.groupId) {
                if (!groupChildrenMap[o.groupId]) groupChildrenMap[o.groupId] = []
                groupChildrenMap[o.groupId].push(o)
                isChildOfGroup[o.id] = true
            }
            if (o.isMask) {
                if (filter === "all" || (o.targetScreen ?? "all") === "all" || o.targetScreen === filter) {
                    var targets = o.maskTargetIds || (o.maskTargetId ? [o.maskTargetId] : [])
                    maskChildrenMap[o.id] = targets
                    for (var t = 0; t < targets.length; t++) {
                        isTargetOfMask[targets[t]] = true
                    }
                }
            }
        }

        var treeList = []

        function addMaskHeaderAndChildren(maskItem, indent, parentGroupId, isInsideGroupLast, hasGroupContinuation, ancestorContinuations) {
            if (filter !== "all") {
                var mts = maskItem.targetScreen ?? "all"
                if (mts !== "all" && mts !== filter) return
            }

            var isCollapsed = !!maskItem.maskCollapsed
            var targetIds = maskChildrenMap[maskItem.id] || []
            var targets = []
            for (var k = 0; k < targetIds.length; k++) {
                if (idToObj[targetIds[k]]) {
                    var tObj = idToObj[targetIds[k]]
                    if (filter === "all" || (tObj.targetScreen ?? "all") === "all" || tObj.targetScreen === filter) {
                        targets.push(tObj)
                    }
                }
            }

            var hasChildrenBelow = (!isCollapsed && targets.length > 0)
            treeList.push({
                data: maskItem,
                treeType: "mask_header",
                treeIndent: indent,
                isCollapsed: isCollapsed,
                childrenCount: targets.length,
                parentGroupId: parentGroupId,
                isInsideGroup: !!parentGroupId,
                isInsideGroupLast: isInsideGroupLast && !hasChildrenBelow,
                hasGroupContinuation: hasGroupContinuation || hasChildrenBelow,
                ancestorContinuations: ancestorContinuations || []
            })

            if (!isCollapsed) {
                for (var m = 0; m < targets.length; m++) {
                    var targetObj = targets[m]
                    var isLastChildOfMask = (m === targets.length - 1)
                    var maskContinuations = (ancestorContinuations || []).concat([!isLastChildOfMask])
                    if (targetObj.type === "group") {
                        addGroupAndChildren(targetObj, indent + 1, parentGroupId, isLastChildOfMask, !isLastChildOfMask, maskContinuations)
                    } else {
                        treeList.push({
                            data: targetObj,
                            treeType: "mask_child",
                            treeIndent: indent + 1,
                            parentMaskId: maskItem.id,
                            parentMaskName: maskItem.name || "Máscara",
                            isFirstMaskChild: (m === 0),
                            isLastMaskChild: isLastChildOfMask,
                            parentGroupId: parentGroupId,
                            isInsideGroup: !!parentGroupId,
                            isInsideGroupLast: isInsideGroupLast && isLastChildOfMask,
                            hasGroupContinuation: hasGroupContinuation || !isLastChildOfMask,
                            ancestorContinuations: maskContinuations
                        })
                    }
                }
            }
        }

        function addGroupAndChildren(groupItem, indent, parentGroupId, isInsideGroupLast, hasGroupContinuation, ancestorContinuations) {
            if (filter !== "all") {
                var gts = groupItem.targetScreen ?? "all"
                if (gts !== "all" && gts !== filter) return
            }
            var isGrpCollapsed = !!groupItem.collapsed
            var grpChildren = groupChildrenMap[groupItem.id] || []
            grpChildren.sort(function(a, b) { return (b.zIndex ?? 0) - (a.zIndex ?? 0) })

            var hasChildrenBelow = (!isGrpCollapsed && grpChildren.length > 0)
            treeList.push({
                data: groupItem,
                treeType: "group_header",
                treeIndent: indent,
                isCollapsed: isGrpCollapsed,
                childrenCount: grpChildren.length,
                childrenIds: grpChildren.map(function(c) { return c.id }),
                parentGroupId: parentGroupId,
                isInsideGroup: !!parentGroupId,
                isInsideGroupLast: isInsideGroupLast && !hasChildrenBelow,
                hasGroupContinuation: hasGroupContinuation || hasChildrenBelow,
                ancestorContinuations: ancestorContinuations || []
            })

            if (!isGrpCollapsed) {
                var grpEntries = []
                for (var c = 0; c < grpChildren.length; c++) {
                    var child = grpChildren[c]
                    if (!child || !child.id) continue
                    if (filter !== "all") {
                        var cts = child.targetScreen ?? "all"
                        if (cts !== "all" && cts !== filter) continue
                    }
                    if (child.type === "group") {
                        grpEntries.push({
                            type: "group",
                            item: child
                        })
                    } else if (child.isMask) {
                        var maskTargets = []
                        var tIds = maskChildrenMap[child.id] || []
                        for (var ti = 0; ti < tIds.length; ti++) {
                            var tObj = idToObj[tIds[ti]]
                            if (tObj) {
                                if (filter === "all" || (tObj.targetScreen ?? "all") === "all" || tObj.targetScreen === filter) {
                                    maskTargets.push(tObj)
                                }
                            }
                        }
                        grpEntries.push({
                            type: "mask",
                            maskItem: child,
                            targets: maskTargets,
                            isCollapsed: !!child.maskCollapsed
                        })
                    } else if (!isTargetOfMask[child.id]) {
                        grpEntries.push({
                            type: "normal",
                            item: child
                        })
                    }
                }

                for (var e = 0; e < grpEntries.length; e++) {
                    var entry = grpEntries[e]
                    var hasMoreEntriesAfter = (e < grpEntries.length - 1)
                    var isChildLast = !hasMoreEntriesAfter
                    var nextAncestorContinuations = (ancestorContinuations || []).concat([hasMoreEntriesAfter])

                    if (entry.type === "group") {
                        addGroupAndChildren(entry.item, indent + 1, groupItem.id, isChildLast, hasMoreEntriesAfter, nextAncestorContinuations)
                    } else if (entry.type === "mask") {
                        addMaskHeaderAndChildren(entry.maskItem, indent + 1, groupItem.id, isChildLast, hasMoreEntriesAfter, nextAncestorContinuations)
                    } else {
                        treeList.push({
                            data: entry.item,
                            treeType: "group_child",
                            treeIndent: indent + 1,
                            parentGroupId: groupItem.id,
                            isInsideGroup: true,
                            isInsideGroupLast: isChildLast,
                            hasGroupContinuation: hasMoreEntriesAfter,
                            ancestorContinuations: nextAncestorContinuations
                        })
                    }
                }
            }
        }

        // Ordenar objetos de arriba a abajo por Z-index descendente (mayor Z arriba)
        var reversed = raw.slice().reverse()
        for (var j = 0; j < reversed.length; j++) {
            var item = reversed[j]
            if (!item || !item.id) continue
            // Los elementos que están dentro de un grupo se gestionan al renderizar el grupo
            if (isChildOfGroup[item.id]) continue
            // Los elementos que son recortados por una máscara activa se gestionan al renderizar la máscara
            if (isTargetOfMask[item.id]) continue

            if (item.type === "group") {
                addGroupAndChildren(item, 0, null, false, false, [])
            } else if (item.isMask) {
                addMaskHeaderAndChildren(item, 0, null, false, false, [])
            } else {
                if (filter !== "all") {
                    var its = item.targetScreen ?? "all"
                    if (its !== "all" && its !== filter) continue
                }
                treeList.push({
                    data: item,
                    treeType: "root",
                    treeIndent: 0,
                    parentGroupId: null,
                    isInsideGroup: false,
                    isInsideGroupLast: false,
                    hasGroupContinuation: false,
                    ancestorContinuations: []
                })
            }
        }

        return treeList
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

    // 2. Contenedor principal del panel de capas
    Rectangle {
        id: panelCard
        anchors.fill: parent
        radius: 14
        color: Qt.hsva(Theme.surface.hsvHue,
                       Math.min(1, Theme.surface.hsvSaturation),
                       Math.min(1, Theme.surface.hsvValue + 0.05),
                       1.0)
        border.color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.12)
        border.width: 1

        layer.enabled: root.visible && !GamemodeService.gamemodeActive
        layer.effect: MultiEffect {
            shadowEnabled: true
            shadowColor: "#80000000"
            shadowBlur: 0.7
            shadowVerticalOffset: 8
        }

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
                    text: "Capas"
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
                            layer.enabled: root.visible && !GamemodeService.gamemodeActive
                            layer.effect: MultiEffect { colorization: 1.0; colorizationColor: Theme.text }
                        }
                        Text {
                            text: "Grupo"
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
                            layer.enabled: root.visible && !GamemodeService.gamemodeActive
                            layer.effect: MultiEffect { colorization: 1.0; colorizationColor: addBtnContainer.isPopoverOpen ? Theme.surface : Theme.accent }
                        }
                        Text {
                            text: "Añadir"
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

                FilterTabBtn { filterId: "all"; label: "Todas" }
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
                                layer.enabled: root.visible && !GamemodeService.gamemodeActive
                                layer.effect: MultiEffect { colorization: 1.0; colorizationColor: Theme.surface }
                            }
                            Text {
                                text: "Agrupar"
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
                                layer.enabled: root.visible && !GamemodeService.gamemodeActive
                                layer.effect: MultiEffect { colorization: 1.0; colorizationColor: Theme.warning }
                            }
                            Text {
                                text: "Recortar"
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
                        layer.enabled: root.visible && !GamemodeService.gamemodeActive
                        layer.effect: MultiEffect { colorization: 1.0; colorizationColor: Theme.muted }
                    }

                    Text {
                        text: "Lienzo vacío"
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
                                layer.enabled: root.visible && !GamemodeService.gamemodeActive
                                layer.effect: MultiEffect { colorization: 1.0; colorizationColor: Theme.accent }
                            }
                            Text {
                                text: "Añadir Widget"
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
                    text: "Ninguna capa coincide con el filtro."
                    color: Theme.muted
                    font { family: Theme.fontFamily; pixelSize: 10 }
                }

                Flickable {
                    id: layersFlickable
                    anchors.fill: parent
                    interactive: !root.isDraggingLayer
                    visible: root.filteredTreeList.length > 0
                    contentWidth: width - layersVbar.reservedSpace
                    contentHeight: layersListColumn.implicitHeight
                    clip: true
                    boundsBehavior: Flickable.StopAtBounds
                    onFlickingChanged: if (flicking) {
                        root.openGroupMenuId = ""
                        root.openMaskMenuId = ""
                        root.activeTooltipVisible = false
                    }

                    CustomScrollBar {
                        id: layersVbar
                        flickable: layersFlickable
                    }

                    ColumnLayout {
                        id: layersListColumn
                        width: layersFlickable.contentWidth
                        spacing: 4

                        Repeater {
                            id: layersRepeater
                            model: root.filteredTreeList
                            delegate: LayerRowDelegate {
                                stateRef: root.stateRef
                                layersRoot: root
                            }
                        }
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
            shadowEnabled: true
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
                layer.enabled: root.visible && root.isDraggingLayer && !GamemodeService.gamemodeActive
                layer.effect: MultiEffect { colorization: 1.0; colorizationColor: Theme.accent }
            }
            Text {
                text: "Soltar para extraer a la raíz"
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
            shadowEnabled: true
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
                layer.enabled: root.visible && root.isDraggingLayer && !GamemodeService.gamemodeActive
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
                    text: root.dropIntent === "into_group" ? "Grupo" : (root.dropIntent === "into_mask" ? "Máscara" : (root.dropIntent === "extract" ? "Extraer" : "Mover"))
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
