import QtQuick
import QtQuick.Effects
import QtQuick.Layouts
import CripertoShell 1.0

// WelcomeHeroPage.qml — Página 1 de la maqueta de bienvenida (logo + título + subtítulo).
Item {
    id: page

    ColumnLayout {
        anchors.centerIn: parent
        width: Math.min(parent.width - 64, 680)
        spacing: 16

        // Contenedor con margen extra para evitar recorte de sombra alrededor del SVG
        Item {
            Layout.alignment: Qt.AlignHCenter
            width: 144
            height: 144

            Image {
                id: logoImg
                anchors.centerIn: parent
                width: 112
                height: 112
                source: Theme.iconsPath + "CripertoShell.svg"
                sourceSize: Qt.size(112, 112)
                fillMode: Image.PreserveAspectFit
                smooth: true
                mipmap: true
                layer.enabled: visible && !GamemodeService.gamemodeActive
                layer.effect: MultiEffect {
                    shadowEnabled: !GamemodeService.gamemodeActive
                    shadowColor: "#A0000000"
                    shadowBlur: 0.65
                    shadowHorizontalOffset: 0
                    shadowVerticalOffset: 4
                }
            }
        }

        Text {
            Layout.fillWidth: true
            horizontalAlignment: Text.AlignHCenter
            wrapMode: Text.WordWrap
            text: I18n.t("welcome.hero.title", "Bienvenido/a a CripertoShell")
            color: Theme.text
            font {
                family: Theme.fontFamilyDisplay
                pixelSize: Math.round(28 * Theme.fontSizeScale)
                bold: true
            }
        }

        Text {
            Layout.fillWidth: true
            horizontalAlignment: Text.AlignHCenter
            wrapMode: Text.WordWrap
            text: I18n.t("welcome.hero.subtitle", "Vamos a configurar algunas cosas para que se adapte a ti")
            color: Theme.muted
            font {
                family: Theme.fontFamily
                pixelSize: Theme.fontSizeTitleLarge
            }
        }
    }
}
