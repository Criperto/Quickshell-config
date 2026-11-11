import QtQuick
import CripertoShell 1.0

Item {
    id: root

    required property var stateRef
    anchors.fill: parent
    visible: stateRef && stateRef.guidelinesVisible && stateRef.hudVisible && !stateRef.isInteracting
    opacity: (stateRef && stateRef.guidelinesVisible && stateRef.hudVisible && !stateRef.isInteracting) ? 1.0 : 0.0

    Behavior on opacity {
        enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
        NumberAnimation { duration: 150; easing.type: Easing.OutCubic }
    }

    readonly property real w: width > 0 ? width : 1920
    readonly property real h: height > 0 ? height : 1080

    readonly property real zoom: (stateRef && stateRef.canvasZoom > 0) ? stateRef.canvasZoom : 1.0
    readonly property real lineThickness: Math.max(1, Math.round(1.0 / Math.max(0.1, zoom)))
    readonly property real extMargin: 50000 / Math.max(0.1, zoom)

    // Coordenadas de composición calculadas
    readonly property real thirdX1: w / 3.0
    readonly property real thirdX2: (w * 2.0) / 3.0
    readonly property real thirdY1: h / 3.0
    readonly property real thirdY2: (h * 2.0) / 3.0
    readonly property real centerX: w / 2.0
    readonly property real centerY: h / 2.0

    // ─────────────────────────────────────────────────────────────────────────
    // 1. ZONA SEGURA (Safe Area - Margen perimetral del 5%)
    // ─────────────────────────────────────────────────────────────────────────
    Rectangle {
        visible: root.stateRef && root.stateRef.showSafeZone
        x: Math.round(root.w * 0.05)
        y: Math.round(root.h * 0.05)
        width: Math.round(root.w * 0.90)
        height: Math.round(root.h * 0.90)
        color: "transparent"
        border.color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.20)
        border.width: root.lineThickness
        radius: 8
    }

    // ─────────────────────────────────────────────────────────────────────────
    // 2. REGLA DE TERCIOS (Rule of Thirds — Guías Infinitas de Encuadre)
    // ─────────────────────────────────────────────────────────────────────────
    // Línea Vertical 1 (33.3%)
    Rectangle {
        visible: root.stateRef && root.stateRef.showThirds
        x: Math.round(root.thirdX1 - root.lineThickness / 2)
        y: -root.extMargin
        width: root.lineThickness
        height: root.h + root.extMargin * 2
        color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.28)
        opacity: 0.70
    }

    // Línea Vertical 2 (66.6%)
    Rectangle {
        visible: root.stateRef && root.stateRef.showThirds
        x: Math.round(root.thirdX2 - root.lineThickness / 2)
        y: -root.extMargin
        width: root.lineThickness
        height: root.h + root.extMargin * 2
        color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.28)
        opacity: 0.70
    }

    // Línea Horizontal 1 (33.3%)
    Rectangle {
        visible: root.stateRef && root.stateRef.showThirds
        x: -root.extMargin
        y: Math.round(root.thirdY1 - root.lineThickness / 2)
        width: root.w + root.extMargin * 2
        height: root.lineThickness
        color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.28)
        opacity: 0.70
    }

    // Línea Horizontal 2 (66.6%)
    Rectangle {
        visible: root.stateRef && root.stateRef.showThirds
        x: -root.extMargin
        y: Math.round(root.thirdY2 - root.lineThickness / 2)
        width: root.w + root.extMargin * 2
        height: root.lineThickness
        color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.28)
        opacity: 0.70
    }

    // ─────────────────────────────────────────────────────────────────────────
    // 3. RETÍCULA Y MIRILLA CENTRAL (Center Crosshairs — Ejes Infinitos)
    // ─────────────────────────────────────────────────────────────────────────
    // Eje Central Vertical (50%)
    Rectangle {
        visible: root.stateRef && root.stateRef.showCenter
        x: Math.round(root.centerX - root.lineThickness / 2)
        y: -root.extMargin
        width: root.lineThickness
        height: root.h + root.extMargin * 2
        color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.35)
        opacity: 0.85
    }

    // Eje Central Horizontal (50%)
    Rectangle {
        visible: root.stateRef && root.stateRef.showCenter
        x: -root.extMargin
        y: Math.round(root.centerY - root.lineThickness / 2)
        width: root.w + root.extMargin * 2
        height: root.lineThickness
        color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.35)
        opacity: 0.85
    }

    // Mirilla central estilo cámara de fotografía
    Item {
        visible: root.stateRef && root.stateRef.showCenter
        x: Math.round(root.centerX - 12)
        y: Math.round(root.centerY - 12)
        width: 24
        height: 24

        Rectangle {
            anchors.centerIn: parent
            width: 10
            height: 10
            radius: 5
            color: "transparent"
            border.color: Theme.text
            border.width: 1.5
            opacity: 0.85
        }
    }

    // ─────────────────────────────────────────────────────────────────────────
    // 4. NODOS DE INTERSECCIÓN ÁUREOS / TERCIOS (+)
    // ─────────────────────────────────────────────────────────────────────────
    Repeater {
        model: root.stateRef.showThirds ? [
            { x: root.thirdX1, y: root.thirdY1 },
            { x: root.thirdX2, y: root.thirdY1 },
            { x: root.thirdX1, y: root.thirdY2 },
            { x: root.thirdX2, y: root.thirdY2 }
        ] : []

        delegate: Item {
            x: Math.round(modelData.x - 8)
            y: Math.round(modelData.y - 8)
            width: 16
            height: 16

            Rectangle {
                anchors.centerIn: parent
                width: 14
                height: 1.5
                color: Theme.text
                opacity: 0.55
            }
            Rectangle {
                anchors.centerIn: parent
                width: 1.5
                height: 14
                color: Theme.text
                opacity: 0.55
            }
        }
    }
}
