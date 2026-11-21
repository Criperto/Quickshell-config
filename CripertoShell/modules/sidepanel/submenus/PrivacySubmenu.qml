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
    // Color de contenido (oscuro para alto contraste sobre fondos verde/naranja)
    readonly property color contentColor: "#0F172A"

    implicitHeight: mainLayout.implicitHeight + 28

    component PrivacySection: ColumnLayout {
        id: secRoot
        required property string iconName
        required property string sectionTitle
        required property var model
        property string labelProp: "appName"

        visible: secRoot.model.count > 0
        Layout.fillWidth: true
        spacing: 4

        RowLayout {
            spacing: 6

            Image {
                width: 14
                height: 14
                source: Theme.iconsPath + secRoot.iconName
                sourceSize: Qt.size(14, 14)
                layer.enabled: visible && !GamemodeService.gamemodeActive
                layer.effect: MultiEffect {
                    colorization: 1
                    colorizationColor: root.contentColor
                }
            }

            Text {
                text: secRoot.sectionTitle
                color: root.contentColor
                font {
                    family: Theme.fontFamily
                    pixelSize: Theme.fontSizeBody
                    bold: true
                }
            }
        }

        Repeater {
            model: secRoot.model

            delegate: RowLayout {
                required property var modelData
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
                    text: modelData[secRoot.labelProp] ?? ""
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
        }

        PrivacySection {
            iconName: "camera.svg"
            sectionTitle: I18n.t("applets.privacy.camera", "Cámara")
            model: cameraApps
        }

        PrivacySection {
            iconName: "cast.svg"
            sectionTitle: I18n.t("applets.privacy.screen_share", "Pantalla compartida")
            model: castApps
        }

        PrivacySection {
            iconName: "terminal.svg"
            sectionTitle: I18n.t("applets.privacy.ssh_access", "SSH")
            model: sshSessions
            labelProp: "sessionInfo"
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
