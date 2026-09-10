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

    readonly property real wallpaperX: root.wallpaperItem ? root.wallpaperItem.x : 0
    readonly property real wallpaperY: root.wallpaperItem ? root.wallpaperItem.y : 0
    readonly property real wallpaperW: root.wallpaperItem ? root.wallpaperItem.width : root.screenWidth
    readonly property real wallpaperH: root.wallpaperItem ? root.wallpaperItem.height : root.screenHeight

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
                        onClicked: root.stateRef.createNewGroup("Grupo " + (root.stateRef.objects.length + 1))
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
                        onClicked: root.addMenuOpen = !root.addMenuOpen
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
                                    previewText: "▲",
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

                    ColumnLayout {
                        id: layersListColumn
                        width: parent.width
                        spacing: 8

                        Repeater {
                            model: {
                                var arr = root.stateRef.objects.slice()
                                var filter = root.stateRef.layersFilterScreen ?? "all"
                                if (filter !== "all") {
                                    arr = arr.filter(function(o) {
                                        var ts = o.targetScreen ?? "all"
                                        return ts === "all" || ts === filter
                                    })
                                }
                                return arr.reverse()
                            }

                            delegate: Rectangle {
                                id: layerDelegate
                                required property var modelData
                                required property int index

                                readonly property bool isSelected: root.stateRef.isObjectSelected(modelData.id)
                                readonly property int realIndex: {
                                    for (var i = 0; i < root.stateRef.objects.length; i++) {
                                        if (root.stateRef.objects[i].id === modelData.id) return i
                                    }
                                    return index
                                }
                                readonly property bool isInsideGroup: modelData.groupId !== null && modelData.groupId !== undefined && modelData.groupId !== ""
                                readonly property var parentGroup: {
                                    if (!isInsideGroup) return null
                                    for (var i = 0; i < root.stateRef.objects.length; i++) {
                                        if (root.stateRef.objects[i].id === modelData.groupId) return root.stateRef.objects[i]
                                    }
                                    return null
                                }
                                property bool groupMenuOpen: false
                                property bool isRenaming: false

                                // Relación de Máscaras bidireccional
                                readonly property var maskingObject: {
                                    for (var i = 0; i < root.stateRef.objects.length; i++) {
                                        var o = root.stateRef.objects[i]
                                        if (o.isMask && o.maskTargetId === modelData.id) return o
                                    }
                                    return null
                                }
                                readonly property bool isTargetOfSelectedMask: {
                                    var sel = root.stateRef.selectedObject
                                    return !!(sel && (sel.isMask ?? false) && sel.maskTargetId === modelData.id)
                                }
                                readonly property bool isMaskOfSelectedTarget: {
                                    var sel = root.stateRef.selectedObject
                                    return !!(sel && !(sel.isMask ?? false) && (modelData.isMask ?? false) && modelData.maskTargetId === sel.id)
                                }
                                readonly property bool isLinkedToSelected: isTargetOfSelectedMask || isMaskOfSelectedTarget

                                Layout.fillWidth: true
                                height: 78
                                radius: 12
                                color: isSelected
                                    ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.18)
                                    : (isLinkedToSelected
                                        ? Qt.hsva(Theme.warning.hsvHue, Theme.warning.hsvSaturation, Theme.warning.hsvValue, 0.15)
                                        : (layerHover.hovered
                                            ? Qt.hsva(Theme.surface.hsvHue, Theme.surface.hsvSaturation, Theme.surface.hsvValue + 0.08, 0.45)
                                            : Qt.hsva(Theme.surface.hsvHue, Theme.surface.hsvSaturation, Theme.surface.hsvValue + 0.04, 0.30)))
                                border.color: isSelected
                                    ? Theme.accent
                                    : (isLinkedToSelected
                                        ? Theme.warning
                                        : (isInsideGroup ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.30) : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.10)))
                                border.width: (isSelected || isLinkedToSelected) ? 1.5 : 1

                                HoverHandler { id: layerHover }

                                MouseArea {
                                    anchors.fill: parent
                                    onClicked: mouse => {
                                        root.stateRef.selectObject(modelData.id, (mouse.modifiers & Qt.ShiftModifier))
                                    }
                                }

                                RowLayout {
                                    anchors.fill: parent
                                    anchors.leftMargin: isInsideGroup ? 14 : 10
                                    anchors.rightMargin: 10
                                    anchors.topMargin: 8
                                    anchors.bottomMargin: 8
                                    spacing: 10

                                    // Indicador visual / Icono según tipo
                                    Rectangle {
                                        width: 36; height: 36; radius: 9
                                        Layout.alignment: Qt.AlignVCenter
                                        color: isSelected
                                            ? Theme.accent
                                            : (isLinkedToSelected
                                                ? Qt.hsva(Theme.warning.hsvHue, Theme.warning.hsvSaturation, Theme.warning.hsvValue, 0.20)
                                                : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.08))

                                        Image {
                                            anchors.centerIn: parent
                                            width: 18; height: 18
                                            source: Theme.iconsPath + (modelData.type === "date" ? "calendar.svg" : (modelData.type === "custom_text" ? "edit.svg" : (modelData.type === "shape" ? "crop.svg" : (modelData.type === "group" ? "folder.svg" : "watch.svg"))))
                                            sourceSize: Qt.size(18, 18)
                                            layer.enabled: true
                                            layer.effect: MultiEffect {
                                                colorization: 1.0
                                                colorizationColor: isSelected ? Theme.surface : (isLinkedToSelected ? Theme.warning : Theme.text)
                                            }
                                        }
                                    }

                                    // Columna principal: Fila 1 (Título + Badges) y Fila 2 (Tipo + Botones de Acción)
                                    ColumnLayout {
                                        Layout.fillWidth: true
                                        Layout.alignment: Qt.AlignVCenter
                                        spacing: 4

                                        // ── FILA 1: TÍTULO Y BADGES ──────────────────
                                        RowLayout {
                                            Layout.fillWidth: true
                                            spacing: 6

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
                                                    text: modelData.name || ("Objeto " + (realIndex + 1))
                                                    color: isSelected ? Theme.accent : Theme.text
                                                    font { family: Theme.fontFamily; pixelSize: 12; bold: true }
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

                                                    ContextMenu {
                                                        id: renameContextMenu
                                                    }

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
                                                            Rectangle {
                                                                width: 2
                                                                radius: 1
                                                                color: Theme.accent
                                                            }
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
                                                                    root.stateRef.renameObject(modelData.id, text.trim())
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
                                                        Keys.onEscapePressed: {
                                                            layerDelegate.isRenaming = false
                                                        }
                                                    }
                                                }

                                                MouseArea {
                                                    anchors.fill: parent
                                                    enabled: !layerDelegate.isRenaming
                                                    cursorShape: Qt.PointingHandCursor
                                                    onDoubleClicked: {
                                                        renameInput.text = modelData.name || ("Objeto " + (realIndex + 1))
                                                        layerDelegate.isRenaming = true
                                                        renameInput.forceActiveFocus()
                                                        renameInput.selectAll()
                                                    }
                                                }
                                            }

                                            // Botón de Renombrar (ícono lápiz) visible en hover
                                            Rectangle {
                                                visible: !layerDelegate.isRenaming && layerHover.hovered
                                                width: 18; height: 18; radius: 4
                                                color: editNameHover.hovered
                                                    ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.25)
                                                    : "transparent"
                                                HoverHandler { id: editNameHover }
                                                Image {
                                                    anchors.centerIn: parent
                                                    width: 12; height: 12
                                                    source: Theme.iconsPath + "edit.svg"
                                                    sourceSize: Qt.size(12, 12)
                                                    layer.enabled: true
                                                    layer.effect: MultiEffect {
                                                        colorization: 1.0
                                                        colorizationColor: editNameHover.hovered ? Theme.accent : Theme.muted
                                                    }
                                                }
                                                MouseArea {
                                                    anchors.fill: parent
                                                    cursorShape: Qt.PointingHandCursor
                                                    onClicked: {
                                                        renameInput.text = modelData.name || ("Objeto " + (realIndex + 1))
                                                        layerDelegate.isRenaming = true
                                                        renameInput.forceActiveFocus()
                                                        renameInput.selectAll()
                                                    }
                                                }
                                            }

                                            // Badge si ES MÁSCARA
                                            Rectangle {
                                                visible: modelData.isMask ?? false
                                                height: 16
                                                implicitWidth: maskTagTxt.implicitWidth + 10
                                                radius: 4
                                                color: Qt.hsva(Theme.warning.hsvHue, Theme.warning.hsvSaturation, Theme.warning.hsvValue, 0.25)
                                                border.color: Theme.warning
                                                border.width: 1
                                                Text {
                                                    id: maskTagTxt
                                                    anchors.centerIn: parent
                                                    text: {
                                                        var target = root.stateRef.getObjectById(modelData.maskTargetId)
                                                        var targetName = target ? (target.name || (target.type === "clock" ? "Reloj" : "Forma")) : "Sin objetivo"
                                                        return "🎭 Máscara ➔ " + targetName
                                                    }
                                                    color: Theme.warning
                                                    font { family: Theme.fontFamily; pixelSize: 9; bold: true }
                                                }
                                            }

                                            // Badge si ES OBJETIVO DE UNA MÁSCARA
                                            Rectangle {
                                                visible: !modelData.isMask && maskingObject !== null
                                                height: 16
                                                implicitWidth: targetTagTxt.implicitWidth + 10
                                                radius: 4
                                                color: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.25)
                                                border.color: Theme.accent
                                                border.width: 1
                                                Text {
                                                    id: targetTagTxt
                                                    anchors.centerIn: parent
                                                    text: "🎯 Recorta: " + (maskingObject ? (maskingObject.name || "Máscara") : "")
                                                    color: Theme.accent
                                                    font { family: Theme.fontFamily; pixelSize: 9; bold: true }
                                                }
                                            }

                                            // Badge Grupo Máscara
                                            Rectangle {
                                                visible: modelData.type === "group" && modelData.isMaskGroup
                                                height: 16
                                                implicitWidth: grpMaskTxt.implicitWidth + 10
                                                radius: 4
                                                color: Qt.hsva(Theme.warning.hsvHue, Theme.warning.hsvSaturation, Theme.warning.hsvValue, 0.25)
                                                border.color: Theme.warning
                                                border.width: 1
                                                Text {
                                                    id: grpMaskTxt
                                                    anchors.centerIn: parent
                                                    text: "🎭 Grupo Máscara"
                                                    color: Theme.warning
                                                    font { family: Theme.fontFamily; pixelSize: 9; bold: true }
                                                }
                                            }

                                            // Badge Pantalla Asignada
                                            Rectangle {
                                                visible: (modelData.targetScreen ?? "all") !== "all"
                                                height: 16
                                                implicitWidth: scrTagTxt.implicitWidth + 8
                                                radius: 4
                                                color: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.18)
                                                border.color: Theme.accent
                                                border.width: 1
                                                Text {
                                                    id: scrTagTxt
                                                    anchors.centerIn: parent
                                                    text: "🖥️ " + (modelData.targetScreen === "primary" ? "Principal" : modelData.targetScreen)
                                                    color: Theme.accent
                                                    font { family: Theme.fontFamily; pixelSize: 9; bold: true }
                                                }
                                            }

                                            // Badge Modo Enfoque
                                            Rectangle {
                                                visible: (modelData.focusMode ?? "always") !== "always"
                                                height: 16
                                                implicitWidth: focTagTxt.implicitWidth + 8
                                                radius: 4
                                                color: modelData.focusMode === "focused_only"
                                                    ? Qt.rgba(0.1, 0.7, 0.4, 0.25)
                                                    : Qt.rgba(0.6, 0.3, 0.9, 0.25)
                                                border.color: modelData.focusMode === "focused_only"
                                                    ? Qt.rgba(0.1, 0.8, 0.4, 0.8)
                                                    : Qt.rgba(0.7, 0.4, 0.9, 0.8)
                                                border.width: 1
                                                Text {
                                                    id: focTagTxt
                                                    anchors.centerIn: parent
                                                    text: modelData.focusMode === "focused_only" ? "🎯 Con Foco" : "🌙 Ambiente"
                                                    color: modelData.focusMode === "focused_only" ? "#4ade80" : "#c084fc"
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
                                                    text: "z:" + (modelData.zIndex ?? (realIndex + 1))
                                                    color: Theme.muted
                                                    font { family: Theme.fontFamily; pixelSize: 9; bold: true }
                                                }
                                            }
                                        }

                                        // ── FILA 2: SUBTÍTULO Y BOTONES DE ACCIÓN ──────
                                        RowLayout {
                                            Layout.fillWidth: true
                                            spacing: 4

                                            // Tipo / Detalle
                                            Text {
                                                Layout.fillWidth: true
                                                text: modelData.type === "date"
                                                    ? "Widget Fecha"
                                                    : (modelData.type === "custom_text"
                                                        ? "Texto Fijo"
                                                        : (modelData.type === "shape"
                                                            ? (modelData.shapeType === "circle" ? "Círculo" : (modelData.shapeType === "triangle" ? "Triángulo" : "Rectángulo"))
                                                            : (modelData.type === "group"
                                                                ? "Grupo de Capas"
                                                                : (modelData.timeFormat === 1 ? "24h + Seg" : (modelData.timeFormat === 2 ? "12h AM/PM" : "24h Estándar")))))
                                                color: Theme.muted
                                                font { family: Theme.fontFamily; pixelSize: 10 }
                                                elide: Text.ElideRight
                                            }

                                            // Chip de Grupo (si pertenece a uno)
                                            Rectangle {
                                                visible: isInsideGroup
                                                height: 16
                                                implicitWidth: grpTagTxt.implicitWidth + 8
                                                radius: 4
                                                color: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.15)
                                                border.color: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.30)
                                                border.width: 1

                                                Text {
                                                    id: grpTagTxt
                                                    anchors.centerIn: parent
                                                    text: "📁 " + (parentGroup ? parentGroup.name : "En grupo")
                                                    color: Theme.accent
                                                    font { family: Theme.fontFamily; pixelSize: 9; bold: true }
                                                }
                                            }

                                            // Barra de Acciones (24x24 px, 14x14 iconos, spacing 3)
                                            RowLayout {
                                                Layout.alignment: Qt.AlignRight | Qt.AlignVCenter
                                                spacing: 3

                                                // Componente de Botón de Capa con Tooltip
                                                component LayerActionBtn: Rectangle {
                                                    id: labRoot
                                                    property string iconSource: ""
                                                    property real iconRotation: 0
                                                    property color iconColor: Theme.text
                                                    property string tooltipText: ""
                                                    property bool activeBadge: false
                                                    signal actionTriggered()

                                                    width: 24; height: 24; radius: 6
                                                    color: labHover.hovered
                                                        ? Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.18)
                                                        : (activeBadge ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.25) : "transparent")
                                                    border.color: activeBadge ? Theme.accent : "transparent"
                                                    border.width: activeBadge ? 1 : 0

                                                    HoverHandler {
                                                        id: labHover
                                                        onHoveredChanged: {
                                                            if (hovered && labRoot.tooltipText !== "") {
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
                                                        width: 14; height: 14
                                                        rotation: labRoot.iconRotation
                                                        source: labRoot.iconSource
                                                        sourceSize: Qt.size(14, 14)
                                                        layer.enabled: true
                                                        layer.effect: MultiEffect { colorization: 1.0; colorizationColor: labRoot.iconColor }
                                                    }

                                                    MouseArea {
                                                        anchors.fill: parent
                                                        cursorShape: Qt.PointingHandCursor
                                                        onClicked: labRoot.actionTriggered()
                                                    }
                                                }

                                                // 1. Subir Capa
                                                LayerActionBtn {
                                                    iconSource: Theme.iconsPath + "chevron-down.svg"
                                                    iconRotation: 180
                                                    tooltipText: "Subir capa (Z+)"
                                                    onActionTriggered: root.stateRef.moveLayerUp(modelData.id)
                                                }

                                                // 2. Bajar Capa
                                                LayerActionBtn {
                                                    iconSource: Theme.iconsPath + "chevron-down.svg"
                                                    tooltipText: "Bajar capa (Z-)"
                                                    onActionTriggered: root.stateRef.moveLayerDown(modelData.id)
                                                }

                                                // 3. Asignar / Mover a Grupo
                                                LayerActionBtn {
                                                    visible: modelData.type !== "group"
                                                    iconSource: Theme.iconsPath + "folder.svg"
                                                    iconColor: isInsideGroup ? Theme.accent : Theme.text
                                                    tooltipText: isInsideGroup ? "Cambiar / Quitar grupo" : "Mover a grupo"
                                                    onActionTriggered: layerDelegate.groupMenuOpen = !layerDelegate.groupMenuOpen
                                                }

                                                // 4. Duplicar Capa
                                                LayerActionBtn {
                                                    visible: modelData.type !== "group"
                                                    iconSource: Theme.iconsPath + "content-copy.svg"
                                                    tooltipText: "Duplicar capa"
                                                    onActionTriggered: root.stateRef.duplicateObject(modelData.id)
                                                }

                                                // 5. Máscara del Elemento Inferior
                                                LayerActionBtn {
                                                    visible: modelData.type !== "group"
                                                    iconSource: Theme.iconsPath + "adjust.svg"
                                                    iconColor: modelData.isMask ? Theme.warning : Theme.text
                                                    activeBadge: modelData.isMask ?? false
                                                    tooltipText: modelData.isMask ? "Desactivar máscara" : "Hacer máscara de la capa inferior"
                                                    onActionTriggered: root.stateRef.toggleMaskBelow(modelData.id)
                                                }

                                                // 6. Visibilidad
                                                LayerActionBtn {
                                                    iconSource: Theme.iconsPath + ((modelData.visible !== false) ? "visibility.svg" : "visibility-off.svg")
                                                    iconColor: (modelData.visible !== false) ? Theme.text : Theme.muted
                                                    tooltipText: (modelData.visible !== false) ? "Ocultar capa" : "Mostrar capa"
                                                    onActionTriggered: root.stateRef.toggleObjectVisibility(modelData.id)
                                                }

                                                // 7. Bloqueo
                                                LayerActionBtn {
                                                    iconSource: Theme.iconsPath + "lock.svg"
                                                    iconColor: modelData.locked ? Theme.warning : Theme.text
                                                    activeBadge: modelData.locked ?? false
                                                    tooltipText: modelData.locked ? "Desbloquear capa" : "Bloquear posición"
                                                    onActionTriggered: root.stateRef.toggleObjectLock(modelData.id)
                                                }

                                                // 8. Eliminar
                                                LayerActionBtn {
                                                    iconSource: Theme.iconsPath + "delete.svg"
                                                    iconColor: Theme.danger
                                                    tooltipText: "Eliminar capa"
                                                    onActionTriggered: root.stateRef.removeObject(modelData.id)
                                                }
                                            }
                                        }
                                    }
                                }

                                // Menú Desplegable Flotante para Asignación de Grupos
                                Rectangle {
                                    visible: layerDelegate.groupMenuOpen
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
                                                    root.stateRef.selectObject(modelData.id, false)
                                                    root.stateRef.groupSelectedObjects()
                                                    layerDelegate.groupMenuOpen = false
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
                                                    color: layerDelegate.modelData.groupId === modelData.id ? Theme.accent : Theme.text
                                                    font { family: Theme.fontFamily; pixelSize: 10; bold: layerDelegate.modelData.groupId === modelData.id }
                                                }
                                                MouseArea {
                                                    anchors.fill: parent
                                                    cursorShape: Qt.PointingHandCursor
                                                    onClicked: {
                                                        root.stateRef.moveObjectToGroup(layerDelegate.modelData.id, modelData.id)
                                                        layerDelegate.groupMenuOpen = false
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
                                                    root.stateRef.removeFromGroup(modelData.id)
                                                    layerDelegate.groupMenuOpen = false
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
        visible: root.activeTooltipVisible && root.activeTooltipText !== ""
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
