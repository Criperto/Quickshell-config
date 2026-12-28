import "."
import QtQuick
import QtQuick.Controls
import QtQuick.Effects
import QtQuick.Layouts
import Quickshell
import CripertoShell 1.0

// BarManager.qml — Vista integral de la Barra en ConfigApp:
//   Tab 0: Apariencia (SchemaForm reutilizado)
//   Tab 1: Constructor interactivo de widgets (3 zonas + BarWidgetInspector + piscina)
//   Tab 2: Botones propios (BarCustomButtonModal + blur de fondo)
//   Tab 3: Monitores (monitorMode, enabledMonitors y overrides; presets ocultos para futura store)
Item {
    id: root

    property int activeTab: 0

    readonly property bool _anyModalShowing: barCustomBtnModal.isShowing
    readonly property bool _anyModalActive: barCustomBtnModal.modalActive
    property real _bgBlurAmount: _anyModalShowing ? 1.0 : 0.0

    // Estado de arrastre vertical en Distribución en vivo (intra-zona y entre zonas)
    property bool _inspectorDragging: false
    property string _dragWidgetZone: ""
    property int _dragWidgetIndex: -1
    property string _dragWidgetId: ""
    property string _dragTargetZone: ""
    property int _dragTargetIndex: -1
    property real _dragYOffset: 0
    property var _zoneListRefs: ({})
    readonly property bool _isDraggingWidget: _dragWidgetIndex !== -1 && _dragWidgetZone !== ""
    readonly property int _widgetRowHeight: 36
    readonly property int _widgetRowSpacing: 4
    readonly property int _widgetRowStep: _widgetRowHeight + _widgetRowSpacing

    function _registerZoneList(zoneKey, item) {
        var map = Object.assign({}, root._zoneListRefs)
        if (item) map[zoneKey] = item
        else delete map[zoneKey]
        root._zoneListRefs = map
    }

    function _clearWidgetDrag() {
        root._dragWidgetZone = ""
        root._dragWidgetIndex = -1
        root._dragWidgetId = ""
        root._dragTargetZone = ""
        root._dragTargetIndex = -1
        root._dragYOffset = 0
    }

    function _resolveDropTarget(pointerInItem, srcItem) {
        if (!srcItem) return
        var zones = ["left", "center", "right"]
        var bestZone = root._dragWidgetZone
        var bestDist = Infinity
        var bestLocalY = 0
        for (var i = 0; i < zones.length; i++) {
            var zk = zones[i]
            var zItem = root._zoneListRefs[zk]
            if (!zItem) continue
            var pt = srcItem.mapToItem(zItem, pointerInItem.x, pointerInItem.y)
            var h = Math.max(root._widgetRowHeight, zItem.height)
            var dist = 0
            if (pt.y < 0) dist = -pt.y
            else if (pt.y > h) dist = pt.y - h
            if (dist < bestDist) {
                bestDist = dist
                bestZone = zk
                bestLocalY = pt.y
            }
        }
        var dstItems = root.zoneItems(bestZone)
        var rawIdx
        if (bestZone === root._dragWidgetZone) {
            rawIdx = Math.floor(bestLocalY / root._widgetRowStep)
            rawIdx = Math.max(0, Math.min(Math.max(0, dstItems.length - 1), rawIdx))
        } else {
            rawIdx = Math.round(bestLocalY / root._widgetRowStep)
            rawIdx = Math.max(0, Math.min(dstItems.length, rawIdx))
        }
        if (root._dragTargetZone !== bestZone) root._dragTargetZone = bestZone
        if (root._dragTargetIndex !== rawIdx) root._dragTargetIndex = rawIdx
    }

    Behavior on _bgBlurAmount {
        enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
        NumberAnimation { duration: 240; easing.type: Easing.OutCubic }
    }

    function resolveIconUrl(iconName) {
        var raw = iconName ? String(iconName).trim() : ""
        if (!raw) return Theme.iconsPath + "apps.svg"
        if (raw.indexOf("image://") === 0) return raw
        if (raw.indexOf("file://") === 0) {
            var resolvedFile = ConfigIO.resolvePath(raw.slice(7))
            return resolvedFile ? ("file://" + resolvedFile) : raw
        }
        if (raw.indexOf("/") === 0 || raw.indexOf("~/") === 0 || raw.indexOf("$") === 0) {
            var resolved = ConfigIO.resolvePath(raw)
            if (resolved.indexOf("file://") === 0) return resolved
            return resolved ? ("file://" + resolved) : (Theme.iconsPath + "apps.svg")
        }
        return Theme.iconsPath + raw
    }

    function widgetMeta(type) {
        return (typeof BarWidgetRegistry !== "undefined" && BarWidgetRegistry)
            ? BarWidgetRegistry.get(type)
            : null
    }

    function widgetTitle(type) {
        var meta = widgetMeta(type)
        if (!meta) return String(type || "")
        return I18n.t(meta.titleKey, meta.titleFallback)
    }

    function widgetIconUrl(item) {
        if (!item) return Theme.iconsPath + "apps.svg"
        if (item.type === "custom_btn") {
            var cfg = BarStyleConfig.getWidgetConfig(item.id, item.type)
            var btn = (cfg && cfg.buttonId && BarStyleConfig._customButtonByIdMap)
                ? BarStyleConfig._customButtonByIdMap[cfg.buttonId]
                : null
            if (btn && btn.icon) return resolveIconUrl(btn.icon)
        }
        var meta = widgetMeta(item.type)
        return resolveIconUrl(meta ? meta.icon : "apps.svg")
    }

    function zoneItems(zoneKey) {
        var layout = BarStyleConfig.barLayout
        if (!layout || !Array.isArray(layout[zoneKey])) return []
        return layout[zoneKey]
    }

    function selectedWidgetEntry() {
        var selId = BarStyleConfig.selectedEditWidgetId
        var layout = BarStyleConfig.barLayout
        if (!selId || !layout) return null
        var zones = ["left", "center", "right"]
        for (var z = 0; z < zones.length; z++) {
            var arr = layout[zones[z]]
            if (!Array.isArray(arr)) continue
            for (var i = 0; i < arr.length; i++) {
                var item = arr[i]
                if (item && item.id === selId) return item
            }
        }
        return null
    }

    function addWidgetAndSelect(zoneKey, type) {
        var newId = BarStyleConfig.addWidget(zoneKey, type)
        if (newId) {
            BarStyleConfig.selectedEditWidgetId = newId
        }
        return newId
    }

    function nextZoneKey(zoneKey) {
        if (zoneKey === "left") return "center"
        if (zoneKey === "center") return "right"
        return "left"
    }

    function isMonitorEnabled(screenName) {
        var list = BarStyleConfig.enabledMonitors
        return Array.isArray(list) && list.indexOf(screenName) !== -1
    }

    function toggleMonitorEnabled(screenName) {
        if (!screenName) return
        var list = Array.isArray(BarStyleConfig.enabledMonitors) ? BarStyleConfig.enabledMonitors.slice() : []
        var idx = list.indexOf(screenName)
        if (idx !== -1) list.splice(idx, 1)
        else list.push(screenName)
        BarStyleConfig.enabledMonitors = list
    }

    function screenOverride(screenName) {
        var ovs = BarStyleConfig.monitorOverrides
        return (screenName && ovs && ovs[screenName]) ? ovs[screenName] : ({})
    }

    function hasScreenOverride(screenName) {
        var ov = screenOverride(screenName)
        return Object.keys(ov).length > 0
    }

    ColumnLayout {
        id: mainCol
        anchors.fill: parent
        spacing: 12
        enabled: !root._anyModalActive
        opacity: 1.0 - (0.55 * root._bgBlurAmount)
        layer.enabled: root._bgBlurAmount > 0.005 && HyprlandConfig.blurEnabled && !GamemodeService.gamemodeActive

        layer.effect: MultiEffect {
            autoPaddingEnabled: false
            blurEnabled: HyprlandConfig.blurEnabled && !GamemodeService.gamemodeActive
            blur: 0.78 * root._bgBlurAmount
            blurMax: HyprlandConfig.quickshellBlurMax
        }

        // Cabecera unificada
        ColumnLayout {
            Layout.fillWidth: true
            Layout.leftMargin: 10
            Layout.rightMargin: 10
            Layout.topMargin: 2
            spacing: 4

            Text {
                text: I18n.t("config.modules.bar", "Bar")
                color: Theme.text
                font { pixelSize: Theme.fontSizeDisplay; bold: true; family: Theme.fontFamilyDisplay }
            }

            Text {
                text: I18n.t("config.bar.manager_subtitle", "Apariencia, constructor de widgets, botones propios y monitores")
                color: Theme.muted
                font { pixelSize: Theme.fontSizeBodySecondary; family: Theme.fontFamily }
                Layout.fillWidth: true
                elide: Text.ElideRight
            }
        }

        // 4 Pestañas
        RowLayout {
            Layout.fillWidth: true
            Layout.leftMargin: 10
            Layout.rightMargin: 10
            spacing: 8

            SettingsTabPill {
                Layout.fillWidth: true
                label: I18n.t("config.bar.tab_appearance", "Apariencia")
                active: root.activeTab === 0
                onClicked: root.activeTab = 0
            }
            SettingsTabPill {
                Layout.fillWidth: true
                label: I18n.t("config.bar.tab_builder", "Constructor")
                active: root.activeTab === 1
                onClicked: root.activeTab = 1
            }
            SettingsTabPill {
                Layout.fillWidth: true
                label: I18n.t("config.bar.tab_custom", "Botones propios")
                active: root.activeTab === 2
                onClicked: root.activeTab = 2
            }
            SettingsTabPill {
                Layout.fillWidth: true
                label: I18n.t("config.bar.tab_monitors", "Monitores")
                active: root.activeTab === 3
                onClicked: root.activeTab = 3
            }
        }

        // Contenido por pestaña
        Item {
            Layout.fillWidth: true
            Layout.fillHeight: true

            // ── TAB 0: Apariencia (SchemaForm nativo) ──
            SchemaForm {
                anchors.fill: parent
                visible: root.activeTab === 0
                moduleId: "bar"
                showHeader: false
                showFooterButtons: true
            }

            // ── TAB 1: Constructor interactivo ──
            Loader {
                anchors.fill: parent
                active: root.activeTab === 1
                visible: active
                sourceComponent: Flickable {
                    id: builderFlick
                    anchors.fill: parent
                    contentWidth: width
                    contentHeight: builderCol.implicitHeight + 24
                    clip: true
                    interactive: !root._isDraggingWidget && !root._inspectorDragging
                    boundsBehavior: Flickable.StopAtBounds
                    ScrollBar.vertical: CustomScrollBar { id: builderVbar }

                    ColumnLayout {
                        id: builderCol
                        x: 10
                        width: builderFlick.width - 20 - builderVbar.reservedSpace
                        spacing: 14

                        // Barra de acciones superior
                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 10

                            SettingsActionButton {
                                iconSource: Theme.iconsPath + "edit.svg"
                                text: BarStyleConfig.editMode
                                    ? I18n.t("config.bar.edit_mode_on", "Modo edición en vivo: Activo")
                                    : I18n.t("config.bar.edit_mode_off", "Modo edición en vivo")
                                btnColor: BarStyleConfig.editMode ? Theme.success : Theme.accent
                                indicatorVisible: BarStyleConfig.editMode
                                implicitHeight: 32
                                fontSize: Theme.fontSizeBody
                                onClicked: BarStyleConfig.editMode = !BarStyleConfig.editMode
                            }

                            Item { Layout.fillWidth: true }

                            SettingsActionButton {
                                iconSource: Theme.iconsPath + "refresh.svg"
                                text: I18n.t("config.bar.reset_layout", "Restaurar layout")
                                btnColor: Theme.danger
                                implicitHeight: 32
                                fontSize: Theme.fontSizeBody
                                onClicked: BarStyleConfig.resetLayout()
                            }
                        }

                        // Vista previa interactiva de las 3 zonas (sin subfondos anidados)
                        ColumnLayout {
                            id: previewCol
                            Layout.fillWidth: true
                            spacing: 10

                            Text {
                                text: I18n.t("config.bar.preview_title", "Vista previa de zonas (clic para inspeccionar)")
                                color: Theme.muted
                                font {
                                    family: Theme.fontFamily
                                    pixelSize: Theme.fontSizeBodySecondary
                                    capitalization: Font.AllUppercase
                                    letterSpacing: 0.8
                                }
                            }

                            RowLayout {
                                Layout.fillWidth: true
                                spacing: 6

                                Image {
                                    Layout.alignment: Qt.AlignVCenter
                                    width: 13
                                    height: 13
                                    source: Theme.iconsPath + "adjust.svg"
                                    sourceSize: Qt.size(13, 13)
                                    fillMode: Image.PreserveAspectFit
                                    layer.enabled: root.visible
                                    layer.effect: MultiEffect {
                                        colorization: 1.0
                                        colorizationColor: Theme.accent
                                    }
                                }

                                Text {
                                    Layout.fillWidth: true
                                    text: I18n.t("config.bar.click_to_configure_hint", "Haz clic en un widget para ajustar sus opciones individuales en el inspector de abajo.")
                                    color: Theme.muted
                                    font { family: Theme.fontFamily; pixelSize: Theme.fontSizeSmall }
                                    wrapMode: Text.WordWrap
                                }
                            }

                            Repeater {
                                model: [
                                    { key: "left", title: I18n.t("config.bar.zone_left", "Izquierda") },
                                    { key: "center", title: I18n.t("config.bar.zone_center", "Centro") },
                                    { key: "right", title: I18n.t("config.bar.zone_right", "Derecha") }
                                ]

                                delegate: ColumnLayout {
                                    id: zoneBlock
                                    required property var modelData
                                    readonly property string zoneKey: modelData.key
                                    readonly property var items: root.zoneItems(zoneKey)

                                    Layout.fillWidth: true
                                    spacing: 6
                                    z: root._dragWidgetZone === zoneBlock.zoneKey ? 100 : 1

                                    RowLayout {
                                        Layout.fillWidth: true
                                        spacing: 8

                                        Text {
                                            text: zoneBlock.modelData.title
                                            color: Theme.text
                                            font { family: Theme.fontFamily; pixelSize: Theme.fontSizeBodySecondary; bold: true }
                                        }

                                        Text {
                                            text: "(" + zoneBlock.items.length + ")"
                                            color: Theme.muted
                                            font { family: Theme.fontFamily; pixelSize: Theme.fontSizeSmall }
                                        }
                                    }

                                    Rectangle {
                                        id: zoneCard
                                        readonly property bool isCrossDropTarget: root._isDraggingWidget
                                            && root._dragTargetZone === zoneBlock.zoneKey
                                            && root._dragWidgetZone !== zoneBlock.zoneKey
                                        Layout.fillWidth: true
                                        implicitHeight: Math.max(48, zoneList.implicitHeight + 12)
                                        radius: 10
                                        z: root._dragWidgetZone === zoneBlock.zoneKey ? 10 : 1
                                        color: isCrossDropTarget
                                            ? Theme.tint(Theme.accent, 0.06)
                                            : "transparent"
                                        border.width: 1
                                        border.color: isCrossDropTarget
                                            ? Theme.accent
                                            : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.08)

                                        Text {
                                            anchors.centerIn: parent
                                            visible: zoneBlock.items.length === 0
                                            text: I18n.t("config.bar.zone_empty", "Zona vacía")
                                            color: Theme.muted
                                            font { family: Theme.fontFamily; pixelSize: Theme.fontSizeSmall }
                                        }

                                        // Línea guía de inserción al arrastrar desde otra zona
                                        Rectangle {
                                            visible: zoneCard.isCrossDropTarget
                                            z: 50
                                            x: 8
                                            width: parent.width - 16
                                            y: Math.max(4, Math.min(parent.height - 6,
                                                6 + (root._dragTargetIndex * root._widgetRowStep) - (root._widgetRowSpacing / 2) - 1))
                                            height: 2
                                            radius: 1
                                            color: Theme.accent
                                        }

                                        ColumnLayout {
                                            id: zoneList
                                            anchors { top: parent.top; left: parent.left; right: parent.right; margins: 6 }
                                            spacing: root._widgetRowSpacing

                                            Component.onCompleted: root._registerZoneList(zoneBlock.zoneKey, zoneList)
                                            Component.onDestruction: root._registerZoneList(zoneBlock.zoneKey, null)

                                            Repeater {
                                                model: zoneBlock.items

                                                delegate: Rectangle {
                                                    id: widgetPill
                                                    required property var modelData
                                                    required property int index
                                                    readonly property bool isSelected: BarStyleConfig.selectedEditWidgetId === modelData.id
                                                    readonly property bool isDragging: root._isDraggingWidget
                                                        && root._dragWidgetZone === zoneBlock.zoneKey
                                                        && root._dragWidgetIndex === widgetPill.index
                                                    readonly property var widgetMeta: (modelData && modelData.type) ? BarWidgetRegistry.get(modelData.type) : null
                                                    readonly property bool isConfigurable: Boolean(widgetPill.widgetMeta && widgetPill.widgetMeta.configSchema && widgetPill.widgetMeta.configSchema.length > 0)

                                                    Layout.fillWidth: true
                                                    Layout.preferredHeight: root._widgetRowHeight
                                                    height: root._widgetRowHeight
                                                    radius: 9
                                                    z: isDragging ? 100 : 1
                                                    opacity: isDragging ? 0.90 : 1.0
                                                    color: isSelected
                                                        ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.22)
                                                        : (isDragging ? Theme.tint(Theme.accent, 0.14) : "transparent")
                                                    border.width: 1
                                                    border.color: (isSelected || isDragging)
                                                        ? Theme.accent
                                                        : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.12)

                                                    Component.onDestruction: {
                                                        if (root._dragWidgetZone === zoneBlock.zoneKey && root._dragWidgetIndex === widgetPill.index) {
                                                            root._clearWidgetDrag()
                                                        }
                                                    }

                                                    MouseArea {
                                                        id: pillMa
                                                        anchors.fill: parent
                                                        hoverEnabled: false
                                                        cursorShape: Qt.PointingHandCursor
                                                        onClicked: BarStyleConfig.selectedEditWidgetId = widgetPill.modelData.id
                                                    }

                                                    RowLayout {
                                                        anchors {
                                                            fill: parent
                                                            leftMargin: 8
                                                            rightMargin: 10
                                                        }
                                                        spacing: 8

                                                        // Asa de arrastre con drag-indicator.svg
                                                        Item {
                                                            Layout.preferredWidth: 24
                                                            Layout.fillHeight: true

                                                            Image {
                                                                anchors.centerIn: parent
                                                                width: 16
                                                                height: 16
                                                                source: Theme.iconsPath + "drag-indicator.svg"
                                                                sourceSize: Qt.size(16, 16)
                                                                fillMode: Image.PreserveAspectFit
                                                                layer.enabled: root.visible
                                                                layer.effect: MultiEffect {
                                                                    colorization: 1.0
                                                                    colorizationColor: (dragMa.pressed || widgetPill.isDragging) ? Theme.accent : Theme.muted
                                                                }
                                                            }

                                                            MouseArea {
                                                                id: dragMa
                                                                property real pressYInCol: 0
                                                                anchors.fill: parent
                                                                preventStealing: true
                                                                hoverEnabled: false
                                                                cursorShape: Qt.SizeAllCursor
                                                                onPressed: (mouse) => {
                                                                    pressYInCol = mapToItem(builderCol, mouse.x, mouse.y).y
                                                                    root._dragWidgetZone = zoneBlock.zoneKey
                                                                    root._dragWidgetIndex = widgetPill.index
                                                                    root._dragWidgetId = widgetPill.modelData.id
                                                                    root._dragTargetZone = zoneBlock.zoneKey
                                                                    root._dragTargetIndex = widgetPill.index
                                                                    root._dragYOffset = 0
                                                                }
                                                                onPositionChanged: (mouse) => {
                                                                    if (root._dragWidgetZone === zoneBlock.zoneKey && root._dragWidgetIndex === widgetPill.index) {
                                                                        var curY = mapToItem(builderCol, mouse.x, mouse.y).y
                                                                        root._dragYOffset = curY - pressYInCol
                                                                        root._resolveDropTarget({ x: mouse.x, y: mouse.y }, dragMa)
                                                                    }
                                                                }
                                                                onReleased: {
                                                                    if (root._dragWidgetZone === zoneBlock.zoneKey && root._dragWidgetIndex === widgetPill.index) {
                                                                        var srcZone = root._dragWidgetZone
                                                                        var srcIdx = root._dragWidgetIndex
                                                                        var dstZone = root._dragTargetZone || srcZone
                                                                        var dstIdx = root._dragTargetIndex
                                                                        root._clearWidgetDrag()
                                                                        if (dstZone !== srcZone || dstIdx !== srcIdx) {
                                                                            BarStyleConfig.moveWidget(srcZone, srcIdx, dstZone, dstIdx)
                                                                        }
                                                                    }
                                                                }
                                                                onCanceled: {
                                                                    if (root._dragWidgetZone === zoneBlock.zoneKey && root._dragWidgetIndex === widgetPill.index) {
                                                                        root._clearWidgetDrag()
                                                                    }
                                                                }
                                                            }
                                                        }

                                                        Image {
                                                            Layout.alignment: Qt.AlignVCenter
                                                            width: 15
                                                            height: 15
                                                            source: root.widgetIconUrl(widgetPill.modelData)
                                                            sourceSize: Qt.size(15, 15)
                                                            fillMode: Image.PreserveAspectFit
                                                            layer.enabled: root.visible
                                                            layer.effect: MultiEffect {
                                                                colorization: 1.0
                                                                colorizationColor: widgetPill.isSelected ? Theme.accent : Theme.text
                                                            }
                                                        }

                                                        Text {
                                                            Layout.fillWidth: true
                                                            text: root.widgetTitle(widgetPill.modelData.type)
                                                            color: Theme.text
                                                            font { family: Theme.fontFamily; pixelSize: Theme.fontSizeBody; bold: widgetPill.isSelected }
                                                            elide: Text.ElideRight
                                                        }

                                                        Image {
                                                            visible: widgetPill.isConfigurable
                                                            Layout.alignment: Qt.AlignVCenter
                                                            width: 13
                                                            height: 13
                                                            source: Theme.iconsPath + "adjust.svg"
                                                            sourceSize: Qt.size(13, 13)
                                                            fillMode: Image.PreserveAspectFit
                                                            opacity: widgetPill.isSelected ? 1.0 : 0.72
                                                            layer.enabled: widgetPill.isConfigurable
                                                            layer.effect: MultiEffect {
                                                                colorization: 1.0
                                                                colorizationColor: widgetPill.isSelected ? Theme.accent : Theme.muted
                                                            }
                                                        }

                                                        // Mover a otra zona (⇄)
                                                        Rectangle {
                                                            Layout.preferredWidth: 22
                                                            Layout.preferredHeight: 22
                                                            radius: 6
                                                            color: "transparent"
                                                            Text {
                                                                anchors.centerIn: parent
                                                                text: "⇄"
                                                                color: Theme.accent
                                                                font { family: Theme.fontFamily; pixelSize: Theme.fontSizeSmall; bold: true }
                                                            }
                                                            MouseArea {
                                                                id: zoneMoveMa
                                                                anchors.fill: parent
                                                                hoverEnabled: false
                                                                cursorShape: Qt.PointingHandCursor
                                                                onClicked: {
                                                                    var targetZone = root.nextZoneKey(zoneBlock.zoneKey)
                                                                    var targetLen = root.zoneItems(targetZone).length
                                                                    BarStyleConfig.moveWidget(zoneBlock.zoneKey, widgetPill.index, targetZone, targetLen)
                                                                }
                                                            }
                                                        }

                                                        // Quitar (×)
                                                        Rectangle {
                                                            Layout.preferredWidth: 22
                                                            Layout.preferredHeight: 22
                                                            radius: 6
                                                            color: "transparent"
                                                            Text {
                                                                anchors.centerIn: parent
                                                                text: "×"
                                                                color: Theme.danger
                                                                font { family: Theme.fontFamily; pixelSize: Theme.fontSizeBodySecondary; bold: true }
                                                            }
                                                            MouseArea {
                                                                id: delMa
                                                                anchors.fill: parent
                                                                hoverEnabled: false
                                                                cursorShape: Qt.PointingHandCursor
                                                                onClicked: BarStyleConfig.removeWidget(zoneBlock.zoneKey, widgetPill.index)
                                                            }
                                                        }
                                                    }

                                                    transform: Translate {
                                                        y: {
                                                            if (!root._isDraggingWidget) return 0
                                                            if (widgetPill.isDragging) return root._dragYOffset
                                                            if (root._dragWidgetZone !== zoneBlock.zoneKey || root._dragTargetZone !== zoneBlock.zoneKey) return 0
                                                            var src = root._dragWidgetIndex
                                                            var dst = root._dragTargetIndex
                                                            if (dst > src && widgetPill.index > src && widgetPill.index <= dst) return -root._widgetRowStep
                                                            if (dst < src && widgetPill.index < src && widgetPill.index >= dst) return root._widgetRowStep
                                                            return 0
                                                        }
                                                        Behavior on y {
                                                            enabled: root._isDraggingWidget && !widgetPill.isDragging && Theme.animationsEnabled && !GamemodeService.gamemodeActive
                                                            NumberAnimation { duration: 150; easing.type: Easing.OutQuad }
                                                        }
                                                    }
                                                }
                                            }
                                        }
                                    }
                                }
                            }
                        }

                        // Inspector de instancia seleccionada
                        ColumnLayout {
                            id: inspectorSection
                            readonly property var sel: root.selectedWidgetEntry()
                            Layout.fillWidth: true
                            spacing: 8
                            visible: widgetInspector.widgetId !== "" && widgetInspector.widgetType !== "" && widgetInspector.meta !== null

                            SettingsHeader {
                                Layout.fillWidth: true
                                topSpacing: 4
                                bottomSpacing: 2
                                title: I18n.t("bar.edit.configure", "Configurar widget")
                            }

                            BarWidgetInspector {
                                id: widgetInspector
                                Layout.fillWidth: true
                                widgetId: inspectorSection.sel ? String(inspectorSection.sel.id || "") : ""
                                widgetType: inspectorSection.sel ? String(inspectorSection.sel.type || "") : ""
                                visible: widgetId !== "" && widgetType !== "" && meta !== null
                                contextMenu: sharedContextMenu
                                onDraggingActiveChanged: root._inspectorDragging = draggingActive
                            }
                        }

                        // Piscina de widgets disponibles
                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 8

                            SettingsHeader {
                                Layout.fillWidth: true
                                lineOnly: true
                                topSpacing: 4
                                bottomSpacing: 2
                            }

                            Text {
                                text: I18n.t("config.bar.available_widgets", "Widgets disponibles")
                                color: Theme.text
                                font { family: Theme.fontFamilyDisplay; pixelSize: Theme.fontSizeTitle; bold: true }
                            }

                            GridLayout {
                                Layout.fillWidth: true
                                columns: builderCol.width >= 680 ? 2 : 1
                                columnSpacing: 10
                                rowSpacing: 10

                                Repeater {
                                    model: (typeof BarWidgetRegistry !== "undefined" && BarWidgetRegistry) ? BarWidgetRegistry.catalogList : []

                                    delegate: Rectangle {
                                        id: poolCard
                                        required property var modelData

                                        Layout.fillWidth: true
                                        implicitHeight: poolRow.implicitHeight + 18
                                        radius: 10
                                        color: "transparent"
                                        border.width: 1
                                        border.color: Theme.tint(Theme.text, 0.06)

                                        RowLayout {
                                            id: poolRow
                                            anchors { top: parent.top; left: parent.left; right: parent.right; margins: 9 }
                                            spacing: 10

                                            Item {
                                                width: 28; height: 28

                                                Image {
                                                    anchors.centerIn: parent
                                                    width: 18; height: 18
                                                    source: root.resolveIconUrl(poolCard.modelData.icon)
                                                    sourceSize: Qt.size(18, 18)
                                                    fillMode: Image.PreserveAspectFit
                                                    layer.enabled: root.visible
                                                    layer.effect: MultiEffect {
                                                        colorization: 1.0
                                                        colorizationColor: Theme.text
                                                    }
                                                }
                                            }

                                            Text {
                                                Layout.fillWidth: true
                                                text: I18n.t(poolCard.modelData.titleKey, poolCard.modelData.titleFallback)
                                                color: Theme.text
                                                font { family: Theme.fontFamily; pixelSize: Theme.fontSizeBodySecondary; bold: true }
                                                elide: Text.ElideRight
                                            }

                                            SettingsActionButton {
                                                text: "+ " + I18n.t("config.bar.short_left", "Izq")
                                                btnColor: Theme.accent
                                                implicitHeight: 28
                                                horizontalPadding: 9
                                                fontSize: Theme.fontSizeSmall
                                                onClicked: root.addWidgetAndSelect("left", poolCard.modelData.type)
                                            }

                                            SettingsActionButton {
                                                text: "+ " + I18n.t("config.bar.short_center", "Cen")
                                                btnColor: Theme.accent
                                                implicitHeight: 28
                                                horizontalPadding: 9
                                                fontSize: Theme.fontSizeSmall
                                                onClicked: root.addWidgetAndSelect("center", poolCard.modelData.type)
                                            }

                                            SettingsActionButton {
                                                text: "+ " + I18n.t("config.bar.short_right", "Der")
                                                btnColor: Theme.accent
                                                implicitHeight: 28
                                                horizontalPadding: 9
                                                fontSize: Theme.fontSizeSmall
                                                onClicked: root.addWidgetAndSelect("right", poolCard.modelData.type)
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }

            // ── TAB 2: Botones propios ──
            Loader {
                anchors.fill: parent
                active: root.activeTab === 2
                visible: active
                sourceComponent: Flickable {
                    id: customTabFlick
                    anchors.fill: parent
                    contentWidth: width
                    contentHeight: customTabCol.implicitHeight + 24
                    clip: true
                    boundsBehavior: Flickable.StopAtBounds
                    ScrollBar.vertical: CustomScrollBar { id: customVbar }

                    ColumnLayout {
                        id: customTabCol
                        x: 10
                        width: customTabFlick.width - 20 - customVbar.reservedSpace
                        spacing: 12

                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 10

                            Text {
                                text: I18n.t("config.bar.custom_intro", "Creá botones propios con ícono, texto y scripts de ejecución o estado para agregarlos a tu barra.")
                                color: Theme.muted
                                font { family: Theme.fontFamily; pixelSize: Theme.fontSizeBodySecondary }
                                wrapMode: Text.WordWrap
                                Layout.fillWidth: true
                            }

                            SettingsActionButton {
                                id: newBarCustomBtn
                                iconSource: Theme.iconsPath + "add.svg"
                                text: I18n.t("config.bar.custom_new_btn", "Nuevo botón")
                                btnColor: Theme.accent
                                implicitHeight: 32
                                fontSize: Theme.fontSizeBody
                                onClicked: barCustomBtnModal.openNew(newBarCustomBtn)
                            }
                        }

                        Item {
                            visible: (BarStyleConfig.customBarButtons || []).length === 0
                            Layout.fillWidth: true
                            implicitHeight: Math.max(96, emptyCustomCol.implicitHeight + 36)

                            Column {
                                id: emptyCustomCol
                                anchors.centerIn: parent
                                spacing: 4
                                Text {
                                    anchors.horizontalCenter: parent.horizontalCenter
                                    text: I18n.t("config.bar.custom_empty", "Todavía no creaste botones propios para la barra")
                                    color: Theme.text
                                    font { family: Theme.fontFamily; pixelSize: Theme.fontSizeBody; bold: true }
                                }
                                Text {
                                    anchors.horizontalCenter: parent.horizontalCenter
                                    text: I18n.t("config.bar.custom_empty_hint", "Pulsá \"+ Nuevo botón\" para asociar un comando o script bash.")
                                    color: Theme.muted
                                    font { family: Theme.fontFamily; pixelSize: Theme.fontSizeSmall }
                                }
                            }
                        }

                        Repeater {
                            model: BarStyleConfig.customBarButtons || []

                            delegate: Rectangle {
                                required property var modelData
                                readonly property string iconUrl: root.resolveIconUrl(modelData.icon)

                                Layout.fillWidth: true
                                implicitHeight: cItemRow.implicitHeight + 20
                                radius: 10
                                color: "transparent"
                                border.width: 1
                                border.color: Theme.tint(Theme.text, 0.06)

                                RowLayout {
                                    id: cItemRow
                                    anchors { top: parent.top; left: parent.left; right: parent.right; margins: 10 }
                                    spacing: 12

                                    Item {
                                        width: 32; height: 32

                                        Image {
                                            anchors.centerIn: parent
                                            width: 20; height: 20
                                            source: iconUrl
                                            sourceSize: Qt.size(20, 20)
                                            fillMode: Image.PreserveAspectFit
                                            layer.enabled: (modelData.colorizeIcon !== false) && visible
                                            layer.effect: MultiEffect {
                                                colorization: 1.0
                                                colorizationColor: Theme.text
                                            }
                                        }
                                    }

                                    ColumnLayout {
                                        Layout.fillWidth: true
                                        spacing: 2

                                        Text {
                                            text: modelData.label || modelData.id
                                            color: Theme.text
                                            font { family: Theme.fontFamily; pixelSize: Theme.fontSizeBody; bold: true }
                                            elide: Text.ElideRight
                                            Layout.fillWidth: true
                                        }

                                        Text {
                                            text: modelData.onClickCommand || ""
                                            color: Theme.muted
                                            font { family: Theme.fontFamilyMonospace; pixelSize: Theme.fontSizeSmall }
                                            elide: Text.ElideRight
                                            Layout.fillWidth: true
                                        }
                                    }

                                    SettingsActionButton {
                                        text: I18n.t("config.bar.add_to_bar", "Agregar a la barra")
                                        btnColor: Theme.success
                                        implicitHeight: 30
                                        horizontalPadding: 12
                                        fontSize: Theme.fontSizeSmall
                                        onClicked: {
                                            var newId = BarStyleConfig.addWidget("right", "custom_btn")
                                            if (newId) {
                                                BarStyleConfig.setWidgetConfig(newId, { buttonId: modelData.id })
                                                BarStyleConfig.selectedEditWidgetId = newId
                                                root.activeTab = 1
                                            }
                                        }
                                    }

                                    SettingsActionButton {
                                        id: editBarCustomBtn
                                        text: I18n.t("common.actions.edit", "Editar")
                                        btnColor: Theme.accent
                                        implicitHeight: 30
                                        horizontalPadding: 12
                                        fontSize: Theme.fontSizeSmall
                                        onClicked: barCustomBtnModal.openEdit(modelData, editBarCustomBtn)
                                    }

                                    SettingsActionButton {
                                        text: I18n.t("common.actions.delete", "Eliminar")
                                        btnColor: Theme.danger
                                        implicitHeight: 30
                                        horizontalPadding: 12
                                        fontSize: Theme.fontSizeSmall
                                        onClicked: BarStyleConfig.deleteCustomButton(modelData.id)
                                    }
                                }
                            }
                        }
                    }
                }
            }

            // ── TAB 3: Monitores (apartado de presets oculto para futura store unificada) ──
            Loader {
                anchors.fill: parent
                active: root.activeTab === 3
                visible: active
                sourceComponent: Flickable {
                    id: monTabFlick
                    anchors.fill: parent
                    contentWidth: width
                    contentHeight: monTabCol.implicitHeight + 24
                    clip: true
                    boundsBehavior: Flickable.StopAtBounds
                    ScrollBar.vertical: CustomScrollBar { id: monVbar }

                    ColumnLayout {
                        id: monTabCol
                        x: 10
                        width: monTabFlick.width - 20 - monVbar.reservedSpace
                        spacing: 14

                        SettingsSegmentedPicker {
                            Layout.fillWidth: true
                            title: I18n.t("config.bar.monitor_mode", "Modo de monitores")
                            comment: I18n.t("config.bar.monitor_mode_desc", "Elegí en qué pantallas se muestra la barra")
                            values: ["all", "primary", "selected"]
                            labels: [
                                I18n.t("config.monitors.all", "Todos"),
                                I18n.t("config.monitors.primary", "Principal"),
                                I18n.t("config.monitors.selected", "Seleccionados")
                            ]
                            currentValue: BarStyleConfig.monitorMode
                            onSelected: val => BarStyleConfig.monitorMode = val
                        }

                        // Chips de monitores habilitados
                        ColumnLayout {
                            Layout.fillWidth: true
                            visible: BarStyleConfig.monitorMode === "selected"
                            spacing: 8

                            Text {
                                text: I18n.t("config.monitors.enabled_chips", "Monitores activos")
                                color: Theme.text
                                font { family: Theme.fontFamily; pixelSize: Theme.fontSizeBodySecondary; bold: true }
                            }

                            Flow {
                                Layout.fillWidth: true
                                spacing: 8

                                Repeater {
                                    model: (Quickshell.screens && Quickshell.screens.length > 0) ? Quickshell.screens : []

                                    delegate: SettingsTabPill {
                                        required property var modelData
                                        readonly property string screenName: modelData ? modelData.name : ""
                                        width: Math.max(110, chipTextMetrics + 28)
                                        readonly property int chipTextMetrics: screenName.length * 8 + 20
                                        label: screenName
                                        active: root.isMonitorEnabled(screenName)
                                        onClicked: root.toggleMonitorEnabled(screenName)
                                    }
                                }
                            }
                        }

                        // Overrides por monitor
                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 10

                            Text {
                                text: I18n.t("config.monitors.overrides_title", "Ajustes por monitor")
                                color: Theme.text
                                font { family: Theme.fontFamilyDisplay; pixelSize: Theme.fontSizeTitle; bold: true }
                            }

                            Repeater {
                                model: (Quickshell.screens && Quickshell.screens.length > 0) ? Quickshell.screens : []

                                delegate: Rectangle {
                                    id: ovCard
                                    required property var modelData
                                    readonly property string screenName: modelData ? modelData.name : ""
                                    readonly property var ov: root.screenOverride(screenName)
                                    readonly property bool hasOv: root.hasScreenOverride(screenName)

                                    Layout.fillWidth: true
                                    implicitHeight: ovCol.implicitHeight + 20
                                    radius: 10
                                    color: "transparent"
                                    border.width: 1
                                    border.color: Theme.tint(Theme.text, 0.08)

                                    ColumnLayout {
                                        id: ovCol
                                        anchors { top: parent.top; left: parent.left; right: parent.right; margins: 10 }
                                        spacing: 8

                                        RowLayout {
                                            Layout.fillWidth: true
                                            spacing: 10

                                            Text {
                                                text: ovCard.screenName + (ovCard.modelData ? (" (" + ovCard.modelData.width + "×" + ovCard.modelData.height + ")") : "")
                                                color: Theme.text
                                                font { family: Theme.fontFamily; pixelSize: Theme.fontSizeBody; bold: true }
                                                Layout.fillWidth: true
                                            }

                                            SettingsSwitch {
                                                checked: ovCard.ov.enabled !== false
                                                onToggled: BarStyleConfig.setMonitorOverride(ovCard.screenName, { enabled: ovCard.ov.enabled === false })
                                            }

                                            SettingsActionButton {
                                                visible: ovCard.hasOv
                                                text: I18n.t("common.actions.reset", "Restaurar")
                                                btnColor: Theme.muted
                                                implicitHeight: 28
                                                horizontalPadding: 10
                                                fontSize: Theme.fontSizeSmall
                                                onClicked: BarStyleConfig.clearMonitorOverride(ovCard.screenName)
                                            }
                                        }

                                        SettingsSegmentedPicker {
                                            Layout.fillWidth: true
                                            title: I18n.t("config.bar.override_style", "Estilo")
                                            values: ["", "floating", "bar", "bar-curved", "islands", "dynamic-island"]
                                            labels: [
                                                I18n.t("common.global", "Global"),
                                                I18n.t("bar.style.label_floating", "Flotante"),
                                                I18n.t("bar.style.label_bar", "Barra"),
                                                I18n.t("bar.style.label_curved", "Curva"),
                                                I18n.t("bar.style.label_islands", "Islas"),
                                                I18n.t("bar.style.label_dynamic_island", "Island")
                                            ]
                                            currentValue: ovCard.ov.barStyle || ""
                                            onSelected: val => {
                                                BarStyleConfig.setMonitorOverride(ovCard.screenName, { barStyle: val === "" ? null : val })
                                            }
                                        }

                                        SettingsSegmentedPicker {
                                            Layout.fillWidth: true
                                            title: I18n.t("config.bar.override_position", "Posición")
                                            values: ["", "top", "bottom", "left", "right"]
                                            labels: [
                                                I18n.t("common.global", "Global"),
                                                I18n.t("bar.position.label_top", "Arriba"),
                                                I18n.t("bar.position.label_bottom", "Abajo"),
                                                I18n.t("bar.position.label_left", "Izq"),
                                                I18n.t("bar.position.label_right", "Der")
                                            ]
                                            currentValue: ovCard.ov.barPosition || ""
                                            onSelected: val => {
                                                BarStyleConfig.setMonitorOverride(ovCard.screenName, { barPosition: val === "" ? null : val })
                                            }
                                        }
                                    }
                                }
                            }
                        }

                        // Apartado de presets oculto temporalmente (LayoutPresetSection/LayoutPresetService
                        // se conservan para una futura store unificada de presets).
                        SettingsHeader {
                            visible: false
                            Layout.fillWidth: true
                            lineOnly: true
                            topSpacing: 4
                            bottomSpacing: 2
                        }

                        Loader {
                            active: false
                            visible: false
                            Layout.fillWidth: true
                            sourceComponent: LayoutPresetSection {
                                Layout.fillWidth: true
                                contextMenu: sharedContextMenu
                            }
                        }
                    }
                }
            }
        }
    }

    BarCustomButtonModal {
        id: barCustomBtnModal
        contextMenu: sharedContextMenu
    }

    ContextMenu {
        id: sharedContextMenu
    }
}
