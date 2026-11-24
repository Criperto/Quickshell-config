import QtQuick
import QtQuick.Layouts
import QtQuick.Effects
import CripertoShell 1.0

Rectangle {
    id: cardRoot

    property string title: ""
    property string subtitle: ""
    property string badgeText: ""
    property bool badgeAccent: false
    property string iconName: ""
    property bool expanded: true
    property bool highlightBorder: false

    default property alias contentData: bodyCol.data

    Layout.fillWidth: true
    implicitHeight: mainCol.implicitHeight + 2
    radius: 10
    color: Qt.hsva(Theme.surface.hsvHue,
                   Theme.surface.hsvSaturation,
                   Math.max(0.0, Theme.surface.hsvValue - 0.01),
                   0.55)
    border.color: highlightBorder
        ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.38)
        : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.09)
    border.width: 1

    ColumnLayout {
        id: mainCol
        anchors {
            top: parent.top
            left: parent.left
            right: parent.right
            margins: 1
        }
        spacing: 0

        Rectangle {
            id: headerRect
            Layout.fillWidth: true
            height: 34
            radius: 9
            color: headerHov.hovered
                ? Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.05)
                : "transparent"

            HoverHandler { id: headerHov }

            RowLayout {
                anchors {
                    fill: parent
                    leftMargin: 10
                    rightMargin: 10
                }
                spacing: 7

                Image {
                    visible: cardRoot.iconName !== ""
                    width: 13
                    height: 13
                    source: cardRoot.iconName !== "" ? (Theme.iconsPath + cardRoot.iconName) : ""
                    sourceSize: Qt.size(13, 13)
                    opacity: cardRoot.expanded ? 0.95 : 0.65
                    layer.enabled: cardRoot.visible && cardRoot.iconName !== "" && !GamemodeService.gamemodeActive
                    layer.effect: MultiEffect {
                        colorization: 1.0
                        colorizationColor: cardRoot.expanded ? Theme.accent : Theme.muted
                    }
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 0

                    Text {
                        text: cardRoot.title
                        color: Theme.text
                        font {
                            family: Theme.fontFamily
                            pixelSize: 11
                            bold: true
                        }
                        elide: Text.ElideRight
                        Layout.fillWidth: true
                    }

                    Text {
                        visible: cardRoot.subtitle !== ""
                        text: cardRoot.subtitle
                        color: Theme.muted
                        font {
                            family: Theme.fontFamily
                            pixelSize: 9
                        }
                        elide: Text.ElideRight
                        Layout.fillWidth: true
                    }
                }

                Rectangle {
                    visible: cardRoot.badgeText !== ""
                    height: 18
                    implicitWidth: badgeLbl.implicitWidth + 10
                    radius: 5
                    color: cardRoot.badgeAccent
                        ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.22)
                        : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.07)
                    border.color: cardRoot.badgeAccent
                        ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.55)
                        : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.12)
                    border.width: 1

                    Text {
                        id: badgeLbl
                        anchors.centerIn: parent
                        text: cardRoot.badgeText
                        color: cardRoot.badgeAccent ? Theme.accent : Theme.muted
                        font {
                            family: Theme.fontFamily
                            pixelSize: 9
                            bold: cardRoot.badgeAccent
                        }
                    }
                }

                Image {
                    width: 12
                    height: 12
                    source: Theme.iconsPath + "chevron-down.svg"
                    sourceSize: Qt.size(12, 12)
                    rotation: cardRoot.expanded ? 0 : -90
                    opacity: 0.75
                    Behavior on rotation {
                        enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                        NumberAnimation { duration: 140; easing.type: Easing.OutCubic }
                    }
                    layer.enabled: cardRoot.visible && !GamemodeService.gamemodeActive
                    layer.effect: MultiEffect {
                        colorization: 1.0
                        colorizationColor: Theme.muted
                    }
                }
            }

            MouseArea {
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                onClicked: cardRoot.expanded = !cardRoot.expanded
            }
        }

        Rectangle {
            visible: cardRoot.expanded
            Layout.fillWidth: true
            height: 1
            color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.07)
        }

        ColumnLayout {
            id: bodyCol
            visible: cardRoot.expanded
            Layout.fillWidth: true
            Layout.margins: 10
            spacing: 8
        }
    }
}
