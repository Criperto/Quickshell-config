// EnergySectionHeader.qml — Encabezado estilizado para secciones de Config App.

import QtQuick
import QtQuick.Layouts
import QtQuick.Effects
import quickshell 1.0

RowLayout {
    id: root

    property string iconSource: ""
    property string title: ""
    property string extraText: ""

    Layout.fillWidth: true
    Layout.topMargin: 16
    Layout.bottomMargin: 10
    spacing: 8

    Image {
        visible: root.iconSource !== ""
        width: 14; height: 14; sourceSize: Qt.size(14, 14)
        source: root.iconSource
        layer.enabled: true
        layer.effect: MultiEffect { colorization: 1.0; colorizationColor: Theme.accent }
    }

    Text {
        text: root.title
        color: Theme.accent
        font {
            pixelSize: 10; bold: true; family: Theme.fontFamily
            capitalization: Font.AllUppercase; letterSpacing: 1.2
        }
    }

    Item { Layout.fillWidth: true }

    Text {
        visible: root.extraText !== ""
        text: root.extraText
        color: Theme.muted
        font { pixelSize: 9; family: Theme.fontFamily }
        opacity: 0.6
    }
}
