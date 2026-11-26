import QtQuick
import QtQuick.Effects
import Quickshell.Widgets
import CripertoShell 1.0

Item {
    id: pillItem

    property bool _isCharging: BatteryState.state === 1
    property bool showHealth: false
    property bool clickOnlyWhenCharging: false
    property int healthFontPixelSize: Theme.fontSizeCaption

    implicitWidth: 58
    implicitHeight: 28

    Timer {
        id: healthRevertTimer
        interval: 3000
        repeat: false
        onTriggered: pillItem.showHealth = false
    }

    MouseArea {
        anchors.fill: parent
        readonly property bool canClick: BatteryState.healthPercentage > 0 && (!pillItem.clickOnlyWhenCharging || pillItem._isCharging)
        cursorShape: canClick ? Qt.PointingHandCursor : Qt.ArrowCursor
        enabled: canClick
        onClicked: {
            if (pillItem.clickOnlyWhenCharging) {
                pillItem.showHealth = true;
                healthRevertTimer.restart();
            } else {
                pillItem.showHealth = !pillItem.showHealth;
                if (pillItem.showHealth) healthRevertTimer.restart();
            }
        }
    }

    ClippingRectangle {
        anchors.fill: parent
        radius: height / 2

        Rectangle {
            anchors.fill: parent
            color: pillItem._isCharging
                ? Qt.hsva(Theme.color1.hsvHue, Theme.color1.hsvSaturation, Theme.color1.hsvValue * 0.5, 1)
                : Qt.hsva(Theme.color15.hsvHue, Theme.color15.hsvSaturation, Theme.color15.hsvValue * 0.4, 1)

            Behavior on color {
                enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                ColorAnimation { duration: 400 }
            }
        }

        Rectangle {
            id: pillFillRect
            width: Math.max(0, Math.min(parent.width, parent.width * (BatteryState.percentage / 100)))
            height: parent.height
            anchors.left: parent.left
            color: pillItem._isCharging ? Theme.color1 : Theme.color15

            Behavior on width {
                enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                NumberAnimation { duration: 600; easing.type: Easing.InOutQuad }
            }
            Behavior on color {
                enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                ColorAnimation { duration: 400 }
            }
        }

        // Split-zone para contraste adaptativo sobre el relleno y el fondo
        Item {
            id: splitZone
            property real fillW: pillFillRect.width
            property color fillColor: pillItem._isCharging ? Theme.color1 : Theme.color15
            property color emptyColor: Qt.hsva(fillColor.hsvHue, fillColor.hsvSaturation, fillColor.hsvValue * (pillItem._isCharging ? 0.5 : 0.4), 1)
            property color colorOnFill: Theme.textOn(fillColor)
            property color colorOnEmpty: Theme.textOn(emptyColor)

            anchors.fill: parent

            Repeater {
                model: [
                    { clipX: 0, clipW: splitZone.fillW, fg: splitZone.colorOnFill },
                    { clipX: splitZone.fillW, clipW: Math.max(0, splitZone.width - splitZone.fillW), fg: splitZone.colorOnEmpty }
                ]
                delegate: Item {
                    required property var modelData
                    clip: true
                    x: modelData.clipX
                    y: 0
                    width: modelData.clipW
                    height: parent.height

                    Image {
                        x: (splitZone.width - 14) / 2 - parent.x
                        anchors.verticalCenter: parent.verticalCenter
                        width: 14
                        height: 14
                        sourceSize: Qt.size(14, 14)
                        source: Theme.iconsPath + "bolt.svg"
                        opacity: pillItem._isCharging && !pillItem.showHealth ? 1 : 0
                        visible: opacity > 0
                        layer.enabled: !GamemodeService.gamemodeActive

                        Behavior on opacity {
                            enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                            NumberAnimation { duration: 300 }
                        }

                        layer.effect: MultiEffect {
                            colorization: 1
                            colorizationColor: modelData.fg
                        }
                    }

                    Row {
                        x: (splitZone.width - implicitWidth) / 2 - parent.x
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 2
                        opacity: (pillItem.showHealth || !pillItem._isCharging) && BatteryState.healthPercentage > 0 ? 1 : 0
                        visible: opacity > 0

                        Behavior on opacity {
                            enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                            NumberAnimation { duration: 300 }
                        }

                        Image {
                            width: 10
                            height: 10
                            sourceSize: Qt.size(10, 10)
                            source: Theme.iconsPath + "battery_plus.svg"
                            anchors.verticalCenter: parent.verticalCenter
                            layer.enabled: !GamemodeService.gamemodeActive
                            layer.effect: MultiEffect {
                                colorization: 1
                                colorizationColor: modelData.fg
                            }
                        }

                        Text {
                            text: Math.round(BatteryState.healthPercentage) + "%"
                            color: modelData.fg
                            anchors.verticalCenter: parent.verticalCenter
                            font {
                                family: Theme.fontFamily
                                pixelSize: pillItem.healthFontPixelSize
                                bold: true
                            }
                        }
                    }
                }
            }
        }
    }
}
