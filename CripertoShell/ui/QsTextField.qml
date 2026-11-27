import QtQuick
import QtQuick.Layouts
import CripertoShell 1.0

// QsTextField.qml — Single-line text input with CustomTextCursor, ContextMenu hook,
// optional leading QsIcon, clear button, and WCAG-safe placeholder.
Rectangle {
    id: root

    property alias text: input.text
    property string placeholderText: ""
    property string leadingIcon: ""
    property bool clearable: true
    property bool readOnly: false
    property int echoMode: TextInput.Normal
    property var validator: null
    property int maximumLength: 32767
    property alias inputMethodHints: input.inputMethodHints
    property alias font: input.font
    property alias cursorPosition: input.cursorPosition
    readonly property alias inputField: input
    readonly property bool inputActiveFocus: input.activeFocus

    // Optional external ContextMenu instance; falls back to an internal instance.
    property var contextMenu: null
    property var contextMenuExtraItems: []

    signal accepted()
    signal cleared()
    signal textEdited()

    function focusInput() {
        input.forceActiveFocus()
    }

    function clear() {
        input.text = ""
        root.cleared()
    }

    function selectAll() {
        input.selectAll()
    }

    implicitWidth: 240
    implicitHeight: 38
    radius: Theme.radiusMd
    color: Theme.surfaceInput
    border.width: 1
    border.color: input.activeFocus
        ? Theme.borderFocus
        : (hov.hovered ? Theme.borderDefault : Theme.borderSubtle)
    opacity: root.enabled ? 1.0 : Theme.disabledOpacity
    clip: true

    Behavior on border.color {
        enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
        ColorAnimation { duration: Theme.animFast }
    }

    HoverHandler {
        id: hov
        enabled: root.enabled
    }

    RowLayout {
        anchors.fill: parent
        anchors.leftMargin: Theme.spaceMd
        anchors.rightMargin: Theme.spaceSm
        spacing: Theme.spaceSm

        QsIcon {
            visible: root.leadingIcon !== ""
            Layout.alignment: Qt.AlignVCenter
            Layout.preferredWidth: 16
            Layout.preferredHeight: 16
            width: 16
            height: 16
            source: root.leadingIcon
            color: input.activeFocus ? Theme.accent : Theme.muted

            Behavior on color {
                enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                ColorAnimation { duration: Theme.animFast }
            }
        }

        Item {
            Layout.fillWidth: true
            Layout.fillHeight: true

            Text {
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                visible: input.text === "" && root.placeholderText !== ""
                text: root.placeholderText
                color: Theme.muted
                opacity: 1.0
                elide: Text.ElideRight
                font.family: input.font.family
                font.pixelSize: input.font.pixelSize
            }

            TextInput {
                id: input
                anchors.fill: parent
                verticalAlignment: TextInput.AlignVCenter
                enabled: root.enabled
                readOnly: root.readOnly
                echoMode: root.echoMode
                maximumLength: root.maximumLength
                validator: root.validator
                color: Theme.text
                clip: true
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontSizeBody

                CustomTextCursor {}

                onAccepted: root.accepted()
                onTextEdited: root.textEdited()

                MouseArea {
                    anchors.fill: parent
                    acceptedButtons: Qt.RightButton
                    onClicked: mouse => {
                        if (mouse.button === Qt.RightButton) {
                            var menu = root.contextMenu ? root.contextMenu : internalMenu
                            menu.open(input, root.contextMenuExtraItems)
                        }
                    }
                }
            }
        }

        Rectangle {
            visible: root.clearable && !root.readOnly && input.text !== "" && root.enabled
            Layout.alignment: Qt.AlignVCenter
            Layout.preferredWidth: 24
            Layout.preferredHeight: 24
            width: 24
            height: 24
            radius: Theme.radiusSm
            color: clearHov.hovered ? Theme.tint(Theme.text, Theme.ghostHover) : "transparent"

            Behavior on color {
                enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                ColorAnimation { duration: Theme.animFast }
            }

            HoverHandler {
                id: clearHov
            }

            QsIcon {
                anchors.centerIn: parent
                width: 14
                height: 14
                source: Theme.iconsPath + "close.svg"
                color: clearHov.hovered ? Theme.text : Theme.muted
            }

            MouseArea {
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                onClicked: {
                    root.clear()
                    input.forceActiveFocus()
                }
            }
        }
    }

    ContextMenu {
        id: internalMenu
    }
}
