import QtQuick
import QtQuick.Layouts
import CripertoShell 1.0

// WelcomeHyprlandPage.qml — Página 2 de la maqueta: encabezado para ajustes básicos de Hyprland.
Item {
    id: page

    ColumnLayout {
        anchors.fill: parent
        anchors.topMargin: 36
        anchors.leftMargin: 44
        anchors.rightMargin: 44
        anchors.bottomMargin: 96
        spacing: 24

        ColumnLayout {
            Layout.fillWidth: true
            spacing: 4

            Text {
                Layout.fillWidth: true
                elide: Text.ElideRight
                text: I18n.t("welcome.hyprland.title", "Configurar Hyprland")
                color: Theme.text
                font {
                    family: Theme.fontFamilyDisplay
                    pixelSize: Math.round(24 * Theme.fontSizeScale)
                    bold: true
                }
            }

            Text {
                Layout.fillWidth: true
                wrapMode: Text.WordWrap
                text: I18n.t("welcome.hyprland.subtitle", "Ajustes básicos de Hyprland")
                color: Theme.muted
                font {
                    family: Theme.fontFamily
                    pixelSize: Theme.fontSizeBody
                }
            }
        }

        // Área reservada para los controles de la maqueta (sliders / switches) en la siguiente fase
        Item {
            id: controlsSlot
            Layout.fillWidth: true
            Layout.fillHeight: true
        }
    }
}
