// AboutDistro.qml — vista "Acerca de → Distribución".
//
// Datos detectados de /etc/os-release vía DistroInfo singleton.
// Botones con URL vacía se ocultan automáticamente.

import "."
import CripertoShell 1.0
import QtQuick
import QtQuick.Layouts
import QtQuick.Controls
import Quickshell

Item {
    id: root

    Flickable {
        id: scroll
        anchors.fill: parent
        contentHeight: col.implicitHeight
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        ScrollBar.vertical: CustomScrollBar { id: vbar }

        ColumnLayout {
            id: col
            x: 10
            width: scroll.width - 20 - vbar.reservedSpace
            spacing: 14

            // Header
            ColumnLayout {
                Layout.fillWidth: true
                Layout.topMargin: 2
                Layout.bottomMargin: 4
                spacing: 4
                Text {
                    text: I18n.t("config.distro.title")
                    color: Theme.text
                    font { pixelSize: 22; bold: true; family: Theme.fontFamilyDisplay }
                }
                Text {
                    text: I18n.t("config.distro.subtitle")
                    color: Theme.muted
                    font { pixelSize: 12; family: Theme.fontFamily }
                }
            }

            AboutCard {
                title: DistroInfo.name !== "" ? DistroInfo.name : I18n.t("config.distro.unknown")
                url:   DistroInfo.homeUrl
                logoSource: DistroInfo.logoPath
                fallbackIcon: "lightbulb.svg"
                actions: [
                    { icon: "folder.svg",       label: I18n.t("config.distro.docs"),    url: DistroInfo.docsUrl    },
                    { icon: "headphones.svg",   label: I18n.t("config.distro.support"), url: DistroInfo.supportUrl },
                    { icon: "alert.svg",        label: I18n.t("config.distro.bug"),     url: DistroInfo.bugUrl     },
                    { icon: "shield-lock.svg",  label: I18n.t("config.distro.privacy"), url: DistroInfo.privacyUrl },
                ]
            }
        }
    }
}
