import QtQuick
import QtQuick.Effects
import QtQuick.Layouts
import Quickshell
// ─────────────────────────────────────────────────────────────────────────────
// PrivacySubmenu.qml — Submenú detallado de Privacidad para SidePanel
// ─────────────────────────────────────────────────────────────────────────────
import CripertoShell 1.0

Item {
    id: root

    required property var panelRoot
    required property var morphingCard
    readonly property var cameraApps: PrivacyState.cameraApps
    readonly property var micApps: PrivacyState.micApps
    readonly property var sshSessions: PrivacyState.sshSessions
    readonly property var castApps: PrivacyState.castApps
    // Color de contenido (oscuro para alto contraste sobre fondos verde/naranja)
    readonly property color contentColor: "#0F172A"

    implicitHeight: mainLayout.implicitHeight + 28

    ColumnLayout {
        id: mainLayout

        spacing: 10

        anchors {
            top: parent.top
            left: parent.left
            right: parent.right
            topMargin: 12
            leftMargin: 14
            rightMargin: 14
        }

        // ── ENCABEZADO ─────────────────────────────────────────────────────────
        RowLayout {
            Layout.fillWidth: true
            spacing: 8

            // Botón Volver (Chevron Left)
            Rectangle {
                width: 32
                height: 32
                radius: 10
                color: backMa.containsPress ? Qt.rgba(0, 0, 0, 0.35) : (backMa.containsMouse ? Qt.rgba(0, 0, 0, 0.28) : Qt.rgba(0, 0, 0, 0.2))

                Image {
                    anchors.centerIn: parent
                    width: 16
                    height: 16
                    source: Theme.iconsPath + "chevron-left.svg"
                    sourceSize: Qt.size(16, 16)
                    layer.enabled: true

                    layer.effect: MultiEffect {
                        colorization: 1
                        colorizationColor: root.contentColor
                    }

                }

                MouseArea {
                    id: backMa

                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        if (root.panelRoot && typeof root.panelRoot.closePrivacyMenu === "function")
                            root.panelRoot.closePrivacyMenu();

                    }
                }

                Behavior on color {
                    enabled: Theme.animationsEnabled

                    ColorAnimation {
                        duration: 150
                    }

                }

            }

            // Ícono de Escudo
            Image {
                width: 18
                height: 18
                source: Theme.iconsPath + "shield.svg"
                sourceSize: Qt.size(18, 18)
                Layout.alignment: Qt.AlignVCenter
                layer.enabled: true

                layer.effect: MultiEffect {
                    colorization: 1
                    colorizationColor: root.contentColor
                }

            }

            // Título
            Text {
                text: I18n.t("applets.privacy.in_use", "Se está usando ahora:")
                color: root.contentColor
                Layout.fillWidth: true

                font {
                    family: Theme.fontFamily
                    pixelSize: Theme.fontSizeSubheading
                    bold: true
                }

            }

        }

        // ── LÍNEA DIVISORIA ────────────────────────────────────────────────────
        Rectangle {
            Layout.fillWidth: true
            height: 1
            color: root.contentColor
            opacity: 0.25
        }

        // ── SECCIÓN MICRÓFONO ──────────────────────────────────────────────────
        ColumnLayout {
            visible: micApps.count > 0
            Layout.fillWidth: true
            spacing: 4

            RowLayout {
                spacing: 6

                Image {
                    width: 14
                    height: 14
                    source: Theme.iconsPath + "microphone.svg"
                    sourceSize: Qt.size(14, 14)
                    layer.enabled: true

                    layer.effect: MultiEffect {
                        colorization: 1
                        colorizationColor: root.contentColor
                    }

                }

                Text {
                    text: I18n.t("applets.privacy.microphone", "Micrófono")
                    color: root.contentColor

                    font {
                        family: Theme.fontFamily
                        pixelSize: Theme.fontSizeBody
                        bold: true
                    }

                }

            }

            Repeater {
                model: micApps

                delegate: RowLayout {
                    Layout.fillWidth: true
                    spacing: 8

                    Rectangle {
                        width: 5
                        height: 5
                        radius: 3
                        color: root.contentColor
                        opacity: 0.7
                        Layout.alignment: Qt.AlignVCenter
                    }

                    Text {
                        text: model.appName
                        color: root.contentColor
                        elide: Text.ElideRight
                        Layout.fillWidth: true

                        font {
                            family: Theme.fontFamily
                            pixelSize: Theme.fontSizeBody
                        }

                    }

                }

            }

        }

        // ── SECCIÓN CÁMARA ─────────────────────────────────────────────────────
        ColumnLayout {
            visible: cameraApps.count > 0
            Layout.fillWidth: true
            spacing: 4

            RowLayout {
                spacing: 6

                Image {
                    width: 14
                    height: 14
                    source: Theme.iconsPath + "camera.svg"
                    sourceSize: Qt.size(14, 14)
                    layer.enabled: true

                    layer.effect: MultiEffect {
                        colorization: 1
                        colorizationColor: root.contentColor
                    }

                }

                Text {
                    text: I18n.t("applets.privacy.camera", "Cámara")
                    color: root.contentColor

                    font {
                        family: Theme.fontFamily
                        pixelSize: Theme.fontSizeBody
                        bold: true
                    }

                }

            }

            Repeater {
                model: cameraApps

                delegate: RowLayout {
                    Layout.fillWidth: true
                    spacing: 8

                    Rectangle {
                        width: 5
                        height: 5
                        radius: 3
                        color: root.contentColor
                        opacity: 0.7
                        Layout.alignment: Qt.AlignVCenter
                    }

                    Text {
                        text: model.appName
                        color: root.contentColor
                        elide: Text.ElideRight
                        Layout.fillWidth: true

                        font {
                            family: Theme.fontFamily
                            pixelSize: Theme.fontSizeBody
                        }

                    }

                }

            }

        }

        // ── SECCIÓN PANTALLA COMPARTIDA / CAST ─────────────────────────────────
        ColumnLayout {
            visible: castApps.count > 0
            Layout.fillWidth: true
            spacing: 4

            RowLayout {
                spacing: 6

                Image {
                    width: 14
                    height: 14
                    source: Theme.iconsPath + "cast.svg"
                    sourceSize: Qt.size(14, 14)
                    layer.enabled: true

                    layer.effect: MultiEffect {
                        colorization: 1
                        colorizationColor: root.contentColor
                    }

                }

                Text {
                    text: I18n.t("applets.privacy.screen_share", "Pantalla compartida")
                    color: root.contentColor

                    font {
                        family: Theme.fontFamily
                        pixelSize: Theme.fontSizeBody
                        bold: true
                    }

                }

            }

            Repeater {
                model: castApps

                delegate: RowLayout {
                    Layout.fillWidth: true
                    spacing: 8

                    Rectangle {
                        width: 5
                        height: 5
                        radius: 3
                        color: root.contentColor
                        opacity: 0.7
                        Layout.alignment: Qt.AlignVCenter
                    }

                    Text {
                        text: model.appName
                        color: root.contentColor
                        elide: Text.ElideRight
                        Layout.fillWidth: true

                        font {
                            family: Theme.fontFamily
                            pixelSize: Theme.fontSizeBody
                        }

                    }

                }

            }

        }

        // ── SECCIÓN SSH ────────────────────────────────────────────────────────
        ColumnLayout {
            visible: sshSessions.count > 0
            Layout.fillWidth: true
            spacing: 4

            RowLayout {
                spacing: 6

                Image {
                    width: 14
                    height: 14
                    source: Theme.iconsPath + "terminal.svg"
                    sourceSize: Qt.size(14, 14)
                    layer.enabled: true

                    layer.effect: MultiEffect {
                        colorization: 1
                        colorizationColor: root.contentColor
                    }

                }

                Text {
                    text: I18n.t("applets.privacy.ssh_access", "SSH")
                    color: root.contentColor

                    font {
                        family: Theme.fontFamily
                        pixelSize: Theme.fontSizeBody
                        bold: true
                    }

                }

            }

            Repeater {
                model: sshSessions

                delegate: RowLayout {
                    Layout.fillWidth: true
                    spacing: 8

                    Rectangle {
                        width: 5
                        height: 5
                        radius: 3
                        color: root.contentColor
                        opacity: 0.7
                        Layout.alignment: Qt.AlignVCenter
                    }

                    Text {
                        text: model.sessionInfo
                        color: root.contentColor
                        elide: Text.ElideRight
                        Layout.fillWidth: true

                        font {
                            family: Theme.fontFamily
                            pixelSize: Theme.fontSizeBody
                        }

                    }

                }

            }

        }

        // ── ESTADO NINGUNA ACTIVIDAD ───────────────────────────────────────────
        Item {
            visible: cameraApps.count === 0 && micApps.count === 0 && sshSessions.count === 0 && castApps.count === 0
            Layout.fillWidth: true
            implicitHeight: emptyTxt.implicitHeight + 10

            Text {
                id: emptyTxt

                anchors.centerIn: parent
                text: I18n.t("applets.privacy.no_activity", "No hay dispositivos en uso")
                color: root.contentColor
                opacity: 0.6

                font {
                    family: Theme.fontFamily
                    pixelSize: Theme.fontSizeBody
                }

            }

        }

        Item {
            height: 4
        }

        // ── BOTÓN HISTORIAL DE AUDITORÍA ───────────────────────────────────────
        Rectangle {
            Layout.fillWidth: true
            height: 32
            radius: 8
            color: auditMa.containsPress ? Qt.rgba(0, 0, 0, 0.25) : (auditMa.containsMouse ? Qt.rgba(0, 0, 0, 0.15) : Qt.rgba(0, 0, 0, 0.08))

            RowLayout {
                anchors.centerIn: parent
                spacing: 6

                Image {
                    width: 14
                    height: 14
                    source: Theme.iconsPath + "recent.svg"
                    sourceSize: Qt.size(14, 14)
                    layer.enabled: true
                    layer.effect: MultiEffect {
                        colorization: 1
                        colorizationColor: root.contentColor
                    }
                }

                Text {
                    text: I18n.t("applets.privacy.view_history", "Ver historial de auditoría")
                    color: root.contentColor
                    font {
                        family: Theme.fontFamily
                        pixelSize: Theme.fontSizeCaption
                        bold: true
                    }
                }
            }

            MouseArea {
                id: auditMa
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: {
                    var auditPath = (Quickshell.env("HOME") || "") + "/.local/state/quickshell/privacy_audit.txt"
                    Quickshell.execDetached(["xdg-open", auditPath])
                }
            }

            Behavior on color {
                enabled: Theme.animationsEnabled
                ColorAnimation { duration: 150 }
            }
        }

    }

}
