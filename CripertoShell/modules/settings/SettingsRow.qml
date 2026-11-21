import QtQuick
import QtQuick.Layouts
import CripertoShell 1.0

Rectangle {
    id: row

    property string title: ""
    property string comment: ""
    property bool active: true
    property bool bordered: true
    property bool hoverHighlight: false
    property bool clickable: false
    property int titlePixelSize: 13
    property int commentPixelSize: 11

    signal clicked()

    default property alias content: rowContent.data

    Layout.fillWidth: true
    implicitHeight: bordered
        ? (comment !== "" ? 54 : 44)
        : (comment !== "" ? 44 : 36)
    radius: bordered ? 8 : 0
    color: (hoverHighlight && rowHov.hovered)
        ? Qt.hsva(Theme.surface.hsvHue, Theme.surface.hsvSaturation, Theme.surface.hsvValue, 0.20)
        : "transparent"
    border.color: bordered
        ? ((hoverHighlight && rowHov.hovered)
            ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.25)
            : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.06))
        : "transparent"
    border.width: bordered ? 1 : 0
    opacity: active ? 1.0 : 0.45

    Behavior on color {
        enabled: row.hoverHighlight && Theme.animationsEnabled && !GamemodeService.gamemodeActive
        ColorAnimation { duration: 150 }
    }
    Behavior on border.color {
        enabled: row.hoverHighlight && Theme.animationsEnabled && !GamemodeService.gamemodeActive
        ColorAnimation { duration: 150 }
    }

    HoverHandler {
        id: rowHov
        enabled: row.hoverHighlight
    }

    MouseArea {
        anchors.fill: parent
        enabled: row.clickable && row.active
        cursorShape: (row.clickable && row.active) ? Qt.PointingHandCursor : Qt.ArrowCursor
        onClicked: row.clicked()
    }

    RowLayout {
        anchors.fill: parent
        anchors.leftMargin: row.bordered ? 12 : 0
        anchors.rightMargin: row.bordered ? 12 : 0
        spacing: 10

        ColumnLayout {
            Layout.fillWidth: true
            spacing: row.bordered ? 2 : 1

            Text {
                text: row.title
                color: Theme.text
                font {
                    pixelSize: row.titlePixelSize
                    family: Theme.fontFamily
                }
            }

            Text {
                visible: row.comment !== ""
                text: row.comment
                color: Theme.muted
                elide: Text.ElideRight
                Layout.fillWidth: true
                font {
                    pixelSize: row.commentPixelSize
                    family: Theme.fontFamily
                }
            }
        }

        RowLayout {
            id: rowContent
            Layout.alignment: Qt.AlignRight | Qt.AlignVCenter
            spacing: 8
        }
    }
}
