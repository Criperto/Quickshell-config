import CripertoShell 1.0
import QtQuick

Item {
    id: root

    property var hints: []
    property bool highContrastMode: false
    property real textOpacity: 1.0

    signal hintClicked(string actionId)

    implicitWidth: hintRow.implicitWidth
    implicitHeight: 24
    height: 24
    clip: true

    Row {
        id: hintRow
        anchors.verticalCenter: parent.verticalCenter
        spacing: 8
        height: 24

        Repeater {
            model: root.hints || []

            delegate: Rectangle {
                id: chip
                required property var modelData

                readonly property string hintKey: (modelData && modelData.key) ? String(modelData.key) : ""
                readonly property string hintLabel: (modelData && modelData.label) ? String(modelData.label) : ""
                readonly property string hintActionId: (modelData && modelData.actionId) ? String(modelData.actionId) : ""
                readonly property bool isDanger: Boolean(modelData && modelData.danger)
                readonly property string hintIcon: (modelData && modelData.icon) ? String(modelData.icon) : ""
                readonly property bool clickable: hintActionId !== ""
                readonly property bool hovered: clickable && chipHover.hovered

                anchors.verticalCenter: parent.verticalCenter
                width: chipRow.implicitWidth + 10
                height: 22
                radius: Theme.radiusSm

                color: {
                    if (isDanger) {
                        return hovered ? Theme.tint(Theme.danger, 0.24) : Theme.tint(Theme.danger, 0.12)
                    }
                    if (hovered) {
                        return Theme.tint(Theme.text, root.highContrastMode ? 0.16 : 0.12)
                    }
                    return Theme.tint(Theme.text, root.highContrastMode ? 0.08 : 0.05)
                }

                border.width: 1
                border.color: isDanger
                    ? Theme.tint(Theme.danger, hovered ? 0.45 : 0.25)
                    : Theme.tint(Theme.text, hovered ? 0.18 : 0.08)

                Behavior on color {
                    enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                    ColorAnimation { duration: 120 }
                }

                Behavior on border.color {
                    enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                    ColorAnimation { duration: 120 }
                }

                Row {
                    id: chipRow
                    anchors.centerIn: parent
                    spacing: 4

                    QsIcon {
                        visible: chip.hintIcon !== ""
                        anchors.verticalCenter: parent.verticalCenter
                        width: visible ? 12 : 0
                        height: 12
                        source: visible
                            ? (chip.hintIcon.indexOf("/") === 0 || chip.hintIcon.indexOf("file://") === 0
                                ? chip.hintIcon
                                : Theme.iconsPath + chip.hintIcon)
                            : ""
                        color: chip.isDanger
                            ? Theme.danger
                            : (chip.hovered ? Theme.accent : Theme.muted)
                        opacity: root.textOpacity
                    }

                    Rectangle {
                        visible: chip.hintKey !== ""
                        anchors.verticalCenter: parent.verticalCenter
                        width: keyText.implicitWidth + 8
                        height: 16
                        radius: 4
                        color: chip.isDanger
                            ? Theme.tint(Theme.danger, 0.22)
                            : Theme.tint(Theme.text, root.highContrastMode ? 0.18 : 0.10)
                        border.width: 1
                        border.color: chip.isDanger
                            ? Theme.tint(Theme.danger, 0.35)
                            : Theme.tint(Theme.text, 0.14)

                        Text {
                            id: keyText
                            anchors.centerIn: parent
                            text: chip.hintKey
                            color: chip.isDanger ? Theme.danger : Theme.text
                            opacity: root.textOpacity
                            font {
                                family: Theme.fontFamilyMonospace
                                pixelSize: Theme.fontSizeCaption
                                bold: true
                            }
                        }
                    }

                    Text {
                        visible: chip.hintLabel !== ""
                        anchors.verticalCenter: parent.verticalCenter
                        text: chip.hintLabel
                        color: chip.isDanger
                            ? Theme.danger
                            : (chip.hovered ? Theme.text : Theme.muted)
                        opacity: root.textOpacity
                        font {
                            family: Theme.fontFamily
                            pixelSize: Theme.fontSizeCaption
                        }
                    }
                }

                HoverHandler {
                    id: chipHover
                    enabled: chip.clickable
                }

                MouseArea {
                    anchors.fill: parent
                    enabled: chip.clickable
                    cursorShape: chip.clickable ? Qt.PointingHandCursor : Qt.ArrowCursor
                    onClicked: {
                        if (chip.clickable) root.hintClicked(chip.hintActionId)
                    }
                }
            }
        }
    }
}
