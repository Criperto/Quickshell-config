import QtQuick
import QtQuick.Layouts
import QtQuick.Effects
import Quickshell
import Quickshell.Wayland
import CripertoShell 1.0

Variants {
    id: overlayRoot

    property bool confirmVisible: false
    property int confirmSeconds: 15

    signal keepRequested()
    signal revertRequested()

    onConfirmVisibleChanged: {
        if (overlayRoot.confirmVisible) {
            OverlayManager.acquireBlocker("display-confirm", OverlayManager.tierSystem);
        } else {
            OverlayManager.releaseBlocker("display-confirm");
        }
    }

    Component.onDestruction: {
        OverlayManager.releaseBlocker("display-confirm");
    }

    model: Quickshell.screens

    PanelWindow {
        id: confirmOverlayWindow

        required property var modelData
        readonly property bool isFocusedScreen: modelData === HyprlandEvents.resolveFocusedScreen()

        screen: modelData
        visible: overlayRoot.confirmVisible
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.keyboardFocus: overlayRoot.confirmVisible && isFocusedScreen ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
        WlrLayershell.namespace: "qs-confirm-displays"
        exclusionMode: ExclusionMode.Ignore
        color: "#60000000"

        anchors {
            top: true
            bottom: true
            left: true
            right: true
        }

        Item {
            anchors.fill: parent
            focus: overlayRoot.confirmVisible && confirmOverlayWindow.isFocusedScreen
            Keys.onEscapePressed: overlayRoot.revertRequested()
            Keys.onReturnPressed: overlayRoot.keepRequested()
            Keys.onEnterPressed: overlayRoot.keepRequested()
            Keys.onSpacePressed: overlayRoot.keepRequested()
        }

    MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.AllButtons
        onClicked: {}
    }

    Item {
        width: Math.min(480, parent.width * 0.9)
        height: confirmCardCol.implicitHeight + 32
        x: (parent.width - width) / 2
        y: (parent.height - height) / 2

        MouseArea {
            anchors.fill: parent
            z: -1
        }

        Rectangle {
            anchors.fill: parent
            radius: 16
            color: Qt.hsva(Theme.surface.hsvHue, Math.min(1, Theme.surface.hsvSaturation), Math.min(1, Theme.surface.hsvValue + 0.05), GamemodeService.gamemodeActive ? 1.0 : 0.90)
            layer.enabled: !GamemodeService.gamemodeActive

            layer.effect: MultiEffect {
                shadowEnabled: !GamemodeService.gamemodeActive
                shadowColor: "#D0000000"
                shadowBlur: 0.8
                shadowVerticalOffset: 12
                shadowHorizontalOffset: 0
            }

            MouseArea {
                id: globalMouseTracker
                anchors.fill: parent
                hoverEnabled: true
                propagateComposedEvents: true
                acceptedButtons: Qt.NoButton
            }

            Rectangle {
                z: -1
                width: 320; height: 320; radius: 160
                x: globalMouseTracker.mouseX - 160
                y: globalMouseTracker.mouseY - 160
                color: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.04)
                opacity: globalMouseTracker.containsMouse ? 1 : 0
                Behavior on opacity {
                    enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                    NumberAnimation { duration: 300 }
                }
                layer.enabled: HyprlandConfig.blurEnabled && !GamemodeService.gamemodeActive
                layer.effect: MultiEffect {
                    blurEnabled: HyprlandConfig.blurEnabled && !GamemodeService.gamemodeActive
                    blurMax: HyprlandConfig.quickshellBlurMax
                    blur: 0.9
                }
            }
        }

        ColumnLayout {
            id: confirmCardCol
            spacing: 16
            anchors {
                top: parent.top
                left: parent.left
                right: parent.right
                margins: 16
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: 12

                Rectangle {
                    width: 36; height: 36; radius: 10
                    color: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.15)
                    border.color: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.3)
                    border.width: 1

                    Image {
                        anchors.centerIn: parent
                        width: 20; height: 20
                        source: Theme.iconsPath + "monitor.svg"
                        sourceSize: Qt.size(20, 20)
                        layer.enabled: true
                        layer.effect: MultiEffect {
                            colorization: 1
                            colorizationColor: Theme.accent
                        }
                    }
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 2

                    Text {
                        text: I18n.t("config.displays.keep_changes", "¿Mantener los cambios?")
                        color: Theme.text
                        font.pixelSize: 15
                        font.bold: true
                        font.family: Theme.fontFamilyDisplay
                    }

                    Text {
                        text: I18n.t("config.displays.revert_auto_desc", "Se revertirán automáticamente si no confirmas.")
                        color: Theme.muted
                        font.pixelSize: 11
                        font.family: Theme.fontFamily
                    }
                }

                Rectangle {
                    implicitWidth: countdownBadgeTxt.implicitWidth + 14
                    implicitHeight: 24
                    radius: 8
                    color: overlayRoot.confirmSeconds <= 5
                        ? Qt.hsva(Theme.danger.hsvHue, Theme.danger.hsvSaturation, Theme.danger.hsvValue, 0.2)
                        : Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.15)
                    border.color: overlayRoot.confirmSeconds <= 5 ? Theme.danger : Theme.accent
                    border.width: 1

                    Text {
                        id: countdownBadgeTxt
                        anchors.centerIn: parent
                        text: overlayRoot.confirmSeconds + " s"
                        color: overlayRoot.confirmSeconds <= 5 ? Theme.danger : Theme.accent
                        font.pixelSize: 11
                        font.bold: true
                        font.family: Theme.fontFamily
                    }
                }
            }

            Rectangle {
                Layout.fillWidth: true
                height: 3
                radius: 1.5
                color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.08)

                Rectangle {
                    height: parent.height
                    radius: 1.5
                    width: Math.max(0, Math.min(parent.width, parent.width * (overlayRoot.confirmSeconds / 15.0)))
                    color: overlayRoot.confirmSeconds <= 5 ? Theme.danger : Theme.accent

                    Behavior on width {
                        enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                        NumberAnimation { duration: 900 }
                    }
                    Behavior on color {
                        enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                        ColorAnimation { duration: 250 }
                    }
                }
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: 8

                SettingsActionButton {
                    Layout.fillWidth: true
                    implicitHeight: 36
                    fontSize: 13
                    text: I18n.t("config.displays.revert", "Revertir") + " (Esc)"
                    btnColor: Theme.color2
                    onClicked: overlayRoot.revertRequested()
                }

                SettingsActionButton {
                    Layout.fillWidth: true
                    implicitHeight: 36
                    fontSize: 13
                    text: I18n.t("config.displays.keep", "Mantener") + " (Enter)"
                    btnColor: Theme.accent
                    onClicked: overlayRoot.keepRequested()
                }
            }
        }
    }
    }
}
