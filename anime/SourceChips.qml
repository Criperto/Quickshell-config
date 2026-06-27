// SourceChips.qml — Rediseño Premium de los controles de selección de fuente y NSFW.
//
// Incorpora:
//   • Indicador deslizante estilo capsule con física elástica (Easing.OutBack).
//   • Toggle NSFW con "Squash and Stretch" (estiramiento orgánico al pulsar).
//   • Estética bento-dashboard limpia alineada con kitchen-sink-v2.qml.

import "."
import quickshell 1.0
import QtQuick
import QtQuick.Layouts

RowLayout {
    id: root
    spacing: 8

    signal providerChanged(string name)
    signal nsfwChanged(bool value)

    // Contenedor deslizable estilo Bento para Proveedores
    Item {
        id: providerContainer
        Layout.preferredWidth: 460
        Layout.preferredHeight: 30

        property int currentIdx: Math.max(0, BooruService.providerKeys.indexOf(BooruService.currentProvider))
        property var chipRefs: []

        // Actualizar el índice cuando el proveedor de BooruService cambia de manera externa
        Connections {
            target: BooruService
            function onCurrentProviderChanged() {
                providerContainer.currentIdx = Math.max(0, BooruService.providerKeys.indexOf(BooruService.currentProvider))
            }
        }

        // Indicador de cápsula deslizante activa
        Rectangle {
            id: providerIndicator
            z: 1
            height: 30; radius: 9
            color: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.14)
            border.color: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.25)
            border.width: 1

            readonly property var activeRef: providerContainer.chipRefs[providerContainer.currentIdx] ?? null
            x: activeRef && providerRow.width > 0
               ? providerRow.mapToItem(providerContainer, activeRef.x, 0).x
               : 0
            width: activeRef ? activeRef.width : 0

            Behavior on x     {
                enabled: !GamemodeService.gamemodeActive
                 NumberAnimation { duration: 260; easing.type: Easing.OutBack } }
            Behavior on width {
                enabled: !GamemodeService.gamemodeActive
                 NumberAnimation { duration: 200; easing.type: Easing.OutBack } }
        }

        RowLayout {
            id: providerRow
            anchors.fill: parent
            spacing: 4

            Repeater {
                model: BooruService.providerKeys
                delegate: Rectangle {
                    id: chipItem
                    Layout.fillWidth: true
                    height: 30; radius: 9
                    color: "transparent"

                    readonly property bool active: BooruService.currentProvider === modelData

                    Component.onCompleted: {
                        var refs = providerContainer.chipRefs.slice()
                        refs[index] = chipItem
                        providerContainer.chipRefs = refs
                    }

                    HoverHandler { id: chipHov }

                    Text {
                        anchors.centerIn: parent
                        text: modelData
                        color: chipItem.active ? Theme.accent : (chipHov.hovered ? Theme.text : Theme.muted)
                        font {
                            pixelSize: 11
                            bold: chipItem.active
                            family: Theme.fontFamily
                        }
                        Behavior on color {
                            enabled: !GamemodeService.gamemodeActive
                             ColorAnimation { duration: 150 } }
                    }

                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            if (!chipItem.active) {
                                BooruService.currentProvider = modelData
                                root.providerChanged(modelData)
                                providerContainer.currentIdx = index
                            }
                        }
                    }
                }
            }
        }
    }

    Item { Layout.fillWidth: true }

    // ── Toggle NSFW (Fluid/Squishy Switch) ──────────────────────────────────
    RowLayout {
        spacing: 10

        Text {
            text: "NSFW"
            color: BooruService.allowNsfw ? Theme.warning : Theme.muted
            font {
                pixelSize: 11
                bold: true
                family: Theme.fontFamily
                letterSpacing: 0.8
                capitalization: Font.AllUppercase
            }
            Behavior on color {
                enabled: !GamemodeService.gamemodeActive
                 ColorAnimation { duration: 150 } }
        }

        Rectangle {
            id: track
            width: 42; height: 22; radius: 11
            color: BooruService.allowNsfw
                ? Qt.hsva(Theme.warning.hsvHue, Theme.warning.hsvSaturation, Theme.warning.hsvValue, 0.70)
                : Qt.hsva(Theme.muted.hsvHue, Theme.muted.hsvSaturation, Theme.muted.hsvValue, 0.35)
            Behavior on color {
                enabled: !GamemodeService.gamemodeActive
                 ColorAnimation { duration: 220 } }

            // Thumb con Squash & Stretch
            Rectangle {
                id: thumb
                width: toggleMouse.pressed ? 20 : 16
                height: 16; radius: 8; color: Theme.text
                anchors.verticalCenter: parent.verticalCenter
                x: BooruService.allowNsfw ? parent.width - width - 3 : 3

                Behavior on x {
                    enabled: !GamemodeService.gamemodeActive
                     NumberAnimation { duration: 250; easing.type: Easing.OutBack } }
                Behavior on width {
                    enabled: !GamemodeService.gamemodeActive
                     NumberAnimation { duration: 150; easing.type: Easing.OutCubic } }
            }

            MouseArea {
                id: toggleMouse
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                onClicked: {
                    BooruService.allowNsfw = !BooruService.allowNsfw
                    root.nsfwChanged(BooruService.allowNsfw)
                }
            }
        }
    }
}
