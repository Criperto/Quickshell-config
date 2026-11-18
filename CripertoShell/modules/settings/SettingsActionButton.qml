import "."
import QtQuick
import QtQuick.Controls
import QtQuick.Effects
import QtQuick.Layouts
import CripertoShell 1.0

// SettingsActionButton.qml — Botón pill unificado sin bordes (0.28 / 0.42 / 0.60),
// compatible con botones con texto+ícono, botones cuadrados de solo ícono, spin y morphing.
Rectangle {
    id: btn

    property string text: ""
    property string iconSource: ""
    property color btnColor: Theme.accent
    readonly property real _safeH: btnColor.hsvHue >= 0 ? btnColor.hsvHue : 0.0
    readonly property real _safeS: btnColor.hsvSaturation
    readonly property real _safeV: btnColor.hsvValue
    property color textColor: btnColor
    property int fontSize: 12
    property int iconSize: text !== "" ? 14 : 15
    property int horizontalPadding: -1
    readonly property int _pad: horizontalPadding >= 0 ? horizontalPadding : (implicitHeight >= 30 ? 24 : 18)
    property int iconSpacing: 6
    property bool active: true
    property bool morphedOut: false
    property bool morphLocked: false
    readonly property bool _isMorphed: btn.morphedOut || btn.morphLocked
    property bool iconSpin: false
    property bool indicatorVisible: false
    property string tooltipText: ""
    readonly property bool _iconOnly: btn.text === "" && btn.iconSource !== ""
    readonly property bool hovered: btnHov.hovered
    readonly property bool pressed: btnMa.pressed

    signal clicked()

    implicitWidth: _iconOnly ? Math.max(implicitHeight, btn.iconSize + 14) : (btnRow.implicitWidth + _pad)
    implicitHeight: 32
    radius: 8
    border.width: 0
    border.color: "transparent"
    opacity: btn._isMorphed ? 0.0 : (btn.active ? 1.0 : 0.45)
    color: !btn.active
        ? Qt.hsva(_safeH, _safeS, _safeV, 0.12)
        : btnMa.pressed
            ? Qt.hsva(_safeH, _safeS, Math.min(1, _safeV + 0.15), 0.60)
            : btnHov.hovered
                ? Qt.hsva(_safeH, _safeS, _safeV, 0.42)
                : Qt.hsva(_safeH, _safeS, _safeV, 0.28)
    scale: (btn.active && !btn._isMorphed && btnMa.pressed) ? 0.94 : 1.0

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
        enabled: !btn._isMorphed
    }

    RowLayout {
        id: btnRow
        anchors.centerIn: parent
        spacing: btn.iconSpacing

        Loader {
            active: btn.iconSource !== ""
            visible: active
            Layout.alignment: Qt.AlignVCenter
            sourceComponent: Component {
                Image {
                    id: btnIconImg
                    width: btn.iconSize
                    height: btn.iconSize
                    sourceSize: Qt.size(btn.iconSize, btn.iconSize)
                    source: btn.iconSource
                    smooth: true
                    layer.enabled: true

                    NumberAnimation {
                        target: btnIconImg
                        property: "rotation"
                        from: 0
                        to: 360
                        duration: 900
                        loops: (Theme.animationsEnabled && !GamemodeService.gamemodeActive) ? Animation.Infinite : 1
                        running: btn.iconSpin && !GamemodeService.gamemodeActive
                        onStopped: btnIconImg.rotation = 0
                    }

                    layer.effect: MultiEffect {
                        colorization: 1
                        colorizationColor: btn.textColor
                    }
                }
            }
        }

        Text {
            visible: btn.text !== ""
            Layout.alignment: Qt.AlignVCenter
            text: btn.text
            color: btn.textColor
            font {
                pixelSize: btn.fontSize
                bold: true
                family: Theme.fontFamily
            }
        }

        Rectangle {
            visible: btn.indicatorVisible
            Layout.alignment: Qt.AlignVCenter
            Layout.preferredWidth: 6
            Layout.preferredHeight: 6
            radius: 3
            color: btn.textColor
        }
    }

    MouseArea {
        id: btnMa
        anchors.fill: parent
        cursorShape: (btn.active && !btn._isMorphed) ? Qt.PointingHandCursor : Qt.ArrowCursor
        enabled: btn.active && !btn._isMorphed
        onClicked: btn.clicked()
    }

    ToolTip {
        id: btnTip
        visible: btnHov.hovered && !btn._isMorphed && btn.tooltipText !== ""
        text: btn.tooltipText
        delay: 350
        padding: 8
        leftPadding: 12
        rightPadding: 12
        background: Rectangle {
            radius: 8
            color: Qt.hsva(Theme.surface.hsvHue, Theme.surface.hsvSaturation, Math.min(1, Theme.surface.hsvValue + 0.1), 1.0)
            border.width: 1
            border.color: Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.1)
        }
        contentItem: Text {
            text: btnTip.text
            color: Theme.text
            font {
                family: Theme.fontFamily
                pixelSize: 12
            }
        }
    }
}
