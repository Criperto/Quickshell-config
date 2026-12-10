import CripertoShell 1.0
import QtQuick
import QtQuick.Controls
import QtQuick.Effects
import QtQuick.Layouts
import Quickshell.Widgets

// QuickSettingTile.qml — Botón reutilizable de Ajustes Rápidos.
// - En filas de 1-2 botones: estilo pill completo (ícono + texto + subtítulo + > opcional).
// - En filas de 3-4 botones: compacto (solo ícono, y > si tiene submenú) con tooltip.
// - Long-press > 3s abre el modo edición estilo Android.
// - En editMode permite arrastrar y soltar libremente sin tapar el contenido.
Rectangle {
    id: tile

    property var tileSpec: null
    property bool compactMode: false
    property bool interactive: true
    property bool editMode: false
    property bool hideWhenElevated: true
    property bool animateColor: true
    property bool isDragSourceGhost: false
    property Item dragHost: null
    property int span: 6
    property int minSpan: 3
    property int maxSpan: 12
    property real resizeUnitStep: 33
    property bool resizable: false
    readonly property bool isResizing: resizeMa.resizing

    signal primaryTriggered()
    signal secondaryTriggered()
    signal longPressEditRequested()
    signal editTapped()
    signal dragStarted(real panelX, real panelY, real grabX, real grabY, real tileW, real tileH, bool compact)
    signal dragMoved(real panelX, real panelY)
    signal dragEnded(real panelX, real panelY)
    signal dragCanceled()
    signal resizeStarted(int curSpan)
    signal resizeDesiredSpanChanged(int desiredSpan)
    signal resizeEnded(int desiredSpan)
    signal resizeCanceled()

    readonly property bool hasSpec: tileSpec !== null && tileSpec !== undefined
    readonly property string titleText: hasSpec ? (tileSpec.title || "") : ""
    readonly property string subtitleText: hasSpec ? (tileSpec.subtitle || "") : ""
    readonly property string iconSource: hasSpec ? (tileSpec.iconSource || "") : ""
    readonly property bool colorizeIcon: hasSpec ? (tileSpec.colorizeIcon !== false) : true
    readonly property real iconRotation: hasSpec ? (tileSpec.iconRotation || 0) : 0
    readonly property bool isActive: hasSpec ? !!tileSpec.active : false
    readonly property bool isDndBell: hasSpec && tileSpec.id === "dnd"
    readonly property bool hasSubmenu: hasSpec ? !!tileSpec.hasSubmenu : false
    readonly property bool hasSecondaryAction: hasSpec ? !!tileSpec.hasSecondaryAction : false
    readonly property bool isElevated: hasSpec ? !!tileSpec.isElevated : false
    readonly property color fgColor: hasSpec && tileSpec.fgColor !== undefined ? tileSpec.fgColor : Theme.text
    readonly property color mutedFgColor: Qt.rgba(fgColor.r, fgColor.g, fgColor.b, 0.72)

    BellSwingAnim {
        id: dndBellSwing
        watchDndOff: tile.visible && tile.isDndBell
    }

    property bool _longPressConsumed: false
    property bool _holdVisualActive: false

    function _startHold() {
        if (!tile.interactive || tile.editMode) return;
        _longPressConsumed = false;
        _holdVisualActive = false;
        holdTimer.restart();
        holdVisualTimer.restart();
    }

    function _cancelHold() {
        holdTimer.stop();
        holdVisualTimer.stop();
        _holdVisualActive = false;
    }

    Timer {
        id: holdVisualTimer
        interval: 280
        repeat: false
        onTriggered: {
            if (holdTimer.running && !tile.editMode) {
                tile._holdVisualActive = true;
            }
        }
    }

    Timer {
        id: holdTimer
        interval: 3000
        repeat: false
        onTriggered: {
            tile._holdVisualActive = false;
            tile._longPressConsumed = true;
            tile.longPressEditRequested();
        }
    }

    Component.onDestruction: {
        holdTimer.stop();
        holdVisualTimer.stop();
        tipDelayTimer.stop();
    }

    height: 52
    radius: 16
    clip: true
    opacity: tile.isDragSourceGhost ? 0.22 : 1.0
    scale: (!tile.editMode && tile._holdVisualActive) ? 0.97 : 1.0
    color: hasSpec && tileSpec.bgColor !== undefined
        ? tileSpec.bgColor
        : Theme.elevatedSurface(Theme.surface, 0.14, -0.10, 1.0)
    border.width: 0
    border.color: "transparent"

    Behavior on color {
        enabled: tile.animateColor && Theme.animationsEnabled && !GamemodeService.gamemodeActive
        ColorAnimation { duration: 250; easing.type: Easing.OutCubic }
    }
    Behavior on scale {
        enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
        NumberAnimation { duration: 160; easing.type: Easing.OutCubic }
    }

    // Contenido visual
    Item {
        id: contentLayer
        anchors.fill: parent
        opacity: (tile.hideWhenElevated && tile.isElevated) ? 0 : 1

        // ── MODO PILL 1-2 COLUMNAS (ícono + texto + subtítulo + chevron opcional) ──
        RowLayout {
            visible: !tile.compactMode
            anchors.fill: parent
            anchors.leftMargin: 12
            anchors.rightMargin: tile.hasSubmenu ? 8 : 12
            spacing: 8

            Item {
                Layout.fillWidth: true
                Layout.fillHeight: true

                RowLayout {
                    anchors.fill: parent
                    spacing: 8

                    Image {
                        width: 18
                        height: 18
                        Layout.alignment: Qt.AlignVCenter
                        source: tile.iconSource
                        sourceSize: Qt.size(18, 18)
                        fillMode: Image.PreserveAspectFit
                        transformOrigin: tile.isDndBell ? Item.Top : Item.Center
                        rotation: tile.iconRotation + (tile.isDndBell ? dndBellSwing.swingAngle : 0)
                        Behavior on rotation {
                            enabled: !tile.isDndBell && tile.animateColor && Theme.animationsEnabled && !GamemodeService.gamemodeActive
                            NumberAnimation { duration: 250; easing.type: Easing.OutCubic }
                        }
                        layer.enabled: tile.colorizeIcon && tile.visible
                        layer.effect: MultiEffect {
                            colorization: 1.0
                            colorizationColor: tile.fgColor
                        }
                    }

                    ColumnLayout {
                        Layout.fillWidth: true
                        Layout.alignment: Qt.AlignVCenter
                        spacing: 1

                        Text {
                            text: tile.titleText
                            color: tile.fgColor
                            font {
                                family: Theme.fontFamily
                                pixelSize: Theme.fontSizeSubheading
                                bold: true
                            }
                            elide: Text.ElideRight
                            Layout.fillWidth: true
                        }

                        Text {
                            text: tile.subtitleText
                            color: tile.mutedFgColor
                            font {
                                family: Theme.fontFamily
                                pixelSize: Theme.fontSizeSmall
                                bold: false
                            }
                            elide: Text.ElideRight
                            Layout.fillWidth: true
                            visible: opacity > 0
                            opacity: text !== "" ? 1 : 0
                            Behavior on opacity {
                                enabled: tile.animateColor && Theme.animationsEnabled && !GamemodeService.gamemodeActive
                                NumberAnimation { duration: 200; easing.type: Easing.OutCubic }
                            }
                        }
                    }
                }

                MouseArea {
                    anchors.fill: parent
                    enabled: tile.interactive && !tile.editMode && !tile.compactMode
                    cursorShape: Qt.PointingHandCursor
                    acceptedButtons: Qt.LeftButton | Qt.RightButton
                    onPressed: mouse => {
                        if (mouse.button === Qt.LeftButton) tile._startHold();
                    }
                    onReleased: tile._cancelHold()
                    onCanceled: tile._cancelHold()
                    onClicked: mouse => {
                        if (tile._longPressConsumed) {
                            tile._longPressConsumed = false;
                            return;
                        }
                        if (mouse.button === Qt.RightButton && tile.hasSecondaryAction) {
                            tile.secondaryTriggered();
                        } else if (mouse.button === Qt.LeftButton) {
                            tile.primaryTriggered();
                        }
                    }
                }
            }

            Item {
                visible: tile.hasSubmenu
                width: 28
                height: 28
                Layout.alignment: Qt.AlignVCenter

                Image {
                    anchors.centerIn: parent
                    width: 15
                    height: 15
                    source: Theme.iconsPath + "chevron-right.svg"
                    sourceSize: Qt.size(15, 15)
                    layer.enabled: tile.visible
                    layer.effect: MultiEffect {
                        colorization: 1.0
                        colorizationColor: tile.fgColor
                    }
                }

                MouseArea {
                    anchors.fill: parent
                    enabled: tile.interactive && !tile.editMode && !tile.compactMode && tile.hasSubmenu
                    cursorShape: Qt.PointingHandCursor
                    onPressed: tile._startHold()
                    onReleased: tile._cancelHold()
                    onCanceled: tile._cancelHold()
                    onClicked: {
                        if (tile._longPressConsumed) {
                            tile._longPressConsumed = false;
                            return;
                        }
                        tile.secondaryTriggered();
                    }
                }
            }
        }

        // ── MODO COMPACTO 3/4 COLUMNAS (solo ícono y > si tiene submenú, sin texto) ──
        Item {
            visible: tile.compactMode
            anchors.fill: parent

            // Caso A: botón compacto con submenú (ícono + >)
            RowLayout {
                visible: tile.hasSubmenu
                anchors.fill: parent
                anchors.leftMargin: 8
                anchors.rightMargin: 6
                spacing: 2

                Item {
                    Layout.fillWidth: true
                    Layout.fillHeight: true

                    Image {
                        anchors.centerIn: parent
                        width: 18
                        height: 18
                        source: tile.iconSource
                        sourceSize: Qt.size(18, 18)
                        fillMode: Image.PreserveAspectFit
                        transformOrigin: tile.isDndBell ? Item.Top : Item.Center
                        rotation: tile.iconRotation + (tile.isDndBell ? dndBellSwing.swingAngle : 0)
                        Behavior on rotation {
                            enabled: !tile.isDndBell && tile.animateColor && Theme.animationsEnabled && !GamemodeService.gamemodeActive
                            NumberAnimation { duration: 250; easing.type: Easing.OutCubic }
                        }
                        layer.enabled: tile.colorizeIcon && tile.visible
                        layer.effect: MultiEffect {
                            colorization: 1.0
                            colorizationColor: tile.fgColor
                        }
                    }

                    HoverHandler {
                        id: compactMainHov
                        enabled: tile.interactive && !tile.editMode && tile.compactMode && tile.hasSubmenu
                    }

                    MouseArea {
                        anchors.fill: parent
                        enabled: tile.interactive && !tile.editMode && tile.compactMode && tile.hasSubmenu
                        cursorShape: Qt.PointingHandCursor
                        acceptedButtons: Qt.LeftButton | Qt.RightButton
                        onPressed: mouse => {
                            if (mouse.button === Qt.LeftButton) tile._startHold();
                        }
                        onReleased: tile._cancelHold()
                        onCanceled: tile._cancelHold()
                        onClicked: mouse => {
                            if (tile._longPressConsumed) {
                                tile._longPressConsumed = false;
                                return;
                            }
                            if (mouse.button === Qt.RightButton) {
                                tile.secondaryTriggered();
                            } else {
                                tile.primaryTriggered();
                            }
                        }
                    }
                }

                Item {
                    width: 18
                    Layout.fillHeight: true

                    Image {
                        anchors.centerIn: parent
                        width: 13
                        height: 13
                        source: Theme.iconsPath + "chevron-right.svg"
                        sourceSize: Qt.size(13, 13)
                        layer.enabled: tile.visible
                        layer.effect: MultiEffect {
                            colorization: 1.0
                            colorizationColor: tile.fgColor
                        }
                    }

                    HoverHandler {
                        id: compactChevHov
                        enabled: tile.interactive && !tile.editMode && tile.compactMode && tile.hasSubmenu
                    }

                    MouseArea {
                        anchors.fill: parent
                        enabled: tile.interactive && !tile.editMode && tile.compactMode && tile.hasSubmenu
                        cursorShape: Qt.PointingHandCursor
                        onPressed: tile._startHold()
                        onReleased: tile._cancelHold()
                        onCanceled: tile._cancelHold()
                        onClicked: {
                            if (tile._longPressConsumed) {
                                tile._longPressConsumed = false;
                                return;
                            }
                            tile.secondaryTriggered();
                        }
                    }
                }
            }

            // Caso B: botón compacto sin submenú (solo ícono centrado)
            Item {
                visible: !tile.hasSubmenu
                anchors.fill: parent

                Image {
                    anchors.centerIn: parent
                    width: 20
                    height: 20
                    source: tile.iconSource
                    sourceSize: Qt.size(20, 20)
                    fillMode: Image.PreserveAspectFit
                    transformOrigin: tile.isDndBell ? Item.Top : Item.Center
                    rotation: tile.iconRotation + (tile.isDndBell ? dndBellSwing.swingAngle : 0)
                    Behavior on rotation {
                        enabled: !tile.isDndBell && tile.animateColor && Theme.animationsEnabled && !GamemodeService.gamemodeActive
                        NumberAnimation { duration: 250; easing.type: Easing.OutCubic }
                    }
                    layer.enabled: tile.colorizeIcon && tile.visible
                    layer.effect: MultiEffect {
                        colorization: 1.0
                        colorizationColor: tile.fgColor
                    }
                }

                HoverHandler {
                    id: compactSingleHov
                    enabled: tile.interactive && !tile.editMode && tile.compactMode && !tile.hasSubmenu
                }

                MouseArea {
                    anchors.fill: parent
                    enabled: tile.interactive && !tile.editMode && tile.compactMode && !tile.hasSubmenu
                    cursorShape: Qt.PointingHandCursor
                    acceptedButtons: Qt.LeftButton | Qt.RightButton
                    onPressed: mouse => {
                        if (mouse.button === Qt.LeftButton) tile._startHold();
                    }
                    onReleased: tile._cancelHold()
                    onCanceled: tile._cancelHold()
                    onClicked: mouse => {
                        if (tile._longPressConsumed) {
                            tile._longPressConsumed = false;
                            return;
                        }
                        if (mouse.button === Qt.RightButton && tile.hasSecondaryAction) {
                            tile.secondaryTriggered();
                        } else if (mouse.button === Qt.LeftButton) {
                            tile.primaryTriggered();
                        }
                    }
                }
            }
        }
    }

    // Barra de progreso de pulsación larga de 3s recortada al radio del botón
    ClippingRectangle {
        id: holdClip
        z: 15
        anchors.fill: parent
        radius: tile.radius
        color: "transparent"
        visible: tile._holdVisualActive

        Rectangle {
            id: holdBar
            anchors.left: parent.left
            anchors.bottom: parent.bottom
            height: 3.5
            color: tile.isActive ? tile.fgColor : Theme.accent
            width: 0

            NumberAnimation on width {
                running: tile._holdVisualActive && Theme.animationsEnabled && !GamemodeService.gamemodeActive
                from: 0
                to: tile.width
                duration: 2720
                easing.type: Easing.Linear
            }
        }
    }

    readonly property bool _wantTip: tile.interactive
        && tile.enabled
        && !(tile.hideWhenElevated && tile.isElevated)
        && !tile.editMode
        && !tile._holdVisualActive
        && tile.compactMode
        && tile.titleText !== ""
        && (compactMainHov.hovered || compactChevHov.hovered || compactSingleHov.hovered)

    property bool _tipShown: false

    on_WantTipChanged: {
        if (_wantTip) {
            tipDelayTimer.restart();
        } else {
            tipDelayTimer.stop();
            _tipShown = false;
        }
    }

    Timer {
        id: tipDelayTimer
        interval: 260
        repeat: false
        onTriggered: {
            if (tile._wantTip) tile._tipShown = true;
        }
    }

    // Tooltip en modo compacto con SpringAnimation estilo DockItemPreview
    ToolTip {
        id: tileTip
        visible: tile._tipShown
        padding: 0
        margins: 6
        background: Item {}
        enter: Transition {
            PauseAnimation { duration: 1 }
        }
        exit: Transition {
            PauseAnimation {
                duration: (Theme.animationsEnabled && !GamemodeService.gamemodeActive) ? 260 : 0
            }
        }
        contentItem: Item {
            implicitWidth: tipBg.implicitWidth
            implicitHeight: tipBg.implicitHeight

            Rectangle {
                id: tipBg
                implicitWidth: tipText.implicitWidth + 20
                implicitHeight: tipText.implicitHeight + 14
                radius: 8
                color: Qt.hsva(Theme.surface.hsvHue, Theme.surface.hsvSaturation, Math.min(1, Theme.surface.hsvValue + 0.1), 1.0)
                border.width: 1
                border.color: Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.14)

                opacity: tile._tipShown ? 1.0 : 0.0
                Behavior on opacity {
                    enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                    NumberAnimation {
                        duration: tile._tipShown ? 75 : 50
                        easing.type: tile._tipShown ? Easing.OutCubic : Easing.InCubic
                    }
                }

                transform: Scale {
                    origin.x: tipBg.width * 0.5
                    origin.y: tipBg.height
                    xScale: tile._tipShown ? 1.0 : 0.15
                    yScale: tile._tipShown ? 1.0 : 0.08

                    Behavior on xScale {
                        enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                        SpringAnimation {
                            spring: 10.0
                            damping: 0.65
                            mass: 1.0
                            epsilon: 0.005
                        }
                    }
                    Behavior on yScale {
                        enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                        SpringAnimation {
                            spring: 10.0
                            damping: 0.65
                            mass: 1.0
                            epsilon: 0.005
                        }
                    }
                }

                Text {
                    id: tipText
                    anchors.centerIn: parent
                    text: tile.subtitleText !== "" ? (tile.titleText + " · " + tile.subtitleText) : tile.titleText
                    color: Theme.text
                    font {
                        family: Theme.fontFamily
                        pixelSize: Theme.fontSizeBodySecondary
                    }
                }
            }
        }
    }

    // Capa de drag & drop estilo Android en editMode
    MouseArea {
        id: dragMa
        anchors.fill: parent
        z: 20
        visible: tile.interactive && tile.editMode
        preventStealing: tile.editMode
        cursorShape: pressed ? Qt.ClosedHandCursor : Qt.OpenHandCursor

        property real _pressX: 0
        property real _pressY: 0
        property bool _dragging: false

        onPressed: mouse => {
            _pressX = mouse.x;
            _pressY = mouse.y;
            _dragging = false;
        }
        onPositionChanged: mouse => {
            if (!pressed) return;
            var host = tile.dragHost ? tile.dragHost : tile.parent;
            var pt = tile.mapToItem(host, mouse.x, mouse.y);
            if (!_dragging) {
                var dx = mouse.x - _pressX;
                var dy = mouse.y - _pressY;
                if ((dx * dx + dy * dy) >= 36) { // 6px umbral
                    _dragging = true;
                    tile.dragStarted(pt.x, pt.y, _pressX, _pressY, tile.width, tile.height, tile.compactMode);
                }
            }
            if (_dragging) {
                tile.dragMoved(pt.x, pt.y);
            }
        }
        onReleased: mouse => {
            if (_dragging) {
                _dragging = false;
                var host = tile.dragHost ? tile.dragHost : tile.parent;
                var pt = tile.mapToItem(host, mouse.x, mouse.y);
                tile.dragEnded(pt.x, pt.y);
            } else {
                tile.editTapped();
            }
        }
        onCanceled: {
            if (_dragging) {
                _dragging = false;
                tile.dragCanceled();
            }
        }
    }

    // Handle diagonal en esquina inferior derecha (chevron-down rotado -45°) para redimensionar span en editMode
    Item {
        id: resizeHandle
        z: 25
        visible: tile.interactive && tile.editMode && tile.resizable && !tile.isDragSourceGhost && !tile.isElevated
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        width: 24
        height: 24

        Image {
            id: resizeChevronIcon
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            anchors.rightMargin: 7
            anchors.bottomMargin: 6
            width: 12
            height: 12
            source: Theme.iconsPath + "chevron-down.svg"
            sourceSize: Qt.size(12, 12)
            rotation: -45
            transformOrigin: Item.Center
            opacity: (resizeMa.containsPress || resizeMa.resizing) ? 1.0 : (resizeMa.containsMouse ? 0.90 : 0.55)
            scale: (resizeMa.containsPress || resizeMa.resizing) ? 1.15 : (resizeMa.containsMouse ? 1.06 : 1.0)

            Behavior on opacity {
                enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                NumberAnimation { duration: 120 }
            }
            Behavior on scale {
                enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                NumberAnimation { duration: 120; easing.type: Easing.OutCubic }
            }

            layer.enabled: resizeHandle.visible
            layer.effect: MultiEffect {
                colorization: 1.0
                colorizationColor: tile.fgColor
            }
        }

        MouseArea {
            id: resizeMa
            anchors.fill: parent
            enabled: resizeHandle.visible
            hoverEnabled: true
            preventStealing: true
            cursorShape: Qt.SizeFDiagCursor

            property bool resizing: false
            property real _startHostX: 0
            property int _startSpan: 6
            property int _currentDesiredSpan: 6

            onPressed: mouse => {
                var host = tile.dragHost ? tile.dragHost : tile.parent;
                var pt = resizeMa.mapToItem(host, mouse.x, mouse.y);
                _startHostX = pt ? pt.x : 0;
                _startSpan = tile.span;
                _currentDesiredSpan = tile.span;
                resizing = true;
                tile.resizeStarted(tile.span);
                mouse.accepted = true;
            }
            onPositionChanged: mouse => {
                if (!resizing) return;
                var host = tile.dragHost ? tile.dragHost : tile.parent;
                var pt = resizeMa.mapToItem(host, mouse.x, mouse.y);
                var curX = pt ? pt.x : _startHostX;
                var step = Math.max(12, tile.resizeUnitStep);
                var rawSpan = _startSpan + ((curX - _startHostX) / step);
                var nextDesired = SidePanelConfig.snapResizeSpan(rawSpan, _currentDesiredSpan, tile.minSpan, tile.maxSpan);
                if (nextDesired !== _currentDesiredSpan) {
                    _currentDesiredSpan = nextDesired;
                    tile.resizeDesiredSpanChanged(nextDesired);
                }
            }
            onReleased: mouse => {
                if (!resizing) return;
                resizing = false;
                tile.resizeEnded(_currentDesiredSpan);
                mouse.accepted = true;
            }
            onCanceled: {
                if (!resizing) return;
                resizing = false;
                tile.resizeCanceled();
            }
        }
    }
}
