pragma Singleton
import Quickshell
import Quickshell.Hyprland
import QtQuick
import quickshell 1.0

Singleton {
    id: root

    property bool isExpanded: false
    property bool isAnimating: false
    property bool isOpening: false

    // Coordenadas de la píldora EN PANTALLA (ya convertidas).
    // El overlay las usa directamente.
    property real pillX: 0
    property real pillY: 0
    property real pillW: 0
    property real pillH: 0
    property real pillRadius: 0
    property var targetScreen: null

    function resolveFocusedScreen(): ShellScreen {
        if (Hyprland.focusedMonitor && Hyprland.focusedMonitor.name && Quickshell.screens) {
            var found = Quickshell.screens.find(s => s.name === Hyprland.focusedMonitor.name);
            if (found) return found;
        }
        return (Quickshell.screens && Quickshell.screens.length > 0) ? Quickshell.screens[0] : null;
    }

    Timer {
        id: openTimer
        interval: 30
        repeat: false
        onTriggered: {
            if (isAnimating) {
                isOpening = false
                isExpanded = true
            }
        }
    }

    function toggle(pillItem, screen, barWindow) {
        var resolvedScreen = screen || resolveFocusedScreen()
        if (isExpanded || isAnimating) {
            if (targetScreen && resolvedScreen && targetScreen.name !== resolvedScreen.name) {
                open(pillItem, resolvedScreen, barWindow)
                return
            }
            close()
        } else {
            open(pillItem, resolvedScreen, barWindow)
        }
    }

    function open(pillItem, screen, barWindow) {
        openTimer.stop()
        var resolvedScreen = screen || resolveFocusedScreen()
        if (pillItem) {
            // mapToItem(null) da coordenadas dentro del PanelWindow de la barra.
            var pos = pillItem.mapToItem(null, 0, 0)
            var screenX = pos.x
            var screenY = pos.y

            if (barWindow) {
                var topMargin = (barWindow.WlrLayershell && barWindow.WlrLayershell.margins)
                    ? (barWindow.WlrLayershell.margins.top || 0) : 0
                var botMargin = (barWindow.WlrLayershell && barWindow.WlrLayershell.margins)
                    ? (barWindow.WlrLayershell.margins.bottom || 0) : 0

                if (BarStyleConfig.barAtBottom) {
                    var scrH = resolvedScreen ? resolvedScreen.height : 1080
                    screenY = scrH - barWindow.height - botMargin + pos.y
                } else {
                    screenY = pos.y + topMargin
                }
            }

            pillX = screenX
            pillY = screenY
            pillW = pillItem.width
            pillH = pillItem.height
            pillRadius = pillItem.radius !== undefined ? pillItem.radius : (pillH / 2)
        } else if (pillW <= 0) {
            pillX = 100; pillY = 0; pillW = 150; pillH = 30; pillRadius = 15
        }
        targetScreen = resolvedScreen
        isOpening = true
        isAnimating = true
        isExpanded = false
        openTimer.restart()
    }

    function close() {
        openTimer.stop()
        if (!isExpanded && !isAnimating) return
        isOpening = false
        isAnimating = true
        isExpanded = false
    }
}
