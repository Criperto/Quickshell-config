import QtQuick
import QtQuick.Effects
import QtQuick.Layouts
import CripertoShell 1.0

RowLayout {
    id: root

    property bool recording: RecordingState.recording
    property bool highQuality: RecordingConfig.highQuality
    property bool noAudio: RecordingConfig.noAudio
    property bool useMic: RecordingConfig.useMic

    // Estilo SidePanel vs GameOverlay
    property int buttonHeight: 42
    property int buttonRadius: 10
    property int iconSize: 18
    property real disabledOpacity: 0.60
    property color contentColor: Theme.text
    property bool overlayStyle: false

    // Soporte de navegación por teclado (indices 1, 2, 3)
    property bool inputFocused: false
    property int focusedKeyIndex: -1

    readonly property real btnWidth: (width - spacing * 2) / 3

    signal keyHovered(int keyIdx)

    spacing: 8

    Repeater {
        model: 3

        delegate: Rectangle {
            id: toggleBtn
            required property int index
            readonly property int keyIdx: index + 1
            readonly property string iconName: index === 0 ? "high-quality.svg" : (index === 1 ? "audio-volume-muted.svg" : "microphone.svg")
            readonly property bool isActive: index === 0 ? root.highQuality : (index === 1 ? root.noAudio : root.useMic)
            readonly property bool isKeyFocused: root.inputFocused && root.focusedKeyIndex === keyIdx

            Layout.fillWidth: true
            Layout.preferredHeight: root.buttonHeight
            radius: root.buttonRadius
            border.width: root.overlayStyle ? (isKeyFocused ? 2 : 1.5) : 1
            opacity: root.recording ? root.disabledOpacity : 1.0

            color: {
                if (root.overlayStyle) {
                    return isActive ? Theme.accent : Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.14);
                }
                if (isActive) {
                    return root.recording ? Qt.rgba(1, 1, 1, 0.35) : Theme.accent;
                }
                return btnMa.containsMouse
                    ? Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.12)
                    : Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.06);
            }

            border.color: {
                if (root.overlayStyle) {
                    if (isKeyFocused) return Theme.accent;
                    return isActive ? Theme.accent : Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.35);
                }
                if (isActive) {
                    return root.recording ? Qt.rgba(1, 1, 1, 0.6) : Theme.accent;
                }
                return Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.15);
            }

            Image {
                anchors.centerIn: parent
                width: root.iconSize
                height: root.iconSize
                source: Theme.iconsPath + toggleBtn.iconName
                sourceSize: Qt.size(root.iconSize, root.iconSize)
                smooth: true
                layer.enabled: visible
                layer.effect: MultiEffect {
                    colorization: 1.0
                    colorizationColor: {
                        if (root.overlayStyle) {
                            return toggleBtn.isActive ? Theme.textOn(toggleBtn.color) : Theme.accent;
                        }
                        return toggleBtn.isActive
                            ? (root.recording ? "#ffffff" : Theme.textOn(Theme.accent))
                            : root.contentColor;
                    }
                }
            }

            MouseArea {
                id: btnMa
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                enabled: !root.recording
                onEntered: root.keyHovered(toggleBtn.keyIdx)
                onClicked: {
                    if (toggleBtn.index === 0) RecordingConfig.highQuality = !RecordingConfig.highQuality;
                    else if (toggleBtn.index === 1) RecordingConfig.noAudio = !RecordingConfig.noAudio;
                    else RecordingConfig.useMic = !RecordingConfig.useMic;
                }
            }

            Behavior on color {
                enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                ColorAnimation { duration: root.overlayStyle ? 180 : 250; easing.type: Easing.OutCubic }
            }

            Behavior on border.color {
                enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                ColorAnimation { duration: root.overlayStyle ? 130 : 250; easing.type: Easing.OutCubic }
            }
        }
    }
}
