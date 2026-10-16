import QtQuick
import QtQuick.Layouts
import QtQuick.Effects
import quickshell 1.0

Rectangle {
    id: r9Root
    property alias text: tInput.text
    property string placeholder: ""
    property bool showClearBtn: false
    property var contextMenu: null
    Loader {
        id: defaultContextMenuLoader
        active: false
        sourceComponent: ContextMenu {}
    }
    readonly property var activeContextMenu: r9Root.contextMenu ? r9Root.contextMenu : defaultContextMenuLoader.item
    signal textModified(string newText)

    Layout.fillWidth: true
    height: 32
    radius: 8
    color: Qt.hsva(Theme.surface.hsvHue, Theme.surface.hsvSaturation, Theme.surface.hsvValue - 0.04, 0.85)
    border.color: tInput.activeFocus ? Theme.accent : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.15)
    border.width: tInput.activeFocus ? 1.5 : 1

    RowLayout {
        anchors.fill: parent
        anchors.leftMargin: 10
        anchors.rightMargin: 6
        spacing: 6

        TextInput {
            id: tInput
            Layout.fillWidth: true
            Layout.fillHeight: true
            verticalAlignment: TextInput.AlignVCenter
            color: Theme.text
            selectionColor: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.35)
            selectedTextColor: Theme.text
            font { family: Theme.fontFamily; pixelSize: Theme.fontSizeBody }
            selectByMouse: true
            clip: true
            onTextEdited: r9Root.textModified(text)
            onAccepted: {
                tInput.focus = false
            }
            Keys.onPressed: (event) => {
                if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter || event.key === Qt.Key_Escape) {
                    tInput.focus = false
                    event.accepted = true
                }
            }

            cursorDelegate: Component {
                Rectangle {
                    width: 2.5
                    radius: 1.25
                    color: Theme.accent
                }
            }

            Text {
                anchors.verticalCenter: parent.verticalCenter
                width: parent.width
                elide: Text.ElideRight
                text: r9Root.placeholder
                color: Theme.muted
                opacity: 0.65
                font: tInput.font
                visible: tInput.text === "" && !tInput.activeFocus
            }

            MouseArea {
                anchors.fill: parent
                acceptedButtons: Qt.RightButton
                onClicked: mouse => {
                    if (mouse.button === Qt.RightButton) {
                        tInput.forceActiveFocus()
                        if (r9Root.contextMenu) {
                            r9Root.contextMenu.open(tInput)
                        } else {
                            defaultContextMenuLoader.active = true
                            if (defaultContextMenuLoader.item) {
                                defaultContextMenuLoader.item.open(tInput)
                            }
                        }
                    }
                }
            }
        }

        Rectangle {
            visible: r9Root.showClearBtn && tInput.text !== ""
            width: 18; height: 18; radius: 9
            color: clearHover.hovered ? Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.15) : "transparent"
            HoverHandler { id: clearHover }
            Image {
                anchors.centerIn: parent
                width: 10; height: 10
                source: Theme.iconsPath + "close.svg"
                sourceSize: Qt.size(10, 10)
                layer.enabled: true
                layer.effect: MultiEffect { colorization: 1.0; colorizationColor: Theme.muted }
            }
            MouseArea {
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                onClicked: {
                    tInput.text = ""
                    r9Root.textModified("")
                }
            }
        }
    }
}
