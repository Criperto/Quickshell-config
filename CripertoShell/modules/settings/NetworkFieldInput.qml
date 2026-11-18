import QtQuick
import QtQuick.Layouts
import CripertoShell 1.0

Rectangle {
    id: fieldRoot

    property alias text: input.text
    property string placeholderText: ""
    property string fontFamily: Theme.fontFamily
    property bool enabled: true
    property var contextMenu: null
    signal accepted()
    signal escaped()

    function focusInput() {
        input.forceActiveFocus();
    }

    Layout.fillWidth: true
    implicitHeight: 30
    radius: 6
    color: "transparent"
    opacity: fieldRoot.enabled ? 1.0 : 0.5
    border.color: input.activeFocus
        ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.75)
        : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.12)
    border.width: 1

    TextInput {
        id: input
        anchors.fill: parent
        anchors.leftMargin: 10
        anchors.rightMargin: 10
        verticalAlignment: TextInput.AlignVCenter
        color: Theme.text
        enabled: fieldRoot.enabled
        clip: true
        CustomTextCursor {}

        font {
            pixelSize: 12
            family: fieldRoot.fontFamily
        }

        Keys.onReturnPressed: fieldRoot.accepted()
        Keys.onEnterPressed: fieldRoot.accepted()
        Keys.onEscapePressed: fieldRoot.escaped()

        Text {
            visible: input.text === "" && fieldRoot.placeholderText !== ""
            anchors.verticalCenter: parent.verticalCenter
            anchors.left: parent.left
            anchors.right: parent.right
            elide: Text.ElideRight
            text: fieldRoot.placeholderText
            color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.35)
            font {
                pixelSize: 11
                family: Theme.fontFamily
            }
        }

        MouseArea {
            anchors.fill: parent
            acceptedButtons: Qt.RightButton
            onClicked: (mouse) => {
                if (mouse.button === Qt.RightButton && fieldRoot.contextMenu) {
                    fieldRoot.contextMenu.open(input);
                }
            }
        }
    }
}
