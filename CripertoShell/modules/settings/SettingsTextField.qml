import QtQuick
import QtQuick.Layouts
import CripertoShell 1.0

ColumnLayout {
    id: root

    property string title: ""
    property string comment: ""
    property string value: ""
    property string placeholder: ""
    property bool active: true
    property bool clearable: true
    property bool uppercaseTitle: true
    property var contextMenu: null

    signal committed(string newValue)
    signal edited(string newValue)

    Layout.fillWidth: true
    width: parent ? parent.width : implicitWidth
    spacing: 4

    onValueChanged: {
        if (input.text !== value && !input.activeFocus) input.text = value;
    }

    Text {
        visible: root.title !== ""
        text: root.title
        color: Theme.muted
        opacity: root.active ? 1.0 : 0.5
        font {
            pixelSize: Theme.fontSizeBodySecondary
            family: Theme.fontFamily
            capitalization: root.uppercaseTitle ? Font.AllUppercase : Font.MixedCase
            letterSpacing: root.uppercaseTitle ? 0.8 : 0
        }
    }

    Rectangle {
        Layout.fillWidth: true
        implicitHeight: 36
        radius: 10
        opacity: root.active ? 1.0 : 0.45
        color: Qt.hsva(Theme.surface.hsvHue, Math.min(1, Theme.surface.hsvSaturation), Math.min(1, Theme.surface.hsvValue + 0.04), 0.35)
        border.color: input.activeFocus
            ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.65)
            : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.12)
        border.width: 1

        RowLayout {
            anchors.fill: parent
            anchors.leftMargin: 10
            anchors.rightMargin: 8
            spacing: 8

            Item {
                Layout.fillWidth: true
                Layout.fillHeight: true

                TextInput {
                    id: input
                    anchors.fill: parent
                    verticalAlignment: TextInput.AlignVCenter
                    color: root.active ? Theme.text : Theme.muted
                    text: root.value
                    clip: true
                    readOnly: !root.active
                    selectByMouse: root.active
                    CustomTextCursor {}
                    onTextEdited: root.edited(text)
                    onEditingFinished: {
                        if (root.active) root.committed(text);
                    }
                    font { pixelSize: Theme.fontSizeBody; family: Theme.fontFamily }

                    MouseArea {
                        anchors.fill: parent
                        acceptedButtons: Qt.RightButton
                        onClicked: mouse => {
                            if (mouse.button === Qt.RightButton && root.contextMenu)
                                root.contextMenu.open(parent);
                        }
                    }
                }

                Text {
                    anchors.fill: parent
                    verticalAlignment: Text.AlignVCenter
                    text: root.placeholder
                    color: Theme.muted
                    elide: Text.ElideRight
                    visible: root.placeholder !== "" && input.text === "" && !input.activeFocus
                    font { pixelSize: Theme.fontSizeBody; family: Theme.fontFamily; italic: true }
                }
            }

            Rectangle {
                visible: root.clearable && root.active && input.text !== ""
                width: 18
                height: 18
                radius: 9
                color: xHov.hovered ? Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.15) : "transparent"
                HoverHandler { id: xHov }
                Text {
                    font.family: Theme.fontFamily
                    anchors.centerIn: parent
                    text: "✕"
                    color: Theme.muted
                    font.pixelSize: Theme.fontSizeSmall
                }
                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        input.text = "";
                        root.edited("");
                        root.committed("");
                    }
                }
                Behavior on color {
                    enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                    ColorAnimation { duration: 100 }
                }
            }
        }

        Behavior on border.color {
            enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
            ColorAnimation { duration: 150 }
        }
    }

    Text {
        visible: root.comment !== ""
        text: root.comment
        color: Theme.muted
        Layout.fillWidth: true
        wrapMode: Text.WordWrap
        font { pixelSize: Theme.fontSizeBodySecondary; family: Theme.fontFamily }
    }
}
