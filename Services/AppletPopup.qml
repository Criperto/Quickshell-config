import QtQuick
import Quickshell
import Quickshell.Wayland
import Quickshell.Widgets
import ".."

LazyLoader {
    id: root

    property string appletName
    property Component contentComponent
    property Component overlayComponent: null
    property color morphBgColor: BarStyleConfig.appletBgColor

    property bool blockDismiss: false
    property bool proximityXOnly: false
    property Item cardItem: null
    property int keyboardFocus: WlrKeyboardFocus.None
    property real maxMorphDistance: 450

    property real morphX: 0
    property real morphY: 0

    active: AppletManager.current === appletName || AppletManager.previous === appletName

    PanelWindow {
        id: win

        screen: AppletManager.anchorScreen ?? Quickshell.screens[0]



        WlrLayershell.namespace:     appletName + "_applet"
        WlrLayershell.layer:         WlrLayer.Overlay
        WlrLayershell.keyboardFocus: root.keyboardFocus

        anchors.top:    true
        anchors.bottom: true
        anchors.left:   true
        anchors.right:  true
        exclusiveZone:  0
        color:          "transparent"

        readonly property real _sideMargin: 8
        function clampX(rawX, w) {
            return Math.max(_sideMargin,
                   Math.min(width - w - _sideMargin, rawX))
        }

        readonly property real effectiveAnchorX:
            AppletManager.current === appletName
                ? AppletManager.anchorX
                : AppletManager.prevAnchorX

        Timer {
            id: _proximityGuard
            interval: 300
            running: false
            repeat: false
        }

        Connections {
            target: AppletManager
            function onCurrentChanged() {
                if (AppletManager.current === appletName) _proximityGuard.restart()
            }
        }

        MouseArea {
            anchors.fill: parent
            z: 0
            hoverEnabled: true
            acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton

            readonly property real _marg: Math.max(80, Math.min(parent.width, parent.height) * 0.10)

            function _checkProx(mx, my) {
                if (root.blockDismiss) return
                if (_proximityGuard.running) return
                if (morphBg.width <= 0 || morphBg.height <= 0) return

                var minX = morphBg.x - _marg
                var maxX = morphBg.x + morphBg.width  + _marg
                var minY = morphBg.y - _marg
                var maxY = morphBg.y + morphBg.height + _marg

                if (AppletManager.barAtBottom) {
                    maxY = parent.height
                } else {
                    minY = 0
                }

                var inZone = root.proximityXOnly
                    ? (mx >= minX && mx <= maxX)
                    : (mx >= minX && mx <= maxX && my >= minY && my <= maxY)
                if (!inZone) AppletManager.close()
            }

            onPositionChanged: (mouse) => _checkProx(mouse.x, mouse.y)
            onClicked: AppletManager.close()
        }

        ClippingRectangle {
            id: morphBg

            anchors.top:          AppletManager.barAtBottom ? undefined : parent.top
            anchors.bottom:       AppletManager.barAtBottom ? parent.bottom : undefined
            anchors.topMargin:    AppletManager.barAtBottom ? 0 : (win.margins.top + AppletManager.barTopOffset + 5)
            anchors.bottomMargin: AppletManager.barAtBottom ? (win.margins.bottom + AppletManager.barBottomOffset + 5) : 0

            radius: 16
            color: root.morphBgColor

            property bool skipAnim: true
            property bool _rebound: false

            // Ancla de X animada independientemente para guiar el posicionamiento reactivo
            property real animatedAnchorX: AppletManager.anchorX
            Behavior on animatedAnchorX {
                enabled: !GamemodeService.gamemodeActive && (!morphBg.skipAnim)
                // spring alto + damping cerca de 1 (su rango útil es 0-1) = asentamiento
                // rápido y casi sin rebote, similar al NumberAnimation de 260ms OutCubic,
                // pero re-apunta suavemente si el target cambia a mitad de camino.
                SpringAnimation { spring: 18; damping: 0.92; mass: 0.7 }
            }

            function rebindWhenReady() {
                if (_rebound || parent.width <= 0 || !root.cardItem)
                    return ;

                _rebound = true;

                var sameScreen = AppletManager.prevAnchorScreen === AppletManager.anchorScreen;
                var dist = Math.abs(AppletManager.anchorX - AppletManager.prevAnchorX);
                var closeEnough = sameScreen && (dist < root.maxMorphDistance);
                var hasPrev = AppletManager.prevAnchorX > 0 && closeEnough;

                if (hasPrev) {
                    skipAnim = false;
                }

                width = Qt.binding(function() { return root.cardItem.width; });
                height = Qt.binding(function() { return root.cardItem.height; });
                animatedAnchorX = Qt.binding(function() { return AppletManager.anchorX; });
                x = Qt.binding(function() {
                    return win.clampX(animatedAnchorX - width / 2, width);
                });

                if (!hasPrev) {
                    skipAnim = false;
                }
            }

            Component.onCompleted: {
                var sameScreen = AppletManager.prevAnchorScreen === AppletManager.anchorScreen;
                var dist = Math.abs(AppletManager.anchorX - AppletManager.prevAnchorX);
                var closeEnough = sameScreen && (dist < root.maxMorphDistance);
                var hasPrev = AppletManager.prevAnchorX > 0 && closeEnough;

                if (root.cardItem) {
                    width = hasPrev ? AppletManager.prevCardWidth : root.cardItem.width;
                    height = hasPrev ? AppletManager.prevCardHeight : root.cardItem.height;
                }

                animatedAnchorX = hasPrev ? AppletManager.prevAnchorX : AppletManager.anchorX;

                // Inicialización directa (sin animaciones iniciales molestas)
                var startAnchor = hasPrev ? AppletManager.prevAnchorX : AppletManager.anchorX;
                x = win.clampX(startAnchor - width / 2, width);

                rebindWhenReady();
            }

            Connections {
                target: morphBg.parent
                function onWidthChanged() {
                    morphBg.rebindWhenReady();
                }
            }

            Behavior on width {
                enabled: !GamemodeService.gamemodeActive && (!morphBg.skipAnim)
                SpringAnimation { spring: 18; damping: 0.92; mass: 0.7 }
            }

            Behavior on height {
                enabled: !GamemodeService.gamemodeActive && (!morphBg.skipAnim)
                SpringAnimation { spring: 18; damping: 0.92; mass: 0.7 }
            }

            Loader {
                id: cardLoader
                anchors.left: parent.left
                anchors.top: parent.top
                sourceComponent: root.contentComponent
                onLoaded: {
                    root.cardItem = item;
                    morphBg.rebindWhenReady();
                }
                onItemChanged: {
                    if (!item) root.cardItem = null;
                }
            }
            onXChanged: root.morphX = x
            onYChanged: root.morphY = y
        }

        Loader {
            id: overlayLoader
            sourceComponent: root.overlayComponent
        }
    }
}
