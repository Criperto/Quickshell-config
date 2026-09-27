// ThisPCToken.qml — Token de componente de hardware para la mesa 2.5D.
// Soporta animación de tirada (toss), arrastre (drag & drop), tooltip
// en hover y fijación permanente (pin) con clic.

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
    property bool pinned: false

    width: 116
    height: 84
    z: isDragging ? 200 : (pinned ? 150 : (isHovered ? 100 : (10 + tokenIndex)))

    // Animación de tirada inicial (toss)
    ParallelAnimation {
        id: tossAnim
        running: false

        SequentialAnimation {
            PauseAnimation {
                duration: (Theme.animationsEnabled && !GamemodeService.gamemodeActive) ? Math.min(500, root.tokenIndex * 55) : 0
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
            root.y = root.targetY + 220
            root.scale = 0.35
            root.rotation = root.targetRot - 40
            root.opacity = 0
            tossAnim.restart()
        }
    }

    // Tarjeta visual del token
    Rectangle {
        id: cardBg
        anchors.fill: parent
        radius: 14

        color: root.isDragging
            ? Qt.hsva(Theme.surface.hsvHue, Math.min(1, Theme.surface.hsvSaturation), Math.min(1, Theme.surface.hsvValue + 0.12), 0.95)
            : root.pinned
                ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.22)
                : root.isHovered
                    ? Qt.hsva(Theme.surface.hsvHue, Math.min(1, Theme.surface.hsvSaturation), Math.min(1, Theme.surface.hsvValue + 0.08), 0.85)
                    : Qt.hsva(Theme.surface.hsvHue, Math.min(1, Theme.surface.hsvSaturation), Math.min(1, Theme.surface.hsvValue + 0.04), 0.65)

        border.color: root.isDragging || root.pinned
            ? Theme.accent
            : root.isHovered
                ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.5)
                : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.16)
        border.width: root.pinned || root.isDragging ? 1.5 : 1

        scale: root.isDragging ? 1.08 : (root.isHovered ? 1.04 : 1.0)
        Behavior on scale {
            enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
            NumberAnimation { duration: 140; easing.type: Easing.OutQuad }
        }
        Behavior on color {
            enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
            ColorAnimation { duration: 140 }
        }
        Behavior on border.color {
            enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
            ColorAnimation { duration: 140 }
        }

        // Sombra de elevación sutil
        layer.enabled: root.isDragging || root.isHovered || root.pinned
        layer.effect: MultiEffect {
            shadowEnabled: true
            shadowColor: Qt.rgba(0, 0, 0, root.isDragging ? 0.55 : 0.35)
            shadowBlur: root.isDragging ? 0.8 : 0.5
            shadowVerticalOffset: root.isDragging ? 6 : 3
            shadowHorizontalOffset: 0
        }

        ColumnLayout {
            anchors.fill: parent
            anchors.margins: 8
            spacing: 3

            // Ícono + Indicador de Pin
            RowLayout {
                Layout.fillWidth: true
                spacing: 6

                Image {
                    Layout.preferredWidth: 32
                    Layout.preferredHeight: 32
                    source: root.tokenIcon
                    sourceSize: Qt.size(32, 32)
                    fillMode: Image.PreserveAspectFit
                    layer.enabled: true
                    layer.effect: MultiEffect {
                        colorization: 1
                        colorizationColor: root.pinned ? Theme.accent : Theme.text
                    }
                }

                Item { Layout.fillWidth: true }

                // Indicador cuando está fijado (pinned)
                Rectangle {
                    visible: root.pinned
                    width: 7
                    height: 7
                    radius: 3.5
                    color: Theme.accent
                }
            }

            // Título
            Text {
                Layout.fillWidth: true
                text: root.tokenTitle
                color: root.pinned ? Theme.accent : Theme.text
                elide: Text.ElideRight
                font {
                    pixelSize: 11
                    bold: true
                    family: Theme.fontFamilyDisplay
                }
            }

            // Subtítulo
            Text {
                Layout.fillWidth: true
                text: root.tokenSubtitle
                color: Theme.muted
                elide: Text.ElideRight
                font {
                    pixelSize: 9
                    family: Theme.fontFamily
                }
            }
        }
    }

    // Área interactiva de arrastre y clic
    MouseArea {
        id: dragArea
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: drag.active ? Qt.ClosedHandCursor : Qt.PointingHandCursor

        drag.target: root
        drag.axis: Drag.XAndYAxis
        drag.minimumX: 10
        drag.maximumX: root.parent ? Math.max(10, root.parent.width - root.width - 10) : 1000
        drag.minimumY: 10
        drag.maximumY: root.parent ? Math.max(10, root.parent.height - root.height - 10) : 800

        onClicked: {
            root.pinned = !root.pinned
        }
    }

    // ── Tooltip Flotante de Especificaciones ────────────────────────────────
    Item {
        id: tooltipContainer
        visible: (root.isHovered || root.pinned) && !root.isDragging
        z: 300

        // Se ancla arriba del token y se contra-rota para que quede siempre horizontal y legible
        x: (root.width - width) / 2
        y: -height - 10
        width: Math.max(200, specCol.implicitWidth + 20)
        height: specCol.implicitHeight + 18

        rotation: -root.rotation
        transformOrigin: Item.BottomCenter

        opacity: visible ? 1.0 : 0.0
        Behavior on opacity {
            enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
            NumberAnimation { duration: 150 }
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
