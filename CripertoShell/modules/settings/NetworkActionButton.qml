import QtQuick
import QtQuick.Effects
import QtQuick.Layouts
import CripertoShell 1.0

Rectangle {
    id: btn

    property string text: ""
    property string iconSource: ""
    property color btnColor: Theme.accent
    property bool subtle: false
    readonly property real _safeH: btnColor.hsvHue >= 0 ? btnColor.hsvHue : 0.0
    readonly property real _safeS: btnColor.hsvSaturation
    readonly property real _safeV: btnColor.hsvValue
    property color textColor: btn.subtle
        ? Qt.hsva(_safeH, Math.min(1, _safeS * 0.72), Math.min(1, Math.max(0.84, _safeV + 0.16)), 0.96)
        : btnColor
    property int fontSize: 11
    property bool active: true
    property bool morphedOut: false
    signal clicked()

    implicitWidth: btnRow.implicitWidth + (btn.implicitHeight >= 30 ? 24 : 18)
    implicitHeight: 30
    radius: 8
    opacity: btn.morphedOut ? 0.0 : (btn.active ? 1.0 : 0.45)
    color: !btn.active
        ? Qt.hsva(_safeH, _safeS, _safeV, btn.subtle ? 0.06 : 0.12)
        : btnMa.pressed
            ? Qt.hsva(_safeH, _safeS, Math.min(1, _safeV + 0.15), btn.subtle ? 0.28 : 0.60)
            : btnHov.hovered
                ? Qt.hsva(_safeH, _safeS, _safeV, btn.subtle ? 0.20 : 0.42)
                : Qt.hsva(_safeH, _safeS, _safeV, btn.subtle ? 0.12 : 0.28)
    border.width: btn.subtle ? 1 : 0
    border.color: btn.subtle
        ? (btnHov.hovered
            ? Qt.hsva(_safeH, Math.min(1, _safeS * 0.8), _safeV, 0.36)
            : Qt.hsva(_safeH, Math.min(1, _safeS * 0.7), _safeV, 0.22))
        : "transparent"
    scale: (btn.active && btnMa.pressed) ? 0.94 : 1.0

    Behavior on color {
        enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
        ColorAnimation { duration: 80 }
    }
    Behavior on scale {
        enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
        NumberAnimation { duration: 80; easing.type: Easing.OutCubic }
    }

    HoverHandler {
        id: btnHov
        enabled: !btn.morphedOut
    }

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
        cursorShape: (btn.active && !btn.morphedOut) ? Qt.PointingHandCursor : Qt.ArrowCursor
        enabled: btn.active && !btn.morphedOut
        onClicked: btn.clicked()
    }
}
