import QtQuick
import QtQuick.Layouts
import QtQuick.Effects
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland
import Quickshell.Services.Pipewire
import Quickshell.Widgets
import CripertoShell 1.0

Item {
    id: root

    property var widgetConfig: ({})
    property bool isVertical: false
    property bool inBar: false
    property bool enableOsdMorph: BarStyleConfig.osdMode === "workspaces_morph"

    property ShellScreen screenScopeData: null
    property var mainBarRef: null

    readonly property int _effBarHeight: (mainBarRef && mainBarRef._effHeight > 0) ? mainBarRef._effHeight : BarStyleConfig.barHeight

    readonly property string effectiveStyle: (widgetConfig && widgetConfig.style && widgetConfig.style !== "inherit")
        ? String(widgetConfig.style)
        : BarStyleConfig.workspaceStyle
    readonly property bool onlyOccupied: (widgetConfig && widgetConfig.onlyOccupied !== undefined)
        ? !!widgetConfig.onlyOccupied
        : BarStyleConfig.onlyOccupiedWorkspaces

    // Visibilidad real de la barra en esta pantalla (reportada por MainPanel)
    readonly property bool isBarVisible: (screenScopeData && screenScopeData.name)
        ? (BarStyleConfig.barVisibleByScreen[screenScopeData.name] !== undefined
            ? BarStyleConfig.barVisibleByScreen[screenScopeData.name]
            : (!BarStyleConfig.autoHide))
        : true

    readonly property bool isOsd: enableOsdMorph && (OsdManager.active !== "") && isBarVisible && !isVertical
    readonly property string osdType: OsdManager.active
    property string lastOsdType: "volume"
    onOsdTypeChanged: {
        if (osdType !== "") lastOsdType = osdType
    }
    readonly property string effectiveOsdType: (osdType !== "") ? osdType : lastOsdType

    readonly property bool isSliderOsd: isOsd && (osdType === "volume" || osdType === "brightness")
    readonly property bool isTextOsd: isOsd && (osdType === "capslock" || osdType === "kblayout" || osdType === "bluetooth" || osdType === "usb")

    property real lastOsdPercent: 0.5
    readonly property real liveOsdPercent: (osdType === "volume" || OsdManager.active === "volume")
        ? OsdManager.volume
        : ((osdType === "brightness" || OsdManager.active === "brightness") ? OsdManager.brightness : lastOsdPercent)

    onLiveOsdPercentChanged: {
        if (isSliderOsd) lastOsdPercent = liveOsdPercent
    }

    readonly property real osdPercent: isSliderOsd ? liveOsdPercent : lastOsdPercent

    opacity: (!BarStyleConfig.hideWorkspaces || isOsd) ? 1.0 : 0.0
    visible: opacity > 0.001
    Behavior on opacity {
        enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
        NumberAnimation { duration: 180; easing.type: Easing.OutCubic }
    }

    anchors.centerIn: (!inBar && parent) ? parent : undefined
    anchors.verticalCenterOffset: (!inBar && !isVertical && BarStyleConfig.effectiveBarStyle === "bar-curved" && mainBarRef)
        ? (BarStyleConfig.barPosition === "bottom" ? (mainBarRef.barCurveR / 2) : -(mainBarRef.barCurveR / 2))
        : 0
    anchors.horizontalCenterOffset: (!inBar && isVertical && BarStyleConfig.effectiveBarStyle === "bar-curved" && mainBarRef)
        ? (BarStyleConfig.barPosition === "right" ? (mainBarRef.barCurveR / 2) : -(mainBarRef.barCurveR / 2))
        : 0

    implicitWidth: workspacesRoot.width
    implicitHeight: workspacesRoot.height
    width: workspacesRoot.width
    height: workspacesRoot.height

    Item {
        id: workspacesRoot
        anchors.centerIn: parent

        readonly property var wsList: {
            var _trigger = OverviewState.workspaceMonitors // force reactivity
            var _wsVer = HyprlandEvents.workspacesVersion // reactivity for dynamic unassigned workspaces
            var _wsVals = (Hyprland.workspaces && Hyprland.workspaces.values) ? Hyprland.workspaces.values : []
            var base = (screenScopeData && screenScopeData.name) ? OverviewState.getWorkspacesForMonitor(screenScopeData.name) : []
            if (!root.onlyOccupied) return base
            var occ = occupiedMap
            var actId = activeWsId
            var filtered = []
            for (var i = 0; i < base.length; i++) {
                var id = base[i]
                if (id === actId || (occ && occ[id])) {
                    filtered.push(id)
                }
            }
            return filtered
        }
        readonly property int count: wsList.length
        readonly property bool animationsEnabled: Theme.animationsEnabled && HyprlandConfig.animationsEnabled && !GamemodeService.gamemodeActive

        readonly property bool showWorkspaceNumbers: !BarStyleConfig.hideWorkspaceLabels || (BarStyleConfig.showWorkspaceLabelsOnSuper && BarStyleConfig.superPressed)

        readonly property int pillH: Math.max(14, Math.round(root._effBarHeight * (20.0 / 30.0)))
        readonly property int basePillGap: Math.max(3, Math.round(pillH * 0.25))
        readonly property real normalPillW: (root.effectiveStyle === "dot")
            ? (pillH * 0.72)
            : (!showWorkspaceNumbers ? pillH : Math.max(pillH, Math.round(root._effBarHeight * (30.0 / 30.0))))
        readonly property real normalPillH: (root.effectiveStyle === "dot") ? (pillH * 0.72) : pillH

        readonly property real sliderTrackW: 220
        readonly property real textTrackW: {
            if (effectiveOsdType === "capslock")  return 180
            if (effectiveOsdType === "bluetooth") return (btRow ? Math.max(160, btRow.implicitWidth + 24) : 180)
            if (effectiveOsdType === "usb")       return (usbRow ? Math.max(160, usbRow.implicitWidth + 24) : 180)
            return 130
        }

        // Transición morphing entre Workspaces y OSD Slider (100% reversible)
        readonly property real targetOsdTransition: isSliderOsd ? 1.0 : 0.0
        property real osdTransition: targetOsdTransition
        Behavior on osdTransition {
            enabled: workspacesRoot.animationsEnabled
            SpringAnimation {
                spring:  12.00
                damping: 0.70
                mass:    0.85
                epsilon: 0.01
            }
        }

        // Ancho/alto total del contenedor
        readonly property real wsTotalW: count * normalPillW + Math.max(0, count - 1) * basePillGap + (count > 5 ? BarStyleConfig.notchSpace : 0)
        readonly property real wsTotalH: count * normalPillH + Math.max(0, count - 1) * basePillGap
        readonly property real _osdLeftExtra: (!root.isVertical && (root.effectiveOsdType === "volume" || root.effectiveOsdType === "brightness"))
            ? Math.max(0.0, 26.0 * workspacesRoot.osdTransition)
            : 0.0
        readonly property real _osdRightExtra: (!root.isVertical && (root.effectiveOsdType === "volume" || root.effectiveOsdType === "brightness"))
            ? Math.max(0.0, (percentLabel.implicitWidth + 8.0) * workspacesRoot.osdTransition)
            : 0.0

        width: root.isVertical ? pillH : Math.ceil(_osdLeftExtra + trackContainer.width + _osdRightExtra)
        height: root.isVertical ? wsTotalH : pillH

        Behavior on height {
            enabled: root.isVertical && workspacesRoot.animationsEnabled
            NumberAnimation { duration: 180; easing.type: Easing.OutCubic }
        }

        // Animación Original de Workspaces (Elastic Stretch con animIndex)
        readonly property int activeWsId: Hyprland.focusedWorkspace ? Hyprland.focusedWorkspace.id : -1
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
            enabled: workspacesRoot.animationsEnabled && !isOsd
            NumberAnimation {
                duration: 180
                easing.type: Easing.OutQuint
            }
        }

        readonly property real minIndex: Math.min(animIndex, targetIndex)
        readonly property real maxIndex: Math.max(animIndex, targetIndex)
        readonly property real extraStretch: (maxIndex - minIndex) * (normalPillW + basePillGap)
        readonly property real extraStretchY: (maxIndex - minIndex) * (normalPillH + basePillGap)

        readonly property real wsPillX: activeIndex >= 0
            ? (minIndex * (normalPillW + basePillGap) + (minIndex >= 5 ? BarStyleConfig.notchSpace : 0))
            : 0
        readonly property real wsPillW: normalPillW + extraStretch
        readonly property real wsPillY: activeIndex >= 0
            ? (minIndex * (normalPillH + basePillGap))
            : 0
        readonly property real wsPillH: normalPillH + extraStretchY

        // Trigger reactivo
        readonly property int _wsTrigger: Hyprland.focusedWorkspace ? Hyprland.focusedWorkspace.id : 0
        readonly property var _wsValues: Hyprland.workspaces ? Hyprland.workspaces.values : []

        readonly property var occupiedMap: {
            var _t = _wsTrigger
            var _w = _wsValues
            return HyprlandEvents.getOccupiedWorkspacesMap()
        }

        // Pista Contenedora Central
        Item {
            id: trackContainer
            x: root.isVertical ? 0 : Math.round(workspacesRoot._osdLeftExtra)
            anchors.verticalCenter: parent.verticalCenter
            readonly property real sliderMorphTrackW: (1.0 - workspacesRoot.osdTransition) * workspacesRoot.wsTotalW + workspacesRoot.osdTransition * workspacesRoot.sliderTrackW
            width: root.isVertical
                ? workspacesRoot.pillH
                : ((isSliderOsd || workspacesRoot.osdTransition > 0.001)
                    ? sliderMorphTrackW
                    : (isTextOsd ? workspacesRoot.textTrackW : workspacesRoot.wsTotalW))
            height: root.isVertical ? workspacesRoot.wsTotalH : workspacesRoot.pillH
            clip: true

            Behavior on width {
                enabled: !root.isVertical && workspacesRoot.animationsEnabled && !isSliderOsd && workspacesRoot.osdTransition <= 0.001
                NumberAnimation { duration: 180; easing.type: Easing.OutCubic }
            }

            // Fondo unificado continuo (visible en modo slider OSD con crossfade simétrico)
            Rectangle {
                anchors.fill: parent
                radius: root.effectiveStyle === "square" ? Theme.radiusSm : (workspacesRoot.pillH / 2)
                color: Qt.rgba(Theme.color8.r, Theme.color8.g, Theme.color8.b, 0.20)
                opacity: isTextOsd ? 0.0 : workspacesRoot.osdTransition
                visible: opacity > 0.001
            }

            // CAPA 1: Fondos de los Workspaces (Se fusionan al entrar en Slider OSD)
            Repeater {
                model: workspacesRoot.wsList
                Rectangle {
                    readonly property real targetPillW: (1.0 - workspacesRoot.osdTransition) * workspacesRoot.normalPillW + workspacesRoot.osdTransition * (workspacesRoot.sliderTrackW / Math.max(1, workspacesRoot.count))
                    readonly property real targetPillGap: (1.0 - workspacesRoot.osdTransition) * workspacesRoot.basePillGap
                    readonly property real styleThickness: root.effectiveStyle === "dot"
                        ? (workspacesRoot.pillH * 0.72)
                        : (root.effectiveStyle === "line" ? Math.max(4, Math.round(workspacesRoot.pillH * 0.28)) : workspacesRoot.pillH)

                    width:  root.isVertical ? styleThickness : targetPillW
                    height: root.isVertical ? workspacesRoot.normalPillH : styleThickness
                    x:      root.isVertical
                        ? ((workspacesRoot.pillH - width) / 2)
                        : (index * (targetPillW + targetPillGap) + ((1.0 - workspacesRoot.osdTransition) * (index >= 5 ? BarStyleConfig.notchSpace : 0)))
                    y:      root.isVertical
                        ? (index * (workspacesRoot.normalPillH + workspacesRoot.basePillGap))
                        : ((workspacesRoot.pillH - height) / 2)
                    radius: root.effectiveStyle === "square"
                        ? Theme.radiusSm
                        : (root.effectiveStyle === "line" ? ((root.isVertical ? width : height) / 2) : (workspacesRoot.pillH / 2))

                    readonly property int wsId: modelData
                    readonly property bool isOccupied: !!workspacesRoot.occupiedMap[wsId]
                    z: isOccupied ? 2 : 0

                    color: isOccupied
                        ? Qt.rgba(Theme.color9.r, Theme.color9.g, Theme.color9.b, 0.40)
                        : Qt.rgba(Theme.color8.r, Theme.color8.g, Theme.color8.b, 0.20)

                    opacity: isTextOsd ? 0.0 : (1.0 - workspacesRoot.osdTransition)
                    visible: opacity > 0.001

                    Behavior on color {
                        enabled: workspacesRoot.animationsEnabled
                        ColorAnimation { duration: 180 }
                    }

                    MouseArea {
                        anchors.fill: parent
                        enabled: !isOsd && workspacesRoot.osdTransition <= 0.001
                        cursorShape:  Qt.PointingHandCursor
                        onClicked:    Hyprland.dispatch("hl.dsp.focus({workspace=" + wsId + "})")
                    }
                }
            }

            // CAPA 2: Píldora Activa (Dos animaciones separadas y tiempo real)
            Rectangle {
                id: activePill
                readonly property real styleThickness: root.effectiveStyle === "dot"
                    ? (workspacesRoot.pillH * 0.72)
                    : (root.effectiveStyle === "line" ? Math.max(4, Math.round(workspacesRoot.pillH * 0.28)) : workspacesRoot.pillH)
                color: Theme.color9
                z: 3

                // En modo slider, el ancho directo en tiempo real (sin delay de spring)
                readonly property real sliderFillW: Math.max(0, Math.min(trackContainer.width, trackContainer.width * osdPercent))

                // Interpolación durante la transición OSD (100% simétrica en entrada y salida)
                width: root.isVertical
                    ? styleThickness
                    : ((1.0 - workspacesRoot.osdTransition) * workspacesRoot.wsPillW + workspacesRoot.osdTransition * sliderFillW)
                height: root.isVertical ? workspacesRoot.wsPillH : styleThickness
                x: root.isVertical
                    ? ((workspacesRoot.pillH - width) / 2)
                    : ((1.0 - workspacesRoot.osdTransition) * workspacesRoot.wsPillX)
                y: root.isVertical
                    ? workspacesRoot.wsPillY
                    : ((workspacesRoot.pillH - height) / 2)
                radius: root.effectiveStyle === "square"
                    ? Theme.radiusSm
                    : (root.effectiveStyle === "line" ? ((root.isVertical ? width : height) / 2) : (workspacesRoot.pillH / 2))

                // En modo texto (caps / layout) la píldora se desvanece suavemente
                opacity: isTextOsd ? 0.0 : ((!isOsd && workspacesRoot.activeIndex < 0) ? 0.0 : 1.0)
                visible: opacity > 0.001

                Behavior on opacity {
                    enabled: workspacesRoot.animationsEnabled
                    NumberAnimation { duration: 150; easing.type: Easing.OutCubic }
                }
            }

            // CAPA 4: Números de los Workspaces
            Repeater {
                model: workspacesRoot.wsList
                Text {
                    readonly property int wsId: modelData
                    readonly property bool isActive: Hyprland.focusedWorkspace && Hyprland.focusedWorkspace.id === wsId
                    readonly property bool isOccupied: !!workspacesRoot.occupiedMap[wsId]
                    z: 4
                    opacity: (!isOsd && workspacesRoot.showWorkspaceNumbers && root.effectiveStyle !== "line" && workspacesRoot.osdTransition < 0.2)
                        ? (1.0 - workspacesRoot.osdTransition / 0.2)
                        : 0.0
                    visible: opacity > 0.001

                    x: root.isVertical ? 0 : (index * (workspacesRoot.normalPillW + workspacesRoot.basePillGap) + (index >= 5 ? BarStyleConfig.notchSpace : 0))
                    y: root.isVertical ? (index * (workspacesRoot.normalPillH + workspacesRoot.basePillGap)) : 0
                    width:  root.isVertical ? workspacesRoot.pillH : workspacesRoot.normalPillW
                    height: root.isVertical ? workspacesRoot.normalPillH : workspacesRoot.pillH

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

            // CAPA 5: Text OSD (Sin fondo extra, icono sin recuadro)
            Item {
                anchors.fill: parent
                visible: isTextOsd
                z: 5

                // A. keyboard layout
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
                        layer.enabled: visible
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

                // B. CAPS LOCK (Solo cambio de color en icono, sin recuadro)
                RowLayout {
                    anchors.centerIn: parent
                    spacing: 8
                    opacity: (isOsd && osdType === "capslock") ? 1.0 : 0.0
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
                        layer.enabled: visible
                        layer.effect: MultiEffect {
                            colorization: 1.0
                            colorizationColor: OsdManager.capsOn ? Theme.accent : Theme.text
                        }
                    }

                    Text {
                        text: OsdManager.capsOn ? I18n.t("osd.capslock_on") : I18n.t("osd.capslock_off")
                        color: OsdManager.capsOn ? Theme.accent : Theme.text
                        font { family: Theme.fontFamily; pixelSize: Math.max(10, Math.round(workspacesRoot.pillH * 0.65)); bold: true }
                        verticalAlignment: Text.AlignVCenter
                    }
                }

                // C. BLUETOOTH (Icono CoD + Nombre/Estado + Icono Bluetooth on/off)
                RowLayout {
                    id: btRow
                    anchors.centerIn: parent
                    spacing: 8
                    opacity: (isOsd && osdType === "bluetooth") ? 1.0 : 0.0
                    visible: opacity > 0.001
                    Behavior on opacity {
                        enabled: workspacesRoot.animationsEnabled
                        NumberAnimation { duration: 150; easing.type: Easing.OutCubic }
                    }

                    Image {
                        Layout.preferredWidth: 16
                        Layout.preferredHeight: 16
                        source: OsdManager.btDeviceIcon
                        sourceSize: Qt.size(16, 16)
                        layer.enabled: visible
                        layer.effect: MultiEffect {
                            colorization: 1.0
                            colorizationColor: OsdManager.btConnected ? Theme.accent : Theme.muted
                        }
                    }

                    Text {
                        text: OsdManager.btText
                        color: Theme.text
                        font { family: Theme.fontFamily; pixelSize: Math.max(10, Math.round(workspacesRoot.pillH * 0.65)); bold: true }
                        verticalAlignment: Text.AlignVCenter
                    }

                    Image {
                        Layout.preferredWidth: 16
                        Layout.preferredHeight: 16
                        source: Theme.iconsPath + (OsdManager.btConnected ? "bluetooth.svg" : "bluetooth-off.svg")
                        sourceSize: Qt.size(16, 16)
                        layer.enabled: visible
                        layer.effect: MultiEffect {
                            colorization: 1.0
                            colorizationColor: OsdManager.btConnected ? Theme.accent : Theme.muted
                        }
                    }
                }

                // D. USB (Icono estándar USB-IF + Nombre/Estado + Icono USB on/off)
                RowLayout {
                    id: usbRow
                    anchors.centerIn: parent
                    spacing: 8
                    opacity: (isOsd && osdType === "usb") ? 1.0 : 0.0
                    visible: opacity > 0.001
                    Behavior on opacity {
                        enabled: workspacesRoot.animationsEnabled
                        NumberAnimation { duration: 150; easing.type: Easing.OutCubic }
                    }

                    Image {
                        Layout.preferredWidth: 16
                        Layout.preferredHeight: 16
                        source: OsdManager.usbDeviceIcon
                        sourceSize: Qt.size(16, 16)
                        layer.enabled: visible
                        layer.effect: MultiEffect {
                            colorization: 1.0
                            colorizationColor: OsdManager.usbConnected ? Theme.accent : Theme.muted
                        }
                    }

                    Text {
                        text: OsdManager.usbText
                        color: Theme.text
                        font { family: Theme.fontFamily; pixelSize: Math.max(10, Math.round(workspacesRoot.pillH * 0.65)); bold: true }
                        verticalAlignment: Text.AlignVCenter
                    }

                    Image {
                        Layout.preferredWidth: 16
                        Layout.preferredHeight: 16
                        source: Theme.iconsPath + (OsdManager.usbConnected ? "usb.svg" : "usb-off.svg")
                        sourceSize: Qt.size(16, 16)
                        layer.enabled: visible
                        layer.effect: MultiEffect {
                            colorization: 1.0
                            colorizationColor: OsdManager.usbConnected ? Theme.accent : Theme.muted
                        }
                    }
                }
            }

            // Hitbox del Mouse para interactuar con el Slider (Click + Drag + Scroll)
            MouseArea {
                id: osdSliderMouseArea
                anchors.fill: parent
                anchors.topMargin: -Math.max(0, Math.round((root._effBarHeight - workspacesRoot.pillH) / 2))
                anchors.bottomMargin: -Math.max(0, Math.round((root._effBarHeight - workspacesRoot.pillH) / 2))
                enabled: isSliderOsd
                cursorShape: Qt.PointingHandCursor
                hoverEnabled: true

                property int _lastSentBrightness: -1
                property int _pendingBrightness: -1
                property int _pendingGammaPct: -1
                property bool _brightnessDepPrompted: false
                property double _lastBrightnessPromptMs: 0

                function _ensureBrightnessctl() {
                    if (typeof DependencyService !== "undefined" && !DependencyService.has("brightnessctl")) {
                        var now = Date.now();
                        if (!_brightnessDepPrompted && (now - _lastBrightnessPromptMs > 1000)) {
                            _brightnessDepPrompted = true;
                            _lastBrightnessPromptMs = now;
                            DependencyService.require("brightnessctl", "Brightness");
                        }
                        return false;
                    }
                    return true;
                }

                Timer {
                    id: brightnessThrottleTimer
                    interval: 35
                    repeat: false
                    onTriggered: {
                        var pct = osdSliderMouseArea._pendingBrightness;
                        if (pct >= 0 && pct !== osdSliderMouseArea._lastSentBrightness) {
                            if (!osdSliderMouseArea._ensureBrightnessctl()) return;
                            osdSliderMouseArea._lastSentBrightness = pct;
                            Quickshell.execDetached(["brightnessctl", "set", pct + "%"]);
                        }
                    }
                }

                Timer {
                    id: gammaPersistDebounce
                    interval: 300
                    repeat: false
                    onTriggered: {
                        if (osdSliderMouseArea._pendingGammaPct >= 0) {
                            DisplaysState.persistGamma(osdSliderMouseArea._pendingGammaPct);
                            osdSliderMouseArea._pendingGammaPct = -1;
                        }
                    }
                }

                Component.onDestruction: {
                    brightnessThrottleTimer.stop();
                    if (gammaPersistDebounce.running && osdSliderMouseArea._pendingGammaPct >= 0) {
                        gammaPersistDebounce.stop();
                        DisplaysState.persistGamma(osdSliderMouseArea._pendingGammaPct);
                        osdSliderMouseArea._pendingGammaPct = -1;
                    }
                }

                function sendBrightnessThrottled(pct) {
                    if (!osdSliderMouseArea._ensureBrightnessctl()) return;
                    if (pct === _lastSentBrightness) return;
                    _pendingBrightness = pct;
                    if (!brightnessThrottleTimer.running) {
                        _lastSentBrightness = pct;
                        Quickshell.execDetached(["brightnessctl", "set", pct + "%"]);
                        brightnessThrottleTimer.start();
                    }
                }

                function commitBrightness(pct) {
                    brightnessThrottleTimer.stop();
                    if (!osdSliderMouseArea._ensureBrightnessctl()) return;
                    _pendingBrightness = pct;
                    if (pct !== _lastSentBrightness) {
                        _lastSentBrightness = pct;
                        Quickshell.execDetached(["brightnessctl", "set", pct + "%"]);
                    }
                }

                function applyMouseFraction(mx) {
                    var frac = Math.max(0.0, Math.min(1.0, mx / Math.max(1, trackContainer.width)));
                    if (osdType === "volume") {
                        var sink = Pipewire.defaultAudioSink;
                        if (sink && sink.audio) {
                            sink.audio.volume = AudioConfig.clampVolume(frac);
                        }
                    } else if (osdType === "brightness") {
                        var pct = Math.round(frac * 100);
                        if (OsdManager.hasPhysicalBacklight) {
                            sendBrightnessThrottled(pct);
                        } else {
                            DisplaysState.updateGammaLive(pct);
                        }
                    }
                    OsdManager.show(osdType);
                }

                onPressed: mouse => {
                    _brightnessDepPrompted = false;
                    _lastBrightnessPromptMs = 0;
                    applyMouseFraction(mouse.x);
                }
                onPositionChanged: mouse => {
                    if (pressed) applyMouseFraction(mouse.x);
                }
                onReleased: mouse => {
                    if (osdType === "brightness") {
                        var frac = Math.max(0.0, Math.min(1.0, mouse.x / Math.max(1, trackContainer.width)));
                        var pct = Math.round(frac * 100);
                        if (OsdManager.hasPhysicalBacklight) {
                            commitBrightness(pct);
                        } else {
                            gammaPersistDebounce.stop();
                            _pendingGammaPct = -1;
                            DisplaysState.persistGamma(pct);
                        }
                    }
                    _brightnessDepPrompted = false;
                }
                onCanceled: {
                    _brightnessDepPrompted = false;
                }
                onWheel: wheel => {
                    if (wheel.angleDelta.y === 0) { wheel.accepted = false; return }
                    if (osdType === "volume") {
                        var step = AudioConfig.scrollStep / 100.0;
                        var sink = Pipewire.defaultAudioSink;
                        if (sink && sink.audio) {
                            var delta = (wheel.angleDelta.y > 0) ? step : -step;
                            sink.audio.volume = AudioConfig.clampVolume(sink.audio.volume + delta);
                        } else {
                            wheel.accepted = false;
                            return;
                        }
                    } else if (osdType === "brightness") {
                        var curB = OsdManager.brightness;
                        var nextB = (wheel.angleDelta.y > 0)
                            ? Math.min(1.0, curB + 0.05)
                            : Math.max(0.05, curB - 0.05);
                        var pct = Math.round(nextB * 100);
                        if (OsdManager.hasPhysicalBacklight) {
                            if (!pressed) _brightnessDepPrompted = false;
                            sendBrightnessThrottled(pct);
                        } else {
                            DisplaysState.updateGammaLive(pct);
                            _pendingGammaPct = pct;
                            gammaPersistDebounce.restart();
                        }
                    } else {
                        wheel.accepted = false;
                        return;
                    }
                    OsdManager.show(osdType);
                }
            }
        }

        // Icono Izquierdo de Slider OSD
        Item {
            id: leftOsdIconArea
            anchors.right: trackContainer.left
            anchors.rightMargin: 8
            anchors.verticalCenter: trackContainer.verticalCenter
            width: Math.max(0, Math.min(18, Math.ceil(workspacesRoot._osdLeftExtra - 8)))
            height: 18
            clip: true
            opacity: (root.effectiveOsdType === "volume" || root.effectiveOsdType === "brightness")
                ? Math.min(1.0, Math.max(0.0, (workspacesRoot.osdTransition - 0.2) / 0.8))
                : 0.0
            visible: opacity > 0.001

            Image {
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                width: 18
                height: 18
                source: root.effectiveOsdType === "volume"
                    ? OsdManager.volumeIconSource()
                    : (root.effectiveOsdType === "brightness" ? OsdManager.brightnessIconSource() : "")
                sourceSize: Qt.size(18, 18)
                layer.enabled: visible
                layer.effect: MultiEffect {
                    colorization: 1.0
                    colorizationColor: Theme.color9
                }
            }
        }

        // Texto de Porcentaje Derecho de Slider OSD
        Item {
            id: rightOsdPercentArea
            anchors.left: trackContainer.right
            anchors.leftMargin: 8
            anchors.verticalCenter: trackContainer.verticalCenter
            width: Math.max(0, Math.min(Math.ceil(percentLabel.implicitWidth), Math.ceil(workspacesRoot._osdRightExtra - 8)))
            height: workspacesRoot.pillH
            clip: true
            opacity: (root.effectiveOsdType === "volume" || root.effectiveOsdType === "brightness")
                ? Math.min(1.0, Math.max(0.0, (workspacesRoot.osdTransition - 0.2) / 0.8))
                : 0.0
            visible: opacity > 0.001

            Text {
                id: percentLabel
                anchors.verticalCenter: parent.verticalCenter
                anchors.left: parent.left
                text: Math.round(root.osdPercent * 100) + "%"
                color: Theme.color9
                font { family: Theme.fontFamily; pixelSize: Math.max(9, Math.round(workspacesRoot.pillH * 0.65)); bold: true }
                verticalAlignment: Text.AlignVCenter
            }
        }

        // Click medio sobre la zona de pills → toggle Overview
        MouseArea {
            id: pillsMiddleClickArea
            anchors.fill: parent
            acceptedButtons: Qt.MiddleButton
            propagateComposedEvents: true
            enabled: !isOsd
            z: -1
            onClicked: {
                OverviewState.toggle()
            }
        }
    }
}
