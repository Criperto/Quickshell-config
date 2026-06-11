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

    LazyLoader {
        active: AppletManager.current === "recording" || AppletManager.previous === "recording"

        PanelWindow {
            id: recWindow

            screen: AppletManager.anchorScreen ?? Quickshell.screens[0]

            WlrLayershell.namespace:     "recording_applet"
            WlrLayershell.layer:         WlrLayer.Overlay
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

            anchors.top:    true
            anchors.bottom: true
            anchors.left:   true
            anchors.right:  true
            exclusiveZone:  0
            color:          "transparent"

            readonly property real _sideMargin: 8
            function clampX(rawX, w) {
                return Math.max(_sideMargin,
                       Math.min(width - w - _sideMargin, rawX))
            }

            readonly property real effectiveAnchorX:
                AppletManager.current === "recording"
                    ? AppletManager.anchorX
                    : AppletManager.prevAnchorX

            // ── Safety timer: evita cierre inmediato al abrir ──────────────────────────
            Timer {
                id: _proximityGuard
                interval: 300
                running: false
                repeat: false
            }
            // Reiniciar el guard cada vez que el applet se abre
            Connections {
                target: AppletManager
                function onCurrentChanged() {
                    if (AppletManager.current === "recording") _proximityGuard.restart()
                }
            }

            // ── Dismiss por proximidad ─────────────────────────────────────────────────
            MouseArea {
                anchors.fill: parent
                z: 0
                hoverEnabled: true
                acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton

                // Margen = 10% de la dimensión menor de la pantalla, mínimo 80px
                readonly property real _marg: Math.max(80, Math.min(parent.width, parent.height) * 0.10)

                function _checkProx(mx, my) {
                    if (_proximityGuard.running) return
                    if (morphBg.width <= 0 || morphBg.height <= 0) return

                    var minX = morphBg.x - _marg
                    var maxX = morphBg.x + morphBg.width  + _marg
                    var minY = morphBg.y - _marg
                    var maxY = morphBg.y + morphBg.height + _marg

                    // Corredor seguro hacia el MainPanel (barra superior o inferior)
                    if (AppletManager.barAtBottom) maxY = parent.height
                    else                           minY = 0

                    var inZone = mx >= minX && mx <= maxX && my >= minY && my <= maxY
                    if (!inZone) AppletManager.close()
                }

                onPositionChanged: (mouse) => _checkProx(mouse.x, mouse.y)
                onClicked: AppletManager.close()
            }

            // ── Estado: leído del singleton RecordingState ─────────────────────
            readonly property bool   recording:        RecordingState.recording
            readonly property bool   paused:           RecordingState.paused
            readonly property string elapsedFormatted: RecordingState.elapsedFormatted

            // ── Toggles locales (la UI los muta antes de iniciar; durante la
            // grabación los singletons mandan; al iniciar se pasan a start()) ──
            property bool noAudio:     RecordingState.recording ? RecordingState.noAudio     : RecordingConfig.noAudio
            property bool useMic:      RecordingState.recording ? RecordingState.useMic      : RecordingConfig.useMic
            property bool highQuality: RecordingState.recording ? RecordingState.highQuality : RecordingConfig.highQuality

            // ── Render settled: evita animar el recBtn en el primer detect ────
            property bool settled: false
            Timer {
                interval: 180
                repeat:   false
                running:  true
                onTriggered: recWindow.settled = true
            }

            // ── FONDO MORFABLE ────────────────────────────────────────────────
            ClippingRectangle {
                id: morphBg

                anchors.top:          AppletManager.barAtBottom ? undefined : parent.top
                anchors.bottom:       AppletManager.barAtBottom ? parent.bottom : undefined
                anchors.topMargin:    AppletManager.barAtBottom ? 0 : (recWindow.margins.top + AppletManager.barTopOffset + 5)
                anchors.bottomMargin: AppletManager.barAtBottom ? (recWindow.margins.bottom + AppletManager.barBottomOffset + 5) : 0

                property bool skipAnim: true
                property bool _rebound: false

                readonly property real targetX: {
                    var w = recCard.width
                    var screenW = AppletManager.anchorScreen ? AppletManager.anchorScreen.width : 1920
                    return AppletManager.calcX(recWindow.effectiveAnchorX, w, screenW, recWindow._sideMargin)
                }
                x: targetX
                Behavior on x      { enabled: !morphBg.skipAnim; NumberAnimation { duration: 260; easing.type: Easing.OutCubic } }
                Behavior on width  { enabled: !morphBg.skipAnim; NumberAnimation { duration: 260; easing.type: Easing.OutCubic } }
                Behavior on height { enabled: !morphBg.skipAnim; NumberAnimation { duration: 260; easing.type: Easing.OutCubic } }

                radius: 16
                color: BarStyleConfig.appletBgColor

                function rebindWhenReady() {
                    if (_rebound || parent.width <= 0) return
                    _rebound = true
                    var hasPrev = AppletManager.prevAnchorX > 0
                                && AppletManager.prevAnchorScreen === AppletManager.anchorScreen
                    if (hasPrev) {
                        skipAnim = false
                        width  = Qt.binding(function() { return recCard.width  })
                        height = Qt.binding(function() { return recCard.height })
                        x      = Qt.binding(function() { return morphBg.targetX })
                    } else {
                        width  = Qt.binding(function() { return recCard.width  })
                        height = Qt.binding(function() { return recCard.height })
                        x      = Qt.binding(function() { return morphBg.targetX })
                        skipAnim = false
                    }
                }

                Component.onCompleted: {
                    width  = AppletManager.prevCardWidth  > 0 ? AppletManager.prevCardWidth  : recCard.width
                    height = AppletManager.prevCardHeight > 0 ? AppletManager.prevCardHeight : recCard.height
                    var sameScreen = AppletManager.prevAnchorScreen === AppletManager.anchorScreen
                    if (AppletManager.prevAnchorX > 0 && sameScreen) {
                        var screenW = AppletManager.anchorScreen ? AppletManager.anchorScreen.width : 1920
                        x = AppletManager.calcX(AppletManager.prevAnchorX, width, screenW, recWindow._sideMargin)
                    } else {
                        var screenW = AppletManager.anchorScreen ? AppletManager.anchorScreen.width : 1920
                        x = parent.width > 0 ? targetX : AppletManager.calcX(AppletManager.anchorX, width, screenW, 8)
                    }
                    rebindWhenReady()
                }

                Connections {
                    target: morphBg.parent
                    function onWidthChanged() { morphBg.rebindWhenReady() }
                }

            // ── Tarjeta principal (hijo de morphBg, clippeada por él) ──────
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
                                Behavior on color { ColorAnimation { duration: 300 } }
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
                                loops:   Animation.Infinite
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
                            Behavior on color { ColorAnimation { duration: 300 } }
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
                            Behavior on color        { ColorAnimation { duration: 220 } }
                            Behavior on border.color { ColorAnimation { duration: 130 } }
                            Behavior on width        { enabled: recWindow.settled; NumberAnimation { duration: 200; easing.type: Easing.OutCubic } }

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
                                            loops:   Animation.Infinite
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
                                    Behavior on color { ColorAnimation { duration: 200 } }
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
                            Behavior on color        { ColorAnimation { duration: 220 } }
                            Behavior on border.color { ColorAnimation { duration: 130 } }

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
                            Behavior on color        { ColorAnimation { duration: 180 } }
                            Behavior on border.color { ColorAnimation { duration: 130 } }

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
                            Behavior on color        { ColorAnimation { duration: 180 } }
                            Behavior on border.color { ColorAnimation { duration: 130 } }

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
                            Behavior on color        { ColorAnimation { duration: 180 } }
                            Behavior on border.color { ColorAnimation { duration: 130 } }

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

            } // morphBg

        }
    }
}
