import QtQuick
import QtQuick.Effects
import QtQuick.Layouts
import Quickshell
import CripertoShell 1.0

Column {
    id: root

    property var model: []
    property var currentNode: null
    property bool menuOpen: false
    property bool headerKbFocused: false
    property bool inputFocused: false
    property int menuCursor: 0
    property string pactlCommand: "set-default-sink"
    property var labelFormatter: null

    signal headerClicked()
    signal deviceSelected(var node)

    function _formatLabel(n) {
        if (root.labelFormatter) return root.labelFormatter(n)
        if (!n) return ""
        var d = n.description
        return (d && d !== "") ? d : (n.name || "")
    }

    spacing: 0

    Rectangle {
        id: headerBtn
        width: parent.width
        height: 36
        radius: 8

        color: root.headerKbFocused
            ? Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.15)
            : (headerHov.containsMouse
                ? Qt.rgba(Theme.foreground.r, Theme.foreground.g, Theme.foreground.b, 0.08)
                : Qt.rgba(Theme.foreground.r, Theme.foreground.g, Theme.foreground.b, 0.05))
        border.color: root.headerKbFocused ? Theme.accent : "transparent"
        border.width: 1.5

        Behavior on color {
            enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
            ColorAnimation { duration: 120 }
        }
        Behavior on border.color {
            enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
            ColorAnimation { duration: 120 }
        }

        HoverHandler { id: headerHov }

        RowLayout {
            anchors { fill: parent; leftMargin: 10; rightMargin: 10 }
            spacing: 6

            Text {
                Layout.fillWidth: true
                text: root._formatLabel(root.currentNode)
                color: Theme.foreground
                font.family: Theme.fontFamily
                font.pointSize: 11
                elide: Text.ElideRight
            }

            Image {
                width: 12
                height: 12
                sourceSize: Qt.size(12, 12)
                source: Theme.iconsPath + "chevron-down.svg"
                rotation: root.menuOpen ? 180 : 0
                Behavior on rotation {
                    enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                    NumberAnimation { duration: 220; easing.type: Easing.InOutQuad }
                }
                layer.enabled: root.visible && !GamemodeService.gamemodeActive
                layer.effect: MultiEffect {
                    colorization: 1.0
                    colorizationColor: Theme.muted
                }
            }
        }

        MouseArea {
            anchors.fill: parent
            cursorShape: Qt.PointingHandCursor
            onClicked: root.headerClicked()
        }
    }

    Rectangle {
        id: dropdownClip
        width: parent.width
        clip: true
        z: 10
        radius: 8
        color: Qt.hsva(
            Theme.surface.hsvHue,
            Theme.surface.hsvSaturation,
            Math.max(0.0, Math.min(1.0, Theme.surface.hsvValue + (Theme.isDark ? 0.04 : -0.04))),
            0.97
        )
        border.color: Qt.rgba(Theme.foreground.r, Theme.foreground.g, Theme.foreground.b, 0.10)
        border.width: 1
        height: root.menuOpen ? dropdownInner.implicitHeight : 0

        Behavior on height {
            enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
            NumberAnimation { duration: 180; easing.type: Easing.OutCubic }
        }

        Column {
            id: dropdownInner
            width: parent.width
            spacing: 2
            topPadding: 4
            bottomPadding: 2

            Repeater {
                model: root.model

                delegate: Rectangle {
                    required property var modelData
                    required property int index

                    width: parent.width
                    height: 30
                    radius: 6

                    readonly property bool isCurrent:
                        root.currentNode !== null &&
                        modelData.name === root.currentNode.name
                    readonly property bool kbFocused:
                        root.inputFocused && root.menuOpen &&
                        root.menuCursor === index

                    color: kbFocused
                        ? Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.18)
                        : (isCurrent
                            ? Qt.rgba(Theme.color2.r, Theme.color2.g, Theme.color2.b, 0.12)
                            : (itemHov.containsMouse
                                ? Qt.rgba(Theme.foreground.r, Theme.foreground.g, Theme.foreground.b, 0.07)
                                : "transparent"))
                    border.color: kbFocused ? Theme.accent : "transparent"
                    border.width: 1.5
                    Behavior on color {
                        enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                        ColorAnimation { duration: 100 }
                    }

                    HoverHandler { id: itemHov }

                    RowLayout {
                        anchors { fill: parent; leftMargin: 10; rightMargin: 8 }
                        spacing: 8

                        Rectangle {
                            width: 6
                            height: 6
                            radius: 3
                            color: isCurrent ? Theme.color2 : "transparent"
                            border.color: isCurrent ? "transparent"
                                : Qt.rgba(Theme.foreground.r, Theme.foreground.g, Theme.foreground.b, 0.3)
                            border.width: 1
                        }

                        Text {
                            Layout.fillWidth: true
                            text: root._formatLabel(modelData)
                            color: isCurrent ? Theme.color2 : Theme.foreground
                            font.family: Theme.fontFamily
                            font.pointSize: 10
                            font.bold: isCurrent
                            elide: Text.ElideRight
                        }
                    }

                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            if (!isCurrent) {
                                Quickshell.execDetached(["pactl", root.pactlCommand, modelData.name])
                            }
                            root.deviceSelected(modelData)
                        }
                    }
                }
            }
        }
    }
}
