// AboutCard.qml — card reusable para "Acerca de" (distro / dotfiles).
// Layout: logo circular | nombre + URL clicable. Debajo, fila de botones
// Icon+Text que abren URLs externas. Botones con URL vacía se ocultan.

import "."
import ".."
import QtQuick
import QtQuick.Effects
import QtQuick.Layouts
import Quickshell
import Quickshell.Widgets

Rectangle {
    id: card

    // Datos del card
    property string title: ""
    property string url: ""
    property string logoSource: "" // file:// o relative path
    property string fallbackIcon: "lightbulb.svg" // si logoSource falla
    // Botones: lista de { icon, label, url }
    property var actions: []

    signal logoClicked(var mouse)

    // Solo abre URLs reales (no placeholders tipo "{HOME_URL}" ni vacíos).
    function _openUrl(u) {
        if (!u || u === "" || u.charAt(0) === "{")
            return ;

        Qt.openUrlExternally(u);
    }

    Layout.fillWidth: true
    implicitHeight: col.implicitHeight + 28
    radius: 12
    color: Qt.hsva(Theme.surface.hsvHue, Math.min(1, Theme.surface.hsvSaturation), Math.min(1, Theme.surface.hsvValue + 0.04), 1)
    border.color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.08)
    border.width: 1

    ColumnLayout {
        id: col

        spacing: 12

        anchors {
            left: parent.left
            right: parent.right
            top: parent.top
            margins: 14
        }

        // ── Header: logo + nombre + URL ──────────────────────────────────
        RowLayout {
            Layout.fillWidth: true
            spacing: 14

            // Logo: 96x96 slot con hitbox expandida para el efecto 3D.
            Item {
                id: logoContainer

                readonly property bool hasLogo: logo.status === Image.Ready
                // ── 3D Tilt Hover Effect ─────────────────────────────────────
                readonly property bool tiltEnabled: !GamemodeService.gamemodeActive
                readonly property real maxAngle: 28
                // Normalized mouse coordinates relative to the 96x96 icon center
                readonly property real normX: tiltEnabled && logoMa.containsMouse ? Math.max(-1, Math.min(1, (logoMa.mouseX - logoMa.hitPad - width / 2) / (width / 2))) : 0
                readonly property real normY: tiltEnabled && logoMa.containsMouse ? Math.max(-1, Math.min(1, (logoMa.mouseY - logoMa.hitPad - height / 2) / (height / 2))) : 0
                property real angleX: tiltEnabled && logoMa.containsMouse ? -normY * maxAngle : 0
                property real angleY: tiltEnabled && logoMa.containsMouse ? normX * maxAngle : 0
                property real scaleFactor: tiltEnabled && logoMa.containsMouse ? 1.15 : 1
                property list<QtObject> tiltTransforms

                tiltTransforms: [
                    Translate {
                        x: -logoContainer.width / 2
                        y: -logoContainer.height / 2
                    },
                    Scale {
                        xScale: logoContainer.scaleFactor
                        yScale: logoContainer.scaleFactor
                    },
                    Rotation {
                        angle: logoContainer.angleX

                        axis {
                            x: 1
                            y: 0
                            z: 0
                        }

                    },
                    Rotation {
                        angle: logoContainer.angleY

                        axis {
                            x: 0
                            y: 1
                            z: 0
                        }

                    },
                    Matrix4x4 {
                        matrix: Qt.matrix4x4(1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, -1 / 180, 0, 0, 0, 1)
                    },
                    Translate {
                        x: logoContainer.width / 2
                        y: logoContainer.height / 2
                    }
                ]
                width: 96
                height: 96
                transform: tiltEnabled ? tiltTransforms : []

                // Círculo accent (solo cuando no hay logo cargado)
                Rectangle {
                    anchors.fill: parent
                    radius: width / 2
                    visible: !logoContainer.hasLogo
                    color: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.18)
                    border.color: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.45)
                    border.width: 1
                    layer.enabled: logoContainer.tiltEnabled

                    Image {
                        anchors.centerIn: parent
                        width: 40
                        height: 40
                        source: Theme.iconsPath + card.fallbackIcon
                        sourceSize: Qt.size(40, 40)
                        layer.enabled: true

                        layer.effect: MultiEffect {
                            colorization: 1
                            colorizationColor: Theme.accent
                        }

                    }

                    layer.effect: MultiEffect {
                        shadowEnabled: true
                        shadowColor: Qt.rgba(0, 0, 0, 0.45)
                        shadowBlur: 0.2 + (logoContainer.scaleFactor - 1) * 4.5
                        shadowHorizontalOffset: -(logoContainer.angleY / logoContainer.maxAngle) * 8
                        shadowVerticalOffset: (logoContainer.angleX / logoContainer.maxAngle) * 8 + 3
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
                    mipmap: false
                    layer.enabled: logoContainer.tiltEnabled

                    layer.effect: MultiEffect {
                        shadowEnabled: true
                        shadowColor: Qt.rgba(0, 0, 0, 0.45)
                        shadowBlur: 0.2 + (logoContainer.scaleFactor - 1) * 4.5
                        shadowHorizontalOffset: -(logoContainer.angleY / logoContainer.maxAngle) * 8
                        shadowVerticalOffset: (logoContainer.angleX / logoContainer.maxAngle) * 8 + 3
                    }

                }

                // Hitbox expandida para facilitar la interacción
                MouseArea {
                    id: logoMa

                    readonly property int hitPad: 20

                    x: -hitPad
                    y: -hitPad
                    width: logoContainer.width + hitPad * 2
                    height: logoContainer.height + hitPad * 2
                    hoverEnabled: logoContainer.tiltEnabled
                    acceptedButtons: Qt.LeftButton | Qt.RightButton
                    cursorShape: Qt.PointingHandCursor
                    onClicked: (mouse) => {
                        return card.logoClicked(mouse);
                    }
                }

                Behavior on angleX {
                    enabled: !GamemodeService.gamemodeActive

                    NumberAnimation {
                        duration: 180
                        easing.type: Easing.OutCubic
                    }

                }

                Behavior on angleY {
                    enabled: !GamemodeService.gamemodeActive

                    NumberAnimation {
                        duration: 180
                        easing.type: Easing.OutCubic
                    }

                }

                Behavior on scaleFactor {
                    enabled: !GamemodeService.gamemodeActive

                    NumberAnimation {
                        duration: 180
                        easing.type: Easing.OutCubic
                    }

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

                    font {
                        pixelSize: 20
                        bold: true
                        family: Theme.fontFamilyDisplay
                    }

                }

                Text {
                    Layout.fillWidth: true
                    text: card.url
                    visible: card.url !== ""
                    color: urlHov.hovered ? Theme.accent : Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.85)
                    elide: Text.ElideRight

                    font {
                        pixelSize: 12
                        family: Theme.fontFamily
                        underline: urlHov.hovered
                    }

                    HoverHandler {
                        id: urlHov
                    }

                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: card._openUrl(card.url)
                    }

                    Behavior on color {
                        enabled: !GamemodeService.gamemodeActive

                        ColorAnimation {
                            duration: 100
                        }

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
                    color: actMa.pressed ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Math.min(1, Theme.accent.hsvValue + 0.18), 0.55) : actHov.containsMouse ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.32) : Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.18)
                    scale: actMa.pressed ? 0.94 : 1

                    HoverHandler {
                        id: actHov
                    }

                    Row {
                        id: actRow

                        anchors.centerIn: parent
                        spacing: 6

                        Image {
                            width: 14
                            height: 14
                            anchors.verticalCenter: parent.verticalCenter
                            source: Theme.iconsPath + modelData.icon
                            sourceSize: Qt.size(14, 14)
                            layer.enabled: true

                            layer.effect: MultiEffect {
                                colorization: 1
                                colorizationColor: Theme.accent
                            }

                        }

                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            text: modelData.label
                            color: Theme.accent

                            font {
                                pixelSize: 12
                                bold: true
                                family: Theme.fontFamily
                            }

                        }

                    }

                    MouseArea {
                        id: actMa

                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: card._openUrl(modelData.url)
                    }

                    Behavior on color {
                        enabled: !GamemodeService.gamemodeActive

                        ColorAnimation {
                            duration: 80
                        }

                    }

                    Behavior on scale {
                        enabled: !GamemodeService.gamemodeActive

                        NumberAnimation {
                            duration: 80
                            easing.type: Easing.OutCubic
                        }

                    }

                }

            }

        }

    }

}
