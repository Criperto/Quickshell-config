import "../components"
import QtQuick
import QtQuick.Effects
import QtQuick.Layouts
import Quickshell
// PrivacySubmenu.qml — Submenú detallado de Privacidad para SidePanel
import CripertoShell 1.0

Item {
    id: root

    required property var panelRoot
    required property var morphingCard
    readonly property var cameraApps: PrivacyState.cameraApps
    readonly property var micApps: PrivacyState.micApps
    readonly property var sshSessions: PrivacyState.sshSessions
    readonly property var castApps: PrivacyState.castApps
    // Color de contenido (alto contraste sobre fondos verde/naranja de privacidad)
    readonly property color contentColor: Theme.textOn(PrivacyState.sshActive ? Theme.privacySsh : Theme.privacyCamMic)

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

        // Encabezado
        SubmenuHeader {
            contentColor: root.contentColor
            backRadius: 10
            backIconSize: 16
            backBgColor: Qt.rgba(0, 0, 0, 0.2)
            backHoverColor: Qt.rgba(0, 0, 0, 0.28)
            backPressColor: Qt.rgba(0, 0, 0, 0.35)
            animateBack: true
            iconSource: Theme.iconsPath + "shield.svg"
            iconSize: 18
            title: I18n.t("applets.privacy.in_use", "Se está usando ahora:")
            titlePixelSize: Theme.fontSizeSubheading
            onBackClicked: {
                if (root.panelRoot && typeof root.panelRoot.closePrivacyMenu === "function")
                    root.panelRoot.closePrivacyMenu()
            }
        }

        // Línea divisoria
        Rectangle {
            Layout.fillWidth: true
            height: 1
            color: root.contentColor
            opacity: 0.25
        }

        PrivacySection {
            iconName: "microphone.svg"
            sectionTitle: I18n.t("applets.privacy.microphone", "Micrófono")
            model: micApps
            contentColor: root.contentColor
        }

        PrivacySection {
            iconName: "camera.svg"
            sectionTitle: I18n.t("applets.privacy.camera", "Cámara")
            model: cameraApps
            contentColor: root.contentColor
        }

        PrivacySection {
            iconName: "cast.svg"
            sectionTitle: I18n.t("applets.privacy.screen_share", "Pantalla compartida")
            model: castApps
            contentColor: root.contentColor
        }

        PrivacySection {
            iconName: "terminal.svg"
            sectionTitle: I18n.t("applets.privacy.ssh_access", "SSH")
            model: sshSessions
            labelProp: "sessionInfo"
            contentColor: root.contentColor
        }

        // Estado ninguna actividad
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

        // Botón historial de auditoría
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
