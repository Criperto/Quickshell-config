// AboutDotfiles.qml — vista "Acerca de → Dotfiles".
//
// Datos hardcoded (los dotfiles son ese repo específico). Patrón
// inspirado en el About de end-4/dots-hyprland.

import "."
import ".."
import QtQuick
import QtQuick.Layouts
import QtQuick.Controls
import Quickshell

Item {
    id: root

    // Placeholders — reemplazar cuando se defina nombre/repo definitivo.
    readonly property string name:           "{NOMBRE GENERICO}"
    readonly property string homeUrl:        "{HOME_URL}"
    readonly property string docsUrl:        "{DOCS_URL}"
    readonly property string issuesUrl:      "{ISSUES_URL}"
    readonly property string discussionsUrl: "{DISCUSSIONS_URL}"
    readonly property string donateUrl:      "{DONATE_URL}"

    Flickable {
        id: scroll
        anchors.fill: parent
        contentHeight: col.implicitHeight
        clip: true
        boundsBehavior: Flickable.StopAtBounds

        ScrollBar.vertical: ScrollBar {
            policy: ScrollBar.AsNeeded
            visible: size < 1.0
            contentItem: Rectangle {
                implicitWidth: 4; radius: 2
                color: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.45)
            }
        }

        ColumnLayout {
            id: col
            width: scroll.width - 12
            spacing: 14

            ColumnLayout {
                Layout.fillWidth: true
                Layout.topMargin: 2
                Layout.bottomMargin: 4
                spacing: 4
                Text {
                    text: I18n.t("config.about.dotfiles_title", "Dotfiles")
                    color: Theme.text
                    font { pixelSize: 22; bold: true; family: Theme.fontFamilyDisplay }
                }
                Text {
                    text: I18n.t("config.about.dotfiles_subtitle", "Configuración base de la sesión")
                    color: Theme.muted
                    font { pixelSize: 12; family: Theme.fontFamily }
                }
            }

            AboutCard {
                title: root.name
                url: root.homeUrl
                logoSource: ""  // TODO: agregar config/assets/dotfiles-logo.svg
                fallbackIcon: "rocket-launch.svg"
                actions: [
                    { icon: "folder.svg",        label: I18n.t("config.about.dotfiles_docs", "Documentación"), url: root.docsUrl        },
                    { icon: "alert.svg",         label: I18n.t("config.about.dotfiles_issues", "Problemas"),     url: root.issuesUrl      },
                    { icon: "send.svg",          label: I18n.t("config.about.dotfiles_discussions", "Discusiones"),   url: root.discussionsUrl },
                    { icon: "smile.svg",         label: I18n.t("config.about.dotfiles_donate", "Donar"),         url: root.donateUrl      },
                ]
            }
        }
    }
}
