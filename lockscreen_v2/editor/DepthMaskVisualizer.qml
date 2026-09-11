import QtQuick
import QtQuick.Shapes
import QtQuick.Layouts
import QtQuick.Effects
import quickshell 1.0

Item {
    id: root

    required property var stateRef
    property real screenWidth: 1920
    property real screenHeight: 1080

    anchors.fill: parent
    visible: root.hasActiveConnection && root.stateRef && root.stateRef.hudVisible
    z: 50 // Por encima de las guías y selección, por debajo del gizmo y paneles

    readonly property var selObj: root.stateRef ? root.stateRef.selectedObject : null

    // Detectar objeto máscara y objeto objetivo
    readonly property var maskObj: {
        if (!selObj || !root.stateRef || !root.stateRef.objects) return null
        if (selObj.isMask && selObj.maskTargetId) return selObj

        // Si el objeto seleccionado es el objetivo de alguna máscara
        for (var i = 0; i < root.stateRef.objects.length; i++) {
            var o = root.stateRef.objects[i]
            if (o.isMask && o.maskTargetId === selObj.id) {
                return o
            }
        }
        return null
    }

    readonly property var targetObj: {
        if (!maskObj || !root.stateRef) return null
        return root.stateRef.getObjectById(maskObj.maskTargetId)
    }

    readonly property bool hasActiveConnection: maskObj !== null && targetObj !== null

    // Coordenadas en pantalla
    readonly property real mX: maskObj ? Math.round((maskObj.posX_ratio ?? 0.5) * root.screenWidth) : 0
    readonly property real mY: maskObj ? Math.round((maskObj.posY_ratio ?? 0.5) * root.screenHeight) : 0

    readonly property real tX: targetObj ? Math.round((targetObj.posX_ratio ?? 0.5) * root.screenWidth) : 0
    readonly property real tY: targetObj ? Math.round((targetObj.posY_ratio ?? 0.5) * root.screenHeight) : 0

    readonly property real midX: (mX + tX) / 2
    readonly property real midY: (mY + tY) / 2

    // Curva Bézier discontinua conectora
    Shape {
        anchors.fill: parent
        layer.enabled: true
        layer.samples: 4
        visible: root.hasActiveConnection

        ShapePath {
            strokeColor: Theme.accent
            strokeWidth: 2
            strokeStyle: ShapePath.DashLine
            dashPattern: [6, 4]
            fillColor: "transparent"

            startX: root.mX
            startY: root.mY

            PathCubic {
                x: root.tX
                y: root.tY
                control1X: root.mX
                control1Y: root.midY
                control2X: root.tX
                control2Y: root.midY
            }
        }
    }

    // ── Nodo Origen: Máscara ──
    Item {
        visible: root.hasActiveConnection
        x: Math.round(root.mX - width / 2)
        y: Math.round(root.mY - height / 2)
        width: 14
        height: 14

        Rectangle {
            anchors.fill: parent
            radius: 7
            color: Theme.surface
            border.color: Theme.accent
            border.width: 2
        }

        // Pill con nombre de la máscara
        Rectangle {
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.bottom: parent.top
            anchors.bottomMargin: 4
            implicitWidth: maskLbl.implicitWidth + 10
            height: 18
            radius: 9
            color: Qt.hsva(Theme.surface.hsvHue, Theme.surface.hsvSaturation, Theme.surface.hsvValue, 0.90)
            border.color: Theme.accent
            border.width: 1

            Text {
                id: maskLbl
                anchors.centerIn: parent
                text: "✂ " + (root.maskObj ? (root.maskObj.name || "Máscara") : "")
                color: Theme.accent
                font { family: Theme.fontFamily; pixelSize: 9; bold: true }
            }
        }
    }

    // ── Nodo Destino: Objetivo ──
    Item {
        visible: root.hasActiveConnection
        x: Math.round(root.tX - width / 2)
        y: Math.round(root.tY - height / 2)
        width: 14
        height: 14

        Rectangle {
            anchors.fill: parent
            radius: 7
            color: Theme.surface
            border.color: Theme.accent
            border.width: 2
        }

        // Pill con nombre del objetivo
        Rectangle {
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.top: parent.bottom
            anchors.topMargin: 4
            implicitWidth: targetLbl.implicitWidth + 10
            height: 18
            radius: 9
            color: Qt.hsva(Theme.surface.hsvHue, Theme.surface.hsvSaturation, Theme.surface.hsvValue, 0.90)
            border.color: Theme.accent
            border.width: 1

            Text {
                id: targetLbl
                anchors.centerIn: parent
                text: "🎯 " + (root.targetObj ? (root.targetObj.name || "Objetivo") : "")
                color: Theme.accent
                font { family: Theme.fontFamily; pixelSize: 9; bold: true }
            }
        }
    }

    // ── Badge Central en Punto Medio ──
    Rectangle {
        visible: root.hasActiveConnection
        x: Math.round(root.midX - width / 2)
        y: Math.round(root.midY - height / 2)
        implicitWidth: midRow.implicitWidth + 16
        height: 24
        radius: 12
        color: Qt.hsva(Theme.surface.hsvHue, Theme.surface.hsvSaturation, Math.min(1, Theme.surface.hsvValue + 0.05), 0.95)
        border.color: Theme.accent
        border.width: 1

        layer.enabled: true
        layer.effect: MultiEffect {
            shadowEnabled: true
            shadowColor: "#80000000"
            shadowBlur: 0.5
            shadowVerticalOffset: 4
            shadowHorizontalOffset: 0
        }

        RowLayout {
            id: midRow
            anchors.centerIn: parent
            spacing: 6

            Image {
                source: Theme.iconsPath + "adjust.svg"
                sourceSize: Qt.size(12, 12)
                Layout.preferredWidth: 12
                Layout.preferredHeight: 12
                fillMode: Image.PreserveAspectFit
                layer.enabled: true
                layer.effect: MultiEffect {
                    colorization: 1.0
                    colorizationColor: Theme.accent
                }
            }

            Text {
                text: "Máscara de Profundidad"
                color: Theme.text
                font { family: Theme.fontFamily; pixelSize: 10; bold: true }
            }
        }
    }
}
