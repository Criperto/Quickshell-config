import CripertoShell 1.0
import QtQuick
import QtQuick.Effects
import QtQuick.Layouts

ColumnLayout {
    id: secRoot

    required property string iconName
    required property string sectionTitle
    required property var model
    required property color contentColor
    property string labelProp: "appName"

    visible: secRoot.model.count > 0
    Layout.fillWidth: true
    spacing: 4

    RowLayout {
        spacing: 6

        Image {
            Layout.preferredWidth: 14
            Layout.preferredHeight: 14
            source: Theme.iconsPath + secRoot.iconName
            sourceSize: Qt.size(14, 14)
            layer.enabled: visible
            layer.effect: MultiEffect {
                colorization: 1
                colorizationColor: secRoot.contentColor
            }
        }

        Text {
            text: secRoot.sectionTitle
            color: secRoot.contentColor
            font {
                family: Theme.fontFamily
                pixelSize: Theme.fontSizeBody
                bold: true
            }
        }
    }

    Repeater {
        model: secRoot.model

        delegate: RowLayout {
            id: itemRow
            required property var model
            readonly property string itemLabel: (typeof itemRow.model === "string")
                ? itemRow.model
                : ((itemRow.model && itemRow.model[secRoot.labelProp] !== undefined && itemRow.model[secRoot.labelProp] !== null)
                    ? String(itemRow.model[secRoot.labelProp])
                    : "")
            Layout.fillWidth: true
            spacing: 8

            Rectangle {
                Layout.preferredWidth: 5
                Layout.preferredHeight: 5
                radius: 3
                color: secRoot.contentColor
                opacity: 0.7
                Layout.alignment: Qt.AlignVCenter
            }

            Text {
                text: itemRow.itemLabel
                color: secRoot.contentColor
                elide: Text.ElideRight
                Layout.fillWidth: true
                font {
                    family: Theme.fontFamily
                    pixelSize: Theme.fontSizeBody
                }
            }
        }
    }
}
