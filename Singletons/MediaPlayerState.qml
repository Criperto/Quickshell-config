pragma Singleton
import Quickshell
import QtQuick
import quickshell 1.0

Singleton {
    id: root

    property bool isExpanded: false
    property bool isAnimating: false

    property real pillX: 0
    property real pillY: 0
    property real pillW: 0
    property real pillH: 0
    property real pillRadius: 0
    property var targetScreen: null

    function toggle(pillItem, screen) {
        if (isExpanded) {
            close()
        } else {
            open(pillItem, screen)
        }
    }

    function open(pillItem, screen) {
        if (pillItem) {
            var pos = pillItem.mapToItem(null, 0, 0)
            pillX = pos.x
            pillY = pos.y
            pillW = pillItem.width
            pillH = pillItem.height
            pillRadius = pillItem.radius !== undefined ? pillItem.radius : (pillH / 2)
        } else {
            pillX = 100
            pillY = 0
            pillW = 150
            pillH = 30
            pillRadius = 15
        }
        targetScreen = (screen !== undefined && screen !== null) ? screen : (Quickshell.screens && Quickshell.screens.length > 0 ? Quickshell.screens[0] : null)
        isAnimating = true
        isExpanded = true
    }

    function close() {
        if (!isExpanded) return
        isAnimating = true
        isExpanded = false
    }
}
