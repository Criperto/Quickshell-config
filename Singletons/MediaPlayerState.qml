pragma Singleton
import Quickshell
import QtQuick
import quickshell 1.0

Singleton {
    id: root

    property bool isExpanded: false
    property bool isAnimating: false

    // Coordenadas de la píldora EN PANTALLA (ya convertidas).
    // El overlay las usa directamente.
    property real pillX: 0
    property real pillY: 0
    property real pillW: 0
    property real pillH: 0
    property real pillRadius: 0
    property var targetScreen: null

    Timer {
        id: openTimer
        interval: 30
        repeat: false
        onTriggered: {
            if (isAnimating) {
                isExpanded = true
            }
        }
    }

    function toggle(pillItem, screen, barWindow) {
        if (isExpanded || isAnimating) {
            close()
        } else {
            open(pillItem, screen, barWindow)
        }
    }

    function open(pillItem, screen, barWindow) {
        openTimer.stop()
        if (pillItem) {
            // mapToItem(null) da coordenadas dentro del PanelWindow de la barra.
            var pos = pillItem.mapToItem(null, 0, 0)

            // Para top bar: la ventana empieza en y≈0 de pantalla (margins.top suele ser 0
            // cuando la barra está visible). Las coords del pill en la ventana = coords de pantalla.
            //
            // Para bottom bar: la ventana se ancla abajo. Su y=0 interno está en:
            //   screenH - barWindowH  (aprox)
            // Necesitamos sumar ese offset para obtener coords de pantalla.
            var screenY = pos.y
            if (BarStyleConfig.barAtBottom && barWindow) {
                var scr = screen || (Quickshell.screens.length > 0 ? Quickshell.screens[0] : null)
                var scrH = scr ? scr.height : 1080
                screenY = scrH - barWindow.height + pos.y
            }

            pillX = pos.x
            pillY = screenY
            pillW = pillItem.width
            pillH = pillItem.height
            pillRadius = pillItem.radius !== undefined ? pillItem.radius : (pillH / 2)
        } else {
            pillX = 100; pillY = 0; pillW = 150; pillH = 30; pillRadius = 15
        }
        targetScreen = screen || (Quickshell.screens.length > 0 ? Quickshell.screens[0] : null)
        isAnimating = true
        isExpanded = false
        openTimer.restart()
    }

    function close() {
        if (!isExpanded) return
        isAnimating = true
        isExpanded = false
    }
}
