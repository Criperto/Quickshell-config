import "../components"
import QtQuick
import QtQuick.Controls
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
    readonly property bool hasAnyActivity: cameraApps.count > 0 || micApps.count > 0 || sshSessions.count > 0 || castApps.count > 0
    // Color de contenido (alto contraste sobre fondos verde/naranja de privacidad)
    readonly property color contentColor: Theme.textOn(PrivacyState.sshActive ? Theme.privacySsh : Theme.privacyCamMic)
    readonly property real targetCardWidth: (morphingCard && morphingCard.expandedWidth > 0)
        ? morphingCard.expandedWidth
        : ((panelRoot && panelRoot.width > 0) ? Math.max(300, panelRoot.width - 32) : 388)
    readonly property real panelHeightBudget: (panelRoot && panelRoot.height > 0) ? panelRoot.height : 900
    readonly property real topBaseHeight: (panelRoot && panelRoot.topSectionHeight > 0) ? panelRoot.topSectionHeight : 220
    readonly property real maxExpandedCardHeight: Math.max(400, panelHeightBudget - 32)
    readonly property real compactMaxCardHeight: Math.max(topBaseHeight, Math.min(Math.floor(panelHeightBudget * 0.50), panelHeightBudget - 220))
    readonly property real chromeHeight: privacyHeader.implicitHeight + privacyDivider.implicitHeight + auditBtn.implicitHeight + mainLayout.spacing * 3 + 28
    readonly property real sectionsNeededH: Math.max(40, Math.ceil(sectionsColumn.implicitHeight))
    readonly property real neededCardHeight: chromeHeight + sectionsNeededH
    readonly property bool needsFullExpand: neededCardHeight > compactMaxCardHeight
    readonly property real targetCardHeight: needsFullExpand
        ? maxExpandedCardHeight
        : Math.max(topBaseHeight, neededCardHeight)

    implicitHeight: Math.min(maxExpandedCardHeight, neededCardHeight)

    ColumnLayout {
        id: mainLayout

        spacing: 10
        x: 14
        y: 14
        width: Math.max(240, root.targetCardWidth - 28)
        height: Math.max(80, root.targetCardHeight - 28)

        // Encabezado
        SubmenuHeader {
            id: privacyHeader
            contentColor: root.contentColor
            backRadius: 10
            backIconSize: 16
            backBgColor: Qt.rgba(0, 0, 0, 0.2)
            backHoverColor: Qt.rgba(0, 0, 0, 0.28)
            backPressColor: Qt.rgba(0, 0, 0, 0.35)
            animateBack: true
            iconSource: Theme.iconsPath + "shield.svg"
            iconSize: 18
            title: I18n.t("applets.privacy.in_use", "In use now:")
            titlePixelSize: Theme.fontSizeSubheading
            onBackClicked: {
                if (root.panelRoot && typeof root.panelRoot.closePrivacyMenu === "function")
                    root.panelRoot.closePrivacyMenu()
            }
        }

        // Línea divisoria
        Rectangle {
            id: privacyDivider
            Layout.fillWidth: true
            Layout.preferredHeight: 1
            implicitHeight: 1
            color: root.contentColor
            opacity: 0.25
        }

        ScrollView {
            id: privacyScrollView
            Layout.fillWidth: true
            Layout.fillHeight: true
            Layout.minimumHeight: Math.min(root.sectionsNeededH, 80)
            implicitHeight: Math.min(root.sectionsNeededH, Math.max(80, root.maxExpandedCardHeight - root.chromeHeight))
            contentWidth: availableWidth
            clip: true

            ScrollBar.horizontal.policy: ScrollBar.AlwaysOff
            ScrollBar.vertical: CustomScrollBar {
                id: privacySb
                baseColor: root.contentColor
            }

            ColumnLayout {
                id: sectionsColumn
                width: Math.max(200, mainLayout.width - privacySb.reservedSpace)
                spacing: 10

                PrivacySection {
                    iconName: "microphone.svg"
                    sectionTitle: I18n.t("applets.privacy.microphone", "Micrófono")
                    model: root.micApps
                    contentColor: root.contentColor
                }

                PrivacySection {
                    iconName: "camera.svg"
                    sectionTitle: I18n.t("applets.privacy.camera", "Cámara")
                    model: root.cameraApps
                    contentColor: root.contentColor
                }

                PrivacySection {
                    iconName: "cast.svg"
                    sectionTitle: I18n.t("applets.privacy.screen_share", "Pantalla compartida")
                    model: root.castApps
                    contentColor: root.contentColor
                }

                PrivacySection {
                    iconName: "terminal.svg"
                    sectionTitle: I18n.t("applets.privacy.ssh_access", "SSH")
                    model: root.sshSessions
                    labelProp: "sessionInfo"
                    contentColor: root.contentColor
                }

                // Estado ninguna actividad
                Item {
                    id: emptyStateItem
                    visible: !root.hasAnyActivity
                    Layout.fillWidth: true
                    implicitHeight: visible ? (emptyTxt.implicitHeight + 16) : 0

                    Text {
                        id: emptyTxt

                        anchors.centerIn: parent
                        width: parent.width
                        horizontalAlignment: Text.AlignHCenter
                        wrapMode: Text.WordWrap
                        text: I18n.t("applets.privacy.no_activity", "No hay dispositivos en uso")
                        color: root.contentColor
                        opacity: 0.65

                        font {
                            family: Theme.fontFamily
                            pixelSize: Theme.fontSizeBody
                        }

                    }

                }
            }
        }

        // Botón historial de auditoría
        Rectangle {
            id: auditBtn
            Layout.fillWidth: true
            Layout.preferredHeight: 34
            implicitHeight: 34
            radius: 8
            color: auditMa.containsPress ? Qt.rgba(0, 0, 0, 0.25) : (auditMa.containsMouse ? Qt.rgba(0, 0, 0, 0.15) : Qt.rgba(0, 0, 0, 0.08))

            RowLayout {
                anchors.centerIn: parent
                spacing: 6

                Image {
                    Layout.preferredWidth: 14
                    Layout.preferredHeight: 14
                    source: Theme.iconsPath + "recent.svg"
                    sourceSize: Qt.size(14, 14)
                    layer.enabled: visible && root.visible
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
                    var stateDir = Quickshell.env("XDG_STATE_HOME") || ((Quickshell.env("HOME") || "") + "/.local/state")
                    var auditPath = stateDir + "/quickshell/privacy_audit.txt"
                    Quickshell.execDetached(["xdg-open", auditPath])
                }
            }

            Behavior on color {
                enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                ColorAnimation { duration: 150 }
            }
        }

    }

}
