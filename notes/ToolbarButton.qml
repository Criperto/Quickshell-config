// ToolbarButton.qml — Botón reusable para la barra de herramientas del editor Markdown
import QtQuick
import QtQuick.Effects
import quickshell 1.0
import "."

Rectangle {
    id: root

    property string iconSource: ""
    property string textLabel: ""
    property bool underlineText: false
    property string tooltipLabel: ""
    property string tooltipShortcut: ""
    property bool active: false

    signal clicked()

    width: 30
    height: 30
    radius: 8

    color: active
        ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.28)
        : (mouseArea.containsMouse ? Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.12) : "transparent")

    Behavior on color {
        ColorAnimation { duration: 120 }
    }

    Image {
        id: iconImg
        visible: root.iconSource !== ""
        anchors.centerIn: parent
        width: 16
        height: 16
        source: root.iconSource
        sourceSize: Qt.size(16, 16)
        layer.enabled: true
        layer.effect: MultiEffect {
            colorization: 1.0
            colorizationColor: root.active ? Theme.accent : (mouseArea.containsMouse ? Theme.accent : Theme.text)
        }
    }

    Text {
        id: lblText
        visible: root.iconSource === "" && root.textLabel !== ""
        anchors.centerIn: parent
        text: root.textLabel
        font.bold: true
        font.underline: root.underlineText
        font.pixelSize: 13
        font.family: Theme.fontFamily
        color: root.active ? Theme.accent : (mouseArea.containsMouse ? Theme.accent : Theme.text)
    }

    EditorToolTip {
        label: root.tooltipLabel
        shortcut: root.tooltipShortcut
        show: mouseArea.containsMouse
    }

    MouseArea {
        id: mouseArea
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: root.clicked()
    }
}
