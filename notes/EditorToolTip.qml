// EditorToolTip.qml — Tooltip flotante para botones de la barra de herramientas
import QtQuick
import quickshell 1.0
import "."

Item {
    id: root
    property string label: ""
    property string shortcut: ""
    property bool show: false

    visible: show && (label !== "" || shortcut !== "")
    anchors.bottom: parent ? parent.top : undefined
    anchors.horizontalCenter: parent ? parent.horizontalCenter : undefined
    anchors.bottomMargin: 6
    z: 1000

    Rectangle {
        id: tipBg
        anchors.centerIn: parent
        width: tipCol.implicitWidth + 22
        height: tipCol.implicitHeight + 14
        radius: 8
        color: Qt.hsva(Theme.surface.hsvHue,
                       Math.min(1, Theme.surface.hsvSaturation),
                       Math.min(1, Theme.surface.hsvValue + 0.08),
                       0.95)
        border.color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.16)
        border.width: 1

        Column {
            id: tipCol
            anchors.centerIn: parent
            spacing: 3

            Text {
                text: root.label
                color: Theme.text
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontSizeCaption + 2
                font.bold: true
                visible: root.label !== ""
                anchors.horizontalCenter: parent.horizontalCenter
            }

            Text {
                text: root.shortcut
                color: Theme.muted
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontSizeCaption + 1
                visible: root.shortcut !== ""
                anchors.horizontalCenter: parent.horizontalCenter
            }
        }
    }

    width: tipBg.width
    height: tipBg.height
}
