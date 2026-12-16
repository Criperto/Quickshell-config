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
    readonly property bool isSelected: BarStyleConfig.editMode && BarStyleConfig.selectedEditWidgetId === root.widgetId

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
    Component.onDestruction: root._destroyed = true

    readonly property int _leadGap: _hasPrevShownSibling ? BarStyleConfig.widgetSpacing : 0
    property real _animLeadGap: _hasPrevShownSibling ? BarStyleConfig.widgetSpacing : 0
    Behavior on _animLeadGap {
        enabled: root._slotReady && Theme.animationsEnabled && !GamemodeService.gamemodeActive
        SpringAnimation { spring: 11.0; damping: 0.72; mass: 1.0; epsilon: 0.25 }
    }
    readonly property int _effectiveLeadGap: Math.round(_animLeadGap)

    readonly property real _contentW: BarStyleConfig.editMode ? Math.max(20, _itemW) : (_isSlotShown ? _itemW : 0)
    readonly property real _contentH: BarStyleConfig.editMode ? Math.max(20, _itemH) : (_isSlotShown ? _itemH : 0)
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

    Loader {
        id: widgetLoader
        x: (!root.isVertical ? root._effectiveLeadGap : 0) + Math.round((root._contentW - root._itemW) / 2)
        y: (root.isVertical ? root._effectiveLeadGap : 0) + Math.round((root._contentH - root._itemH) / 2)
        source: root._compUrl
        asynchronous: false
        onLoaded: root.syncLoadedProps()
    }

    function openWidgetContextMenu() {
        var entry = BarWidgetRegistry.get(root.widgetType)
        var title = entry ? I18n.t(entry.titleKey, entry.titleFallback || root.widgetType) : root.widgetType
        var zoneList = (BarStyleConfig.barLayout && BarStyleConfig.barLayout[root.zoneName])
            ? BarStyleConfig.barLayout[root.zoneName]
            : []
        var canMovePrev = root.zoneIndex > 0
        var canMoveNext = root.zoneIndex >= 0 && root.zoneIndex < (zoneList.length - 1)

        var items = [
            { kind: "header", text: title },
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
                    BarStyleConfig.moveWidget(root.zoneName, root.zoneIndex, root.zoneName, root.zoneIndex - 1)
                }
            },
            {
                text: I18n.t("bar.edit.move_next", "Mover adelante"),
                enabled: canMoveNext,
                onTriggered: function() {
                    BarStyleConfig.moveWidget(root.zoneName, root.zoneIndex, root.zoneName, root.zoneIndex + 1)
                }
            },
            {
                text: I18n.t("bar.edit.remove", "Quitar widget"),
                onTriggered: function() {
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

    // Overlay de modo edición
    Rectangle {
        id: editOverlay
        x: !root.isVertical ? root._effectiveLeadGap : 0
        y: root.isVertical ? root._effectiveLeadGap : 0
        width: root._contentW
        height: root._contentH
        z: 50
        visible: BarStyleConfig.editMode
        radius: 6
        color: root.isSelected
            ? Theme.tint(Theme.accent, 0.16)
            : (editMouseArea.containsMouse ? Theme.tint(Theme.text, 0.08) : "transparent")
        border.width: root.isSelected ? 2 : 1
        border.color: root.isSelected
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

        MouseArea {
            id: editMouseArea
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            acceptedButtons: Qt.LeftButton | Qt.RightButton
            onClicked: (mouse) => {
                if (mouse.button === Qt.RightButton) {
                    BarStyleConfig.selectedEditWidgetId = root.widgetId
                    root.openWidgetContextMenu()
                } else if (mouse.button === Qt.LeftButton) {
                    BarStyleConfig.selectedEditWidgetId = root.widgetId
                    ConfigAppState.select("bar")
                }
            }
        }

        // Controles rápidos en hover/selección (<, >, ×)
        Row {
            id: quickEditControls
            anchors.centerIn: parent
            spacing: 2
            z: 52
            visible: BarStyleConfig.editMode && (editMouseArea.containsMouse || controlsHover.hovered)

            readonly property var zoneList: (BarStyleConfig.barLayout && BarStyleConfig.barLayout[root.zoneName])
                ? BarStyleConfig.barLayout[root.zoneName]
                : []
            readonly property bool canMovePrev: root.zoneIndex > 0
            readonly property bool canMoveNext: root.zoneIndex >= 0 && root.zoneIndex < (zoneList.length - 1)

            HoverHandler {
                id: controlsHover
            }

            Rectangle {
                width: 16
                height: 16
                radius: 4
                visible: quickEditControls.canMovePrev
                color: prevMa.containsMouse ? Theme.accent : Theme.tint(Theme.bg, 0.85)

                Image {
                    anchors.centerIn: parent
                    width: 10
                    height: 10
                    source: Theme.iconsPath + "chevron-left.svg"
                    sourceSize: Qt.size(width, height)
                    layer.enabled: visible
                    layer.effect: MultiEffect {
                        colorization: 1.0
                        colorizationColor: prevMa.containsMouse ? Theme.textOn(Theme.accent) : Theme.text
                    }
                }

                MouseArea {
                    id: prevMa
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: BarStyleConfig.moveWidget(root.zoneName, root.zoneIndex, root.zoneName, root.zoneIndex - 1)
                }
            }

            Rectangle {
                width: 16
                height: 16
                radius: 4
                visible: quickEditControls.canMoveNext
                color: nextMa.containsMouse ? Theme.accent : Theme.tint(Theme.bg, 0.85)

                Image {
                    anchors.centerIn: parent
                    width: 10
                    height: 10
                    source: Theme.iconsPath + "chevron-right.svg"
                    sourceSize: Qt.size(width, height)
                    layer.enabled: visible
                    layer.effect: MultiEffect {
                        colorization: 1.0
                        colorizationColor: nextMa.containsMouse ? Theme.textOn(Theme.accent) : Theme.text
                    }
                }

                MouseArea {
                    id: nextMa
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: BarStyleConfig.moveWidget(root.zoneName, root.zoneIndex, root.zoneName, root.zoneIndex + 1)
                }
            }

            Rectangle {
                width: 16
                height: 16
                radius: 4
                color: delMa.containsMouse ? Theme.danger : Theme.tint(Theme.bg, 0.85)

                Image {
                    anchors.centerIn: parent
                    width: 10
                    height: 10
                    source: Theme.iconsPath + "close.svg"
                    sourceSize: Qt.size(width, height)
                    layer.enabled: visible
                    layer.effect: MultiEffect {
                        colorization: 1.0
                        colorizationColor: delMa.containsMouse ? Theme.textOn(Theme.danger) : Theme.text
                    }
                }

                MouseArea {
                    id: delMa
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: BarStyleConfig.removeWidget(root.zoneName, root.zoneIndex)
                }
            }
        }
    }

    ContextMenu {
        id: slotContextMenu
    }
}
