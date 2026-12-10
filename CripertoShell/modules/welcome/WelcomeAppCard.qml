import QtQuick
import QtQuick.Effects
import QtQuick.Layouts
import CripertoShell 1.0

// WelcomeAppCard.qml — Tarjeta de selección única de aplicación para la grilla de WelcomeAppsPage.
Rectangle {
    id: card

    property string pkg: ""
    property string name: ""
    property string description: ""
    property string iconUrl: ""
    property string fallbackIconName: "travel-explore.svg"
    property bool installed: false
    property bool isDefault: false
    property bool selected: false
    property bool installing: false
    property bool interactionBlocked: false

    signal clicked()

    readonly property string badgeText: {
        if (card.installing) return I18n.t("welcome.apps.badge_installing", "Instalando...");
        if (card.isDefault) return I18n.t("welcome.apps.badge_default", "Por defecto");
        if (card.installed) return I18n.t("welcome.apps.badge_installed", "Instalado");
        if (card.selected) return I18n.t("welcome.apps.badge_pending", "Se instalará");
        return "";
    }
    readonly property color badgeColor: (card.installed && !card.installing) ? Theme.success : Theme.accent

    implicitHeight: 86
    radius: 10
    opacity: (card.interactionBlocked && !card.installing) ? 0.52 : 1.0
    color: card.selected
        ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, cardHov.hovered ? 0.22 : 0.16)
        : (cardHov.hovered
            ? Qt.hsva(Theme.surface.hsvHue, Theme.surface.hsvSaturation, Math.min(1.0, Theme.surface.hsvValue + 0.08), 0.45)
            : Qt.hsva(Theme.surface.hsvHue, Theme.surface.hsvSaturation, Math.min(1.0, Theme.surface.hsvValue + 0.04), 0.28))
    border.width: card.selected ? 1.5 : 1
    border.color: card.selected
        ? Theme.accent
        : (cardHov.hovered
            ? Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.35)
            : Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.08))

    Behavior on color {
        enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
        ColorAnimation { duration: 120 }
    }
    Behavior on border.color {
        enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
        ColorAnimation { duration: 120 }
    }
    Behavior on opacity {
        enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
        NumberAnimation { duration: 150 }
    }

    HoverHandler {
        id: cardHov
        enabled: !card.interactionBlocked
    }

    MouseArea {
        anchors.fill: parent
        enabled: !card.interactionBlocked
        cursorShape: card.interactionBlocked ? Qt.ArrowCursor : Qt.PointingHandCursor
        onClicked: card.clicked()
    }

    RowLayout {
        anchors.fill: parent
        anchors.margins: 14
        spacing: 12

        Item {
            Layout.preferredWidth: 40
            Layout.preferredHeight: 40
            Layout.alignment: Qt.AlignVCenter

            Image {
                id: iconImg
                anchors.fill: parent
                source: (!card.installing && card.iconUrl !== "") ? card.iconUrl : ""
                sourceSize: Qt.size(48, 48)
                fillMode: Image.PreserveAspectFit
                smooth: true
                mipmap: true
                asynchronous: true
                visible: !card.installing && status === Image.Ready
            }

            Image {
                id: fallbackImg
                anchors.centerIn: parent
                width: 28
                height: 28
                sourceSize: Qt.size(28, 28)
                source: Theme.iconsPath + card.fallbackIconName
                smooth: true
                visible: !card.installing && !iconImg.visible
                layer.enabled: visible && !GamemodeService.gamemodeActive
                layer.effect: MultiEffect {
                    colorization: 1.0
                    colorizationColor: card.selected ? Theme.accent : Theme.muted
                }
            }

            Image {
                id: spinImg
                anchors.centerIn: parent
                width: 24
                height: 24
                sourceSize: Qt.size(24, 24)
                source: Theme.iconsPath + "loading.svg"
                smooth: true
                visible: card.installing
                layer.enabled: visible && !GamemodeService.gamemodeActive
                layer.effect: MultiEffect {
                    colorization: 1.0
                    colorizationColor: Theme.accent
                }

                NumberAnimation {
                    target: spinImg
                    property: "rotation"
                    from: 0
                    to: 360
                    duration: 900
                    loops: (Theme.animationsEnabled && !GamemodeService.gamemodeActive) ? Animation.Infinite : 1
                    running: card.installing && Theme.animationsEnabled && !GamemodeService.gamemodeActive
                    onStopped: spinImg.rotation = 0
                }
            }
        }

        ColumnLayout {
            Layout.fillWidth: true
            Layout.alignment: Qt.AlignVCenter
            spacing: 4

            RowLayout {
                Layout.fillWidth: true
                spacing: 6

                Text {
                    Layout.fillWidth: true
                    text: card.name
                    color: Theme.text
                    elide: Text.ElideRight
                    font {
                        family: Theme.fontFamily
                        pixelSize: Theme.fontSizeSubheading
                        bold: true
                    }
                }

                Rectangle {
                    visible: card.badgeText !== ""
                    Layout.alignment: Qt.AlignVCenter
                    implicitWidth: badgeLbl.implicitWidth + 12
                    implicitHeight: 18
                    radius: 9
                    color: Qt.hsva(card.badgeColor.hsvHue, card.badgeColor.hsvSaturation, card.badgeColor.hsvValue, 0.16)
                    border.width: 1
                    border.color: Qt.hsva(card.badgeColor.hsvHue, card.badgeColor.hsvSaturation, card.badgeColor.hsvValue, 0.35)

                    Text {
                        id: badgeLbl
                        anchors.centerIn: parent
                        text: card.badgeText
                        color: card.badgeColor
                        font {
                            family: Theme.fontFamily
                            pixelSize: Theme.fontSizeCaption
                            bold: true
                        }
                    }
                }
            }

            Text {
                Layout.fillWidth: true
                text: card.description
                color: Theme.muted
                wrapMode: Text.WordWrap
                maximumLineCount: 2
                elide: Text.ElideRight
                font {
                    family: Theme.fontFamily
                    pixelSize: Theme.fontSizeBodySecondary
                }
            }
        }
    }
}
