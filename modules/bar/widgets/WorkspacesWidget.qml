import QtQuick
import QtQuick.Layouts
import QtQuick.Effects
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland
import Quickshell.Services.Pipewire
import Quickshell.Widgets
import quickshell 1.0

Item {
    id: root

    required property ShellScreen screenScopeData
    required property var mainBarRef

    // Visibilidad real de la barra en esta pantalla (reportada por MainPanel)
    readonly property bool isBarVisible: (screenScopeData && screenScopeData.name)
        ? (BarStyleConfig.barVisibleByScreen[screenScopeData.name] !== undefined
            ? BarStyleConfig.barVisibleByScreen[screenScopeData.name]
            : (!BarStyleConfig.autoHide))
        : true

    readonly property bool isOsd: (OsdManager.active !== "") && isBarVisible
    readonly property string osdType: OsdManager.active
    readonly property bool isSliderOsd: isOsd && (osdType === "volume" || osdType === "brightness")
    readonly property bool isTextOsd: isOsd && (osdType === "capslock" || osdType === "kblayout")
    readonly property real osdPercent: isOsd
        ? (osdType === "volume" ? OsdManager.volume : (osdType === "brightness" ? OsdManager.brightness : 0.0))
        : 0.0

    opacity: (!BarStyleConfig.hideWorkspaces || isOsd) ? 1.0 : 0.0
    visible: opacity > 0.001
    Behavior on opacity {
        enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
        NumberAnimation { duration: 180; easing.type: Easing.OutCubic }
    }

    anchors.centerIn: parent
    anchors.verticalCenterOffset: BarStyleConfig.barStyle === "bar-curved"
        ? (BarStyleConfig.barPosition === "bottom" ? (mainBarRef.barCurveR / 2) : -(mainBarRef.barCurveR / 2))
        : 0

    // ── Fondo de la zona de Workspaces ─────────────────────────────────────
    Item {
        anchors.centerIn: workspacesRoot
        width: workspacesRoot.width + 10
        height: BarStyleConfig.barHeight
        clip: true

        Rectangle {
            anchors.fill: parent
            anchors.topMargin:    BarStyleConfig.barPosition === "bottom" ? 0 : -(BarStyleConfig.barHeight / 2)
            anchors.bottomMargin: BarStyleConfig.barPosition === "bottom" ? -(BarStyleConfig.barHeight / 2) : 0
            radius: BarStyleConfig.barHeight / 2
            color: mainBarRef.transparentBgColor
            Behavior on color {
                enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                ColorAnimation { duration: 200; easing.type: Easing.InOutQuad }
            }
        }
    }

    Item {
        id: workspacesRoot
        anchors.centerIn: parent

        readonly property var wsList: {
            var _trigger = OverviewState.workspaceMonitors // force reactivity
            return screenScopeData?.name ? OverviewState.getWorkspacesForMonitor(screenScopeData.name) : []
        }
        readonly property int count: wsList.length
        readonly property bool animationsEnabled: Theme.animationsEnabled && HyprlandConfig.animationsEnabled && !GamemodeService.gamemodeActive

        readonly property bool showWorkspaceNumbers: !BarStyleConfig.hideWorkspaceLabels || (BarStyleConfig.showWorkspaceLabelsOnSuper && BarStyleConfig.superPressed)

        readonly property int pillH: Math.max(14, Math.round(BarStyleConfig.barHeight * (20.0 / 30.0)))
        readonly property int basePillGap: Math.max(3, Math.round(pillH * 0.25))

        readonly property real targetPillGap: isOsd ? 0 : basePillGap
        property real pillGap: targetPillGap
        Behavior on pillGap {
            enabled: workspacesRoot.animationsEnabled
            SpringAnimation {
                spring:  10.00
                damping: 0.65
                mass:    1.00
                epsilon: 0.10
            }
        }

        readonly property real normalPillW: !showWorkspaceNumbers ? pillH : Math.max(pillH, Math.round(BarStyleConfig.barHeight * (30.0 / 30.0)))
        readonly property real baseWsWidth: count * normalPillW + Math.max(0, count - 1) * basePillGap + (count > 5 ? BarStyleConfig.notchSpace : 0)
        readonly property real sliderTrackW: Math.max(200, Math.min(260, baseWsWidth > 0 ? Math.round(baseWsWidth * 0.8) : 220))
        readonly property real textTrackW: osdType === "capslock" ? 220 : 150

        readonly property real targetPillW: {
            if (isSliderOsd) return sliderTrackW / Math.max(1, count);
            if (isTextOsd)   return textTrackW / Math.max(1, count);
            return normalPillW;
        }
        property real pillW: targetPillW
        Behavior on pillW {
            enabled: workspacesRoot.animationsEnabled
            SpringAnimation {
                spring:  10.00
                damping: 0.65
                mass:    1.00
                epsilon: 0.20
            }
        }

        readonly property real sideIconW: isSliderOsd ? 20 : 0
        readonly property real sidePercentW: isSliderOsd ? rightOsdPercentArea.targetTextWidth : 0
        readonly property real targetRootWidth: trackContainer.width + (isSliderOsd ? (sideIconW + sidePercentW + 16) : 0)

        width: targetRootWidth
        height: pillH

        Behavior on width {
            enabled: workspacesRoot.animationsEnabled
            SpringAnimation {
                spring:  10.00
                damping: 0.65
                mass:    1.00
                epsilon: 0.50
            }
        }

        readonly property int activeWsId: Hyprland.focusedWorkspace?.id ?? -1
        readonly property int activeIndex: {
            var actId = activeWsId
            for (var i = 0; i < wsList.length; i++) {
                if (wsList[i] === actId) return i
            }
            return -1
        }

        readonly property real targetIndex: activeIndex >= 0 ? activeIndex : 0
        property real animIndex: targetIndex
        Behavior on animIndex {
            enabled: workspacesRoot.animationsEnabled
            NumberAnimation {
                duration: 180
                easing.type: Easing.OutQuint
            }
        }

        readonly property real minIndex: Math.min(animIndex, targetIndex)
        readonly property real maxIndex: Math.max(animIndex, targetIndex)
        readonly property real extraStretch: (maxIndex - minIndex) * (pillW + pillGap)

        // Trigger reactivo: fuerza re-evaluación cuando cambia el workspace o la lista de workspaces.
        readonly property int _wsTrigger: Hyprland.focusedWorkspace?.id ?? 0
        readonly property var _wsValues: Hyprland.workspaces?.values ?? []

        readonly property var occupiedMap: {
            var _t = _wsTrigger
            var _w = _wsValues
            return HyprlandEvents.getOccupiedWorkspacesMap()
        }

        // ── Pista Contenedora Central ────────────────────────────────────────
        Item {
            id: trackContainer
            anchors.centerIn: parent
            width: Math.max(
                workspacesRoot.count === 0 ? (isSliderOsd ? workspacesRoot.sliderTrackW : (isTextOsd ? workspacesRoot.textTrackW : 0)) : 0,
                workspacesRoot.count * workspacesRoot.pillW + Math.max(0, workspacesRoot.count - 1) * workspacesRoot.pillGap + (isOsd ? 0 : (workspacesRoot.count > 5 ? BarStyleConfig.notchSpace : 0))
            )
            height: workspacesRoot.pillH
            clip: true

            // Fondo unificado continuo (visible en modo OSD o si no hay workspaces)
            Rectangle {
                anchors.fill: parent
                radius: workspacesRoot.pillH / 2
                color: Qt.rgba(Theme.color8.r, Theme.color8.g, Theme.color8.b, 0.20)
                opacity: isOsd || workspacesRoot.count === 0 ? 1.0 : 0.0
                Behavior on opacity {
                    enabled: workspacesRoot.animationsEnabled
                    NumberAnimation { duration: 150; easing.type: Easing.OutCubic }
                }
            }

            // ── CAPA 1: Fondos de los Workspaces ─────────────────────────────
            Repeater {
                model: workspacesRoot.wsList
                Rectangle {
                    x:      index * (workspacesRoot.pillW + workspacesRoot.pillGap) + (isOsd ? 0 : (index >= 5 ? BarStyleConfig.notchSpace : 0))
                    y:      0
                    width:  workspacesRoot.pillW
                    height: workspacesRoot.pillH
                    radius: workspacesRoot.pillH / 2

                    readonly property int wsId: modelData
                    readonly property bool isOccupied: !!workspacesRoot.occupiedMap[wsId]
                    z: isOccupied ? 2 : 0

                    color: isOsd
                        ? "transparent"
                        : (isOccupied
                            ? Qt.rgba(Theme.color9.r, Theme.color9.g, Theme.color9.b, 0.40)
                            : Qt.rgba(Theme.color8.r, Theme.color8.g, Theme.color8.b, 0.20))

                    Behavior on color {
                        enabled: workspacesRoot.animationsEnabled
                        ColorAnimation { duration: 180 }
                    }

                    MouseArea {
                        anchors.fill: parent
                        enabled: !isOsd
                        cursorShape:  Qt.PointingHandCursor
                        onClicked:    Hyprland.dispatch("hl.dsp.focus({workspace=" + wsId + "})")
                    }
                }
            }

            // ── CAPA 2: Píldora Activa (Morphing hacia Slider de OSD) ────────
            Rectangle {
                id: activePill
                y: 0
                height: workspacesRoot.pillH
                radius: workspacesRoot.pillH / 2
                color: Theme.color9
                z: 3

                readonly property real wsTargetX: workspacesRoot.activeIndex >= 0
                    ? (workspacesRoot.minIndex * (workspacesRoot.pillW + workspacesRoot.pillGap) + (workspacesRoot.minIndex >= 5 ? BarStyleConfig.notchSpace : 0))
                    : 0
                readonly property real wsTargetW: workspacesRoot.activeIndex >= 0
                    ? (workspacesRoot.pillW + workspacesRoot.extraStretch)
                    : 0

                readonly property real osdSliderW: (osdPercent > 0.0)
                    ? Math.max(workspacesRoot.pillH, Math.min(trackContainer.width, trackContainer.width * osdPercent))
                    : 0

                readonly property real targetX: isSliderOsd ? 0 : wsTargetX
                readonly property real targetW: isSliderOsd ? osdSliderW : (isTextOsd ? 0 : wsTargetW)

                property real animX: targetX
                property real animW: targetW

                x: animX
                width: animW

                visible: isSliderOsd ? (targetW > 0 || animW > 0.5) : (workspacesRoot.activeIndex >= 0)

                Behavior on animX {
                    enabled: workspacesRoot.animationsEnabled
                    SpringAnimation {
                        spring:  10.00
                        damping: 0.65
                        mass:    1.00
                        epsilon: 0.50
                    }
                }

                Behavior on animW {
                    enabled: workspacesRoot.animationsEnabled
                    SpringAnimation {
                        spring:  10.00
                        damping: 0.65
                        mass:    1.00
                        epsilon: 0.50
                    }
                }
            }

            // ── CAPA 4: Números de los Workspaces ─────────────────────────────
            Repeater {
                model: workspacesRoot.wsList
                Text {
                    readonly property int wsId: modelData
                    readonly property bool isActive: Hyprland.focusedWorkspace?.id === wsId
                    readonly property bool isOccupied: !!workspacesRoot.occupiedMap[wsId]
                    z: 4
                    opacity: (!isOsd && workspacesRoot.showWorkspaceNumbers) ? 1.0 : 0.0
                    visible: opacity > 0.001
                    Behavior on opacity {
                        enabled: workspacesRoot.animationsEnabled
                        NumberAnimation {
                            duration: 150
                            easing.type: Easing.InOutQuad
                        }
                    }

                    x: index * (workspacesRoot.pillW + workspacesRoot.pillGap) + (isOsd ? 0 : (index >= 5 ? BarStyleConfig.notchSpace : 0))
                    width:  workspacesRoot.pillW
                    height: workspacesRoot.pillH

                    text: BarStyleConfig.formatWorkspaceLabel(wsId)
                    color: isActive
                        ? Theme.textOn(Theme.color9)
                        : (isOccupied ? Theme.color9 : Theme.color8)
                    font { family: Theme.fontFamily; pixelSize: Math.max(9, Math.round(workspacesRoot.pillH * 0.65)); bold: true }
                    verticalAlignment:   Text.AlignVCenter
                    horizontalAlignment: Text.AlignHCenter

                    MouseArea {
                        anchors.fill: parent
                        enabled: !isOsd
                        cursorShape:  Qt.PointingHandCursor
                        onClicked:    Hyprland.dispatch("hl.dsp.focus({workspace=" + wsId + "})")
                    }
                }
            }

            // ── CAPA 5: Text OSD (Keyboard Layout y Caps Lock) ───────────────
            Item {
                anchors.fill: parent
                visible: isTextOsd
                z: 5

                // A. KEYBOARD LAYOUT
                RowLayout {
                    anchors.centerIn: parent
                    spacing: 8
                    opacity: (isOsd && osdType === "kblayout") ? 1.0 : 0.0
                    visible: opacity > 0.001
                    Behavior on opacity {
                        enabled: workspacesRoot.animationsEnabled
                        NumberAnimation { duration: 150; easing.type: Easing.OutCubic }
                    }

                    Image {
                        Layout.preferredWidth: 16
                        Layout.preferredHeight: 16
                        source: Theme.iconsPath + "keyboard.svg"
                        sourceSize: Qt.size(16, 16)
                        layer.enabled: true
                        layer.effect: MultiEffect {
                            colorization: 1.0
                            colorizationColor: Theme.accent
                        }
                    }

                    Text {
                        text: OsdManager.translateLayout(OsdManager.currentLayout)
                        color: Theme.text
                        font { family: Theme.fontFamily; pixelSize: Math.max(10, Math.round(workspacesRoot.pillH * 0.65)); bold: true }
                        verticalAlignment: Text.AlignVCenter
                    }
                }

                // B. CAPS LOCK
                RowLayout {
                    anchors.centerIn: parent
                    spacing: 8
                    opacity: (isOsd && osdType === "capslock") ? 1.0 : 0.0
                    visible: opacity > 0.001
                    Behavior on opacity {
                        enabled: workspacesRoot.animationsEnabled
                        NumberAnimation { duration: 150; easing.type: Easing.OutCubic }
                    }

                    Rectangle {
                        Layout.preferredWidth: 20
                        Layout.preferredHeight: 20
                        radius: 4
                        color: "transparent"
                        border.width: 1
                        border.color: OsdManager.capsOn ? Theme.accent : Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.3)

                        Image {
                            anchors.centerIn: parent
                            width: 14
                            height: 14
                            source: Theme.iconsPath + "keyboard.svg"
                            sourceSize: Qt.size(14, 14)
                            layer.enabled: true
                            layer.effect: MultiEffect {
                                colorization: 1.0
                                colorizationColor: OsdManager.capsOn ? Theme.accent : Theme.text
                            }
                        }
                    }

                    Text {
                        text: OsdManager.capsOn ? "Bloq Mayus: ACTIVO" : "Bloq Mayus: INACTIVO"
                        color: OsdManager.capsOn ? Theme.accent : Theme.text
                        font { family: Theme.fontFamily; pixelSize: Math.max(10, Math.round(workspacesRoot.pillH * 0.65)); bold: true }
                        verticalAlignment: Text.AlignVCenter
                    }
                }
            }

            // Scroll con rueda del ratón sobre la barra de OSD para subir/bajar volumen
            MouseArea {
                anchors.fill: parent
                enabled: isSliderOsd
                propagateComposedEvents: true
                onWheel: wheel => {
                    if (osdType === "volume") {
                        var step = AudioConfig.scrollStep / 100.0;
                        var sink = Pipewire.defaultAudioSink;
                        if (sink && sink.audio) {
                            var next = (wheel.angleDelta.y > 0)
                                ? Math.min(1.0, sink.audio.volume + step)
                                : Math.max(0.0, sink.audio.volume - step);
                            sink.audio.volume = next;
                        }
                    }
                }
            }
        }

        // ── Icono Izquierdo de Slider OSD ────────────────────────────────────
        Item {
            id: leftOsdIconArea
            anchors.right: trackContainer.left
            anchors.rightMargin: 8
            anchors.verticalCenter: trackContainer.verticalCenter
            width: isSliderOsd ? 20 : 0
            height: 20
            clip: true
            opacity: isSliderOsd ? 1.0 : 0.0
            visible: opacity > 0.001

            Behavior on width {
                enabled: workspacesRoot.animationsEnabled
                SpringAnimation { spring: 10.0; damping: 0.65; mass: 1.0; epsilon: 0.5 }
            }
            Behavior on opacity {
                enabled: workspacesRoot.animationsEnabled
                NumberAnimation { duration: 150; easing.type: Easing.OutCubic }
            }

            Image {
                anchors.centerIn: parent
                width: 18
                height: 18
                source: osdType === "volume"
                    ? OsdManager.volumeIconSource()
                    : (osdType === "brightness" ? OsdManager.brightnessIconSource() : "")
                sourceSize: Qt.size(18, 18)
                layer.enabled: true
                layer.effect: MultiEffect {
                    colorization: 1.0
                    colorizationColor: Theme.text
                }
            }
        }

        // ── Texto de Porcentaje Derecho de Slider OSD ────────────────────────
        Item {
            id: rightOsdPercentArea
            anchors.left: trackContainer.right
            anchors.leftMargin: 8
            anchors.verticalCenter: trackContainer.verticalCenter
            readonly property real targetTextWidth: percentLabel.implicitWidth
            width: isSliderOsd ? targetTextWidth : 0
            height: workspacesRoot.pillH
            clip: true
            opacity: isSliderOsd ? 1.0 : 0.0
            visible: opacity > 0.001

            Behavior on width {
                enabled: workspacesRoot.animationsEnabled
                SpringAnimation { spring: 10.0; damping: 0.65; mass: 1.0; epsilon: 0.5 }
            }
            Behavior on opacity {
                enabled: workspacesRoot.animationsEnabled
                NumberAnimation { duration: 150; easing.type: Easing.OutCubic }
            }

            Text {
                id: percentLabel
                anchors.verticalCenter: parent.verticalCenter
                text: Math.round(osdPercent * 100) + "%"
                color: Theme.text
                font { family: Theme.fontFamily; pixelSize: Math.max(9, Math.round(workspacesRoot.pillH * 0.65)); bold: true }
                verticalAlignment: Text.AlignVCenter
            }
        }

        // ── Click medio sobre la zona de pills → toggle Overview ─────────────
        MouseArea {
            id: pillsMiddleClickArea
            anchors.fill: parent
            acceptedButtons: Qt.MiddleButton
            propagateComposedEvents: true
            enabled: !isOsd
            z: -1
            onClicked: {
                Quickshell.execDetached(["qs", "ipc", "call", "overview", "toggle"])
            }
        }
    }
}
