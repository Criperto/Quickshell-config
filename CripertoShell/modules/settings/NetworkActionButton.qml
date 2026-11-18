import QtQuick
import QtQuick.Effects
import QtQuick.Layouts
import CripertoShell 1.0

Rectangle {
    id: btn

    property string text: ""
    property string iconSource: ""
    property color btnColor: Theme.accent
    property color textColor: btnColor
    property int fontSize: 11
    property bool active: true
    signal clicked()

    implicitWidth: btnRow.implicitWidth + (btn.implicitHeight >= 30 ? 24 : 18)
    implicitHeight: 30
    radius: 8
    opacity: btn.active ? 1.0 : 0.45
    color: !btn.active
        ? Qt.hsva(btnColor.hsvHue, btnColor.hsvSaturation, btnColor.hsvValue, 0.12)
        : btnMa.pressed
            ? Qt.hsva(btnColor.hsvHue, btnColor.hsvSaturation, Math.min(1, btnColor.hsvValue + 0.15), 0.60)
            : btnHov.hovered
                ? Qt.hsva(btnColor.hsvHue, btnColor.hsvSaturation, btnColor.hsvValue, 0.42)
                : Qt.hsva(btnColor.hsvHue, btnColor.hsvSaturation, btnColor.hsvValue, 0.28)
    scale: (btn.active && btnMa.pressed) ? 0.94 : 1.0

    Behavior on color {
        enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
        ColorAnimation { duration: 80 }
    }
    Behavior on scale {
        enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
        NumberAnimation { duration: 80; easing.type: Easing.OutCubic }
    }

    HoverHandler { id: btnHov }

    RowLayout {
        id: btnRow
        anchors.centerIn: parent
        spacing: 5

        Loader {
            active: btn.iconSource !== ""
            visible: active
            sourceComponent: Component {
                Image {
                    width: 13
                    height: 13
                    sourceSize: Qt.size(13, 13)
                    source: btn.iconSource
                    layer.enabled: true
                    layer.effect: MultiEffect {
                        colorization: 1
                        colorizationColor: btn.textColor
                    }
                }
            }
        }

        Text {
            visible: btn.text !== ""
            text: btn.text
            color: btn.textColor
            font {
                pixelSize: btn.fontSize
                bold: true
                family: Theme.fontFamily
            }
        }
    }

    MouseArea {
        id: btnMa
        anchors.fill: parent
        cursorShape: btn.active ? Qt.PointingHandCursor : Qt.ArrowCursor
        enabled: btn.active
        onClicked: btn.clicked()
    }
}
