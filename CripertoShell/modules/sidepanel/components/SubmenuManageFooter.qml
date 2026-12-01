import CripertoShell 1.0
import QtQuick
import QtQuick.Effects
import QtQuick.Layouts

Rectangle {
    id: root

    property string text: ""
    property string configSection: ""
    property color baseColor: Theme.accent
    property color contentColor: Theme.textOn(Theme.accent)
    property int fontPixelSize: Theme.fontSizeBody
    property bool solidContrastMode: false
    property bool activeContrast: true

    Layout.fillWidth: true
    Layout.preferredHeight: 42
    implicitHeight: 42
    radius: 12
    clip: true

    color: {
        if (!root.solidContrastMode) {
            return ma.pressed
                ? Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.35)
                : (hov.containsMouse
                    ? Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.25)
                    : Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.16))
        }
        if (root.activeContrast) {
            return ma.pressed
                ? Qt.hsva(root.baseColor.hsvHue, root.baseColor.hsvSaturation, Math.max(0, root.baseColor.hsvValue - 0.1), 0.95)
                : (hov.containsMouse
                    ? Qt.hsva(root.baseColor.hsvHue, root.baseColor.hsvSaturation, Math.min(1, root.baseColor.hsvValue + 0.08), 0.9)
                    : root.baseColor)
        }
        return ma.pressed
            ? Qt.hsva(root.baseColor.hsvHue, root.baseColor.hsvSaturation, Math.max(0, root.baseColor.hsvValue - 0.12), 0.9)
            : (hov.containsMouse
                ? Qt.hsva(root.baseColor.hsvHue, root.baseColor.hsvSaturation, Math.min(1, root.baseColor.hsvValue + 0.08), 0.95)
                : root.baseColor)
    }

    Behavior on color {
        enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
        ColorAnimation { duration: 120 }
    }

    RowLayout {
        anchors.centerIn: parent
        spacing: 6

        Image {
            width: 14
            height: 14
            source: Theme.iconsPath + "settings.svg"
            sourceSize: Qt.size(14, 14)
            layer.enabled: root.visible
            layer.effect: MultiEffect {
                colorization: 1.0
                colorizationColor: root.contentColor
            }
        }

        Text {
            text: root.text
            color: root.contentColor
            font {
                family: Theme.fontFamily
                pixelSize: root.fontPixelSize
                bold: true
            }
        }
    }

    HoverHandler { id: hov }

    MouseArea {
        id: ma
        anchors.fill: parent
        cursorShape: Qt.PointingHandCursor
        onClicked: {
            if (root.configSection !== "")
                ConfigAppState.select(root.configSection)
        }
    }
}
