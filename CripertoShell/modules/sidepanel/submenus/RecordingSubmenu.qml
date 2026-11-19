import QtQuick
import QtQuick.Effects
import QtQuick.Layouts
import Quickshell
// ─────────────────────────────────────────────────────────────────────────────
// RecordingSubmenu.qml — Submenú detallado de Grabación para SidePanel
// ─────────────────────────────────────────────────────────────────────────────
import CripertoShell 1.0

Item {
    id: root

    required property var panelRoot
    required property var morphingCard
    readonly property bool recording: RecordingState.recording
    readonly property bool paused: RecordingState.paused
    readonly property string elapsedFormatted: RecordingState.elapsedFormatted
    // Color de contenido (blanco si grabando en fondo rojo, o color de texto contrastado sobre wifiOffColor)
    readonly property color contentColor: recording ? "#ffffff" : ((panelRoot && panelRoot.wifiOffTextColor !== undefined) ? panelRoot.wifiOffTextColor : Theme.text)

    implicitHeight: mainLayout.implicitHeight + 24

    ColumnLayout {
        id: mainLayout

        spacing: 12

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
                color: backMa.containsPress
                    ? Qt.rgba(root.contentColor.r, root.contentColor.g, root.contentColor.b, 0.22)
                    : (backMa.containsMouse
                        ? Qt.rgba(root.contentColor.r, root.contentColor.g, root.contentColor.b, 0.16)
                        : Qt.rgba(root.contentColor.r, root.contentColor.g, root.contentColor.b, 0.10))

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
                    onClicked: (mouse) => {
                        mouse.accepted = true;
                        if (root.panelRoot && typeof root.panelRoot.closeRecordingMenu === "function")
                            root.panelRoot.closeRecordingMenu();

                    }
                }

                Behavior on color {
                    enabled: Theme.animationsEnabled

                    ColorAnimation {
                        duration: 150
                    }

                }

            }

            // Ícono de Grabación
            Image {
                width: 18
                height: 18
                source: Theme.iconsPath + "screen-record.svg"
                sourceSize: Qt.size(18, 18)
                Layout.alignment: Qt.AlignVCenter
                layer.enabled: true

                layer.effect: MultiEffect {
                    colorization: 1
                    colorizationColor: root.contentColor
                }

            }

            // Título y Estado
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 1

                Text {
                    text: I18n.t("applets.quicksettings.recording", "Grabación")
                    color: root.contentColor
                    elide: Text.ElideRight
                    Layout.fillWidth: true

                    font {
                        family: Theme.fontFamily
                        pixelSize: Theme.fontSizeSubheading
                        bold: true
                    }

                }

                Text {
                    text: {
                        if (root.paused)
                            return I18n.t("applets.recording.paused", "Pausado") + "  " + root.elapsedFormatted;

                        if (root.recording)
                            return I18n.t("applets.recording.recording_label", "Grabando") + "  " + root.elapsedFormatted;

                        return I18n.t("applets.recording.ready_to_record", "Listo para grabar");
                    }
                    color: root.recording ? (root.paused ? "#ffcc33" : "#ffffff") : Theme.muted
                    elide: Text.ElideRight
                    Layout.fillWidth: true

                    font {
                        family: Theme.fontFamily
                        pixelSize: Theme.fontSizeSmall
                    }

                }

            }

        }

        // ── FILA 1: BOTÓN INICIAR/DETENER + PAUSA ─────────────────────────────
        RowLayout {
            Layout.fillWidth: true
            height: 46
            spacing: 8

            Rectangle {
                id: recBtn

                Layout.fillWidth: true
                height: parent.height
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
                    enabled: Theme.animationsEnabled

                    ColorAnimation {
                        duration: 200
                    }

                }

            }

            Rectangle {
                id: pauseBtn

                visible: root.recording
                Layout.preferredWidth: 46
                height: parent.height
                radius: 12
                color: root.paused ? (pauseMa.containsMouse ? Qt.rgba(1, 0.85, 0.3, 0.95) : Qt.rgba(1, 0.8, 0.2, 0.85)) : (pauseMa.containsMouse ? Qt.rgba(0, 0, 0, 0.4) : Qt.rgba(0, 0, 0, 0.3))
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
                        colorizationColor: root.paused ? "#000000" : "#ffffff"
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

        // ── FILA 2: TOGGLES HIGH QUALITY / NO AUDIO / MIC ─────────────────────
        RowLayout {
            Layout.fillWidth: true
            height: 42
            spacing: 8

            // High Quality Toggle
            Rectangle {
                id: highBtn

                property bool active: RecordingConfig.highQuality

                Layout.fillWidth: true
                height: parent.height
                radius: 10
                color: active ? (root.recording ? Qt.rgba(1, 1, 1, 0.35) : Theme.accent) : (highMa.containsMouse ? Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.12) : Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.06))
                border.color: active ? (root.recording ? Qt.rgba(1, 1, 1, 0.6) : Theme.accent) : Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.15)
                border.width: 1
                opacity: root.recording ? 0.6 : 1

                Image {
                    anchors.centerIn: parent
                    width: 18
                    height: 18
                    source: Theme.iconsPath + "high-quality.svg"
                    sourceSize: Qt.size(18, 18)
                    layer.enabled: true

                    layer.effect: MultiEffect {
                        colorization: 1
                        colorizationColor: highBtn.active ? (root.recording ? "#ffffff" : Theme.textOn(Theme.accent)) : root.contentColor
                    }

                }

                MouseArea {
                    id: highMa

                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    enabled: !root.recording
                    onClicked: RecordingConfig.highQuality = !RecordingConfig.highQuality
                }

                Behavior on color {
                    enabled: Theme.animationsEnabled

                    ColorAnimation {
                        duration: 250
                        easing.type: Easing.OutCubic
                    }

                }

                Behavior on border.color {
                    enabled: Theme.animationsEnabled

                    ColorAnimation {
                        duration: 250
                        easing.type: Easing.OutCubic
                    }

                }

            }

            // No Audio Toggle
            Rectangle {
                id: naBtn

                property bool active: RecordingConfig.noAudio

                Layout.fillWidth: true
                height: parent.height
                radius: 10
                color: active ? (root.recording ? Qt.rgba(1, 1, 1, 0.35) : Theme.accent) : (naMa.containsMouse ? Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.12) : Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.06))
                border.color: active ? (root.recording ? Qt.rgba(1, 1, 1, 0.6) : Theme.accent) : Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.15)
                border.width: 1
                opacity: root.recording ? 0.6 : 1

                Image {
                    anchors.centerIn: parent
                    width: 18
                    height: 18
                    source: Theme.iconsPath + "audio-volume-muted.svg"
                    sourceSize: Qt.size(18, 18)
                    layer.enabled: true

                    layer.effect: MultiEffect {
                        colorization: 1
                        colorizationColor: naBtn.active ? (root.recording ? "#ffffff" : Theme.textOn(Theme.accent)) : root.contentColor
                    }

                }

                MouseArea {
                    id: naMa

                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    enabled: !root.recording
                    onClicked: RecordingConfig.noAudio = !RecordingConfig.noAudio
                }

                Behavior on color {
                    enabled: Theme.animationsEnabled

                    ColorAnimation {
                        duration: 250
                        easing.type: Easing.OutCubic
                    }

                }

                Behavior on border.color {
                    enabled: Theme.animationsEnabled

                    ColorAnimation {
                        duration: 250
                        easing.type: Easing.OutCubic
                    }

                }

            }

            // Microphone Toggle
            Rectangle {
                id: micBtn

                property bool active: RecordingConfig.useMic

                Layout.fillWidth: true
                height: parent.height
                radius: 10
                color: active ? (root.recording ? Qt.rgba(1, 1, 1, 0.35) : Theme.accent) : (micMa.containsMouse ? Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.12) : Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.06))
                border.color: active ? (root.recording ? Qt.rgba(1, 1, 1, 0.6) : Theme.accent) : Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.15)
                border.width: 1
                opacity: root.recording ? 0.6 : 1

                Image {
                    anchors.centerIn: parent
                    width: 18
                    height: 18
                    source: Theme.iconsPath + "microphone.svg"
                    sourceSize: Qt.size(18, 18)
                    layer.enabled: true

                    layer.effect: MultiEffect {
                        colorization: 1
                        colorizationColor: micBtn.active ? (root.recording ? "#ffffff" : Theme.textOn(Theme.accent)) : root.contentColor
                    }

                }

                MouseArea {
                    id: micMa

                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    enabled: !root.recording
                    onClicked: RecordingConfig.useMic = !RecordingConfig.useMic
                }

                Behavior on color {
                    enabled: Theme.animationsEnabled

                    ColorAnimation {
                        duration: 250
                        easing.type: Easing.OutCubic
                    }

                }

                Behavior on border.color {
                    enabled: Theme.animationsEnabled

                    ColorAnimation {
                        duration: 250
                        easing.type: Easing.OutCubic
                    }

                }

            }

        }

    }

}
