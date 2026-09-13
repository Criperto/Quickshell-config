import QtQuick
import QtQuick.Layouts
import QtQuick.Effects
import Quickshell
import quickshell 1.0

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

    width: Math.min(360, Math.max(260, Math.round(root.screenWidth * 0.26)))
    height: Math.min(700, Math.max(260, root.screenHeight - 116))

    visible: root.stateRef.layersPanelVisible && root.stateRef.hudVisible

    // Tooltip flotante global del panel de capas (fuera del Flickable para evitar cortes)
    property string activeTooltipText: ""
    property real activeTooltipGlobalX: 0
    property real activeTooltipGlobalY: 0
    property bool activeTooltipVisible: false
    property string openGroupMenuId: ""
    onOpenGroupMenuIdChanged: {
        if (openGroupMenuId !== "") activeTooltipVisible = false
    }
    onVisibleChanged: {
        if (!visible) {
            activeTooltipVisible = false
            openGroupMenuId = ""
            addMenuOpen = false
        }
    }

    readonly property real wallpaperX: root.wallpaperItem ? root.wallpaperItem.x : 0
    readonly property real wallpaperY: root.wallpaperItem ? root.wallpaperItem.y : 0
    readonly property real wallpaperW: root.wallpaperItem ? root.wallpaperItem.width : root.screenWidth
    readonly property real wallpaperH: root.wallpaperItem ? root.wallpaperItem.height : root.screenHeight

    function buildLayerTree() {
        var raw = (root.stateRef && root.stateRef.objects) ? root.stateRef.objects.slice() : []
        var filter = root.stateRef ? (root.stateRef.layersFilterScreen ?? "all") : "all"

        var groupChildrenMap = {}
        var maskMap = {}
        var isChildOfGroup = {}
        var isMaskOfTarget = {}

        for (var i = 0; i < raw.length; i++) {
            var o = raw[i]
            if (o.groupId) {
                if (!groupChildrenMap[o.groupId]) groupChildrenMap[o.groupId] = []
                groupChildrenMap[o.groupId].push(o)
                isChildOfGroup[o.id] = true
            }
            if (o.isMask && o.maskTargetId) {
                if (!maskMap[o.maskTargetId]) maskMap[o.maskTargetId] = []
                maskMap[o.maskTargetId].push(o)
                isMaskOfTarget[o.id] = true
            }
        }

        var treeList = []

        function addTargetWithMasks(targetItem, indent, parentGroupId, isInsideGroupLast) {
            var masks = maskMap[targetItem.id] || []
            // Las máscaras crecen de abajo hacia arriba:
            // En una lista vertical ordenada de arriba a abajo por Z-index,
            // la máscara superior (mayor Z) se dibuja ARRIBA del objetivo base,
            // con un conector invertido (↳) que desciende hacia la capa objetivo base inferior.
            masks.sort(function(a, b) { return (b.zIndex ?? 0) - (a.zIndex ?? 0) })

            for (var m = 0; m < masks.length; m++) {
                var mObj = masks[m]
                if (filter !== "all") {
                    var mts = mObj.targetScreen ?? "all"
                    if (mts !== "all" && mts !== filter) continue
                }
                treeList.push({
                    data: mObj,
                    treeType: "mask",
                    treeIndent: indent + 1,
                    targetId: targetItem.id,
                    targetName: targetItem.name || "Base",
                    isFirstMask: (m === 0),
                    isLastMask: (m === masks.length - 1),
                    parentGroupId: parentGroupId,
                    isInsideGroupLast: false
                })
            }

            if (filter === "all" || (targetItem.targetScreen ?? "all") === "all" || targetItem.targetScreen === filter) {
                treeList.push({
                    data: targetItem,
                    treeType: masks.length > 0 ? "masked_target" : (parentGroupId ? "group_child" : "root"),
                    treeIndent: indent,
                    hasMasks: masks.length > 0,
                    maskCount: masks.length,
                    parentGroupId: parentGroupId,
                    isInsideGroupLast: isInsideGroupLast
                })
            }
        }

        // Ordenar objetos de arriba a abajo por Z-index descendente (mayor Z arriba)
        var reversed = raw.slice().reverse()
        for (var j = 0; j < reversed.length; j++) {
            var item = reversed[j]
            if (isChildOfGroup[item.id]) continue
            if (isMaskOfTarget[item.id]) continue

            if (item.type === "group") {
                if (filter !== "all") {
                    var gts = item.targetScreen ?? "all"
                    if (gts !== "all" && gts !== filter) continue
                }
                var isCollapsed = !!item.collapsed
                var children = groupChildrenMap[item.id] || []
                children.sort(function(a, b) { return (b.zIndex ?? 0) - (a.zIndex ?? 0) })

                treeList.push({
                    data: item,
                    treeType: "group_header",
                    treeIndent: 0,
                    isCollapsed: isCollapsed,
                    childrenCount: children.length,
                    childrenIds: children.map(function(c) { return c.id })
                })

                if (!isCollapsed) {
                    for (var c = 0; c < children.length; c++) {
                        var child = children[c]
                        if (isMaskOfTarget[child.id]) continue
                        var isLastChild = (c === children.length - 1)
                        addTargetWithMasks(child, 1, item.id, isLastChild)
                    }
                }
            } else {
                addTargetWithMasks(item, 0, null, false)
            }
        }

        return treeList
    }

    Rectangle {
        id: cardMask
        anchors.fill: parent
        radius: 18
        visible: false
        layer.enabled: true
        layer.smooth: true
    }

    ShaderEffectSource {
        id: blurShaderSrc
        anchors.fill: parent
        sourceItem: root.underLayer
        sourceRect: {
            if (!root.underLayer) return Qt.rect(0, 0, 0, 0)
            var sx = Math.max(0, Math.min(root.wallpaperW - root.width, root.x - root.wallpaperX))
            var sy = Math.max(0, Math.min(root.wallpaperH - root.height, root.y - root.wallpaperY))
            var sw = Math.min(root.width, Math.max(0, root.wallpaperW - sx))
            var sh = Math.min(root.height, Math.max(0, root.wallpaperH - sy))
            return Qt.rect(Math.round(sx), Math.round(sy), Math.round(sw), Math.round(sh))
        }
        live: Theme.animationsEnabled && HyprlandConfig.blurEnabled
        visible: root.underLayer !== null && Theme.animationsEnabled && HyprlandConfig.blurEnabled
        hideSource: false
        layer.enabled: Theme.animationsEnabled && HyprlandConfig.blurEnabled
        layer.smooth: true
        layer.effect: MultiEffect {
            blurEnabled: HyprlandConfig.blurEnabled && Theme.animationsEnabled && !GamemodeService.gamemodeActive
            blur: 1.0
            blurMax: HyprlandConfig.quickshellBlurMax
            saturation: 0.2
            maskEnabled: true
            maskSource: cardMask
        }
    }

    // ─────────────────────────────────────────────────────────────────────────
    // 2. CONTENEDOR PRINCIPAL DEL PANEL DE CAPAS
    // ─────────────────────────────────────────────────────────────────────────
    Rectangle {
        id: panelCard
        anchors.fill: parent
        radius: 18
        color: (GamemodeService.gamemodeActive || !HyprlandConfig.blurEnabled)
            ? Qt.hsva(Theme.surface.hsvHue,
                      Math.min(1, Theme.surface.hsvSaturation),
                      Math.min(1, Theme.surface.hsvValue + 0.05), 1.0)
            : Qt.hsva(Theme.surface.hsvHue,
                      Math.min(1, Theme.surface.hsvSaturation),
                      Math.min(1, Theme.surface.hsvValue + 0.05),
                      Theme.panelOpacity)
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
            anchors.margins: 14
            spacing: 12

            // ── Header del Panel ─────────────────────────────────────────────
            RowLayout {
                Layout.fillWidth: true
                spacing: 8

                Rectangle {
                    width: 8; height: 8; radius: 4
                    color: Theme.accent
                }

                Text {
                    text: "Capas y Elementos"
                    color: Theme.text
                    font { family: Theme.fontFamily; pixelSize: 13; bold: true }
                    Layout.fillWidth: true
                }

                // Botón "+ Grupo"
                Rectangle {
                    height: 28
                    implicitWidth: grpBtnRow.implicitWidth + 14
                    radius: 8
                    color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.08)
                    border.color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.15)
                    border.width: 1

                    RowLayout {
                        id: grpBtnRow
                        anchors.centerIn: parent
                        spacing: 4
                        Image {
                            width: 13; height: 13
                            source: Theme.iconsPath + "folder.svg"
                            sourceSize: Qt.size(13, 13)
                            layer.enabled: true
                            layer.effect: MultiEffect { colorization: 1.0; colorizationColor: Theme.text }
                        }
                        Text {
                            text: "+ Grupo"
                            color: Theme.text
                            font { family: Theme.fontFamily; pixelSize: 10; bold: true }
                        }
                    }

                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            root.openGroupMenuId = ""
                            root.activeTooltipVisible = false
                            root.stateRef.createNewGroup("Grupo " + (root.stateRef.objects.length + 1))
                        }
                    }
                }

                // Botón "+ Agregar" con Menú Desplegable
                Rectangle {
                    id: addBtnContainer
                    height: 28
                    implicitWidth: addBtnRow.implicitWidth + 18
                    radius: 8
                    color: root.addMenuOpen
                        ? Theme.accent
                        : Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.22)
                    border.color: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.60)
                    border.width: 1

                    RowLayout {
                        id: addBtnRow
                        anchors.centerIn: parent
                        spacing: 6
                        Image {
                            width: 14; height: 14
                            source: Theme.iconsPath + "add.svg"
                            sourceSize: Qt.size(14, 14)
                            layer.enabled: true
                            layer.effect: MultiEffect { colorization: 1.0; colorizationColor: root.addMenuOpen ? Theme.surface : Theme.accent }
                        }
                        Text {
                            text: "Agregar"
                            color: root.addMenuOpen ? Theme.surface : Theme.accent
                            font { family: Theme.fontFamily; pixelSize: 11; bold: true }
                        }
                    }

                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            root.openGroupMenuId = ""
                            root.activeTooltipVisible = false
                            root.addMenuOpen = !root.addMenuOpen
                        }
                    }
                }
            }

            // ── Filtro de Pantalla para Capas ──
            RowLayout {
                Layout.fillWidth: true
                spacing: 6

                Text {
                    text: "Ver:"
                    color: Theme.muted
                    font { family: Theme.fontFamily; pixelSize: 10 }
                }

                component FilterTabBtn: Rectangle {
                    id: ftb
                    required property string filterId
                    required property string label
                    readonly property bool isCur: (root.stateRef.layersFilterScreen ?? "all") === filterId
                    height: 22
                    implicitWidth: ftbTxt.implicitWidth + 12
                    radius: 6
                    color: isCur ? Theme.accent : (ftbHov.hovered ? Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.12) : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.05))
                    border.color: isCur ? Theme.accent : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.10)
                    border.width: 1

                    HoverHandler { id: ftbHov }
                    Text {
                        id: ftbTxt
                        anchors.centerIn: parent
                        text: ftb.label
                        color: ftb.isCur ? Theme.surface : Theme.text
                        font { family: Theme.fontFamily; pixelSize: 10; bold: ftb.isCur }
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
                                }
                            ]

                            Repeater {
                                model: templateGrid.templates

                                delegate: Rectangle {
                                    Layout.fillWidth: true
                                    height: 62
                                    radius: 8
                                    color: cardHover.hovered
                                        ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.16)
                                        : Qt.hsva(Theme.surface.hsvHue, Theme.surface.hsvSaturation, Theme.surface.hsvValue + 0.04, 0.50)
                                    border.color: cardHover.hovered ? Theme.accent : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.10)
                                    border.width: cardHover.hovered ? 1.5 : 1

                                    HoverHandler { id: cardHover }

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

                                            Text {
                                                anchors.centerIn: parent
                                                text: modelData.previewText
                                                color: cardHover.hovered ? Theme.accent : Theme.text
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
                                            color: cardHover.hovered ? Theme.accent : Theme.muted
                                            font { family: Theme.fontFamily; pixelSize: 9; bold: true }
                                            Layout.alignment: Qt.AlignHCenter
                                        }
                                    }

                                    MouseArea {
                                        anchors.fill: parent
                                        cursorShape: Qt.PointingHandCursor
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
                    anchors.fill: parent
                    visible: root.stateRef.objects.length > 0
                    contentWidth: width
                    contentHeight: layersListColumn.implicitHeight
                    clip: true
                    onFlickingChanged: if (flicking) {
                        root.openGroupMenuId = ""
                        root.activeTooltipVisible = false
                    }

                    ColumnLayout {
                        id: layersListColumn
                        width: parent.width
                        spacing: 8

                        Repeater {
                            model: root.buildLayerTree()

                            delegate: Item {
                                id: layerDelegate
                                required property var modelData
                                required property int index
                                z: isGroupMenuOpen ? 1000 : 0

                                readonly property var itemObj: (modelData && modelData.data) ? modelData.data : modelData
                                readonly property string treeType: (modelData && modelData.treeType) ? modelData.treeType : "root"
                                readonly property int treeIndent: (modelData && modelData.treeIndent) ? modelData.treeIndent : 0
                                readonly property bool isGroupHeader: treeType === "group_header"
                                readonly property bool isGroupChild: treeType === "group_child"
                                readonly property bool isMask: treeType === "mask"
                                readonly property bool isMaskedTarget: treeType === "masked_target"
                                readonly property bool isCollapsed: modelData.isCollapsed ?? false
                                readonly property int childrenCount: modelData.childrenCount ?? 0
                                readonly property bool isInsideGroupLast: modelData.isInsideGroupLast ?? false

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
                                readonly property bool isGroupMenuOpen: root.openGroupMenuId === itemObj.id
                                property bool isRenaming: false

                                // Relación de Máscaras bidireccional
                                readonly property var maskingObject: {
                                    for (var i = 0; i < root.stateRef.objects.length; i++) {
                                        var o = root.stateRef.objects[i]
                                        if (o.isMask && o.maskTargetId === itemObj.id) return o
                                    }
                                    return null
                                }
                                readonly property bool isTargetOfSelectedMask: {
                                    var sel = root.stateRef.selectedObject
                                    return !!(sel && (sel.isMask ?? false) && sel.maskTargetId === itemObj.id)
                                }
                                readonly property bool isMaskOfSelectedTarget: {
                                    var sel = root.stateRef.selectedObject
                                    return !!(sel && !(sel.isMask ?? false) && (itemObj.isMask ?? false) && itemObj.maskTargetId === sel.id)
                                }
                                readonly property bool isLinkedToSelected: isTargetOfSelectedMask || isMaskOfSelectedTarget

                                Layout.fillWidth: true
                                height: cardRect.height

                                RowLayout {
                                    anchors.fill: parent
                                    spacing: 0

                                    // ── CONECTOR DE ÁRBOL VISUAL ─────────────────────
                                    Item {
                                        visible: treeIndent > 0
                                        Layout.preferredWidth: treeIndent * 20
                                        Layout.fillHeight: true

                                        // 1. Conector de Rama de Grupo (Desciende de arriba hacia abajo)
                                        Item {
                                            anchors.fill: parent
                                            visible: isGroupChild || (isMaskedTarget && isInsideGroup)

                                            // Línea vertical que baja desde el grupo
                                            Rectangle {
                                                width: 2
                                                anchors.left: parent.left
                                                anchors.leftMargin: 8
                                                anchors.top: parent.top
                                                anchors.bottom: isInsideGroupLast ? parent.verticalCenter : parent.bottom
                                                color: isSelected
                                                    ? Theme.accent
                                                    : Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.40)
                                            }

                                            // Codo horizontal hacia la tarjeta
                                            Rectangle {
                                                height: 2
                                                anchors.left: parent.left
                                                anchors.leftMargin: 8
                                                anchors.right: parent.right
                                                anchors.rightMargin: 2
                                                anchors.verticalCenter: parent.verticalCenter
                                                color: isSelected
                                                    ? Theme.accent
                                                    : Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.40)
                                            }
                                        }

                                        // 2. Conector de Máscara Invertida (Nace en la máscara y baja hacia la base objetivo)
                                        Item {
                                            anchors.fill: parent
                                            visible: isMask

                                            // Línea horizontal desde la máscara
                                            Rectangle {
                                                height: 2
                                                anchors.left: parent.left
                                                anchors.leftMargin: 8
                                                anchors.right: parent.right
                                                anchors.rightMargin: 2
                                                anchors.verticalCenter: parent.verticalCenter
                                                color: isSelected ? Theme.accent : Theme.warning
                                            }

                                            // Línea vertical que desciende hacia la capa inferior que está siendo recortada
                                            Rectangle {
                                                width: 2
                                                anchors.left: parent.left
                                                anchors.leftMargin: 8
                                                anchors.top: parent.verticalCenter
                                                anchors.bottom: parent.bottom
                                                color: isSelected ? Theme.accent : Theme.warning
                                            }

                                            // Flecha curva / indicadora de recorte hacia la base ↳
                                            Text {
                                                anchors.right: parent.right
                                                anchors.rightMargin: 3
                                                anchors.verticalCenter: parent.verticalCenter
                                                text: "↳"
                                                color: isSelected ? Theme.accent : Theme.warning
                                                font { family: Theme.fontFamily; pixelSize: 11; bold: true }
                                            }
                                        }
                                    }

                                    // ── TARJETA DEL OBJETO ───────────────────────────
                                    Rectangle {
                                        id: cardRect
                                        Layout.fillWidth: true
                                        height: (isGroupChild || isMask) ? 68 : 76
                                        radius: 12
                                        color: isSelected
                                            ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.18)
                                            : (isMask
                                                ? Qt.hsva(Theme.warning.hsvHue, Theme.warning.hsvSaturation, Theme.warning.hsvValue, 0.14)
                                                : (isLinkedToSelected
                                                    ? Qt.hsva(Theme.warning.hsvHue, Theme.warning.hsvSaturation, Theme.warning.hsvValue, 0.15)
                                                    : (isGroupHeader
                                                        ? Qt.hsva(Theme.surface.hsvHue, Theme.surface.hsvSaturation, Theme.surface.hsvValue + 0.06, 0.55)
                                                        : (layerHover.hovered
                                                            ? Qt.hsva(Theme.surface.hsvHue, Theme.surface.hsvSaturation, Theme.surface.hsvValue + 0.08, 0.45)
                                                            : (isGroupChild
                                                                ? Qt.hsva(Theme.surface.hsvHue, Theme.surface.hsvSaturation, Theme.surface.hsvValue + 0.02, 0.22)
                                                                : Qt.hsva(Theme.surface.hsvHue, Theme.surface.hsvSaturation, Theme.surface.hsvValue + 0.04, 0.30))))))
                                        border.color: isSelected
                                            ? Theme.accent
                                            : (isMask
                                                ? Qt.hsva(Theme.warning.hsvHue, Theme.warning.hsvSaturation, Theme.warning.hsvValue, 0.50)
                                                : (isLinkedToSelected
                                                    ? Theme.warning
                                                    : (isGroupHeader
                                                        ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.40)
                                                        : (isGroupChild
                                                            ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.20)
                                                            : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.10)))))
                                        border.width: (isSelected || isLinkedToSelected || isGroupHeader) ? 1.5 : 1

                                        HoverHandler { id: layerHover }

                                        MouseArea {
                                            anchors.fill: parent
                                            onClicked: mouse => {
                                                if (root.openGroupMenuId !== "") {
                                                    root.openGroupMenuId = ""
                                                    root.activeTooltipVisible = false
                                                    return
                                                }
                                                root.stateRef.selectObject(itemObj.id, (mouse.modifiers & Qt.ShiftModifier))
                                            }
                                        }

                                        RowLayout {
                                            anchors.fill: parent
                                            anchors.leftMargin: 8
                                            anchors.rightMargin: 8
                                            anchors.topMargin: 6
                                            anchors.bottomMargin: 6
                                            spacing: 8

                                            // Chevron para Plegar / Desplegar Grupos
                                            Rectangle {
                                                visible: isGroupHeader
                                                width: 18; height: 18; radius: 4
                                                Layout.alignment: Qt.AlignVCenter
                                                color: chvHov.hovered ? Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.15) : "transparent"
                                                HoverHandler { id: chvHov }
                                                Image {
                                                    anchors.centerIn: parent
                                                    width: 11; height: 11
                                                    source: Theme.iconsPath + "chevron-down.svg"
                                                    rotation: isCollapsed ? -90 : 0
                                                    layer.enabled: true
                                                    layer.effect: MultiEffect { colorization: 1.0; colorizationColor: Theme.accent }
                                                }
                                                MouseArea {
                                                    anchors.fill: parent
                                                    cursorShape: Qt.PointingHandCursor
                                                    onClicked: root.stateRef.toggleGroupCollapse(itemObj.id)
                                                }
                                            }

                                            // Indicador visual / Icono según tipo
                                            Rectangle {
                                                width: (isGroupChild || isMask) ? 32 : 36
                                                height: (isGroupChild || isMask) ? 32 : 36
                                                radius: 8
                                                Layout.alignment: Qt.AlignVCenter
                                                color: isSelected
                                                    ? Theme.accent
                                                    : (isMask
                                                        ? Qt.hsva(Theme.warning.hsvHue, Theme.warning.hsvSaturation, Theme.warning.hsvValue, 0.25)
                                                        : (isLinkedToSelected
                                                            ? Qt.hsva(Theme.warning.hsvHue, Theme.warning.hsvSaturation, Theme.warning.hsvValue, 0.20)
                                                            : (isGroupHeader
                                                                ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.18)
                                                                : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.08))))

                                                Image {
                                                    anchors.centerIn: parent
                                                    width: 16; height: 16
                                                    source: Theme.iconsPath + (isGroupHeader ? (isCollapsed ? "folder.svg" : "folder.svg") : (isMask ? "adjust.svg" : (itemObj.type === "date" ? "calendar.svg" : (itemObj.type === "custom_text" ? "edit.svg" : (itemObj.type === "shape" ? "crop.svg" : (itemObj.type === "group" ? "folder.svg" : "watch.svg"))))))
                                                    sourceSize: Qt.size(16, 16)
                                                    layer.enabled: true
                                                    layer.effect: MultiEffect {
                                                        colorization: 1.0
                                                        colorizationColor: isSelected ? Theme.surface : (isMask ? Theme.warning : (isLinkedToSelected ? Theme.warning : (isGroupHeader ? Theme.accent : Theme.text)))
                                                    }
                                                }
                                            }

                                            // Columna principal: Fila 1 (Título + Badges) y Fila 2 (Tipo + Botones de Acción)
                                            ColumnLayout {
                                                Layout.fillWidth: true
                                                Layout.alignment: Qt.AlignVCenter
                                                spacing: 3

                                                // ── FILA 1: TÍTULO Y BADGES ──────────────
                                                RowLayout {
                                                    Layout.fillWidth: true
                                                    spacing: 5

                                                    // Título con Marquee o Renombrado Inline
                                                    Item {
                                                        id: layerTitleClip
                                                        Layout.fillWidth: true
                                                        height: 20
                                                        clip: true

                                                        readonly property bool overflows: layerTitleText.implicitWidth > layerTitleClip.width
                                                        readonly property real gap: 32
                                                        readonly property real stride: layerTitleText.implicitWidth + gap
                                                        property real offset: 0

                                                        SequentialAnimation on offset {
                                                            running: !layerDelegate.isRenaming && layerTitleClip.overflows && layerHover.hovered
                                                            loops: Animation.Infinite
                                                            PauseAnimation { duration: 1200 }
                                                            NumberAnimation {
                                                                from: 0; to: -layerTitleClip.stride
                                                                duration: layerTitleClip.stride * 18
                                                                easing.type: Easing.Linear
                                                            }
                                                        }

                                                        Text {
                                                            id: layerTitleText
                                                            visible: !layerDelegate.isRenaming
                                                            x: layerTitleClip.overflows ? layerTitleClip.offset : 0
                                                            anchors.verticalCenter: parent.verticalCenter
                                                            text: itemObj.name || (isGroupHeader ? ("Grupo " + (realIndex + 1)) : ("Objeto " + (realIndex + 1)))
                                                            color: isSelected ? Theme.accent : (isMask ? Theme.warning : Theme.text)
                                                            font { family: Theme.fontFamily; pixelSize: (isGroupChild || isMask) ? 11 : 12; bold: true }
                                                            onTextChanged: layerTitleClip.offset = 0
                                                        }
                                                        Text {
                                                            visible: !layerDelegate.isRenaming && layerTitleClip.overflows
                                                            x: layerTitleClip.overflows ? (layerTitleClip.offset + layerTitleClip.stride) : 0
                                                            anchors.verticalCenter: parent.verticalCenter
                                                            text: layerTitleText.text
                                                            color: layerTitleText.color
                                                            font: layerTitleText.font
                                                        }

                                                        Rectangle {
                                                            id: renameBox
                                                            visible: layerDelegate.isRenaming
                                                            anchors.fill: parent
                                                            radius: 4
                                                            color: Qt.hsva(Theme.surface.hsvHue, Theme.surface.hsvSaturation, Theme.surface.hsvValue, 0.90)
                                                            border.color: Theme.accent
                                                            border.width: 1.5

                                                            ContextMenu { id: renameContextMenu }

                                                            TextInput {
                                                                id: renameInput
                                                                anchors { fill: parent; leftMargin: 6; rightMargin: 6 }
                                                                verticalAlignment: TextInput.AlignVCenter
                                                                color: Theme.text
                                                                selectionColor: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.35)
                                                                selectedTextColor: Theme.text
                                                                font { family: Theme.fontFamily; pixelSize: Theme.fontSizeSmall; bold: true }
                                                                selectByMouse: true
                                                                clip: true

                                                                cursorDelegate: Component {
                                                                    Rectangle { width: 2; radius: 1; color: Theme.accent }
                                                                }

                                                                MouseArea {
                                                                    anchors.fill: parent
                                                                    acceptedButtons: Qt.RightButton
                                                                    onClicked: mouse => {
                                                                        if (mouse.button === Qt.RightButton) {
                                                                            renameInput.forceActiveFocus()
                                                                            renameContextMenu.open(renameInput)
                                                                        }
                                                                    }
                                                                }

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
                                                                        if (renameContextMenu.visible) return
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
                                                            onDoubleClicked: {
                                                                renameInput.text = itemObj.name || ("Objeto " + (realIndex + 1))
                                                                layerDelegate.isRenaming = true
                                                                renameInput.forceActiveFocus()
                                                                renameInput.selectAll()
                                                            }
                                                        }
                                                    }

                                                    // Botón de Renombrar (lápiz) en hover
                                                    Rectangle {
                                                        visible: !layerDelegate.isRenaming && layerHover.hovered
                                                        width: 18; height: 18; radius: 4
                                                        color: renHov.hovered ? Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.15) : "transparent"
                                                        HoverHandler { id: renHov }
                                                        Image {
                                                            anchors.centerIn: parent
                                                            width: 10; height: 10
                                                            source: Theme.iconsPath + "edit.svg"
                                                            sourceSize: Qt.size(10, 10)
                                                            layer.enabled: true
                                                            layer.effect: MultiEffect { colorization: 1.0; colorizationColor: Theme.accent }
                                                        }
                                                        MouseArea {
                                                            anchors.fill: parent
                                                            cursorShape: Qt.PointingHandCursor
                                                            onClicked: {
                                                                renameInput.text = itemObj.name || ("Objeto " + (realIndex + 1))
                                                                layerDelegate.isRenaming = true
                                                                renameInput.forceActiveFocus()
                                                                renameInput.selectAll()
                                                            }
                                                        }
                                                    }

                                                    // Badge Conteo de Elementos en Grupo
                                                    Rectangle {
                                                        visible: isGroupHeader
                                                        height: 16
                                                        implicitWidth: grpCountTxt.implicitWidth + 8
                                                        radius: 4
                                                        color: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.20)
                                                        border.color: Theme.accent
                                                        border.width: 1
                                                        Text {
                                                            id: grpCountTxt
                                                            anchors.centerIn: parent
                                                            text: childrenCount + (childrenCount === 1 ? " elemento" : " elementos")
                                                            color: Theme.accent
                                                            font { family: Theme.fontFamily; pixelSize: 9; bold: true }
                                                        }
                                                    }

                                                    // Badge si ES MÁSCARA
                                                    Rectangle {
                                                        visible: isMask
                                                        height: 16
                                                        implicitWidth: maskTagTxt.implicitWidth + 8
                                                        radius: 4
                                                        color: Qt.hsva(Theme.warning.hsvHue, Theme.warning.hsvSaturation, Theme.warning.hsvValue, 0.25)
                                                        border.color: Theme.warning
                                                        border.width: 1
                                                        Text {
                                                            id: maskTagTxt
                                                            anchors.centerIn: parent
                                                            text: "🎭 ➔ " + (modelData.targetName || "Base")
                                                            color: Theme.warning
                                                            font { family: Theme.fontFamily; pixelSize: 9; bold: true }
                                                        }
                                                    }

                                                    // Badge si ES CAPA BASE OBJETIVO DE MÁSCARA
                                                    Rectangle {
                                                        visible: isMaskedTarget
                                                        height: 16
                                                        implicitWidth: targetTagTxt.implicitWidth + 8
                                                        radius: 4
                                                        color: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.25)
                                                        border.color: Theme.accent
                                                        border.width: 1
                                                        Text {
                                                            id: targetTagTxt
                                                            anchors.centerIn: parent
                                                            text: "🎯 Base (" + (modelData.maskCount ?? 1) + " máscaras)"
                                                            color: Theme.accent
                                                            font { family: Theme.fontFamily; pixelSize: 9; bold: true }
                                                        }
                                                    }

                                                    // Badge Pantalla Asignada
                                                    Rectangle {
                                                        visible: (itemObj.targetScreen ?? "all") !== "all"
                                                        height: 16
                                                        implicitWidth: scrTagTxt.implicitWidth + 8
                                                        radius: 4
                                                        color: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.18)
                                                        border.color: Theme.accent
                                                        border.width: 1
                                                        Text {
                                                            id: scrTagTxt
                                                            anchors.centerIn: parent
                                                            text: "🖥️ " + (itemObj.targetScreen === "primary" ? "Principal" : itemObj.targetScreen)
                                                            color: Theme.accent
                                                            font { family: Theme.fontFamily; pixelSize: 9; bold: true }
                                                        }
                                                    }

                                                    // Badge Modo Enfoque
                                                    Rectangle {
                                                        visible: (itemObj.focusMode ?? "always") !== "always"
                                                        height: 16
                                                        implicitWidth: focTagTxt.implicitWidth + 8
                                                        radius: 4
                                                        color: itemObj.focusMode === "focused_only"
                                                            ? Qt.rgba(0.1, 0.7, 0.4, 0.25)
                                                            : Qt.rgba(0.6, 0.3, 0.9, 0.25)
                                                        border.color: itemObj.focusMode === "focused_only"
                                                            ? Qt.rgba(0.1, 0.8, 0.4, 0.8)
                                                            : Qt.rgba(0.7, 0.4, 0.9, 0.8)
                                                        border.width: 1
                                                        Text {
                                                            id: focTagTxt
                                                            anchors.centerIn: parent
                                                            text: itemObj.focusMode === "focused_only" ? "🎯 Con Foco" : "🌙 Ambiente"
                                                            color: itemObj.focusMode === "focused_only" ? "#4ade80" : "#c084fc"
                                                            font { family: Theme.fontFamily; pixelSize: 9; bold: true }
                                                        }
                                                    }

                                                    // Badge zIndex
                                                    Rectangle {
                                                        height: 16
                                                        implicitWidth: zText.implicitWidth + 8
                                                        radius: 4
                                                        color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.12)
                                                        Text {
                                                            id: zText
                                                            anchors.centerIn: parent
                                                            text: "z:" + (itemObj.zIndex ?? (realIndex + 1))
                                                            color: Theme.muted
                                                            font { family: Theme.fontFamily; pixelSize: 9; bold: true }
                                                        }
                                                    }
                                                }

                                                // ── FILA 2: SUBTÍTULO Y BOTONES DE ACCIÓN ──
                                                RowLayout {
                                                    Layout.fillWidth: true
                                                    spacing: 4

                                                    // Tipo / Detalle
                                                    Text {
                                                        Layout.fillWidth: true
                                                        text: isGroupHeader
                                                            ? (isCollapsed ? "Grupo de Capas (Plegado)" : "Grupo de Capas")
                                                            : (isMask
                                                                ? ("Máscara de recorte (" + (itemObj.maskMode ?? "cutout") + ")")
                                                                : (itemObj.type === "date"
                                                                    ? "Widget Fecha"
                                                                    : (itemObj.type === "custom_text"
                                                                        ? "Texto Fijo"
                                                                        : (itemObj.type === "shape"
                                                                            ? (itemObj.shapeType === "circle"
                                                                                ? (itemObj.circleRatio > 0 ? "Anillo / Dona" : (itemObj.circleSweep < 360 ? "Arco Círculo" : "Círculo"))
                                                                                : ((itemObj.shapeType === "triangle" || itemObj.shapeType === "polygon")
                                                                                    ? (itemObj.polygonSides && itemObj.polygonSides > 3 ? ("Polígono (" + itemObj.polygonSides + ")") : "Triángulo")
                                                                                    : (itemObj.shapeType === "star" ? ("Estrella (" + (itemObj.starPoints ?? 5) + ")") : "Rectángulo")))
                                                                            : (itemObj.timeFormat === 1 ? "24h + Seg" : (itemObj.timeFormat === 2 ? "12h AM/PM" : "24h Estándar"))))))
                                                        color: Theme.muted
                                                        font { family: Theme.fontFamily; pixelSize: 10 }
                                                        elide: Text.ElideRight
                                                    }

                                                    // Barra de Acciones
                                                    RowLayout {
                                                        Layout.alignment: Qt.AlignRight | Qt.AlignVCenter
                                                        spacing: 2

                                                        // Componente de Botón de Capa con Tooltip
                                                        component LayerActionBtn: Rectangle {
                                                            id: labRoot
                                                            property string iconSource: ""
                                                            property real iconRotation: 0
                                                            property color iconColor: Theme.text
                                                            property string tooltipText: ""
                                                            property bool activeBadge: false
                                                            signal actionTriggered()

                                                            width: 22; height: 22; radius: 5
                                                            color: labHover.hovered
                                                                ? Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.18)
                                                                : (activeBadge ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.25) : "transparent")
                                                            border.color: activeBadge ? Theme.accent : "transparent"
                                                            border.width: activeBadge ? 1 : 0

                                                            HoverHandler {
                                                                id: labHover
                                                                enabled: root.openGroupMenuId === "" && !root.addMenuOpen
                                                                onHoveredChanged: {
                                                                    if (hovered && labRoot.tooltipText !== "" && root.openGroupMenuId === "" && !root.addMenuOpen) {
                                                                        var p = labRoot.mapToItem(root, labRoot.width / 2, 0)
                                                                        root.activeTooltipGlobalX = p.x
                                                                        root.activeTooltipGlobalY = p.y
                                                                        root.activeTooltipText = labRoot.tooltipText
                                                                        root.activeTooltipVisible = true
                                                                    } else if (!hovered && root.activeTooltipText === labRoot.tooltipText) {
                                                                        root.activeTooltipVisible = false
                                                                    }
                                                                }
                                                            }

                                                            Image {
                                                                anchors.centerIn: parent
                                                                width: 13; height: 13
                                                                rotation: labRoot.iconRotation
                                                                source: labRoot.iconSource
                                                                sourceSize: Qt.size(13, 13)
                                                                layer.enabled: true
                                                                layer.effect: MultiEffect { colorization: 1.0; colorizationColor: labRoot.iconColor }
                                                            }

                                                            MouseArea {
                                                                anchors.fill: parent
                                                                cursorShape: Qt.PointingHandCursor
                                                                onClicked: {
                                                                    root.activeTooltipVisible = false
                                                                    labRoot.actionTriggered()
                                                                }
                                                            }
                                                        }

                                                        // 1. Subir Capa
                                                        LayerActionBtn {
                                                            iconSource: Theme.iconsPath + "chevron-down.svg"
                                                            iconRotation: 180
                                                            tooltipText: "Subir capa (Z+)"
                                                            onActionTriggered: root.stateRef.moveLayerUp(itemObj.id)
                                                        }

                                                        // 2. Bajar Capa
                                                        LayerActionBtn {
                                                            iconSource: Theme.iconsPath + "chevron-down.svg"
                                                            tooltipText: "Bajar capa (Z-)"
                                                            onActionTriggered: root.stateRef.moveLayerDown(itemObj.id)
                                                        }

                                                        // 3. Desagrupar (Solo para grupos)
                                                        LayerActionBtn {
                                                            visible: isGroupHeader
                                                            iconSource: Theme.iconsPath + "select-all.svg"
                                                            iconColor: Theme.accent
                                                            tooltipText: "Desagrupar elementos"
                                                            onActionTriggered: root.stateRef.ungroupObject(itemObj.id)
                                                        }

                                                        // 4. Asignar / Mover a Grupo (Para no grupos)
                                                        LayerActionBtn {
                                                            visible: !isGroupHeader
                                                            iconSource: Theme.iconsPath + "folder.svg"
                                                            iconColor: isInsideGroup ? Theme.accent : Theme.text
                                                            tooltipText: isInsideGroup ? "Cambiar / Quitar grupo" : "Mover a grupo"
                                                            onActionTriggered: {
                                                                root.activeTooltipVisible = false
                                                                root.openGroupMenuId = (root.openGroupMenuId === itemObj.id) ? "" : itemObj.id
                                                            }
                                                        }

                                                        // 5. Duplicar Capa
                                                        LayerActionBtn {
                                                            visible: !isGroupHeader
                                                            iconSource: Theme.iconsPath + "content-copy.svg"
                                                            tooltipText: "Duplicar capa"
                                                            onActionTriggered: root.stateRef.duplicateObject(itemObj.id)
                                                        }

                                                        // 6. Máscara del Elemento Inferior
                                                        LayerActionBtn {
                                                            visible: !isGroupHeader
                                                            iconSource: Theme.iconsPath + "adjust.svg"
                                                            iconColor: itemObj.isMask ? Theme.warning : Theme.text
                                                            activeBadge: itemObj.isMask ?? false
                                                            tooltipText: itemObj.isMask ? "Desactivar máscara" : "Hacer máscara de la capa inferior"
                                                            onActionTriggered: root.stateRef.toggleMaskBelow(itemObj.id)
                                                        }

                                                        // 7. Visibilidad
                                                        LayerActionBtn {
                                                            iconSource: Theme.iconsPath + ((itemObj.visible !== false) ? "visibility.svg" : "visibility-off.svg")
                                                            iconColor: (itemObj.visible !== false) ? Theme.text : Theme.muted
                                                            tooltipText: (itemObj.visible !== false) ? "Ocultar capa" : "Mostrar capa"
                                                            onActionTriggered: root.stateRef.toggleObjectVisibility(itemObj.id)
                                                        }

                                                        // 8. Bloqueo
                                                        LayerActionBtn {
                                                            iconSource: Theme.iconsPath + "lock.svg"
                                                            iconColor: itemObj.locked ? Theme.warning : Theme.text
                                                            activeBadge: itemObj.locked ?? false
                                                            tooltipText: itemObj.locked ? "Desbloquear capa" : "Bloquear posición"
                                                            onActionTriggered: root.stateRef.toggleObjectLock(itemObj.id)
                                                        }

                                                        // 9. Eliminar
                                                        LayerActionBtn {
                                                            iconSource: Theme.iconsPath + "delete.svg"
                                                            iconColor: Theme.danger
                                                            tooltipText: isGroupHeader ? "Eliminar grupo y capas" : "Eliminar capa"
                                                            onActionTriggered: {
                                                                if (isGroupHeader) {
                                                                    root.stateRef.deleteGroupAndChildren(itemObj.id)
                                                                } else {
                                                                    root.stateRef.removeObject(itemObj.id)
                                                                }
                                                            }
                                                        }
                                                    }
                                                }
                                            }
                                        }

                                        // Menú Desplegable Flotante para Asignación de Grupos
                                        Rectangle {
                                            id: groupMenuPopup
                                            visible: layerDelegate.isGroupMenuOpen
                                            z: 1001
                                            anchors.right: parent.right
                                            anchors.top: parent.bottom
                                            anchors.topMargin: 2
                                            width: 180
                                            height: grpCol.implicitHeight + 12
                                            radius: 8
                                            color: Qt.hsva(Theme.surface.hsvHue, Theme.surface.hsvSaturation, Theme.surface.hsvValue - 0.04, 0.98)
                                            border.color: Theme.accent
                                            border.width: 1

                                            layer.enabled: true
                                            layer.effect: MultiEffect {
                                                shadowEnabled: true
                                                shadowColor: "#80000000"
                                                shadowBlur: 0.5
                                                shadowVerticalOffset: 4
                                            }

                                            HoverHandler {
                                                blocking: true
                                            }

                                            MouseArea {
                                                anchors.fill: parent
                                                onClicked: mouse => mouse.accepted = true
                                            }

                                            ColumnLayout {
                                                id: grpCol
                                                anchors.fill: parent
                                                anchors.margins: 6
                                                spacing: 3

                                                Text {
                                                    text: "Asignar a Grupo:"
                                                    color: Theme.muted
                                                    font { family: Theme.fontFamily; pixelSize: 9; bold: true }
                                                }

                                                // Opción: Crear Nuevo Grupo con esta Capa
                                                Rectangle {
                                                    Layout.fillWidth: true
                                                    height: 22; radius: 4
                                                    color: ngrpHov.hovered ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.20) : "transparent"
                                                    HoverHandler { id: ngrpHov }
                                                    Text { anchors.centerIn: parent; text: "➕ Nuevo Grupo"; color: Theme.accent; font { family: Theme.fontFamily; pixelSize: 10; bold: true } }
                                                    MouseArea {
                                                        anchors.fill: parent
                                                        cursorShape: Qt.PointingHandCursor
                                                        onClicked: {
                                                            var cId = itemObj.id
                                                            root.openGroupMenuId = ""
                                                            root.stateRef.selectObject(cId, false)
                                                            root.stateRef.groupSelectedObjects()
                                                        }
                                                    }
                                                }

                                                // Grupos Existentes
                                                Repeater {
                                                    model: root.stateRef.getAvailableGroups()
                                                    delegate: Rectangle {
                                                        required property var modelData
                                                        Layout.fillWidth: true
                                                        height: 22; radius: 4
                                                        color: gHov.hovered ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.20) : "transparent"
                                                        HoverHandler { id: gHov }
                                                        Text {
                                                            anchors.left: parent.left; anchors.leftMargin: 6; anchors.verticalCenter: parent.verticalCenter
                                                            text: "📁 " + modelData.name
                                                            color: itemObj.groupId === modelData.id ? Theme.accent : Theme.text
                                                            font { family: Theme.fontFamily; pixelSize: 10; bold: itemObj.groupId === modelData.id }
                                                        }
                                                        MouseArea {
                                                            anchors.fill: parent
                                                            cursorShape: Qt.PointingHandCursor
                                                            onClicked: {
                                                                var cId = itemObj.id
                                                                var targetGId = modelData.id
                                                                root.openGroupMenuId = ""
                                                                root.stateRef.moveObjectToGroup(cId, targetGId)
                                                            }
                                                        }
                                                    }
                                                }

                                                // Opción: Quitar de Grupo (si está en uno)
                                                Rectangle {
                                                    visible: layerDelegate.isInsideGroup
                                                    Layout.fillWidth: true
                                                    height: 22; radius: 4
                                                    color: qgrpHov.hovered ? Qt.hsva(Theme.danger.hsvHue, Theme.danger.hsvSaturation, Theme.danger.hsvValue, 0.20) : "transparent"
                                                    HoverHandler { id: qgrpHov }
                                                    Text { anchors.centerIn: parent; text: "❌ Quitar del Grupo"; color: Theme.danger; font { family: Theme.fontFamily; pixelSize: 9 } }
                                                    MouseArea {
                                                        anchors.fill: parent
                                                        cursorShape: Qt.PointingHandCursor
                                                        onClicked: {
                                                            var cId = itemObj.id
                                                            root.openGroupMenuId = ""
                                                            root.stateRef.removeFromGroup(cId)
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
            }

            // ── Footer con Info de Capas ─────────────────────────────────────
            Rectangle {
                Layout.fillWidth: true
                height: 28
                radius: 6
                color: Qt.hsva(Theme.surface.hsvHue, Theme.surface.hsvSaturation, Theme.surface.hsvValue + 0.04, 0.35)
                RowLayout {
                    anchors.fill: parent
                    anchors.margins: 6
                    Text {
                        text: "Total Elementos: " + root.stateRef.objects.length
                        color: Theme.muted
                        font { family: Theme.fontFamily; pixelSize: 10 }
                    }
                    Item { Layout.fillWidth: true }
                    Text {
                        text: "Clic para editar"
                        color: Theme.accent
                        font { family: Theme.fontFamily; pixelSize: 10; bold: true }
                    }
                }
            }
        }
    }

    // ─────────────────────────────────────────────────────────────────────────
    // TOOLTIP FLOTANTE GLOBAL (Fuera del Flickable para evitar recortes)
    // ─────────────────────────────────────────────────────────────────────────
    Rectangle {
        id: globalLayerTooltip
        visible: root.activeTooltipVisible && root.activeTooltipText !== "" && root.openGroupMenuId === "" && !root.addMenuOpen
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
