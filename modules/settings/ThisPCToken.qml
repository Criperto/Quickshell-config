// ThisPCToken.qml — Ícono SVG puro sobre la mesa 2.5D.
// Sin fondos de tarjeta ni textos estáticos. Arrastrable con clic izquierdo,
// rotable en 360° con clic derecho sostenido, y tooltip fijable con clic izquierdo.

import QtQuick
import QtQuick.Controls
import QtQuick.Effects
import QtQuick.Layouts
import Quickshell
import quickshell 1.0

Item {
    id: root

    property string tokenIcon: "settings.svg"
    property string tokenTitle: ""
    property string tokenSubtitle: ""
    property var    tokenRows: [] // [{ label, value }]

    property real targetX: 0
    property real targetY: 0
    property real targetRot: 0
    property int  tokenIndex: 0
    property bool tossTrigger: false

    property bool isHovered: dragArea.containsMouse
    property bool isDragging: dragArea.drag.active
    property bool isRotating: false
    property bool pinned: false

    // Estado interno para rotación con clic derecho
    property real _rotStartAngle: 0
    property real _mouseStartAngle: 0

    width: 60
    height: 60
    z: (isDragging || isRotating) ? 200 : (pinned ? 150 : (isHovered ? 100 : (10 + tokenIndex)))

    // Animación de tirada inicial (toss)
    ParallelAnimation {
        id: tossAnim
        running: false

        SequentialAnimation {
            PauseAnimation {
                duration: (Theme.animationsEnabled && !GamemodeService.gamemodeActive) ? Math.min(500, root.tokenIndex * 50) : 0
            }
            ParallelAnimation {
                NumberAnimation {
                    target: root
                    property: "y"
                    to: root.targetY
                    duration: (Theme.animationsEnabled && !GamemodeService.gamemodeActive) ? 460 : 0
                    easing.type: Easing.OutBack
                    easing.overshoot: 1.2
                }
                NumberAnimation {
                    target: root
                    property: "scale"
                    to: 1.0
                    duration: (Theme.animationsEnabled && !GamemodeService.gamemodeActive) ? 420 : 0
                    easing.type: Easing.OutBack
                    easing.overshoot: 1.15
                }
                NumberAnimation {
                    target: root
                    property: "rotation"
                    to: root.targetRot
                    duration: (Theme.animationsEnabled && !GamemodeService.gamemodeActive) ? 460 : 0
                    easing.type: Easing.OutQuad
                }
                NumberAnimation {
                    target: root
                    property: "opacity"
                    to: 1.0
                    duration: (Theme.animationsEnabled && !GamemodeService.gamemodeActive) ? 220 : 0
                    easing.type: Easing.OutQuad
                }
            }
        }
    }

    onTossTriggerChanged: {
        if (tossTrigger) {
            root.x = root.targetX
            root.y = root.targetY + 200
            root.scale = 0.35
            root.rotation = root.targetRot - 45
            root.opacity = 0
            tossAnim.restart()
        }
    }

    // ── Ícono SVG Puro (Literalmente solo el SVG) ───────────────────────────
    Image {
        id: iconImg
        anchors.fill: parent
        source: root.tokenIcon
        sourceSize: Qt.size(64, 64)
        fillMode: Image.PreserveAspectFit

        layer.enabled: true
        layer.effect: MultiEffect {
            colorization: 1
            colorizationColor: (root.isHovered || root.pinned || root.isDragging || root.isRotating)
                ? Theme.accent
                : Theme.text

            shadowEnabled: true
            shadowBlur: (root.isDragging || root.isRotating) ? 0.75 : (root.isHovered ? 0.55 : 0.35)
            shadowVerticalOffset: (root.isDragging || root.isRotating) ? 6 : 2
            shadowHorizontalOffset: 0
            shadowColor: Qt.rgba(0, 0, 0, (root.isDragging || root.isRotating) ? 0.6 : 0.35)
        }

        scale: (root.isDragging || root.isRotating) ? 1.15 : (root.isHovered ? 1.08 : 1.0)
        Behavior on scale {
            enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
            NumberAnimation { duration: 120; easing.type: Easing.OutQuad }
        }
    }

    // Indicador sutil de fijado (pin) en la esquina
    Rectangle {
        visible: root.pinned
        anchors.top: parent.top
        anchors.right: parent.right
        width: 8
        height: 8
        radius: 4
        color: Theme.accent
        border.color: Theme.surface
        border.width: 1
    }

    // ── Área interactiva: Clic Izquierdo (Mover/Pin) y Clic Derecho (Rotar) ─
    MouseArea {
        id: dragArea
        anchors.fill: parent
        hoverEnabled: true
        acceptedButtons: Qt.LeftButton | Qt.RightButton

        cursorShape: root.isRotating
            ? Qt.SizeAllCursor
            : (drag.active ? Qt.ClosedHandCursor : Qt.PointingHandCursor)

        drag.target: (pressedButtons & Qt.LeftButton) ? root : null
        drag.axis: Drag.XAndYAxis
        drag.minimumX: 10
        drag.maximumX: root.parent ? Math.max(10, root.parent.width - root.width - 10) : 1000
        drag.minimumY: 10
        drag.maximumY: root.parent ? Math.max(10, root.parent.height - root.height - 10) : 800

        onPressed: (mouse) => {
            if (mouse.button === Qt.RightButton) {
                root.isRotating = true
                root._rotStartAngle = root.rotation
                var cx = root.width / 2
                var cy = root.height / 2
                root._mouseStartAngle = Math.atan2(mouse.y - cy, mouse.x - cx) * 180 / Math.PI
            }
        }

        onPositionChanged: (mouse) => {
            if (root.isRotating && (mouse.buttons & Qt.RightButton)) {
                var cx = root.width / 2
                var cy = root.height / 2
                var curAngle = Math.atan2(mouse.y - cy, mouse.x - cx) * 180 / Math.PI
                var delta = curAngle - root._mouseStartAngle
                root.rotation = Math.round(root._rotStartAngle + delta)
            }
        }

        onReleased: (mouse) => {
            if (mouse.button === Qt.RightButton) {
                root.isRotating = false
            }
        }

        onClicked: (mouse) => {
            if (mouse.button === Qt.LeftButton) {
                root.pinned = !root.pinned
            }
        }
    }

    // ── Tooltip Flotante de Especificaciones ────────────────────────────────
    Item {
        id: tooltipContainer
        visible: (root.isHovered || root.pinned) && !root.isDragging && !root.isRotating
        z: 300

        x: (root.width - width) / 2
        y: -height - 10
        width: Math.max(200, specCol.implicitWidth + 20)
        height: specCol.implicitHeight + 18

        rotation: -root.rotation
        transformOrigin: Item.BottomCenter

        opacity: visible ? 1.0 : 0.0
        Behavior on opacity {
            enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
            NumberAnimation { duration: 140 }
        }

        Rectangle {
            anchors.fill: parent
            radius: 10
            color: Qt.hsva(Theme.surface.hsvHue, Math.min(1, Theme.surface.hsvSaturation), Math.min(1, Theme.surface.hsvValue + 0.07), 0.96)
            border.color: root.pinned
                ? Theme.accent
                : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.20)
            border.width: root.pinned ? 1.5 : 1

            layer.enabled: true
            layer.effect: MultiEffect {
                shadowEnabled: true
                shadowColor: Qt.rgba(0, 0, 0, 0.5)
                shadowBlur: 0.6
                shadowVerticalOffset: 4
            }

            ColumnLayout {
                id: specCol
                anchors.fill: parent
                anchors.margins: 10
                spacing: 5

                // Cabecera del Tooltip
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 6

                    Text {
                        Layout.fillWidth: true
                        text: root.tokenTitle
                        color: Theme.accent
                        font {
                            pixelSize: 11
                            bold: true
                            family: Theme.fontFamilyDisplay
                        }
                        elide: Text.ElideRight
                    }

                    Text {
                        text: root.pinned ? I18n.t("config.about.pinned", "Fijado") : I18n.t("config.about.click_to_pin", "Clic fija")
                        color: Theme.muted
                        font {
                            pixelSize: 9
                            family: Theme.fontFamily
                        }
                    }
                }

                Rectangle {
                    Layout.fillWidth: true
                    height: 1
                    color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.08)
                }

                // Filas de Especificaciones
                Repeater {
                    model: root.tokenRows

                    delegate: RowLayout {
                        required property var modelData
                        Layout.fillWidth: true
                        spacing: 8

                        Text {
                            Layout.preferredWidth: 105
                            text: modelData.label || ""
                            color: Theme.muted
                            elide: Text.ElideRight
                            font {
                                pixelSize: 10
                                family: Theme.fontFamily
                            }
                        }

                        Text {
                            Layout.fillWidth: true
                            text: modelData.value || "—"
                            color: Theme.text
                            wrapMode: Text.WrapAtWordBoundaryOrAnywhere
                            font {
                                pixelSize: 10
                                family: Theme.fontFamilyMonospace
                            }
                        }
                    }
                }
            }
        }
    }
}
