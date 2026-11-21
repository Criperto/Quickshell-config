import CripertoShell 1.0
import QtQuick
import QtQuick.Effects
import QtQuick.Layouts

RowLayout {
    id: root

    property color contentColor: Theme.text
    property int backSize: 32
    property int backRadius: 8
    property int backIconSize: 18
    property color backBgColor: Qt.rgba(root.contentColor.r, root.contentColor.g, root.contentColor.b, 0.12)
    property color backHoverColor: root.backBgColor
    property color backPressColor: root.backBgColor
    property bool animateBack: false

    property string iconSource: ""
    property int iconSize: 20
    property color iconColor: root.contentColor

    property string title: ""
    property int titlePixelSize: Theme.fontSizeTitle
    property string subtitle: ""
    property color subtitleColor: Qt.rgba(root.contentColor.r, root.contentColor.g, root.contentColor.b, 0.78)
    property int subtitlePixelSize: Theme.fontSizeSmall
    property bool subtitleFade: false

    default property alias trailing: trailingRow.data

    signal backClicked()

    Layout.fillWidth: true
    spacing: 8

    Rectangle {
        width: root.backSize
        height: root.backSize
        radius: root.backRadius
        clip: true
        color: backMa.containsPress
            ? root.backPressColor
            : (backMa.containsMouse ? root.backHoverColor : root.backBgColor)

        Behavior on color {
            enabled: root.animateBack && Theme.animationsEnabled && !GamemodeService.gamemodeActive
            ColorAnimation { duration: 150 }
        }

        Image {
            anchors.centerIn: parent
            width: root.backIconSize
            height: root.backIconSize
            source: Theme.iconsPath + "chevron-left.svg"
            sourceSize: Qt.size(root.backIconSize, root.backIconSize)
            layer.enabled: root.visible && !GamemodeService.gamemodeActive
            layer.effect: MultiEffect {
                colorization: 1.0
                colorizationColor: root.contentColor
            }
        }

        MouseArea {
            id: backMa
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: mouse => {
                mouse.accepted = true
                root.backClicked()
            }
        }
    }

    Image {
        visible: root.iconSource !== ""
        width: root.iconSize
        height: root.iconSize
        Layout.alignment: Qt.AlignVCenter
        source: root.iconSource
        sourceSize: Qt.size(root.iconSize, root.iconSize)
        layer.enabled: visible && root.visible && !GamemodeService.gamemodeActive
        layer.effect: MultiEffect {
            colorization: 1.0
            colorizationColor: root.iconColor
        }
    }

    ColumnLayout {
        Layout.fillWidth: true
        Layout.alignment: Qt.AlignVCenter
        spacing: 1

        Text {
            text: root.title
            color: root.contentColor
            font {
                family: Theme.fontFamily
                pixelSize: root.titlePixelSize
                bold: true
            }
            Layout.fillWidth: true
            elide: Text.ElideRight
        }

        Text {
            visible: root.subtitleFade ? opacity > 0 : root.subtitle !== ""
            opacity: (!root.subtitleFade || root.subtitle !== "") ? 1 : 0
            text: root.subtitle
            color: root.subtitleColor
            font {
                family: Theme.fontFamily
                pixelSize: root.subtitlePixelSize
            }
            Layout.fillWidth: true
            elide: Text.ElideRight

            Behavior on opacity {
                enabled: root.subtitleFade && Theme.animationsEnabled && !GamemodeService.gamemodeActive
                NumberAnimation { duration: 180; easing.type: Easing.OutCubic }
            }
        }
    }

    RowLayout {
        id: trailingRow
        visible: children.length > 0
        spacing: 8
    }
}
