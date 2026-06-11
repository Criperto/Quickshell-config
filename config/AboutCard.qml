// AboutCard.qml — card reusable para "Acerca de" (distro / dotfiles).
//
// Layout: logo circular | nombre + URL clicable. Debajo, fila de botones
// Icon+Text que abren URLs externas. Botones con URL vacía se ocultan.

import "."
import ".."
import QtQuick
import QtQuick.Layouts
import QtQuick.Effects
import Quickshell
import Quickshell.Widgets

Rectangle {
    id: card

    // Datos del card
    property string title: ""
    property string url: ""
    property string logoSource: ""        // file:// o relative path
    property string fallbackIcon: "lightbulb.svg"  // si logoSource falla

    // Botones: lista de { icon, label, url }
    property var actions: []

    // Solo abre URLs reales (no placeholders tipo "{HOME_URL}" ni vacíos).
    function _openUrl(u) {
        if (!u || u === "" || u.charAt(0) === "{") return
        Qt.openUrlExternally(u)
    }

    Layout.fillWidth: true
    implicitHeight: col.implicitHeight + 28
    radius: 12
    color: Qt.hsva(Theme.surface.hsvHue,
                   Math.min(1, Theme.surface.hsvSaturation),
                   Math.min(1, Theme.surface.hsvValue + 0.04), 1)
    border.color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.08)
    border.width: 1

    ColumnLayout {
        id: col
        anchors { left: parent.left; right: parent.right; top: parent.top; margins: 14 }
        spacing: 12

        // ── Header: logo + nombre + URL ──────────────────────────────────
        RowLayout {
            Layout.fillWidth: true
            spacing: 14

            // Logo: 64x64 slot. Si la imagen carga → flotante, sin círculo,
            // PreserveAspectFit. Si falla → círculo accent + ícono fallback.
            Item {
                width: 64; height: 64

                readonly property bool hasLogo: logo.status === Image.Ready

                // Círculo accent (solo cuando no hay logo cargado)
                Rectangle {
                    anchors.fill: parent
                    radius: width / 2
                    visible: !parent.hasLogo
                    color: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.18)
                    border.color: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.45)
                    border.width: 1

                    Image {
                        anchors.centerIn: parent
                        width: 28; height: 28
                        source: Theme.iconsPath + card.fallbackIcon
                        sourceSize: Qt.size(28,28)
                        layer.enabled: true
                        layer.effect: MultiEffect { colorization: 1.0; colorizationColor: Theme.accent }
                    }
                }

                // Logo flotante (sin clip, mismo bbox que tendría el círculo)
                Image {
                    id: logo
                    anchors.fill: parent
                    source: card.logoSource
                    fillMode: Image.PreserveAspectFit
                    sourceSize: Qt.size(128, 128)
                    asynchronous: true
                    visible: status === Image.Ready
                    smooth: true
                    mipmap: true
                }
            }

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 4

                Text {
                    Layout.fillWidth: true
                    text: card.title
                    color: Theme.text
                    elide: Text.ElideRight
                    font { pixelSize: 20; bold: true; family: Theme.fontFamilyDisplay }
                }

                Text {
                    Layout.fillWidth: true
                    text: card.url
                    visible: card.url !== ""
                    color: urlHov.hovered ? Theme.accent
                          : Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.85)
                    elide: Text.ElideRight
                    font { pixelSize: 12; family: Theme.fontFamily; underline: urlHov.hovered }
                    Behavior on color { ColorAnimation { duration: 100 } }
                    HoverHandler { id: urlHov }
                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: card._openUrl(card.url)
                    }
                }
            }
        }

        // ── Fila de botones de acción ───────────────────────────────────
        Flow {
            Layout.fillWidth: true
            Layout.topMargin: 4
            spacing: 8

            Repeater {
                model: card.actions

                delegate: Rectangle {
                    required property var modelData
                    visible: modelData.url !== ""

                    implicitWidth: actRow.implicitWidth + 20
                    implicitHeight: 32
                    radius: 8
                    color: actMa.pressed
                        ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Math.min(1, Theme.accent.hsvValue + 0.18), 0.55)
                        : actHov.containsMouse
                          ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.32)
                          : Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.18)
                    scale: actMa.pressed ? 0.94 : 1
                    Behavior on color { ColorAnimation { duration: 80 } }
                    Behavior on scale { NumberAnimation { duration: 80; easing.type: Easing.OutCubic } }
                    HoverHandler { id: actHov }

                    Row {
                        id: actRow
                        anchors.centerIn: parent
                        spacing: 6
                        Image {
                            width: 14; height: 14
                            anchors.verticalCenter: parent.verticalCenter
                            source: Theme.iconsPath + modelData.icon
                            sourceSize: Qt.size(14,14)
                            layer.enabled: true
                            layer.effect: MultiEffect { colorization: 1.0; colorizationColor: Theme.accent }
                        }
                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            text: modelData.label
                            color: Theme.accent
                            font { pixelSize: 12; bold: true; family: Theme.fontFamily }
                        }
                    }

                    MouseArea {
                        id: actMa
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: card._openUrl(modelData.url)
                    }
                }
            }
        }
    }
}
