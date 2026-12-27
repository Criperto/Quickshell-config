import QtQuick
import QtQuick.Layouts
import QtQuick.Effects
import Quickshell
import CripertoShell 1.0

Item {
    id: root

    property string widgetId: ""
    property string widgetType: ""
    property string zoneName: "left"
    property int zoneIndex: 0
    property bool isVertical: false
    property ShellScreen screenScopeData: null
    property var mainBarRef: null
    property var mediaRef: null
    property bool barVisibleToUser: true

    readonly property var widgetConfig: BarStyleConfig.getWidgetConfig(widgetId, widgetType)
    readonly property url _compUrl: BarWidgetRegistry.componentUrlFor(widgetType)
    readonly property var _widgetMeta: BarWidgetRegistry.get(root.widgetType)
    readonly property bool isSelected: BarStyleConfig.editMode && BarStyleConfig.selectedEditWidgetId === root.widgetId

    property bool isDragging: false
    property real dragOffsetX: 0
    property real dragOffsetY: 0
    z: root.isDragging ? 100 : 0

    readonly property bool _animatesOwnSize: widgetType === "bar_osd"
        || widgetType === "media"
        || widgetType === "recording"
        || widgetType === "privacy"
    readonly property real _itemW: widgetLoader.item
        ? (_animatesOwnSize
            ? widgetLoader.item.width
            : (widgetLoader.item.width > 0 ? widgetLoader.item.width : widgetLoader.item.implicitWidth))
        : 0
    readonly property real _itemH: widgetLoader.item
        ? (_animatesOwnSize
            ? widgetLoader.item.height
            : (widgetLoader.item.height > 0 ? widgetLoader.item.height : widgetLoader.item.implicitHeight))
        : 0
    readonly property bool _itemVisible: widgetLoader.item ? widgetLoader.item.visible : false
    readonly property bool _isSlotShown: BarStyleConfig.editMode || (_itemVisible && _itemW > 0 && _itemH > 0)
    readonly property bool _hasPrevShownSibling: {
        if (!_isSlotShown || !parent || !parent.children) return false
        var ch = parent.children
        for (var i = 0; i < ch.length; i++) {
            var c = ch[i]
            if (c === root) return false
            if (c && ("_isSlotShown" in c) && c._isSlotShown) return true
        }
        return false
    }
    property bool _slotReady: false
    property bool _destroyed: false
    Component.onCompleted: Qt.callLater(() => { if (!root._destroyed) root._slotReady = true })
    Component.onDestruction: {
        root._destroyed = true
        if (root.isDragging && root.mainBarRef && root.mainBarRef.endDrag) {
            root.mainBarRef.endDrag()
        }
    }

    function _resetDrag() {
        root.isDragging = false
        root.dragOffsetX = 0
        root.dragOffsetY = 0
    }

    Connections {
        target: BarStyleConfig
        function onEditModeChanged() {
            if (!BarStyleConfig.editMode) {
                if (root.isDragging && root.mainBarRef && root.mainBarRef.endDrag) {
                    root.mainBarRef.endDrag()
                }
                root._resetDrag()
            }
        }
    }

    readonly property int _leadGap: _hasPrevShownSibling ? BarStyleConfig.widgetSpacing : 0
    property real _animLeadGap: _hasPrevShownSibling ? BarStyleConfig.widgetSpacing : 0
    Behavior on _animLeadGap {
        enabled: root._slotReady && Theme.animationsEnabled && !GamemodeService.gamemodeActive
        SpringAnimation { spring: 11.0; damping: 0.72; mass: 1.0; epsilon: 0.25 }
    }
    readonly property int _effectiveLeadGap: Math.round(_animLeadGap)

    readonly property int _effBarHeight: (mainBarRef && mainBarRef._effHeight > 0) ? mainBarRef._effHeight : BarStyleConfig.barHeight
    readonly property bool _hasScreenLayoutOverride: !!(root.screenScopeData
        && root.screenScopeData.name
        && BarStyleConfig.monitorOverrides
        && BarStyleConfig.monitorOverrides[root.screenScopeData.name]
        && BarStyleConfig.monitorOverrides[root.screenScopeData.name].barLayout)
    readonly property int _minEditExtent: Math.max(22, Math.round(root._effBarHeight * 0.76))
    readonly property bool _isBlankSpacer: root.widgetType === "spacer"
        && (!root.widgetConfig || !root.widgetConfig.style || root.widgetConfig.style === "space")
    readonly property bool _showEditPlaceholder: BarStyleConfig.editMode && (
        _isBlankSpacer
        || !widgetLoader.item
        || !widgetLoader.item.visible
        || _itemW < 4
        || _itemH < 4
        || widgetLoader.item.opacity < 0.05
    )

    readonly property real _contentW: BarStyleConfig.editMode ? Math.max(_minEditExtent, _itemW) : (_isSlotShown ? _itemW : 0)
    readonly property real _contentH: BarStyleConfig.editMode ? Math.max(_minEditExtent, _itemH) : (_isSlotShown ? _itemH : 0)
    implicitWidth: _contentW + (!isVertical ? _effectiveLeadGap : 0)
    implicitHeight: _contentH + (isVertical ? _effectiveLeadGap : 0)
    width: implicitWidth
    height: implicitHeight
    // Nunca bindear root.visible a widgetLoader.item.visible: en Qt Quick child.visible hereda false del padre.
    visible: true

    function syncLoadedProps() {
        var it = widgetLoader.item
        if (!it) return
        if ("inBar" in it && it.inBar !== true) it.inBar = true
        if ("widgetId" in it && it.widgetId !== root.widgetId) it.widgetId = root.widgetId
        if ("widgetConfig" in it) it.widgetConfig = root.widgetConfig
        if ("isVertical" in it && it.isVertical !== root.isVertical) it.isVertical = root.isVertical
        if ("screenScopeData" in it && it.screenScopeData !== root.screenScopeData) it.screenScopeData = root.screenScopeData
        if ("mainBarRef" in it && it.mainBarRef !== root.mainBarRef) it.mainBarRef = root.mainBarRef
        if ("mediaRef" in it && it.mediaRef !== root.mediaRef) it.mediaRef = root.mediaRef
        if ("barVisibleToUser" in it && it.barVisibleToUser !== root.barVisibleToUser) it.barVisibleToUser = root.barVisibleToUser
    }

    onWidgetIdChanged: syncLoadedProps()
    onWidgetConfigChanged: syncLoadedProps()
    onIsVerticalChanged: syncLoadedProps()
    onScreenScopeDataChanged: syncLoadedProps()
    onMainBarRefChanged: syncLoadedProps()
    onMediaRefChanged: syncLoadedProps()
    onBarVisibleToUserChanged: syncLoadedProps()

    Item {
        id: slotVisual
        anchors.fill: parent
        transform: Translate {
            x: root.dragOffsetX
            y: root.dragOffsetY
        }

        Loader {
            id: widgetLoader
            x: (!root.isVertical ? root._effectiveLeadGap : 0) + Math.round((root._contentW - root._itemW) / 2)
            y: (root.isVertical ? root._effectiveLeadGap : 0) + Math.round((root._contentH - root._itemH) / 2)
            source: root._compUrl
            asynchronous: false
            onLoaded: root.syncLoadedProps()
        }

        Image {
            id: editPlaceholderIcon
            readonly property int iconSize: Math.max(12, Math.round(root._effBarHeight * 0.48))
            visible: root._showEditPlaceholder
            x: (!root.isVertical ? root._effectiveLeadGap : 0) + Math.round((root._contentW - iconSize) / 2)
            y: (root.isVertical ? root._effectiveLeadGap : 0) + Math.round((root._contentH - iconSize) / 2)
            width: iconSize
            height: iconSize
            z: 49
            opacity: 0.75
            source: Theme.iconsPath + (root._widgetMeta && root._widgetMeta.icon ? root._widgetMeta.icon : "apps.svg")
            sourceSize: Qt.size(width, height)
            layer.enabled: root._showEditPlaceholder
            layer.effect: MultiEffect {
                colorization: 1.0
                colorizationColor: root.isSelected ? Theme.accent : Theme.text
            }
        }

        // Overlay visual de modo edición
        Rectangle {
            id: editOverlay
            x: !root.isVertical ? root._effectiveLeadGap : 0
            y: root.isVertical ? root._effectiveLeadGap : 0
            width: root._contentW
            height: root._contentH
            z: 50
            visible: BarStyleConfig.editMode
            radius: 6
            opacity: root.isDragging ? 0.92 : 1.0
            color: root.isSelected
                ? Theme.tint(Theme.accent, root.isDragging ? 0.24 : 0.16)
                : (editMouseArea.containsMouse ? Theme.tint(Theme.text, 0.08) : "transparent")
            border.width: (root.isSelected || root.isDragging) ? 2 : 1
            border.color: (root.isSelected || root.isDragging)
                ? Theme.accent
                : (editMouseArea.containsMouse ? Theme.tint(Theme.text, 0.45) : Theme.tint(Theme.text, 0.22))

            Behavior on color {
                enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                ColorAnimation { duration: Theme.animFast }
            }

            Behavior on border.color {
                enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                ColorAnimation { duration: Theme.animFast }
            }
        }
    }

    // Capa de interacción para seleccionar, abrir menú contextual o arrastrar en modo edición
    MouseArea {
        id: editMouseArea
        x: !root.isVertical ? root._effectiveLeadGap : 0
        y: root.isVertical ? root._effectiveLeadGap : 0
        width: root._contentW
        height: root._contentH
        z: 60
        visible: BarStyleConfig.editMode
        enabled: BarStyleConfig.editMode
        hoverEnabled: true
        preventStealing: true
        cursorShape: root.isDragging ? Qt.ClosedHandCursor : (pressed ? Qt.ClosedHandCursor : Qt.OpenHandCursor)
        acceptedButtons: Qt.LeftButton | Qt.RightButton

        property point _pressScenePos: Qt.point(0, 0)
        property int _pressButton: Qt.NoButton
        property bool _didDrag: false

        onPressed: (mouse) => {
            _pressButton = mouse.button
            _didDrag = false
            BarStyleConfig.selectedEditWidgetId = root.widgetId
            if (mouse.button === Qt.LeftButton) {
                var contentArea = root.mainBarRef ? root.mainBarRef.barContentAreaRef : null
                _pressScenePos = contentArea
                    ? editMouseArea.mapToItem(contentArea, mouse.x, mouse.y)
                    : Qt.point(mouse.x, mouse.y)
                root.isDragging = false
                root.dragOffsetX = 0
                root.dragOffsetY = 0
            }
        }

        onPositionChanged: (mouse) => {
            if (!pressed || _pressButton !== Qt.LeftButton) return
            var contentArea = root.mainBarRef ? root.mainBarRef.barContentAreaRef : null
            if (!contentArea) return
            var ptInBarContent = editMouseArea.mapToItem(contentArea, mouse.x, mouse.y)
            var dx = ptInBarContent.x - _pressScenePos.x
            var dy = ptInBarContent.y - _pressScenePos.y
            if (!root.isDragging) {
                if ((dx * dx + dy * dy) > 36) {
                    root.isDragging = true
                    _didDrag = true
                    if (root.mainBarRef && root.mainBarRef.beginDrag) {
                        root.mainBarRef.beginDrag(root.zoneName, root.zoneIndex, root.widgetId)
                    }
                } else {
                    return
                }
            }
            root.dragOffsetX = root.isVertical ? Math.max(-10, Math.min(10, dx * 0.4)) : dx
            root.dragOffsetY = root.isVertical ? dy : Math.max(-10, Math.min(10, dy * 0.4))
            if (root.mainBarRef && root.mainBarRef.updateDragTarget) {
                root.mainBarRef.updateDragTarget(ptInBarContent.x, ptInBarContent.y)
            }
        }

        onReleased: (mouse) => {
            if (mouse.button !== Qt.LeftButton) return
            if (root.isDragging) {
                var fromZ = root.zoneName
                var fromI = root.zoneIndex
                var contentArea = root.mainBarRef ? root.mainBarRef.barContentAreaRef : null
                var target = null
                if (contentArea && root.mainBarRef && root.mainBarRef.resolveDropTarget) {
                    var ptInBarContent = editMouseArea.mapToItem(contentArea, mouse.x, mouse.y)
                    target = root.mainBarRef.resolveDropTarget(ptInBarContent.x, ptInBarContent.y)
                }
                root._resetDrag()
                if (root.mainBarRef && root.mainBarRef.endDrag) {
                    root.mainBarRef.endDrag()
                }
                if (!root._hasScreenLayoutOverride && target && target.zone && (target.zone !== fromZ || target.index !== fromI)) {
                    BarStyleConfig.moveWidget(fromZ, fromI, target.zone, target.index)
                }
            }
            _pressButton = Qt.NoButton
        }

        onCanceled: {
            _pressButton = Qt.NoButton
            _didDrag = false
            if (root.isDragging && root.mainBarRef && root.mainBarRef.endDrag) {
                root.mainBarRef.endDrag()
            }
            root._resetDrag()
        }

        onClicked: (mouse) => {
            if (_didDrag) {
                _didDrag = false
                return
            }
            if (mouse.button === Qt.RightButton) {
                BarStyleConfig.selectedEditWidgetId = root.widgetId
                root.openWidgetContextMenu()
            } else if (mouse.button === Qt.LeftButton) {
                BarStyleConfig.selectedEditWidgetId = root.widgetId
            }
        }

        onDoubleClicked: (mouse) => {
            if (mouse.button === Qt.LeftButton && !_didDrag) {
                BarStyleConfig.selectedEditWidgetId = root.widgetId
                ConfigAppState.select("bar")
            }
        }
    }

    function openWidgetContextMenu() {
        var entry = BarWidgetRegistry.get(root.widgetType)
        var title = entry ? I18n.t(entry.titleKey, entry.titleFallback || root.widgetType) : root.widgetType
        var scrName = (root.screenScopeData && root.screenScopeData.name) ? root.screenScopeData.name : ""
        var activeLayout = scrName ? BarStyleConfig.effectiveLayoutForScreen(scrName) : BarStyleConfig.barLayout
        var zoneList = (activeLayout && activeLayout[root.zoneName])
            ? activeLayout[root.zoneName]
            : []
        var canMutateLayout = !root._hasScreenLayoutOverride
        var canMovePrev = canMutateLayout && root.zoneIndex > 0
        var canMoveNext = canMutateLayout && root.zoneIndex >= 0 && root.zoneIndex < (zoneList.length - 1)
        var headerText = root._hasScreenLayoutOverride ? (title + " · " + scrName) : title

        var items = [
            { kind: "header", text: headerText },
            {
                text: I18n.t("bar.edit.configure", "Configurar widget"),
                onTriggered: function() {
                    BarStyleConfig.selectedEditWidgetId = root.widgetId
                    ConfigAppState.select("bar")
                }
            },
            {
                text: BarStyleConfig.editMode
                    ? I18n.t("bar.edit.exit_mode", "Salir del modo edición")
                    : I18n.t("bar.edit.enter_mode", "Activar modo edición"),
                onTriggered: function() {
                    BarStyleConfig.editMode = !BarStyleConfig.editMode
                }
            },
            { kind: "separator" },
            {
                text: I18n.t("bar.edit.move_prev", "Mover atrás"),
                enabled: canMovePrev,
                onTriggered: function() {
                    if (!canMutateLayout) return
                    BarStyleConfig.moveWidget(root.zoneName, root.zoneIndex, root.zoneName, root.zoneIndex - 1)
                }
            },
            {
                text: I18n.t("bar.edit.move_next", "Mover adelante"),
                enabled: canMoveNext,
                onTriggered: function() {
                    if (!canMutateLayout) return
                    BarStyleConfig.moveWidget(root.zoneName, root.zoneIndex, root.zoneName, root.zoneIndex + 1)
                }
            },
            {
                text: I18n.t("bar.edit.remove", "Quitar widget"),
                enabled: canMutateLayout,
                onTriggered: function() {
                    if (!canMutateLayout) return
                    BarStyleConfig.removeWidget(root.zoneName, root.zoneIndex)
                }
            }
        ]
        slotContextMenu.open(root, items)
    }

    // Shift + Clic derecho en modo normal para abrir menú contextual del widget
    TapHandler {
        id: shiftContextTap
        enabled: !BarStyleConfig.editMode
        acceptedButtons: Qt.RightButton
        acceptedModifiers: Qt.ShiftModifier
        onTapped: root.openWidgetContextMenu()
    }

    ContextMenu {
        id: slotContextMenu
    }
}
