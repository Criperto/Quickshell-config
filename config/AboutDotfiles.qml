// AboutDotfiles.qml — vista "Acerca de → Dotfiles".
// Datos hardcoded (los dotfiles son ese repo específico). Patrón
// inspirado en el About de end-4/dots-hyprland.

import "."
import ".."
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import Quickshell.Io

Item {
    id: root

    property int leftClickCount: 0
    property int rightClickCount: 0
    // Placeholders — reemplazar cuando se defina nombre/repo definitivo.
    readonly property string name: "{NOMBRE GENERICO}"
    readonly property string homeUrl: "{HOME_URL}"
    readonly property string docsUrl: "{DOCS_URL}"
    readonly property string issuesUrl: "{ISSUES_URL}"
    readonly property string discussionsUrl: "{DISCUSSIONS_URL}"
    readonly property string donateUrl: "{DONATE_URL}"

    function sendNotification(message) {
        var startNotify = function startNotify() {
            notifyProc.command = ["notify-send", "-a", I18n.t("common.system", "Sistema"), message];
            notifyProc.running = true;
        };
        if (notifyProc.running) {
            notifyProc.running = false;
            Qt.callLater(startNotify);
        } else {
            startNotify();
        }
    }

    Timer {
        id: leftClickResetTimer

        interval: 2000
        onTriggered: leftClickCount = 0
    }

    Timer {
        id: rightClickResetTimer

        interval: 2000
        onTriggered: rightClickCount = 0
    }

    Process {
        id: notifyProc

        running: false
        onExited: running = false
    }

    Flickable {
        id: scroll

        anchors.fill: parent
        contentHeight: col.implicitHeight
        clip: true
        boundsBehavior: Flickable.StopAtBounds

        ColumnLayout {
            id: col

            x: 10

            width: scroll.width - 22
            spacing: 14

            ColumnLayout {
                Layout.fillWidth: true
                Layout.topMargin: 2
                Layout.bottomMargin: 4
                spacing: 4

                Text {
                    text: I18n.t("config.about.dotfiles_title", "Dotfiles")
                    color: Theme.text

                    font {
                        pixelSize: 22
                        bold: true
                        family: Theme.fontFamilyDisplay
                    }

                }

                Text {
                    text: I18n.t("config.about.dotfiles_subtitle", "Configuración base de la sesión")
                    color: Theme.muted

                    font {
                        pixelSize: 12
                        family: Theme.fontFamily
                    }

                }

            }

            AboutCard {
                title: root.name
                url: root.homeUrl
                logoSource: "" // TODO: agregar config/assets/dotfiles-logo.svg
                fallbackIcon: "rocket-launch.svg"
                actions: [{
                    "icon": "folder.svg",
                    "label": I18n.t("config.about.dotfiles_docs", "Documentación"),
                    "url": root.docsUrl
                }, {
                    "icon": "alert.svg",
                    "label": I18n.t("config.about.dotfiles_issues", "Problemas"),
                    "url": root.issuesUrl
                }, {
                    "icon": "send.svg",
                    "label": I18n.t("config.about.dotfiles_discussions", "Discusiones"),
                    "url": root.discussionsUrl
                }, {
                    "icon": "smile.svg",
                    "label": I18n.t("config.about.dotfiles_donate", "Donar"),
                    "url": root.donateUrl
                }]
                onLogoClicked: (mouse) => {
                    if (mouse.button === Qt.LeftButton) {
                        if (leftClickCount === 0)
                            leftClickResetTimer.restart();

                        leftClickCount++;
                        if (leftClickCount >= 5) {
                            leftClickResetTimer.stop();
                            leftClickCount = 0;
                            if (!TestConfig.devModeActive) {
                                TestConfig.devModeActive = true;
                                sendNotification(I18n.t("config.about.dev_mode_unlocked", "Se desbloquearon los menús de desarrollador"));
                            }
                        }
                    } else if (mouse.button === Qt.RightButton) {
                        if (rightClickCount === 0)
                            rightClickResetTimer.restart();

                        rightClickCount++;
                        if (rightClickCount >= 5) {
                            rightClickResetTimer.stop();
                            rightClickCount = 0;
                            if (TestConfig.devModeActive) {
                                TestConfig.devModeActive = false;
                                sendNotification(I18n.t("config.about.dev_mode_locked", "Se bloquearon las opciones de desarrollador"));
                            }
                        }
                    }
                }
            }

        }

        ScrollIndicatorOverlay {}
        ScrollBar.vertical: ScrollBar {
            policy: ScrollBar.AsNeeded
            visible: !Theme.hideScrollbars && (size < 1)

            contentItem: Rectangle {
                implicitWidth: 4
                radius: 2
                color: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.45)
            }

        }

    }

}
