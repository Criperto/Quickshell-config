// ─────────────────────────────────────────────────────────────────────────────
// RecordingApplet.qml  —  Popup mini de grabación (desde la píldora REC)
//
// Clave: "recording"
// Reaprovecha la lógica de game_overlay/RecordingMenu.qml pero en versión
// compacta: solo controles (rec/stop, pausa, flags) sin lista de videos.
// ─────────────────────────────────────────────────────────────────────────────

import Quickshell
import Quickshell.Wayland
import Quickshell.Io
import Quickshell.Widgets
import QtQuick
import QtQuick.Effects
import ".."

Scope {
    id: root

    // ── LÓGICA DE FONDO Y PROPIEDADES (Siempre vivas) ──────────────────────
    readonly property var recWindow: root

    readonly property bool   recording:        RecordingState.recording
    readonly property bool   paused:           RecordingState.paused
    readonly property string elapsedFormatted: RecordingState.elapsedFormatted

    // ── Toggles locales ──────────────────────────────────────────────────────
    property bool noAudio:     RecordingState.recording ? RecordingState.noAudio     : RecordingConfig.noAudio
    property bool useMic:      RecordingState.recording ? RecordingState.useMic      : RecordingConfig.useMic
    property bool highQuality: RecordingState.recording ? RecordingState.highQuality : RecordingConfig.highQuality

    // ── Render settled ───────────────────────────────────────────────────────
    property bool settled: false
    Timer {
        id: settledTimer
        interval: 180
        repeat:   false
        running:  true
        onTriggered: root.settled = true
    }

    AppletPopup {
        id: popup
        appletName: "recording"

        contentComponent: Component {
            Item {
                id: recCardContainer
                width: recCard.width
                height: recCard.height

                Rectangle {
                    id: recCard
                    width:  280
                    height: cardCol.implicitHeight + 24
                    radius: 16
                    color:  "transparent"

                    Component.onCompleted: {
                        AppletManager.cardWidth  = width
                        AppletManager.cardHeight = height
                    }
                    onWidthChanged:  AppletManager.cardWidth  = width
                    onHeightChanged: AppletManager.cardHeight = height

                    MouseArea { anchors.fill: parent; onClicked: {} }

                Column {
                    id: cardCol
                    anchors {
                        left:  parent.left;  right: parent.right
                        top:   parent.top
                        leftMargin:  14;     rightMargin: 14
                        topMargin:   12
                    }
                    spacing: 8

                    // ── Header: estado + timer ────────────────────────────────
                    Row {
                        spacing: 8
                        width:   parent.width

                        Item {
                            id: statusIndicator
                            width:  10; height: 10
                            anchors.verticalCenter: parent.verticalCenter

                            Rectangle {
                                anchors.centerIn: parent
                                width: 8; height: 8; radius: 4
                                visible: !recWindow.paused
                                color: recWindow.recording ? "#ff3333" : Theme.muted
                                Behavior on color {
                                    enabled: !GamemodeService.gamemodeActive
                                     ColorAnimation { duration: 300 } }
                            }

                            Image {
                                id: pauseStatusIcon
                                anchors.fill: parent
                                source:       Theme.iconsPath + "pause.svg"
                                sourceSize:   Qt.size(10, 10)
                                smooth:       true
                                visible:      false
                            }
                            MultiEffect {
                                source:            pauseStatusIcon
                                anchors.fill:      pauseStatusIcon
                                colorization:      1.0
                                colorizationColor: "#ffcc33"
                                visible:           recWindow.paused
                            }

                            SequentialAnimation on opacity {
                                running: recWindow.recording
                                loops: GamemodeService.gamemodeActive ? 0 : Animation.Infinite
                                NumberAnimation { to: 0.25; duration: 500 }
                                NumberAnimation { to: 1.0;  duration: 500 }
                                onStopped: statusIndicator.opacity = 1.0
                            }
                        }

                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            text: {
                                if (recWindow.paused)    return I18n.t("applets.recording.paused") + "  " + recWindow.elapsedFormatted
                                if (recWindow.recording) return I18n.t("applets.recording.recording_label") + "  " + recWindow.elapsedFormatted
                                return I18n.t("applets.recording.ready_to_record")
                            }
                            color: recWindow.paused
                                ? "#ffcc33"
                                : (recWindow.recording ? "#ff4444" : Theme.muted)
                            font.family:    Theme.fontFamily
                            font.pointSize: 10
                            Behavior on color {
                                enabled: !GamemodeService.gamemodeActive
                                 ColorAnimation { duration: 300 } }
                        }
                    }

                    // ── Fila 1: botón grabar/detener + pausa/reanudar ─────────
                    Row {
                        width:   parent.width
                        height:  54
                        spacing: 8

                        Rectangle {
                            id: recBtn
                            width:  recWindow.recording ? parent.width - pauseBtn.width - parent.spacing : parent.width
                            height: parent.height
                            radius: 12
                            color: recWindow.recording
                                ? (recMa.containsMouse ? Qt.rgba(0.96, 0.24, 0.24, 1.0) : Qt.rgba(0.92, 0.15, 0.15, 1.0))
                                : (recMa.containsMouse ? Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.24) : Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.14))
                            border.color: recWindow.recording
                                ? (recMa.containsMouse ? Qt.rgba(1.0, 0.50, 0.50, 0.70) : Qt.rgba(1.0, 0.35, 0.35, 0.50))
                                : (recMa.containsMouse ? Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.55) : Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.35))
                            border.width: 1.5
                            Behavior on color        {
                                enabled: !GamemodeService.gamemodeActive
                                 ColorAnimation { duration: 220 } }
                            Behavior on border.color {
                                enabled: !GamemodeService.gamemodeActive
                                 ColorAnimation { duration: 130 } }
                            Behavior on width        { enabled: !GamemodeService.gamemodeActive && (recWindow.settled); NumberAnimation { duration: 200; easing.type: Easing.OutCubic } }

                            Row {
                                anchors.centerIn: parent
                                spacing: 10

                                Item {
                                    width:  22; height: 22
                                    anchors.verticalCenter: parent.verticalCenter

                                    Rectangle {
                                        id:      recDot
                                        visible: recWindow.recording
                                        anchors.centerIn: parent
                                        width:  12; height: 12; radius: 6
                                        color:  "black"

                                        SequentialAnimation on opacity {
                                            running: recWindow.recording && !recWindow.paused
                                            loops: GamemodeService.gamemodeActive ? 0 : Animation.Infinite
                                            NumberAnimation { to: 0.25; duration: 500 }
                                            NumberAnimation { to: 1.00; duration: 500 }
                                            onStopped: recDot.opacity = 1.0
                                        }
                                    }

                                    Image {
                                        id: recIcon
                                        anchors.fill: parent
                                        source:       Theme.iconsPath + "screen-record.svg"
                                        sourceSize:   Qt.size(22, 22)
                                        smooth:       true
                                        visible:      false
                                    }
                                    MultiEffect {
                                        source:            recIcon
                                        anchors.fill:      recIcon
                                        colorization:      1.0
                                        colorizationColor: Theme.accent
                                        visible:           !recWindow.recording
                                    }
                                }

                                Text {
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: recWindow.recording ? I18n.t("applets.recording.stop") : I18n.t("applets.recording.start")
                                    color: recWindow.recording ? "black" : Theme.foreground
                                    font.family:    Theme.fontFamily
                                    font.pointSize: 11
                                    font.weight:    Font.Medium
                                    Behavior on color {
                                        enabled: !GamemodeService.gamemodeActive
                                         ColorAnimation { duration: 200 } }
                                }
                            }

                            MouseArea {
                                id: recMa
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape:  Qt.PointingHandCursor
                                onClicked: {
                                    if (recWindow.recording) {
                                        RecordingState.stop()
                                    } else {
                                        RecordingState.start({
                                            highQuality: recWindow.highQuality,
                                            noAudio:     recWindow.noAudio,
                                            useMic:      recWindow.useMic
                                        })
                                    }
                                }
                            }
                        }

                        Rectangle {
                            id: pauseBtn
                            visible: recWindow.recording
                            width:   recWindow.recording ? toggleRow.btnWidth : 0
                            height:  parent.height
                            radius:  12
                            color: recWindow.paused
                                ? (pauseMa.containsMouse ? Qt.rgba(1.0, 0.85, 0.30, 0.95) : Qt.rgba(1.0, 0.80, 0.20, 0.85))
                                : (pauseMa.containsMouse ? Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.32) : Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.22))
                            border.color: recWindow.paused
                                ? (pauseMa.containsMouse ? Qt.rgba(1.0, 0.90, 0.40, 0.85) : Qt.rgba(1.0, 0.85, 0.30, 0.70))
                                : (pauseMa.containsMouse ? Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.65) : Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.45))
                            border.width: 1.5
                            Behavior on color        {
                                enabled: !GamemodeService.gamemodeActive
                                 ColorAnimation { duration: 220 } }
                            Behavior on border.color {
                                enabled: !GamemodeService.gamemodeActive
                                 ColorAnimation { duration: 130 } }

                            Image {
                                id: pauseIconImg
                                anchors.centerIn: parent
                                width:  22; height: 22
                                source: recWindow.paused
                                    ? Theme.iconsPath + "play.svg"
                                    : Theme.iconsPath + "pause.svg"
                                sourceSize: Qt.size(22, 22)
                                smooth:     true
                                visible:    false
                            }
                            MultiEffect {
                                source:            pauseIconImg
                                anchors.fill:      pauseIconImg
                                colorization:      1.0
                                colorizationColor: recWindow.paused ? "black" : Theme.foreground
                            }

                            MouseArea {
                                id: pauseMa
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape:  Qt.PointingHandCursor
                                onClicked: RecordingState.togglePause()
                            }
                        }
                    }

                    // ── Fila 2: toggles high / na / mic ───────────────────────
                    Row {
                        id:      toggleRow
                        width:   parent.width
                        height:  54
                        spacing: 8

                        property color inactiveColor:  Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.14)
                        property color inactiveBorder: Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.35)
                        property real  btnWidth:       (width - spacing * 2) / 3

                        Rectangle {
                            id: highBtn
                            width:  parent.btnWidth
                            height: parent.height
                            radius: 12
                            property bool active: recWindow.highQuality
                            color: active
                                ? (highMa.containsMouse ? Qt.lighter(Theme.color2, 1.15) : Theme.color2)
                                : (highMa.containsMouse ? Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.24) : parent.inactiveColor)
                            border.color: active
                                ? (highMa.containsMouse ? Qt.lighter(Theme.color2, 1.3) : Theme.color2)
                                : (highMa.containsMouse ? Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.55) : parent.inactiveBorder)
                            border.width: 1.5
                            opacity: recWindow.recording ? 0.55 : 1.0
                            Behavior on color        {
                                enabled: !GamemodeService.gamemodeActive
                                 ColorAnimation { duration: 180 } }
                            Behavior on border.color {
                                enabled: !GamemodeService.gamemodeActive
                                 ColorAnimation { duration: 130 } }

                            Image {
                                id: highIcon
                                anchors.centerIn: parent
                                source:     Theme.iconsPath + "high-quality.svg"
                                sourceSize: Qt.size(22, 22)
                                smooth:     true
                                visible:    false
                            }
                            MultiEffect {
                                source:            highIcon
                                anchors.fill:      highIcon
                                colorization:      1.0
                                colorizationColor: highBtn.active ? Theme.textOn(highBtn.color) : Theme.accent
                            }

                            MouseArea {
                                id: highMa
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape:  Qt.PointingHandCursor
                                enabled:      !recWindow.recording
                                onClicked:    RecordingConfig.highQuality = !RecordingConfig.highQuality
                            }
                        }

                        Rectangle {
                            id: naBtn
                            width:  parent.btnWidth
                            height: parent.height
                            radius: 12
                            property bool active: recWindow.noAudio
                            color: active
                                ? (naMa.containsMouse ? Qt.lighter(Theme.color2, 1.15) : Theme.color2)
                                : (naMa.containsMouse ? Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.24) : parent.inactiveColor)
                            border.color: active
                                ? (naMa.containsMouse ? Qt.lighter(Theme.color2, 1.3) : Theme.color2)
                                : (naMa.containsMouse ? Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.55) : parent.inactiveBorder)
                            border.width: 1.5
                            opacity: recWindow.recording ? 0.55 : 1.0
                            Behavior on color        {
                                enabled: !GamemodeService.gamemodeActive
                                 ColorAnimation { duration: 180 } }
                            Behavior on border.color {
                                enabled: !GamemodeService.gamemodeActive
                                 ColorAnimation { duration: 130 } }

                            Image {
                                id: naIcon
                                anchors.centerIn: parent
                                source:     Theme.iconsPath + "audio-volume-muted.svg"
                                sourceSize: Qt.size(22, 22)
                                smooth:     true
                                visible:    false
                            }
                            MultiEffect {
                                source:            naIcon
                                anchors.fill:      naIcon
                                colorization:      1.0
                                colorizationColor: naBtn.active ? Theme.textOn(naBtn.color) : Theme.accent
                            }

                            MouseArea {
                                id: naMa
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape:  Qt.PointingHandCursor
                                enabled:      !recWindow.recording
                                onClicked:    RecordingConfig.noAudio = !RecordingConfig.noAudio
                            }
                        }

                        Rectangle {
                            id: micBtn
                            width:  parent.btnWidth
                            height: parent.height
                            radius: 12
                            property bool active: recWindow.useMic
                            color: active
                                ? (micMa.containsMouse ? Qt.lighter(Theme.color2, 1.15) : Theme.color2)
                                : (micMa.containsMouse ? Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.24) : parent.inactiveColor)
                            border.color: active
                                ? (micMa.containsMouse ? Qt.lighter(Theme.color2, 1.3) : Theme.color2)
                                : (micMa.containsMouse ? Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.55) : parent.inactiveBorder)
                            border.width: 1.5
                            opacity: recWindow.recording ? 0.55 : 1.0
                            Behavior on color        {
                                enabled: !GamemodeService.gamemodeActive
                                 ColorAnimation { duration: 180 } }
                            Behavior on border.color {
                                enabled: !GamemodeService.gamemodeActive
                                 ColorAnimation { duration: 130 } }

                            Image {
                                id: micIcon
                                anchors.centerIn: parent
                                source:     Theme.iconsPath + "microphone.svg"
                                sourceSize: Qt.size(22, 22)
                                smooth:     true
                                visible:    false
                            }
                            MultiEffect {
                                source:            micIcon
                                anchors.fill:      micIcon
                                colorization:      1.0
                                colorizationColor: micBtn.active ? Theme.textOn(micBtn.color) : Theme.accent
                            }

                            MouseArea {
                                id: micMa
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape:  Qt.PointingHandCursor
                                enabled:      !recWindow.recording
                                onClicked:    RecordingConfig.useMic = !RecordingConfig.useMic
                            }
                        }
                    }
                }
            }
        }
    }
}
}
