import QtQuick
import QtQuick.Layouts
import QtQuick.Effects
import QtQuick.Shapes
import Quickshell
import CripertoShell 1.0
import ".."
import "../widgets"

Item {
    id: root

    required property var stateRef
    property Item underLayer: null
    property var wallpaperItem: null
    property string wallpaperPath: ""
    property real screenWidth: 1920
    property real screenHeight: 1080
    property string screenName: ""

    property bool addMenuOpen: false

    width: Math.min(270, Math.max(195, Math.round(root.screenWidth * 0.195)))
    height: Math.min(525, Math.max(195, Math.round((root.screenHeight - 116) * 0.75)))

    visible: root.stateRef.layersPanelVisible && root.stateRef.hudVisible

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
            addMenuOpen = false
        }
    }

    // ── Drag & Drop de Capas ─────────────────────────────────────────────────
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

    // ─────────────────────────────────────────────────────────────────────────
    // 2. CONTENEDOR PRINCIPAL DEL PANEL DE CAPAS
    // ─────────────────────────────────────────────────────────────────────────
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

        layer.enabled: true
        layer.effect: MultiEffect {
            shadowEnabled: true
            shadowColor: "#80000000"
            shadowBlur: 0.7
            shadowVerticalOffset: 8
        }

        ColumnLayout {
            anchors.fill: parent
            anchors.margins: 10
            spacing: 8

            // ── Header del Panel ─────────────────────────────────────────────
            RowLayout {
                Layout.fillWidth: true
                spacing: 6

                Rectangle {
                    width: 7; height: 7; radius: 3.5
                    color: Theme.accent
                }

                Text {
                    text: "Capas y Elementos"
                    color: Theme.text
                    font { family: Theme.fontFamily; pixelSize: 11; bold: true }
                    Layout.fillWidth: true
                    elide: Text.ElideRight
                }

                // Botón "+ Grupo"
                Rectangle {
                    height: 24
                    implicitWidth: grpBtnRow.implicitWidth + 10
                    radius: 6
                    color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.08)
                    border.color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.15)
                    border.width: 1

                    RowLayout {
                        id: grpBtnRow
                        anchors.centerIn: parent
                        spacing: 3
                        Image {
                            width: 11; height: 11
                            source: Theme.iconsPath + "folder.svg"
                            sourceSize: Qt.size(11, 11)
                            layer.enabled: true
                            layer.effect: MultiEffect { colorization: 1.0; colorizationColor: Theme.text }
                        }
                        Text {
                            text: "+ Grupo"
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
                            root.stateRef.createNewGroup("Grupo " + (root.stateRef.objects.length + 1))
                        }
                    }
                }

                // Botón "+ Agregar" con Menú Desplegable
                Rectangle {
                    id: addBtnContainer
                    height: 24
                    implicitWidth: addBtnRow.implicitWidth + 12
                    radius: 6
                    color: root.addMenuOpen
                        ? Theme.accent
                        : Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.22)
                    border.color: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.60)
                    border.width: 1

                    RowLayout {
                        id: addBtnRow
                        anchors.centerIn: parent
                        spacing: 4
                        Image {
                            width: 12; height: 12
                            source: Theme.iconsPath + "add.svg"
                            sourceSize: Qt.size(12, 12)
                            layer.enabled: true
                            layer.effect: MultiEffect { colorization: 1.0; colorizationColor: root.addMenuOpen ? Theme.surface : Theme.accent }
                        }
                        Text {
                            text: "Agregar"
                            color: root.addMenuOpen ? Theme.surface : Theme.accent
                            font { family: Theme.fontFamily; pixelSize: 10; bold: true }
                        }
                    }

                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            root.openGroupMenuId = ""
                            root.openMaskMenuId = ""
                            root.activeTooltipVisible = false
                            root.addMenuOpen = !root.addMenuOpen
                        }
                    }
                }
            }

            // ── Filtro de Pantalla para Capas ──
            RowLayout {
                Layout.fillWidth: true
                spacing: 5

                Text {
                    text: "Ver:"
                    color: Theme.muted
                    font { family: Theme.fontFamily; pixelSize: 9 }
                }

                component FilterTabBtn: Rectangle {
                    id: ftb
                    required property string filterId
                    required property string label
                    readonly property bool isCur: (root.stateRef.layersFilterScreen ?? "all") === filterId
                    height: 19
                    implicitWidth: ftbTxt.implicitWidth + 8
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
                        onClicked: root.stateRef.layersFilterScreen = ftb.filterId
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
            }

            // Banner de Selección Múltiple
            RowLayout {
                Layout.fillWidth: true
                visible: root.stateRef.selectedObjectIds && root.stateRef.selectedObjectIds.length > 1
                spacing: 6

                Rectangle {
                    height: 30
                    Layout.fillWidth: true
                    radius: 8
                    color: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.18)
                    border.color: Theme.accent
                    border.width: 1

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 8
                        anchors.rightMargin: 8
                        spacing: 6

                        Text {
                            text: (root.stateRef.selectedObjectIds ? root.stateRef.selectedObjectIds.length : 0) + " capas seleccionadas (Shift)"
                            color: Theme.accent
                            font { family: Theme.fontFamily; pixelSize: 10; bold: true }
                            Layout.fillWidth: true
                        }

                        Rectangle {
                            height: 22
                            implicitWidth: grpSelTxt.implicitWidth + 14
                            radius: 5
                            color: Theme.accent

                            Text {
                                id: grpSelTxt
                                anchors.centerIn: parent
                                text: "📦 Agrupar (Ctrl+G)"
                                color: Theme.surface
                                font { family: Theme.fontFamily; pixelSize: 9; bold: true }
                            }

                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: root.stateRef.groupSelectedObjects()
                            }
                        }

                        Rectangle {
                            height: 22
                            implicitWidth: maskSelTxt.implicitWidth + 14
                            radius: 5
                            color: Qt.hsva(Theme.warning.hsvHue, Theme.warning.hsvSaturation, Theme.warning.hsvValue, 0.25)
                            border.color: Theme.warning
                            border.width: 1

                            Text {
                                id: maskSelTxt
                                anchors.centerIn: parent
                                text: I18n.t("lockscreen.editor.mask_with_top", "✂ Recortar con superior")
                                color: Theme.warning
                                font { family: Theme.fontFamily; pixelSize: 9; bold: true }
                            }

                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: root.stateRef.maskSelectedWithTop()
                            }
                        }
                    }
                }
            }

            // ── Menú Desplegable: Galería de Objetos (Grid 2x4 con Previews) ──
            Rectangle {
                visible: root.addMenuOpen
                Layout.fillWidth: true
                Layout.preferredHeight: 330
                radius: 12
                color: Qt.hsva(Theme.surface.hsvHue, Theme.surface.hsvSaturation, Theme.surface.hsvValue - 0.04, 0.95)
                border.color: Theme.accent
                border.width: 1

                ColumnLayout {
                    id: addMenuContent
                    anchors.fill: parent
                    anchors.margins: 8
                    spacing: 6

                    RowLayout {
                        Layout.fillWidth: true
                        Text {
                            text: "Añadir Elemento Predefinido"
                            color: Theme.muted
                            font { family: Theme.fontFamily; pixelSize: 10; bold: true }
                            Layout.fillWidth: true
                        }
                        Rectangle {
                            width: 18; height: 18; radius: 9
                            color: closeMenuHover.hovered ? Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.15) : "transparent"
                            HoverHandler { id: closeMenuHover }
                            Image {
                                anchors.centerIn: parent
                                width: 10; height: 10
                                source: Theme.iconsPath + "close.svg"
                                sourceSize: Qt.size(10, 10)
                                layer.enabled: true
                                layer.effect: MultiEffect { colorization: 1.0; colorizationColor: Theme.muted }
                            }
                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: root.addMenuOpen = false
                            }
                        }
                    }

                    Flickable {
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        contentWidth: width
                        contentHeight: templateGrid.implicitHeight
                        clip: true
                        boundsBehavior: Flickable.StopAtBounds

                        GridLayout {
                            id: templateGrid
                            width: parent.width
                            columns: 2
                            columnSpacing: 6
                            rowSpacing: 6

                            readonly property var templates: [
                                {
                                    name: "Reloj 24h",
                                    type: "clock",
                                    timeFormat: 0,
                                    previewText: Qt.formatDateTime(new Date(), "hh:mm"),
                                    previewSub: "24h Estándar",
                                    previewFontBold: true
                                },
                                {
                                    name: "Reloj Segundos",
                                    type: "clock",
                                    timeFormat: 1,
                                    previewText: Qt.formatDateTime(new Date(), "hh:mm:ss"),
                                    previewSub: "Segundero",
                                    previewFontBold: true
                                },
                                {
                                    name: "Reloj 12h",
                                    type: "clock",
                                    timeFormat: 2,
                                    previewText: Qt.formatDateTime(new Date(), "hh:mm AP"),
                                    previewSub: "Formato AM/PM",
                                    previewFontBold: true
                                },
                                {
                                    name: "Solo Horas",
                                    type: "clock",
                                    timeFormat: 3,
                                    previewText: Qt.formatDateTime(new Date(), "hh"),
                                    previewSub: "Horas",
                                    previewFontBold: true
                                },
                                {
                                    name: "Solo Minutos",
                                    type: "clock",
                                    timeFormat: 4,
                                    previewText: Qt.formatDateTime(new Date(), "mm"),
                                    previewSub: "Minutos",
                                    previewFontBold: true
                                },
                                {
                                    name: "Solo Segundos",
                                    type: "clock",
                                    timeFormat: 5,
                                    previewText: Qt.formatDateTime(new Date(), "ss"),
                                    previewSub: "Segundos",
                                    previewFontBold: true
                                },
                                {
                                    name: "Reloj Vertical",
                                    type: "clock",
                                    timeFormat: 6,
                                    previewText: Qt.formatDateTime(new Date(), "hh") + "\n" + Qt.formatDateTime(new Date(), "mm"),
                                    previewSub: "Apilado",
                                    previewFontBold: true
                                },
                                {
                                    name: "Hora (1° Díg.)",
                                    type: "clock",
                                    timeFormat: 7,
                                    previewText: Qt.formatDateTime(new Date(), "hh").padStart(2, "0").charAt(0),
                                    previewSub: "Decena Hora",
                                    previewFontBold: true
                                },
                                {
                                    name: "Hora (2° Díg.)",
                                    type: "clock",
                                    timeFormat: 8,
                                    previewText: Qt.formatDateTime(new Date(), "hh").padStart(2, "0").charAt(1),
                                    previewSub: "Unidad Hora",
                                    previewFontBold: true
                                },
                                {
                                    name: "Minuto (1° Díg.)",
                                    type: "clock",
                                    timeFormat: 9,
                                    previewText: Qt.formatDateTime(new Date(), "mm").padStart(2, "0").charAt(0),
                                    previewSub: "Decena Min.",
                                    previewFontBold: true
                                },
                                {
                                    name: "Minuto (2° Díg.)",
                                    type: "clock",
                                    timeFormat: 10,
                                    previewText: Qt.formatDateTime(new Date(), "mm").padStart(2, "0").charAt(1),
                                    previewSub: "Unidad Min.",
                                    previewFontBold: true
                                },
                                {
                                    name: "Reloj 2×2",
                                    type: "clock",
                                    isCompositeClock2x2: true,
                                    previewText: Qt.formatDateTime(new Date(), "hh").padStart(2, "0").split("").join(" ") + "\n" + Qt.formatDateTime(new Date(), "mm").padStart(2, "0").split("").join(" "),
                                    previewSub: "Grupo 4 Dígitos",
                                    previewFontBold: true
                                },
                                {
                                    name: "Fecha Completa",
                                    type: "date",
                                    dateFormat: 0,
                                    previewText: (I18n.tArr("common.calendar.days_long") && I18n.tArr("common.calendar.days_long")[new Date().getDay()] ? I18n.tArr("common.calendar.days_long")[new Date().getDay()] : "Lunes") + ", " + new Date().getDate(),
                                    previewSub: "Día y Número",
                                    previewFontBold: false
                                },
                                {
                                    name: "Fecha Numérica",
                                    type: "date",
                                    dateFormat: 1,
                                    previewText: Qt.formatDateTime(new Date(), "dd/MM/yyyy"),
                                    previewSub: "D/M/A",
                                    previewFontBold: false
                                },
                                {
                                    name: "Texto / Quote",
                                    type: "custom_text",
                                    customContent: "Quickshell Lockscreen",
                                    fontItalic: true,
                                    previewText: "Quickshell",
                                    previewSub: "Texto Cursiva",
                                    previewFontBold: false
                                },
                                {
                                    name: "Temperatura",
                                    type: "weather_temp",
                                    baseWidth: 80,
                                    baseHeight: 40,
                                    baseFontSize: 32,
                                    previewText: (typeof WeatherService !== "undefined" && WeatherService.currentTemp !== undefined && !isNaN(WeatherService.currentTemp)) ? Math.round(WeatherService.currentTemp) + "°" : "20°",
                                    previewSub: "Clima Actual",
                                    previewFontBold: true
                                },
                                {
                                    name: "Icono de Clima",
                                    type: "weather_icon",
                                    baseWidth: 36,
                                    baseHeight: 36,
                                    previewIcon: "weather/sunny.svg",
                                    previewSub: "Condición",
                                    previewFontBold: true
                                },
                                {
                                    name: "Rectángulo / Card",
                                    type: "shape",
                                    shapeType: "rectangle",
                                    baseWidth: 260,
                                    baseHeight: 140,
                                    radiusUniform: 16,
                                    previewText: "⬛",
                                    previewSub: "Forma 2D",
                                    previewFontBold: true
                                },
                                {
                                    name: "Círculo / Badge",
                                    type: "shape",
                                    shapeType: "circle",
                                    baseWidth: 160,
                                    baseHeight: 160,
                                    previewText: "⬤",
                                    previewSub: "Forma 2D",
                                    previewFontBold: true
                                },
                                {
                                    name: "Triángulo",
                                    type: "shape",
                                    shapeType: "triangle",
                                    baseWidth: 180,
                                    baseHeight: 160,
                                    polygonSides: 3,
                                    polygonRadius: 0.0,
                                    previewText: "▲",
                                    previewSub: "Vectorial",
                                    previewFontBold: true
                                },
                                {
                                    name: "Estrella",
                                    type: "shape",
                                    shapeType: "star",
                                    baseWidth: 160,
                                    baseHeight: 160,
                                    starPoints: 5,
                                    starRatio: 0.382,
                                    starRadius: 0.0,
                                    previewText: "★",
                                    previewSub: "Vectorial",
                                    previewFontBold: true
                                },
                                {
                                    name: "Recorte de Fondo",
                                    type: "wallpaper_mask",
                                    isMask: true,
                                    maskModelName: "birefnet-general",
                                    maskChoke: 1.5,
                                    invertMask: false,
                                    previewText: "✂",
                                    previewSub: "Profundidad IA",
                                    previewFontBold: true
                                },
                                {
                                    name: "Campo Contraseña",
                                    type: "password_input",
                                    previewText: "••••",
                                    previewSub: "Contraseña",
                                    previewFontBold: true
                                },
                                {
                                    name: "Botón Enviar",
                                    type: "password_submit",
                                    iconName: "send.svg",
                                    previewText: "➔",
                                    previewSub: "Confirmar",
                                    previewFontBold: true
                                },
                                {
                                    name: "Mensaje de Autenticación",
                                    type: "auth_feedback",
                                    iconName: "alert.svg",
                                    previewText: "!",
                                    previewSub: "Estado / Avisos",
                                    previewFontBold: true
                                },
                                {
                                    name: "Botón Apagar",
                                    type: "power_shutdown",
                                    powerAction: "shutdown",
                                    iconName: "shutdown.svg",
                                    previewIcon: "shutdown.svg",
                                    previewSub: "Apagar",
                                    previewFontBold: true
                                },
                                {
                                    name: "Botón Reiniciar",
                                    type: "power_reboot",
                                    powerAction: "reboot",
                                    iconName: "reboot.svg",
                                    previewIcon: "reboot.svg",
                                    previewSub: "Reiniciar",
                                    previewFontBold: true
                                },
                                {
                                    name: "Botón Suspender",
                                    type: "power_suspend",
                                    powerAction: "suspend",
                                    iconName: "suspend.svg",
                                    previewIcon: "suspend.svg",
                                    previewSub: "Suspender",
                                    previewFontBold: true
                                },
                                {
                                    name: "Botón Cerrar Sesión",
                                    type: "power_logout",
                                    powerAction: "logout",
                                    iconName: "logout.svg",
                                    previewIcon: "logout.svg",
                                    previewSub: "Cerrar sesión",
                                    previewFontBold: true
                                },
                                {
                                    name: "Portada Música",
                                    type: "media_art",
                                    iconName: "music-note.svg",
                                    previewIcon: "music-note.svg",
                                    previewSub: "Carátula",
                                    previewFontBold: true
                                },
                                {
                                    name: "Título Canción",
                                    type: "media_title",
                                    baseFontSize: 20,
                                    previewText: "Canción",
                                    previewSub: "Título MPRIS",
                                    previewFontBold: true
                                },
                                {
                                    name: "Artista Canción",
                                    type: "media_artist",
                                    baseFontSize: 16,
                                    previewText: "Artista",
                                    previewSub: "Artista MPRIS",
                                    previewFontBold: false
                                },
                                {
                                    name: "Posición Audio",
                                    type: "media_position",
                                    baseFontSize: 16,
                                    previewText: "01:15",
                                    previewSub: "Tiempo actual",
                                    previewFontBold: false
                                },
                                {
                                    name: "Duración Audio",
                                    type: "media_duration",
                                    baseFontSize: 16,
                                    previewText: "03:32",
                                    previewSub: "Tiempo total",
                                    previewFontBold: false
                                },
                                {
                                    name: "Botón Play / Pausa",
                                    type: "media_play_pause",
                                    mediaAction: "play_pause",
                                    iconName: "play.svg",
                                    previewIcon: "play.svg",
                                    previewSub: "Play / Pausa",
                                    previewFontBold: true
                                },
                                {
                                    name: "Botón Anterior",
                                    type: "media_prev",
                                    mediaAction: "prev",
                                    iconName: "skip-back.svg",
                                    previewIcon: "skip-back.svg",
                                    previewSub: "Anterior",
                                    previewFontBold: true
                                },
                                {
                                    name: "Botón Siguiente",
                                    type: "media_next",
                                    mediaAction: "next",
                                    iconName: "skip-forward.svg",
                                    previewIcon: "skip-forward.svg",
                                    previewSub: "Siguiente",
                                    previewFontBold: true
                                },
                                {
                                    name: "Botón Aleatorio",
                                    type: "media_shuffle",
                                    mediaAction: "shuffle",
                                    iconName: "shuffle.svg",
                                    previewIcon: "shuffle.svg",
                                    previewSub: "Aleatorio",
                                    previewFontBold: true
                                },
                                {
                                    name: "Botón Repetir",
                                    type: "media_loop",
                                    mediaAction: "loop",
                                    iconName: "repeat.svg",
                                    previewIcon: "repeat.svg",
                                    previewSub: "Repetir",
                                    previewFontBold: true
                                }
                            ]

                            Repeater {
                                model: templateGrid.templates

                                delegate: Rectangle {
                                    Layout.fillWidth: true
                                    height: 62
                                    radius: 8
                                    readonly property bool canAdd: root.stateRef ? root.stateRef.canAddObjectType(modelData.type) : true
                                    opacity: canAdd ? 1.0 : 0.35
                                    enabled: canAdd
                                    color: (canAdd && cardHover.hovered)
                                        ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.16)
                                        : Qt.hsva(Theme.surface.hsvHue, Theme.surface.hsvSaturation, Theme.surface.hsvValue + 0.04, 0.50)
                                    border.color: (canAdd && cardHover.hovered) ? Theme.accent : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.10)
                                    border.width: (canAdd && cardHover.hovered) ? 1.5 : 1

                                    HoverHandler { id: cardHover; enabled: canAdd }

                                    ColumnLayout {
                                        anchors.fill: parent
                                        anchors.margins: 5
                                        spacing: 2

                                        // Mini Pantalla de Vista Previa del Objeto
                                        Rectangle {
                                            Layout.fillWidth: true
                                            Layout.fillHeight: true
                                            radius: 5
                                            color: Qt.hsva(Theme.surface.hsvHue, Theme.surface.hsvSaturation, Theme.surface.hsvValue - 0.08, 0.80)
                                            border.color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.06)
                                            border.width: 1

                                            Image {
                                                anchors.centerIn: parent
                                                width: 16; height: 16
                                                visible: !!modelData.previewIcon
                                                source: modelData.previewIcon ? (Theme.iconsPath + modelData.previewIcon) : ""
                                                sourceSize: Qt.size(16, 16)
                                                layer.enabled: true
                                                layer.effect: MultiEffect {
                                                    colorization: 1.0
                                                    colorizationColor: (canAdd && cardHover.hovered) ? Theme.accent : Theme.text
                                                }
                                            }

                                            Text {
                                                anchors.centerIn: parent
                                                visible: !modelData.previewIcon
                                                text: modelData.previewText ?? ""
                                                color: (canAdd && cardHover.hovered) ? Theme.accent : Theme.text
                                                font {
                                                    family: Theme.fontFamily
                                                    pixelSize: modelData.type === "clock" ? 11 : 9
                                                    bold: modelData.previewFontBold
                                                    italic: modelData.fontItalic ?? false
                                                }
                                            }
                                        }

                                        // Nombre del template
                                        Text {
                                            text: modelData.name
                                            color: (canAdd && cardHover.hovered) ? Theme.accent : Theme.muted
                                            font { family: Theme.fontFamily; pixelSize: 9; bold: true }
                                            Layout.alignment: Qt.AlignHCenter
                                        }
                                    }

                                    MouseArea {
                                        anchors.fill: parent
                                        enabled: canAdd
                                        cursorShape: canAdd ? Qt.PointingHandCursor : Qt.ArrowCursor
                                        onClicked: {
                                            root.stateRef.addNewObjectFromTemplate(modelData)
                                            root.addMenuOpen = false
                                        }
                                    }
                                }
                            }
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

            // ── Lista de Capas (Orden descendente de zIndex) ─────────────────
            Item {
                Layout.fillWidth: true
                Layout.fillHeight: true

                // Vista Vacía si se borraron todos los elementos
                ColumnLayout {
                    anchors.centerIn: parent
                    visible: root.stateRef.objects.length === 0
                    spacing: 10

                    Image {
                        Layout.alignment: Qt.AlignHCenter
                        width: 32; height: 32
                        source: Theme.iconsPath + "draft.svg"
                        sourceSize: Qt.size(32, 32)
                        layer.enabled: true
                        layer.effect: MultiEffect {
                            colorization: 1.0
                            colorizationColor: Theme.muted
                        }
                    }

                    Text {
                        text: "Lienzo sin elementos"
                        color: Theme.muted
                        font { family: Theme.fontFamily; pixelSize: 12; bold: true }
                        Layout.alignment: Qt.AlignHCenter
                    }

                    Rectangle {
                        Layout.alignment: Qt.AlignHCenter
                        height: 28
                        implicitWidth: emptyBtnRow.implicitWidth + 20
                        radius: 8
                        color: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.25)
                        border.color: Theme.accent
                        border.width: 1

                        RowLayout {
                            id: emptyBtnRow
                            anchors.centerIn: parent
                            spacing: 6
                            Image {
                                width: 14; height: 14
                                source: Theme.iconsPath + "add.svg"
                                sourceSize: Qt.size(14, 14)
                                layer.enabled: true
                                layer.effect: MultiEffect { colorization: 1.0; colorizationColor: Theme.accent }
                            }
                            Text {
                                text: "Crear Reloj"
                                color: Theme.accent
                                font { family: Theme.fontFamily; pixelSize: 11; bold: true }
                            }
                        }

                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.stateRef.addNewObject("clock")
                        }
                    }
                }

                Flickable {
                    id: layersFlickable
                    anchors.fill: parent
                    interactive: !root.isDraggingLayer
                    visible: root.stateRef.objects.length > 0
                    contentWidth: width
                    contentHeight: layersListColumn.implicitHeight
                    clip: true
                    onFlickingChanged: if (flicking) {
                        root.openGroupMenuId = ""
                        root.openMaskMenuId = ""
                        root.activeTooltipVisible = false
                    }

                    ColumnLayout {
                        id: layersListColumn
                        width: parent.width
                        spacing: 4

                        Repeater {
                            id: layersRepeater
                            model: root.cachedTreeList

                            delegate: Item {
                                id: layerDelegate
                                required property var modelData
                                required property int index
                                z: (isGroupMenuOpen || isMaskMenuOpen) ? 1000 : 0

                                readonly property var itemObj: (modelData && modelData.data) ? modelData.data : modelData
                                readonly property string treeType: (modelData && modelData.treeType) ? modelData.treeType : "root"
                                readonly property int treeIndent: (modelData && modelData.treeIndent) ? modelData.treeIndent : 0
                                readonly property bool isGroupHeader: treeType === "group_header"
                                readonly property bool isGroupChild: treeType === "group_child"
                                readonly property bool isMaskHeader: treeType === "mask_header"
                                readonly property bool isMaskChild: treeType === "mask_child"
                                readonly property bool isMask: isMaskHeader || treeType === "mask"
                                readonly property bool isMaskedTarget: isMaskChild || treeType === "masked_target"
                                readonly property bool isCollapsed: modelData.isCollapsed ?? false
                                readonly property int childrenCount: modelData.childrenCount ?? 0
                                readonly property bool isInsideGroupLast: modelData.isInsideGroupLast ?? false
                                readonly property bool isGroupMember: (modelData && !!modelData.parentGroupId) || isGroupChild
                                readonly property bool isLastMaskChild: (modelData && !!modelData.isLastMaskChild) ?? false
                                readonly property bool hasGroupContinuation: (modelData && !!modelData.hasGroupContinuation) ?? false
                                readonly property bool isBeingDragged: root.isDraggingLayer && (root.draggedLayerId === itemObj.id)

                                opacity: isBeingDragged ? 0.35 : 1.0
                                Behavior on opacity {
                                    NumberAnimation { duration: 150; easing.type: Easing.OutCubic }
                                }

                                readonly property bool isSelected: root.stateRef.isObjectSelected(itemObj.id)
                                readonly property int realIndex: {
                                    for (var i = 0; i < root.stateRef.objects.length; i++) {
                                        if (root.stateRef.objects[i].id === itemObj.id) return i
                                    }
                                    return index
                                }
                                readonly property bool isInsideGroup: itemObj.groupId !== null && itemObj.groupId !== undefined && itemObj.groupId !== ""
                                readonly property var parentGroup: {
                                    if (!isInsideGroup) return null
                                    for (var i = 0; i < root.stateRef.objects.length; i++) {
                                        if (root.stateRef.objects[i].id === itemObj.groupId) return root.stateRef.objects[i]
                                    }
                                    return null
                                }
                                readonly property bool isParentGroupLocked: parentGroup ? !!parentGroup.locked : false
                                readonly property bool isParentGroupHidden: parentGroup ? (parentGroup.visible === false) : false
                                readonly property bool isGroupMenuOpen: (itemObj && itemObj.id) ? (root.openGroupMenuId === itemObj.id) : false
                                readonly property bool isMaskMenuOpen: (itemObj && itemObj.id) ? (root.openMaskMenuId === itemObj.id) : false
                                property bool isRenaming: false

                                // Relación de Máscaras bidireccional (multi-objetivo)
                                readonly property var maskingObjects: {
                                    var list = []
                                    for (var i = 0; i < root.stateRef.objects.length; i++) {
                                        var o = root.stateRef.objects[i]
                                        if (o.isMask) {
                                            var targets = o.maskTargetIds || (o.maskTargetId ? [o.maskTargetId] : [])
                                            if (targets.indexOf(itemObj.id) !== -1) list.push(o)
                                        }
                                    }
                                    return list
                                }
                                readonly property bool isTargetOfSelectedMask: {
                                    var sel = root.stateRef.selectedObject
                                    if (!sel || !sel.isMask) return false
                                    var targets = sel.maskTargetIds || (sel.maskTargetId ? [sel.maskTargetId] : [])
                                    return targets.indexOf(itemObj.id) !== -1
                                }
                                readonly property bool isMaskOfSelectedTarget: {
                                    var sel = root.stateRef.selectedObject
                                    if (!sel || (sel.isMask ?? false) || !(itemObj.isMask ?? false)) return false
                                    var targets = itemObj.maskTargetIds || (itemObj.maskTargetId ? [itemObj.maskTargetId] : [])
                                    return targets.indexOf(sel.id) !== -1
                                }
                                readonly property bool isLinkedToSelected: isTargetOfSelectedMask || isMaskOfSelectedTarget

                                Layout.fillWidth: true
                                height: cardRect.height

                                RowLayout {
                                    anchors.fill: parent
                                    spacing: 0

                                    // ── CONECTOR DE ÁRBOL VISUAL MULTINIVEL ──────────
                                    Row {
                                        visible: treeIndent > 0
                                        Layout.preferredWidth: treeIndent * 20
                                        Layout.fillHeight: true
                                        spacing: 0

                                        Repeater {
                                            model: treeIndent
                                            delegate: Item {
                                                id: colItem
                                                required property int index
                                                width: 20
                                                height: layerDelegate.height
                                                readonly property bool isConnectingLevel: (colItem.index === treeIndent - 1)
                                                readonly property var continuations: (modelData && modelData.ancestorContinuations) ? modelData.ancestorContinuations : []
                                                readonly property bool hasContinuation: colItem.index < continuations.length ? continuations[colItem.index] : false

                                                // 1. Tronco vertical continuo para niveles ancestros
                                                Rectangle {
                                                    visible: !colItem.isConnectingLevel && colItem.hasContinuation
                                                    width: 2
                                                    x: 8
                                                    anchors.top: parent.top
                                                    anchors.bottom: parent.bottom
                                                    color: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.35)
                                                }

                                                // 2. Línea vertical del nivel inmediato conectando a la tarjeta
                                                Rectangle {
                                                    visible: colItem.isConnectingLevel
                                                    width: 2
                                                    x: 8
                                                    anchors.top: parent.top
                                                    anchors.bottom: ((isGroupMember && isInsideGroupLast) || (isMaskChild && isLastMaskChild) || (!isGroupMember && !isMaskChild && isInsideGroupLast))
                                                        ? parent.verticalCenter
                                                        : parent.bottom
                                                    color: (isSelected && colItem.isConnectingLevel)
                                                        ? Theme.accent
                                                        : (isMaskChild
                                                            ? Qt.hsva(Theme.warning.hsvHue, Theme.warning.hsvSaturation, Theme.warning.hsvValue, 0.65)
                                                            : Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.45))
                                                }

                                                // 3. Codo horizontal hacia la tarjeta en el nivel inmediato
                                                Rectangle {
                                                    visible: colItem.isConnectingLevel
                                                    height: 2
                                                    x: 8
                                                    anchors.right: parent.right
                                                    anchors.rightMargin: 2
                                                    anchors.verticalCenter: parent.verticalCenter
                                                    color: isSelected
                                                        ? Theme.accent
                                                        : (isMaskChild
                                                            ? Qt.hsva(Theme.warning.hsvHue, Theme.warning.hsvSaturation, Theme.warning.hsvValue, 0.65)
                                                            : Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.45))
                                                }
                                            }
                                        }
                                    }

                                    // ── TARJETA DEL OBJETO ───────────────────────────
                                    Rectangle {
                                        id: cardRect
                                        Layout.fillWidth: true
                                        height: 34
                                        radius: 6
                                        color: isSelected
                                            ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.22)
                                            : (isMask
                                                ? Qt.hsva(Theme.warning.hsvHue, Theme.warning.hsvSaturation, Theme.warning.hsvValue, 0.14)
                                                : (isLinkedToSelected
                                                    ? Qt.hsva(Theme.warning.hsvHue, Theme.warning.hsvSaturation, Theme.warning.hsvValue, 0.12)
                                                    : (layerHover.hovered
                                                        ? Qt.hsva(Theme.surface.hsvHue, Theme.surface.hsvSaturation, Theme.surface.hsvValue + 0.08, 0.40)
                                                        : (isGroupHeader
                                                            ? Qt.hsva(Theme.surface.hsvHue, Theme.surface.hsvSaturation, Theme.surface.hsvValue + 0.04, 0.35)
                                                            : (isGroupChild
                                                                ? Qt.hsva(Theme.surface.hsvHue, Theme.surface.hsvSaturation, Theme.surface.hsvValue + 0.02, 0.20)
                                                                : Qt.hsva(Theme.surface.hsvHue, Theme.surface.hsvSaturation, Theme.surface.hsvValue + 0.04, 0.28))))))
                                        border.color: isSelected
                                            ? Theme.accent
                                            : (isMask
                                                ? Qt.hsva(Theme.warning.hsvHue, Theme.warning.hsvSaturation, Theme.warning.hsvValue, 0.45)
                                                : (isLinkedToSelected
                                                    ? Theme.warning
                                                    : (isGroupHeader
                                                        ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.30)
                                                        : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.08))))
                                        border.width: isSelected ? 1.5 : 1

                                        HoverHandler { id: layerHover }

                                        MouseArea {
                                            id: cardMouseArea
                                            anchors.fill: parent
                                            cursorShape: root.isDraggingLayer ? Qt.ClosedHandCursor : Qt.OpenHandCursor
                                            acceptedButtons: Qt.LeftButton | Qt.RightButton
                                            property real startX: 0
                                            property real startY: 0
                                            property bool moved: false

                                            onPressed: mouse => {
                                                if (mouse.button === Qt.RightButton) {
                                                    if (!root.stateRef.isObjectSelected(itemObj.id)) {
                                                        root.stateRef.selectObject(itemObj.id, false)
                                                    }
                                                    var gPos = cardMouseArea.mapToItem(null, mouse.x, mouse.y)
                                                    root.stateRef.showContextMenu(gPos.x, gPos.y, itemObj.id)
                                                    mouse.accepted = true
                                                    return
                                                }
                                                startX = mouse.x
                                                startY = mouse.y
                                                moved = false
                                            }

                                            onPositionChanged: mouse => {
                                                if (mouse.buttons & Qt.RightButton) return
                                                if (!moved) {
                                                    var dx = mouse.x - startX
                                                    var dy = mouse.y - startY
                                                    if (Math.abs(dx) > 6 || Math.abs(dy) > 6) {
                                                        moved = true
                                                        var p = cardMouseArea.mapToItem(root, mouse.x, mouse.y)
                                                        root.startDrag(itemObj.id, itemObj.name || (isGroupHeader ? ("Grupo " + (realIndex + 1)) : ("Objeto " + (realIndex + 1))), p.x, p.y)
                                                    }
                                                }
                                                if (root.isDraggingLayer) {
                                                    var pt = cardMouseArea.mapToItem(root, mouse.x, mouse.y)
                                                    root.dragGhostX = pt.x
                                                    root.dragGhostY = pt.y
                                                    root.updateDropTarget(pt.x, pt.y)
                                                }
                                            }

                                            onReleased: mouse => {
                                                if (mouse.button === Qt.RightButton) return
                                                if (root.isDraggingLayer) {
                                                    root.completeDrop()
                                                } else if (!moved) {
                                                    if (root.openGroupMenuId !== "" || root.openMaskMenuId !== "") {
                                                        root.openGroupMenuId = ""
                                                        root.openMaskMenuId = ""
                                                        root.activeTooltipVisible = false
                                                        return
                                                    }
                                                    root.stateRef.selectObject(itemObj.id, (mouse.modifiers & Qt.ShiftModifier))
                                                }
                                            }

                                            onCanceled: {
                                                if (root.isDraggingLayer) {
                                                    root.cancelDrag()
                                                }
                                            }
                                        }

                                        // ── INDICADORES DE DROP INTENT ───────────
                                        // 1. Inserción superior (Reorder Before)
                                        Rectangle {
                                            visible: root.isDraggingLayer && (root.dropTargetId === itemObj.id) && (root.dropIntent === "before")
                                            anchors.top: parent.top
                                            anchors.topMargin: -4
                                            anchors.left: parent.left
                                            anchors.right: parent.right
                                            height: 3
                                            radius: 1.5
                                            color: Theme.accent
                                            z: 2500

                                            Rectangle {
                                                width: 7; height: 7; radius: 3.5
                                                color: Theme.accent
                                                anchors.left: parent.left
                                                anchors.verticalCenter: parent.verticalCenter
                                            }
                                        }

                                        // 2. Inserción inferior (Reorder After)
                                        Rectangle {
                                            visible: root.isDraggingLayer && (root.dropTargetId === itemObj.id) && (root.dropIntent === "after")
                                            anchors.bottom: parent.bottom
                                            anchors.bottomMargin: -4
                                            anchors.left: parent.left
                                            anchors.right: parent.right
                                            height: 3
                                            radius: 1.5
                                            color: Theme.accent
                                            z: 2500

                                            Rectangle {
                                                width: 7; height: 7; radius: 3.5
                                                color: Theme.accent
                                                anchors.left: parent.left
                                                anchors.verticalCenter: parent.verticalCenter
                                            }
                                        }

                                        // 3. Resplandor soltar dentro de Grupo (into_group)
                                        Rectangle {
                                            visible: root.isDraggingLayer && (root.dropTargetId === itemObj.id) && (root.dropIntent === "into_group")
                                            anchors.fill: parent
                                            radius: cardRect.radius
                                            color: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.28)
                                            border.color: Theme.accent
                                            border.width: 2
                                            z: 2500

                                            RowLayout {
                                                anchors.centerIn: parent
                                                spacing: 6
                                                Text {
                                                    text: "📁 Soltar para añadir al Grupo"
                                                    color: Theme.accent
                                                    font { family: Theme.fontFamily; pixelSize: 11; bold: true }
                                                }
                                            }
                                        }

                                        // 4. Resplandor soltar dentro de Máscara (into_mask)
                                        Rectangle {
                                            visible: root.isDraggingLayer && (root.dropTargetId === itemObj.id) && (root.dropIntent === "into_mask")
                                            anchors.fill: parent
                                            radius: cardRect.radius
                                            color: Qt.hsva(Theme.warning.hsvHue, Theme.warning.hsvSaturation, Theme.warning.hsvValue, 0.28)
                                            border.color: Theme.warning
                                            border.width: 2
                                            z: 2500

                                            RowLayout {
                                                anchors.centerIn: parent
                                                spacing: 6
                                                Text {
                                                    text: "✂ Soltar para recortar con esta Máscara"
                                                    color: Theme.warning
                                                    font { family: Theme.fontFamily; pixelSize: 11; bold: true }
                                                }
                                            }
                                        }

                                        RowLayout {
                                            anchors.fill: parent
                                            anchors.leftMargin: 8
                                            anchors.rightMargin: 8
                                            spacing: 6

                                            // 1. Icono de Agarre (Drag Indicator :::)
                                            Image {
                                                width: 12; height: 12
                                                Layout.alignment: Qt.AlignVCenter
                                                source: Theme.iconsPath + "drag-indicator.svg"
                                                sourceSize: Qt.size(12, 12)
                                                opacity: (layerHover.hovered || isBeingDragged) ? 0.70 : 0.25
                                                layer.enabled: true
                                                layer.effect: MultiEffect {
                                                    colorization: 1.0
                                                    colorizationColor: isSelected ? Theme.accent : Theme.text
                                                }
                                            }

                                            // 2. Chevron para Plegar / Desplegar Grupos o Máscaras
                                            Rectangle {
                                                visible: isGroupHeader || isMaskHeader
                                                width: 16; height: 16; radius: 4
                                                Layout.alignment: Qt.AlignVCenter
                                                color: chvHov.hovered ? Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.15) : "transparent"
                                                HoverHandler { id: chvHov }
                                                Image {
                                                    anchors.centerIn: parent
                                                    width: 10; height: 10
                                                    source: Theme.iconsPath + "chevron-down.svg"
                                                    rotation: isCollapsed ? -90 : 0
                                                    Behavior on rotation {
                                                        NumberAnimation { duration: 120; easing.type: Easing.OutCubic }
                                                    }
                                                    layer.enabled: true
                                                    layer.effect: MultiEffect {
                                                        colorization: 1.0
                                                        colorizationColor: isMaskHeader ? Theme.warning : (isSelected ? Theme.accent : Theme.text)
                                                    }
                                                }
                                                MouseArea {
                                                    anchors.fill: parent
                                                    cursorShape: Qt.PointingHandCursor
                                                    onClicked: {
                                                        if (isGroupHeader) {
                                                            root.stateRef.toggleGroupCollapse(itemObj.id)
                                                        } else if (isMaskHeader) {
                                                            root.stateRef.toggleMaskCollapse(itemObj.id)
                                                        }
                                                    }
                                                }
                                            }

                                            // 2b. Icono representativo para objetos hoja (cuando no es grupo ni máscara)
                                            Image {
                                                visible: !isGroupHeader && !isMaskHeader
                                                width: 13; height: 13
                                                Layout.alignment: Qt.AlignVCenter
                                                source: Theme.iconsPath + (itemObj.type === "clock" ? "watch.svg" : (itemObj.type === "date" ? "calendar.svg" : (itemObj.type === "weather_temp" ? "weather/thermostat.svg" : (itemObj.type === "weather_icon" ? "weather/sunny.svg" : (itemObj.type === "custom_text" ? "edit.svg" : (itemObj.type === "password_input" ? "lock.svg" : (itemObj.type === "password_submit" ? "send.svg" : (itemObj.type === "auth_feedback" ? "alert.svg" : (WidgetRegistry.isPowerButton(itemObj.type) ? ((itemObj.powerAction === "reboot" || itemObj.type === "power_reboot") ? "reboot.svg" : ((itemObj.powerAction === "suspend" || itemObj.type === "power_suspend") ? "suspend.svg" : ((itemObj.powerAction === "logout" || itemObj.type === "power_logout") ? "logout.svg" : "shutdown.svg"))) : (itemObj.type === "shape" ? "crop.svg" : (itemObj.type === "wallpaper_mask" ? "wallpaper.svg" : "draft.svg")))))))))))
                                                sourceSize: Qt.size(13, 13)
                                                opacity: isSelected ? 0.90 : 0.40
                                                layer.enabled: true
                                                layer.effect: MultiEffect {
                                                    colorization: 1.0
                                                    colorizationColor: isSelected ? Theme.accent : (isMaskChild ? Theme.warning : Theme.text)
                                                }
                                            }

                                            // 3. Título de Capa y Renombrado Inline
                                            Item {
                                                id: layerTitleClip
                                                Layout.fillWidth: true
                                                height: 24
                                                Layout.alignment: Qt.AlignVCenter
                                                clip: true

                                                readonly property bool overflows: layerTitleText.implicitWidth > layerTitleClip.width
                                                readonly property real gap: 24
                                                readonly property real stride: layerTitleText.implicitWidth + gap
                                                property real offset: 0

                                                SequentialAnimation on offset {
                                                    running: layerTitleClip.overflows && (layerDelegate.isSelected || layerHover.hovered) && !layerDelegate.isRenaming && Theme.animationsEnabled && !GamemodeService.gamemodeActive
                                                    loops: Animation.Infinite
                                                    PauseAnimation { duration: 1200 }
                                                    NumberAnimation {
                                                        from: 0; to: -layerTitleClip.stride
                                                        duration: Math.max(1200, layerTitleClip.stride * 18)
                                                        easing.type: Easing.Linear
                                                    }
                                                }

                                                Connections {
                                                    target: layerHover
                                                    function onHoveredChanged() {
                                                        if (!layerHover.hovered && !layerDelegate.isSelected)
                                                            layerTitleClip.offset = 0
                                                    }
                                                }

                                                Connections {
                                                    target: layerDelegate
                                                    function onIsSelectedChanged() {
                                                        if (!layerDelegate.isSelected && !layerHover.hovered)
                                                            layerTitleClip.offset = 0
                                                    }
                                                }

                                                Text {
                                                    id: layerTitleText
                                                    visible: !layerDelegate.isRenaming
                                                    x: layerTitleClip.overflows ? layerTitleClip.offset : 0
                                                    anchors.verticalCenter: parent.verticalCenter
                                                    text: itemObj.name || (isGroupHeader ? ("Grupo " + (realIndex + 1)) : ("Objeto " + (realIndex + 1)))
                                                    color: isSelected
                                                        ? Theme.accent
                                                        : (isMask
                                                            ? Theme.warning
                                                            : ((itemObj.visible === false || isParentGroupHidden)
                                                                ? Theme.muted
                                                                : Theme.text))
                                                    font {
                                                        family: Theme.fontFamily
                                                        pixelSize: 11
                                                        bold: isGroupHeader || isSelected
                                                    }
                                                    onTextChanged: layerTitleClip.offset = 0
                                                }

                                                Text {
                                                    x: layerTitleClip.offset + layerTitleClip.stride
                                                    anchors.verticalCenter: parent.verticalCenter
                                                    visible: !layerDelegate.isRenaming && layerTitleClip.overflows
                                                    text: layerTitleText.text
                                                    color: layerTitleText.color
                                                    font: layerTitleText.font
                                                }

                                                Rectangle {
                                                    id: renameBox
                                                    visible: layerDelegate.isRenaming
                                                    anchors.fill: parent
                                                    radius: 4
                                                    color: Qt.hsva(Theme.surface.hsvHue, Theme.surface.hsvSaturation, Theme.surface.hsvValue, 0.95)
                                                    border.color: Theme.accent
                                                    border.width: 1.5

                                                    TextInput {
                                                        id: renameInput
                                                        anchors { fill: parent; leftMargin: 6; rightMargin: 6 }
                                                        verticalAlignment: TextInput.AlignVCenter
                                                        color: Theme.text
                                                        font { family: Theme.fontFamily; pixelSize: 11; bold: true }
                                                        selectByMouse: true
                                                        clip: true
                                                        CustomTextCursor {}

                                                        function commitRename() {
                                                            if (layerDelegate.isRenaming) {
                                                                if (text.trim().length > 0) {
                                                                    root.stateRef.renameObject(itemObj.id, text.trim())
                                                                }
                                                                layerDelegate.isRenaming = false
                                                            }
                                                        }

                                                        onAccepted: commitRename()
                                                        onActiveFocusChanged: {
                                                            if (!activeFocus && layerDelegate.isRenaming) {
                                                                commitRename()
                                                            }
                                                        }
                                                        Keys.onEscapePressed: { layerDelegate.isRenaming = false }
                                                    }
                                                }

                                                MouseArea {
                                                    anchors.fill: parent
                                                    enabled: !layerDelegate.isRenaming
                                                    cursorShape: Qt.PointingHandCursor
                                                    acceptedButtons: Qt.LeftButton | Qt.RightButton
                                                    onClicked: mouse => {
                                                        if (mouse.button === Qt.RightButton) {
                                                            if (!root.stateRef.isObjectSelected(itemObj.id)) {
                                                                root.stateRef.selectObject(itemObj.id, false)
                                                            }
                                                            var gPos = mapToItem(null, mouse.x, mouse.y)
                                                            root.stateRef.showContextMenu(gPos.x, gPos.y, itemObj.id)
                                                            return
                                                        }
                                                        root.stateRef.selectObject(itemObj.id, (mouse.modifiers & Qt.ShiftModifier))
                                                    }
                                                    onDoubleClicked: mouse => {
                                                        if (mouse.button === Qt.LeftButton) {
                                                            renameInput.text = itemObj.name || (isGroupHeader ? ("Grupo " + (realIndex + 1)) : ("Objeto " + (realIndex + 1)))
                                                            layerDelegate.isRenaming = true
                                                            renameInput.forceActiveFocus()
                                                            renameInput.selectAll()
                                                        }
                                                    }
                                                }
                                            }

                                            // 4. Indicadores de estado sutiles a la derecha (solo visibles cuando aplique)
                                            RowLayout {
                                                Layout.alignment: Qt.AlignRight | Qt.AlignVCenter
                                                spacing: 4

                                                // Indicador si está bloqueado
                                                Image {
                                                    visible: (itemObj.locked ?? false) || isParentGroupLocked
                                                    width: 12; height: 12
                                                    source: Theme.iconsPath + "lock.svg"
                                                    sourceSize: Qt.size(12, 12)
                                                    opacity: 0.55
                                                    layer.enabled: true
                                                    layer.effect: MultiEffect {
                                                        colorization: 1.0
                                                        colorizationColor: Theme.warning
                                                    }
                                                }

                                                // Indicador si está oculto
                                                Image {
                                                    visible: (itemObj.visible === false) || isParentGroupHidden
                                                    width: 12; height: 12
                                                    source: Theme.iconsPath + "visibility-off.svg"
                                                    sourceSize: Qt.size(12, 12)
                                                    opacity: 0.45
                                                    layer.enabled: true
                                                    layer.effect: MultiEffect {
                                                        colorization: 1.0
                                                        colorizationColor: Theme.muted
                                                    }
                                                }

                                                // Indicador si es elemento duplicado
                                                Rectangle {
                                                    visible: !!(root.stateRef && root.stateRef.isDuplicateObject && root.stateRef.isDuplicateObject(itemObj.id))
                                                    width: 6; height: 6; radius: 3
                                                    color: Theme.warning
                                                }
                                            }
                                        }
                                    }

                                    Connections {
                                        target: root.stateRef
                                        enabled: root.stateRef !== null
                                        function onRequestRenameObject(objId) {
                                            if (objId === itemObj.id) {
                                                renameInput.text = itemObj.name || (isGroupHeader ? ("Grupo " + (realIndex + 1)) : ("Objeto " + (realIndex + 1)))
                                                layerDelegate.isRenaming = true
                                                renameInput.forceActiveFocus()
                                                renameInput.selectAll()
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
        }
    }
}

    // ─────────────────────────────────────────────────────────────────────────
    // ZONA DE EXTRACCIÓN (Soltar para desvincular de Grupo o Máscara)
    // ─────────────────────────────────────────────────────────────────────────
    Rectangle {
        id: extractDropZone
        visible: root.isDraggingLayer && root.dropIntent === "extract"
        z: 99998
        x: 8
        y: Math.max(60, Math.min(root.height - 70, root.dragGhostY - 20))
        width: root.width - 16
        height: 40
        radius: 8
        color: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.35)
        border.color: Theme.accent
        border.width: 2

        layer.enabled: true
        layer.effect: MultiEffect {
            shadowEnabled: true
            shadowColor: "#80000000"
            shadowBlur: 0.4
            shadowVerticalOffset: 2
        }

        RowLayout {
            anchors.centerIn: parent
            spacing: 8
            Text {
                text: "↩"
                color: Theme.accent
                font { family: Theme.fontFamily; pixelSize: 16; bold: true }
            }
            Text {
                text: "Soltar para extraer a la raíz (desvincular)"
                color: Theme.text
                font { family: Theme.fontFamily; pixelSize: 11; bold: true }
            }
        }
    }

    // ─────────────────────────────────────────────────────────────────────────
    // FANTASMA FLOTANTE DE ARRASTRE (Drag Ghost)
    // ─────────────────────────────────────────────────────────────────────────
    Rectangle {
        id: dragGhostItem
        visible: root.isDraggingLayer
        z: 99999
        width: 200
        height: 44
        radius: 10
        x: Math.max(4, Math.min(root.width - width - 4, root.dragGhostX - width / 2))
        y: Math.max(4, Math.min(root.height - height - 4, root.dragGhostY - height / 2))
        color: Qt.hsva(Theme.surface.hsvHue, Theme.surface.hsvSaturation, Theme.surface.hsvValue + 0.12, 0.92)
        border.color: root.dropIntent === "into_mask" ? Theme.warning : Theme.accent
        border.width: 1.5

        layer.enabled: true
        layer.effect: MultiEffect {
            shadowEnabled: true
            shadowColor: "#b0000000"
            shadowBlur: 0.6
            shadowVerticalOffset: 4
        }

        RowLayout {
            anchors.fill: parent
            anchors.margins: 8
            spacing: 8

            Image {
                width: 14; height: 14
                source: Theme.iconsPath + "drag-indicator.svg"
                sourceSize: Qt.size(14, 14)
                layer.enabled: true
                layer.effect: MultiEffect {
                    colorization: 1.0
                    colorizationColor: root.dropIntent === "into_mask" ? Theme.warning : Theme.accent
                }
            }

            Text {
                text: root.draggedLayerName
                color: Theme.text
                font { family: Theme.fontFamily; pixelSize: 11; bold: true }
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
                    text: root.dropIntent === "into_group" ? "📁 Grupo" : (root.dropIntent === "into_mask" ? "✂ Máscara" : (root.dropIntent === "extract" ? "↩ Extraer" : "↕ Mover"))
                    color: root.dropIntent === "into_mask" ? Theme.warning : Theme.accent
                    font { family: Theme.fontFamily; pixelSize: 9; bold: true }
                }
            }
        }
    }

    // ─────────────────────────────────────────────────────────────────────────
    // TOOLTIP FLOTANTE GLOBAL (Fuera del Flickable para evitar recortes)
    // ─────────────────────────────────────────────────────────────────────────
    Rectangle {
        id: globalLayerTooltip
        visible: root.activeTooltipVisible && root.activeTooltipText !== "" && root.openGroupMenuId === "" && root.openMaskMenuId === "" && !root.addMenuOpen
        z: 99999
        x: Math.max(8, Math.min(root.width - width - 8, root.activeTooltipGlobalX - width / 2))
        y: Math.max(8, root.activeTooltipGlobalY - height - 6)
        implicitWidth: gTipTxt.implicitWidth + 18
        height: 26
        radius: 6
        color: Qt.hsva(Theme.surface.hsvHue, Theme.surface.hsvSaturation, Theme.surface.hsvValue - 0.08, 0.98)
        border.color: Theme.accent
        border.width: 1

        layer.enabled: true
        layer.effect: MultiEffect {
            shadowEnabled: true
            shadowColor: "#80000000"
            shadowBlur: 0.4
            shadowVerticalOffset: 2
        }

        Text {
            id: gTipTxt
            anchors.centerIn: parent
            text: root.activeTooltipText
            color: Theme.text
            font { family: Theme.fontFamily; pixelSize: 11; bold: true }
        }
    }
}
