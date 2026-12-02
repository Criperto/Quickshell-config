import QtQuick
import QtQuick.Layouts
import CripertoShell 1.0

ColumnLayout {
    id: root

    required property string label
    required property var currentColor
    required property var palette
    property string placeholder: "#ffffff"

    signal colorSelected(var value)

    Layout.fillWidth: true
    spacing: 6

    RowLayout {
        Layout.fillWidth: true

        Text {
            text: root.label
            color: Theme.muted
            font {
                family: Theme.fontFamily
                pixelSize: Theme.fontSizeSmall
                bold: true
            }
            Layout.fillWidth: true
        }

        Rectangle {
            width: 20
            height: 20
            radius: 10
            color: root.currentColor
            border.color: "#ffffff"
            border.width: 1
        }
    }

    Flow {
        Layout.fillWidth: true
        spacing: 6

        Repeater {
            model: root.palette

            delegate: Rectangle {
                required property var modelData
                width: 20
                height: 20
                radius: 10
                color: modelData
                border.color: ("" + root.currentColor) === ("" + modelData) ? "#ffffff" : Qt.rgba(1, 1, 1, 0.2)
                border.width: ("" + root.currentColor) === ("" + modelData) ? 2 : 1

                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.colorSelected(modelData)
                }
            }
        }
    }

    Rule9TextInput {
        text: "" + root.currentColor
        placeholder: root.placeholder
        onTextModified: newText => {
            var trimmed = newText.trim()
            if (/^#(?:[0-9a-fA-F]{3}|[0-9a-fA-F]{4}|[0-9a-fA-F]{6}|[0-9a-fA-F]{8})$/.test(trimmed)) {
                root.colorSelected(trimmed)
            }
        }
    }
}
