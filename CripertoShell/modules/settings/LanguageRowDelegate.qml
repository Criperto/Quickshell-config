import QtQuick
import QtQuick.Layouts
import CripertoShell 1.0

Item {
    id: row

    property string titleText: ""
    property string subtitleText: ""
    property string badgeText: ""
    property bool selected: false
    property bool enabledRow: true
    property bool showDivider: false
    property int rowHeight: subtitleText !== "" ? 44 : 34
    property int titlePixelSize: Theme.fontSizeSubheading
    property int horizontalPadding: 16
    property int pillMarginH: 4
    property int pillMarginV: 2
    property int pillRadius: 6
    property int dotSize: 8
    property int dotMarginRight: 16

    signal clicked()

    Layout.fillWidth: true
    Layout.preferredHeight: visible ? rowHeight : 0
    opacity: enabledRow ? 1.0 : 0.5

    // GTK4 Adwaita-style hover: accent pill con margen horizontal y borde
    Rectangle {
        anchors {
            fill: parent
            leftMargin: row.pillMarginH
            rightMargin: row.pillMarginH
            topMargin: row.pillMarginV
            bottomMargin: row.pillMarginV
        }
        radius: row.pillRadius
        color: (rowMA.containsMouse && row.enabledRow)
            ? Theme.elevatedSurface(Theme.accent, 0, 0, 0.12)
            : "transparent"
        border.color: (rowMA.containsMouse && row.enabledRow)
            ? Theme.elevatedSurface(Theme.accent, 0, 0, 0.40)
            : "transparent"
        border.width: 1

        Behavior on color {
            enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
            ColorAnimation { duration: 80 }
        }
        Behavior on border.color {
            enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
            ColorAnimation { duration: 80 }
        }
    }

    RowLayout {
        anchors {
            fill: parent
            leftMargin: row.horizontalPadding
            rightMargin: row.dotMarginRight
        }
        spacing: 8

        ColumnLayout {
            Layout.fillWidth: true
            spacing: 1

            Text {
                Layout.fillWidth: true
                text: row.titleText
                color: !row.enabledRow
                    ? Theme.muted
                    : (rowMA.containsMouse ? Theme.accent : Theme.text)
                elide: Text.ElideRight
                font {
                    family: Theme.fontFamily
                    pixelSize: row.titlePixelSize
                }
            }

            Text {
                visible: row.subtitleText !== ""
                Layout.fillWidth: true
                text: row.subtitleText
                color: Theme.muted
                elide: Text.ElideRight
                font {
                    family: Theme.fontFamily
                    pixelSize: Theme.fontSizeSmall
                }
            }
        }

        Rectangle {
            visible: row.badgeText !== ""
            Layout.alignment: Qt.AlignVCenter
            implicitWidth: badgeLabel.implicitWidth + 10
            implicitHeight: badgeLabel.implicitHeight + 4
            radius: 4
            color: Theme.elevatedSurface(Theme.surface, 0.10, -0.06, 0.9)

            Text {
                id: badgeLabel
                anchors.centerIn: parent
                text: row.badgeText
                color: Theme.muted
                font {
                    family: Theme.fontFamily
                    pixelSize: Theme.fontSizeBadge
                    bold: true
                }
            }
        }

        Rectangle {
            visible: row.selected
            Layout.alignment: Qt.AlignVCenter
            Layout.preferredWidth: row.dotSize
            Layout.preferredHeight: row.dotSize
            radius: row.dotSize / 2
            color: Theme.accent
        }
    }

    Rectangle {
        visible: row.showDivider
        anchors {
            left: parent.left
            right: parent.right
            bottom: parent.bottom
            leftMargin: row.horizontalPadding
            rightMargin: row.dotMarginRight
        }
        height: 1
        color: Theme.elevatedSurface(Theme.text, 0, 0, 0.08)
    }

    MouseArea {
        id: rowMA
        anchors.fill: parent
        enabled: row.enabledRow
        hoverEnabled: row.enabledRow
        cursorShape: row.enabledRow ? Qt.PointingHandCursor : Qt.ArrowCursor
        onClicked: row.clicked()
    }
}
