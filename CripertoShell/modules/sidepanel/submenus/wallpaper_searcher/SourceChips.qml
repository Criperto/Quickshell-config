// SourceChips.qml — Selector de proveedor con cápsula deslizante adaptada al ancho del SidePanel.

import CripertoShell 1.0
import QtQuick
import QtQuick.Layouts

Item {
    id: root
    implicitHeight: 30
    Layout.fillWidth: true

    signal providerChanged(string name)

    property int currentIdx: Math.max(0, BooruService.providerKeys.indexOf(BooruService.currentProvider))
    property var chipRefs: []

    // Actualizar el índice cuando el proveedor de BooruService cambia de manera externa
    Connections {
        target: BooruService
        function onCurrentProviderChanged() {
            root.currentIdx = Math.max(0, BooruService.providerKeys.indexOf(BooruService.currentProvider))
        }
    }

    // Indicador de cápsula deslizante activa
    Rectangle {
        id: providerIndicator
        z: 1
        height: 30
        radius: 9
        color: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.14)
        border.color: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.25)
        border.width: 1

        readonly property var activeRef: root.chipRefs[root.currentIdx] ?? null
        x: activeRef && providerRow.width > 0
           ? providerRow.mapToItem(root, activeRef.x, 0).x
           : 0
        width: activeRef ? activeRef.width : 0

        Behavior on x {
            enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
            NumberAnimation { duration: 260; easing.type: Easing.OutBack }
        }
        Behavior on width {
            enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
            NumberAnimation { duration: 200; easing.type: Easing.OutBack }
        }
    }

    RowLayout {
        id: providerRow
        anchors.fill: parent
        spacing: 4

        Repeater {
            model: BooruService.providerKeys
            delegate: Rectangle {
                id: chipItem
                required property string modelData
                required property int index

                Layout.fillWidth: true
                Layout.preferredHeight: 30
                radius: 9
                color: "transparent"

                readonly property bool active: BooruService.currentProvider === modelData

                Component.onCompleted: {
                    var refs = root.chipRefs.slice()
                    refs[index] = chipItem
                    root.chipRefs = refs
                }

                HoverHandler { id: chipHov }

                Text {
                    anchors.centerIn: parent
                    width: Math.max(20, parent.width - 6)
                    horizontalAlignment: Text.AlignHCenter
                    elide: Text.ElideRight
                    text: chipItem.modelData
                    color: chipItem.active ? Theme.readableOn(Theme.accent, Theme.surface, 4.5) : (chipHov.hovered ? Theme.text : Theme.muted)
                    font {
                        pixelSize: chipItem.width > 0 && chipItem.width < 66 ? 9 : 10
                        bold: chipItem.active
                        family: Theme.fontFamily
                    }
                    Behavior on color {
                        enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                        ColorAnimation { duration: 150 }
                    }
                }

                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        if (!chipItem.active) {
                            BooruService.currentProvider = chipItem.modelData
                            root.providerChanged(chipItem.modelData)
                            root.currentIdx = chipItem.index
                        }
                    }
                }
            }
        }
    }
}
