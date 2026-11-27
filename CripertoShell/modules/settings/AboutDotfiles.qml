// AboutDotfiles.qml — vista "Acerca de → Dotfiles".
// Mantiene enlaces oficiales y el easter-egg de 5 clics para DevMode sobre el
// logo, adoptando el banner superior con Theme.color1 como fallback y botones
// de ancho completo sin tarjeta derecha.

import "."
import CripertoShell 1.0
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import Quickshell.Io

Item {
    id: root

    property int leftClickCount: 0
    property int rightClickCount: 0
    readonly property string name: "CripertoShell"
    readonly property string homeUrl: "https://criperto.github.io/CripertoShellWeb/"
    readonly property string docsUrl: "https://github.com/Criperto/CripertoShell"
    readonly property string issuesUrl: "https://github.com/Criperto/CripertoShell/issues"
    readonly property string discussionsUrl: "https://github.com/Criperto/CripertoShell/discussions"
    readonly property string donateUrl: ""

    readonly property color baseBtnColor: "#FF5912"

    readonly property var actionButtons: [
        { icon: "folder.svg", label: I18n.t("config.about.dotfiles_docs", "Documentación"),        url: root.docsUrl },
        { icon: "alert.svg",  label: I18n.t("config.about.dotfiles_issues", "Problemas"),          url: root.issuesUrl },
        { icon: "send.svg",   label: I18n.t("config.about.dotfiles_discussions", "Discusiones"),   url: root.discussionsUrl },
        { icon: "smile.svg",  label: I18n.t("config.about.dotfiles_donate", "Donar"),              url: root.donateUrl }
    ].filter(function(item) { return item.url !== ""; })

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

    Component.onDestruction: {
        notifyProc.running = false;
    }

    Flickable {
        id: scroll

        anchors.fill: parent
        contentHeight: col.implicitHeight + 16
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        ScrollBar.vertical: CustomScrollBar { id: vbar }

        ColumnLayout {
            id: col

            x: 10
            width: scroll.width - 20 - vbar.reservedSpace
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
                        pixelSize: Theme.fontSizeDisplay
                        bold: true
                        family: Theme.fontFamilyDisplay
                    }
                }

                Text {
                    text: I18n.t("config.about.dotfiles_subtitle", "Configuración base de la sesión")
                    color: Theme.muted

                    font {
                        pixelSize: Theme.fontSizeBody
                        family: Theme.fontFamily
                    }
                }
            }

            AboutHeroBanner {
                Layout.fillWidth: true
                title: root.name
                url: root.homeUrl
                logoSource: Theme.iconsPath + "CripertoShell.svg"
                bannerImageSource: Theme.iconsPath + "CripertoShellBanner.svg"
                fallbackIcon: "rocket-launch.svg"
                fallbackColor: root.baseBtnColor
                logoClickable: true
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

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 10

                Repeater {
                    model: root.actionButtons

                    delegate: AboutActionButton {
                        required property var modelData

                        Layout.fillWidth: true
                        icon: modelData.icon
                        label: modelData.label
                        url: modelData.url
                        baseColor: root.baseBtnColor
                        foregroundColor: root.baseBtnColor
                    }
                }
            }
        }
    }
}
