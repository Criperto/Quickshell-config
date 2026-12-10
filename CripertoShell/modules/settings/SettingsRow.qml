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
    property real titlePixelSize: Theme.fontSizeSubheading
    property real commentPixelSize: Theme.fontSizeBodySecondary

    readonly property bool pressed: rowMouse.containsPress

    signal clicked()

    default property alias content: rowContent.data

    Layout.fillWidth: true
    implicitHeight: bordered
        ? (comment !== "" ? 54 : 44)
        : (comment !== "" ? 44 : 36)
    radius: bordered ? 8 : 0
    color: (hoverHighlight && rowHov.hovered)
        ? Theme.tint(Theme.surface, 0.20)
        : "transparent"
    border.color: bordered
        ? ((hoverHighlight && rowHov.hovered)
            ? Theme.tint(Theme.accent, 0.25)
            : Theme.tint(Theme.text, 0.06))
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
        id: rowMouse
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
