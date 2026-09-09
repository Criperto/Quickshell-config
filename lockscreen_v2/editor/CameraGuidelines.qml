import QtQuick
import quickshell 1.0

Item {
    id: root

    required property var stateRef
    anchors.fill: parent
    visible: stateRef.guidelinesVisible && stateRef.hudVisible
    opacity: visible ? 1.0 : 0.0

    Behavior on opacity {
        enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
        NumberAnimation { duration: 150; easing.type: Easing.OutCubic }
    }

    readonly property real w: width > 0 ? width : 1920
    readonly property real h: height > 0 ? height : 1080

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
        visible: root.stateRef.showSafeZone
        x: Math.round(root.w * 0.05)
        y: Math.round(root.h * 0.05)
        width: Math.round(root.w * 0.90)
        height: Math.round(root.h * 0.90)
        color: "transparent"
        border.color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.20)
        border.width: 1
        radius: 8
    }

    // ─────────────────────────────────────────────────────────────────────────
    // 2. REGLA DE TERCIOS (Rule of Thirds — Siempre visibles simultáneamente)
    // ─────────────────────────────────────────────────────────────────────────
    // Línea Vertical 1 (33.3%)
    Rectangle {
        visible: root.stateRef.showThirds
        x: Math.round(root.thirdX1)
        y: 0
        width: root.stateRef.snappedThirdLeft ? 2 : 1
        height: root.h
        color: root.stateRef.snappedThirdLeft
            ? Theme.accent
            : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.28)
        opacity: root.stateRef.snappedThirdLeft ? 1.0 : 0.70
    }

    // Línea Vertical 2 (66.6%)
    Rectangle {
        visible: root.stateRef.showThirds
        x: Math.round(root.thirdX2)
        y: 0
        width: root.stateRef.snappedThirdRight ? 2 : 1
        height: root.h
        color: root.stateRef.snappedThirdRight
            ? Theme.accent
            : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.28)
        opacity: root.stateRef.snappedThirdRight ? 1.0 : 0.70
    }

    // Línea Horizontal 1 (33.3%)
    Rectangle {
        visible: root.stateRef.showThirds
        x: 0
        y: Math.round(root.thirdY1)
        width: root.w
        height: root.stateRef.snappedThirdTop ? 2 : 1
        color: root.stateRef.snappedThirdTop
            ? Theme.accent
            : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.28)
        opacity: root.stateRef.snappedThirdTop ? 1.0 : 0.70
    }

    // Línea Horizontal 2 (66.6%)
    Rectangle {
        visible: root.stateRef.showThirds
        x: 0
        y: Math.round(root.thirdY2)
        width: root.w
        height: root.stateRef.snappedThirdBottom ? 2 : 1
        color: root.stateRef.snappedThirdBottom
            ? Theme.accent
            : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.28)
        opacity: root.stateRef.snappedThirdBottom ? 1.0 : 0.70
    }

    // ─────────────────────────────────────────────────────────────────────────
    // 3. RETÍCULA Y MIRILLA CENTRAL (Center Crosshairs)
    // ─────────────────────────────────────────────────────────────────────────
    // Eje Central Vertical (50%)
    Rectangle {
        visible: root.stateRef.showCenter
        x: Math.round(root.centerX)
        y: 0
        width: root.stateRef.snappedCenterX ? 2 : 1
        height: root.h
        color: root.stateRef.snappedCenterX
            ? Theme.accent
            : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.35)
        opacity: root.stateRef.snappedCenterX ? 1.0 : 0.85
    }

    // Eje Central Horizontal (50%)
    Rectangle {
        visible: root.stateRef.showCenter
        x: 0
        y: Math.round(root.centerY)
        width: root.w
        height: root.stateRef.snappedCenterY ? 2 : 1
        color: root.stateRef.snappedCenterY
            ? Theme.accent
            : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.35)
        opacity: root.stateRef.snappedCenterY ? 1.0 : 0.85
    }

    // Mirilla central estilo cámara de fotografía
    Item {
        visible: root.stateRef.showCenter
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
            border.color: (root.stateRef.snappedCenterX && root.stateRef.snappedCenterY) ? Theme.accent : Theme.text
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
