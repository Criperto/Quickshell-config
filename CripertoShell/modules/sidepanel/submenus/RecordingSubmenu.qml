import QtQuick
import QtQuick.Effects
import QtQuick.Layouts
import Quickshell
// RecordingSubmenu.qml — Submenú detallado de Grabación para SidePanel
import CripertoShell 1.0

Item {
    id: root

    required property var panelRoot
    required property var morphingCard
    readonly property bool recording: RecordingState.recording
    readonly property bool paused: RecordingState.paused
    readonly property string elapsedFormatted: RecordingState.elapsedFormatted
    // Color de contenido (contrastado sobre Theme.recording, o color de texto contrastado sobre wifiOffColor)
    readonly property color contentColor: recording ? Theme.textOn(Theme.recording) : ((panelRoot && panelRoot.wifiOffTextColor !== undefined) ? panelRoot.wifiOffTextColor : Theme.text)
    readonly property real targetCardWidth: (morphingCard && morphingCard.expandedWidth > 0)
        ? morphingCard.expandedWidth
        : ((panelRoot && panelRoot.width > 0) ? Math.max(300, panelRoot.width - 32) : 388)
    readonly property real footerHeight: (manageFooter.implicitHeight > 0 ? manageFooter.implicitHeight : manageFooter.height)
    readonly property real baseContentHeight: recHeader.implicitHeight + Math.max(48, recActionRow.implicitHeight) + recToggles.implicitHeight + mainLayout.spacing * 2 + 28
    readonly property real targetCardHeight: (morphingCard && morphingCard.expandedHeight > 0)
        ? morphingCard.expandedHeight
        : ((panelRoot && panelRoot.topSectionHeight > 0) ? Math.max(panelRoot.topSectionHeight, baseContentHeight) : baseContentHeight)
    readonly property bool showManageFooter: targetCardHeight >= (baseContentHeight + mainLayout.spacing + footerHeight)

    implicitHeight: baseContentHeight

    ColumnLayout {
        id: mainLayout

        spacing: 12
        x: 14
        y: 14
        width: Math.max(240, root.targetCardWidth - 28)
        height: Math.max(root.baseContentHeight - 28, root.targetCardHeight - 28)

        // Encabezado
        SubmenuHeader {
            id: recHeader
            contentColor: root.contentColor
            backRadius: 10
            backIconSize: 16
            backBgColor: Qt.rgba(root.contentColor.r, root.contentColor.g, root.contentColor.b, 0.10)
            backHoverColor: Qt.rgba(root.contentColor.r, root.contentColor.g, root.contentColor.b, 0.16)
            backPressColor: Qt.rgba(root.contentColor.r, root.contentColor.g, root.contentColor.b, 0.22)
            animateBack: true
            iconSource: Theme.iconsPath + "screen-record.svg"
            iconSize: 18
            title: I18n.t("applets.quicksettings.recording", "Grabación")
            titlePixelSize: Theme.fontSizeSubheading
            subtitle: {
                if (root.paused)
                    return I18n.t("applets.recording.paused", "Pausado") + "  " + root.elapsedFormatted
                if (root.recording)
                    return I18n.t("applets.recording.recording_label", "Grabando") + "  " + root.elapsedFormatted
                return I18n.t("applets.recording.ready_to_record", "Listo para grabar")
            }
            subtitleColor: root.recording ? (root.paused ? Theme.paused : root.contentColor) : Theme.muted
            subtitlePixelSize: Theme.fontSizeSmall
            onBackClicked: {
                if (root.panelRoot && typeof root.panelRoot.closeRecordingMenu === "function")
                    root.panelRoot.closeRecordingMenu()
            }
        }

        // Fila 1: botón iniciar/detener + pausa
        RowLayout {
            id: recActionRow
            Layout.fillWidth: true
            Layout.minimumHeight: 48
            Layout.preferredHeight: 48
            Layout.maximumHeight: 58
            Layout.fillHeight: true
            spacing: 8

            Rectangle {
                id: recBtn

                implicitHeight: 48
                Layout.fillWidth: true
                Layout.fillHeight: true
                radius: 12
                color: root.recording ? (recMa.containsMouse ? Qt.rgba(0, 0, 0, 0.4) : Qt.rgba(0, 0, 0, 0.3)) : (recMa.containsMouse ? Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.28) : Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.18))
                border.color: root.recording ? Qt.rgba(1, 1, 1, 0.4) : Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.4)
                border.width: 1.5

                RowLayout {
                    anchors.centerIn: parent
                    spacing: 8

                    Image {
                        width: 18
                        height: 18
                        source: Theme.iconsPath + "screen-record.svg"
                        sourceSize: Qt.size(18, 18)
                        layer.enabled: true

                        layer.effect: MultiEffect {
                            colorization: 1
                            colorizationColor: root.contentColor
                        }

                    }

                    Text {
                        text: root.recording ? I18n.t("applets.recording.stop", "Detener") : I18n.t("applets.recording.start", "Iniciar")
                        color: root.contentColor

                        font {
                            family: Theme.fontFamily
                            pixelSize: Theme.fontSizeSubheading
                            bold: true
                        }

                    }

                }

                MouseArea {
                    id: recMa

                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        if (root.recording)
                            RecordingState.stop();
                        else
                            RecordingState.start({
                                "highQuality": RecordingConfig.highQuality,
                                "noAudio": RecordingConfig.noAudio,
                                "useMic": RecordingConfig.useMic
                            });
                    }
                }

                Behavior on color {
                    enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive

                    ColorAnimation {
                        duration: 200
                    }

                }

            }

            Rectangle {
                id: pauseBtn

                visible: root.recording
                Layout.preferredWidth: 46
                Layout.fillHeight: true
                radius: 12
                color: root.paused ? (pauseMa.containsMouse ? Theme.tint(Theme.paused, 0.95) : Theme.tint(Theme.paused, 0.85)) : (pauseMa.containsMouse ? Qt.rgba(0, 0, 0, 0.4) : Qt.rgba(0, 0, 0, 0.3))
                border.color: Qt.rgba(1, 1, 1, 0.4)
                border.width: 1.5

                Image {
                    anchors.centerIn: parent
                    width: 18
                    height: 18
                    source: root.paused ? Theme.iconsPath + "play.svg" : Theme.iconsPath + "pause.svg"
                    sourceSize: Qt.size(18, 18)
                    layer.enabled: true

                    layer.effect: MultiEffect {
                        colorization: 1
                        colorizationColor: root.paused ? Theme.textOn(Theme.paused) : Theme.textOn(pauseBtn.color)
                    }

                }

                MouseArea {
                    id: pauseMa

                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: RecordingState.togglePause()
                }

            }

        }

        // Fila 2: toggles high quality / no audio / mic
        RecordingToggles {
            id: recToggles
            Layout.fillWidth: true
            recording: root.recording
            buttonHeight: 46
            buttonRadius: 10
            iconSize: 18
            disabledOpacity: 0.60
            contentColor: root.contentColor
            overlayStyle: false
        }

        // Pie opcional cuando hay espacio vertical disponible (precalculado antes de animar)
        SubmenuManageFooter {
            id: manageFooter
            visible: root.showManageFooter
            text: I18n.t("applets.recording.manage", "Gestionar grabación")
            configSection: "recording"
            baseColor: root.recording ? root.contentColor : Theme.accent
            contentColor: root.recording ? Theme.recording : Theme.textOn(Theme.accent)
            fontPixelSize: Theme.fontSizeBody
            solidContrastMode: true
            activeContrast: root.recording
        }

    }

}
