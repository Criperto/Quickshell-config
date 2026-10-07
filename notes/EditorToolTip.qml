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
        width: tipCol.implicitWidth + 16
        height: tipCol.implicitHeight + 10
        radius: 7
        color: Qt.rgba(0.08, 0.08, 0.12, 0.97)
        border.color: Qt.rgba(1, 1, 1, 0.08)
        border.width: 1

        Column {
            id: tipCol
            anchors.centerIn: parent
            spacing: 2

            Text {
                text: root.label
                color: "white"
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontSizeCaption
                visible: root.label !== ""
                anchors.horizontalCenter: parent.horizontalCenter
            }

            Text {
                text: root.shortcut
                color: Qt.rgba(1, 1, 1, 0.55)
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontSizeCaption - 1
                visible: root.shortcut !== ""
                anchors.horizontalCenter: parent.horizontalCenter
            }
        }
    }

    width: tipBg.width
    height: tipBg.height
}
