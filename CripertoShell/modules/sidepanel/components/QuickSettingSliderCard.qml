import CripertoShell 1.0
import QtQuick
import QtQuick.Effects
import QtQuick.Layouts
import Quickshell
import Quickshell.Services.Pipewire
import Quickshell.Widgets

// QuickSettingSliderCard.qml — Tarjeta full-width reutilizable para sliders de Volumen y Brillo
// en la grilla activa, en el cajón inferior de disponibles y como fantasma de arrastre.
Rectangle {
    id: card

    property string sliderKind: "volume" // "volume" | "brightness"
    property Item panelRoot: null
    property var dragController: null
    property Item dragHost: null
    property int rowIndex: -1
    property bool interactive: true
    property bool editMode: false
    property bool isPoolPreview: false
    property bool isDragSourceGhost: false
    property bool isFloatingGhost: false

    signal longPressEditRequested()
    signal chevronMountChanged(Item chevItem, bool unregister)
    signal chevronGeomChanged()

    readonly property bool isVolume: sliderKind !== "brightness"
    readonly property var effectiveSink: (panelRoot && panelRoot.sink) ? panelRoot.sink : Pipewire.defaultAudioSink
    readonly property bool effectiveMuted: effectiveSink && effectiveSink.audio ? !!effectiveSink.audio.muted : false
    readonly property real effectiveVolumeLevel: effectiveSink && effectiveSink.audio ? (effectiveSink.audio.volume || 0) : 0.0

    readonly property color baseColor: (panelRoot && panelRoot.wifiOffColor !== undefined)
        ? panelRoot.wifiOffColor
        : Theme.elevatedSurface(Theme.surface, 0.14, -0.10, 1.0)
    readonly property color fgColor: (panelRoot && panelRoot.wifiOffTextColor !== undefined)
        ? panelRoot.wifiOffTextColor
        : Theme.textOn(baseColor)
    readonly property color accentIconColor: Theme.readableOn(Theme.accent, baseColor, 4.0)

    readonly property bool _controlsInteractive: card.interactive && !card.editMode && !card.isPoolPreview && !card.isFloatingGhost

    property bool _holdVisual: false
    property bool _holdConsumed: false

    function _startHold() {
        if (!card.interactive || card.editMode || card.isPoolPreview || card.isFloatingGhost) return;
        _holdConsumed = false;
        _holdVisual = false;
        holdTimer.restart();
        holdVisualTimer.restart();
    }

    function _cancelHold() {
        holdTimer.stop();
        holdVisualTimer.stop();
        _holdVisual = false;
    }

    property int _lastSentBrightnessPct: -1
    property int _pendingBrightnessPct: -1
    property bool _brightnessDepPrompted: false
    property double _lastBrightnessPromptMs: 0

    function _ensureBrightnessctl(isCommit) {
        if (typeof DependencyService !== "undefined" && !DependencyService.has("brightnessctl")) {
            var now = Date.now();
            if (!_brightnessDepPrompted && (now - _lastBrightnessPromptMs > 1000)) {
                _brightnessDepPrompted = true;
                _lastBrightnessPromptMs = now;
                DependencyService.require("brightnessctl", "Brightness");
            }
            if (isCommit) _brightnessDepPrompted = false;
            return false;
        }
        return true;
    }

    Timer {
        id: brightnessThrottleTimer
        interval: 35
        repeat: false
        onTriggered: {
            var pct = card._pendingBrightnessPct;
            if (pct >= 0 && pct !== card._lastSentBrightnessPct) {
                if (!card._ensureBrightnessctl(false)) return;
                card._lastSentBrightnessPct = pct;
                Quickshell.execDetached(["brightnessctl", "set", pct + "%"]);
            }
        }
    }

    function _setBrightnessLive(val) {
        if (!isFinite(val)) return;
        var pct = Math.max(5, Math.min(100, Math.round(val * 100)));
        if (OsdManager.hasPhysicalBacklight) {
            if (!_ensureBrightnessctl(false)) return;
            if (pct === _lastSentBrightnessPct) return;
            _pendingBrightnessPct = pct;
            if (!brightnessThrottleTimer.running) {
                _lastSentBrightnessPct = pct;
                Quickshell.execDetached(["brightnessctl", "set", pct + "%"]);
                brightnessThrottleTimer.start();
            }
        } else {
            DisplaysState.updateGammaLive(pct);
        }
    }

    function _commitBrightness(val) {
        if (!isFinite(val)) return;
        var pct = Math.max(5, Math.min(100, Math.round(val * 100)));
        if (OsdManager.hasPhysicalBacklight) {
            brightnessThrottleTimer.stop();
            if (!_ensureBrightnessctl(true)) return;
            _brightnessDepPrompted = false;
            if (pct !== _lastSentBrightnessPct) {
                _lastSentBrightnessPct = pct;
                Quickshell.execDetached(["brightnessctl", "set", pct + "%"]);
            }
        } else {
            DisplaysState.persistGamma(pct);
        }
    }

    Component.onDestruction: {
        holdTimer.stop();
        holdVisualTimer.stop();
        brightnessThrottleTimer.stop();
    }

    Timer {
        id: holdVisualTimer
        interval: 280
        repeat: false
        onTriggered: {
            if (holdTimer.running && !card.editMode) {
                card._holdVisual = true;
            }
        }
    }

    Timer {
        id: holdTimer
        interval: 3000
        repeat: false
        onTriggered: {
            card._holdVisual = false;
            card._holdConsumed = true;
            card.longPressEditRequested();
        }
    }

    height: 52
    radius: 16
    clip: true
    color: card.baseColor
    opacity: card.isDragSourceGhost ? 0.22 : 1.0
    scale: (!card.editMode && !card.isPoolPreview && card._holdVisual) ? 0.985 : 1.0
    border.width: 0
    border.color: "transparent"

    Behavior on scale {
        enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
        NumberAnimation { duration: 160; easing.type: Easing.OutCubic }
    }

    // Fondo receptor de long-press 3s fuera del thumb/iconos
    MouseArea {
        anchors.fill: parent
        z: -1
        enabled: card._controlsInteractive
        onPressed: card._startHold()
        onReleased: card._cancelHold()
        onCanceled: card._cancelHold()
    }

    RowLayout {
        anchors.fill: parent
        anchors.leftMargin: 8
        anchors.rightMargin: card.isVolume ? 8 : 14
        spacing: 10
        enabled: card._controlsInteractive

        // Pastilla ícono izquierda (Volumen Mute o ícono dinámico de Brillo)
        Rectangle {
            width: 38
            height: 38
            radius: 14
            color: Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.16)

            Image {
                anchors.centerIn: parent
                width: 18
                height: 18
                source: {
                    if (!card.isVolume) return OsdManager.brightnessIconSource();
                    if (card.isPoolPreview || card.isFloatingGhost) return Theme.iconsPath + "audio-volume-high.svg";
                    if (card.effectiveMuted) return Theme.iconsPath + "audio-volume-muted.svg";
                    return (card.effectiveVolumeLevel > 0.5)
                        ? (Theme.iconsPath + "audio-volume-high.svg")
                        : (Theme.iconsPath + "audio-volume-low.svg");
                }
                sourceSize: Qt.size(18, 18)
                layer.enabled: visible
                layer.effect: MultiEffect {
                    colorization: 1.0
                    colorizationColor: card.accentIconColor
                }
            }

            MouseArea {
                anchors.fill: parent
                enabled: card._controlsInteractive
                cursorShape: card.isVolume ? Qt.PointingHandCursor : Qt.ArrowCursor
                onPressed: card._startHold()
                onReleased: card._cancelHold()
                onCanceled: card._cancelHold()
                onClicked: {
                    if (card._holdConsumed) {
                        card._holdConsumed = false;
                        return;
                    }
                    if (card.isVolume && card.effectiveSink && card.effectiveSink.audio) {
                        card.effectiveSink.audio.muted = !card.effectiveSink.audio.muted;
                    }
                }
            }
        }

        // Slider unificado (Audio PipeWire o Brillo/Gamma)
        VolumeSliderRow {
            Layout.fillWidth: true
            spacing: 10
            enableWheel: card._controlsInteractive
            externalMode: !card.isVolume
            externalMin: OsdManager.hasPhysicalBacklight ? 0.05 : 0.20
            externalMax: 1.0
            externalStep: 0.05
            externalValue: OsdManager.brightness
            node: card.isVolume ? card.effectiveSink : null
            trackHeight: 24
            railHeight: 8
            railRadius: 4
            thumbWidth: 10
            thumbHeight: 24
            thumbRadius: 5
            clampThumbToWidth: true
            animateThumbScale: false
            percentageWidth: 38
            percentageColor: Qt.rgba(card.fgColor.r, card.fgColor.g, card.fgColor.b, 0.85)
            percentagePixelSize: Theme.fontSizeSubheading
            railBgColor: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.22)
            progressColor: Theme.accent
            mutedProgressColor: Theme.accent
            thumbColor: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Math.min(1.0, Theme.accent.hsvValue + 0.15), 0.95)
            onExternalValueUpdated: val => card._setBrightnessLive(val)
            onExternalValueCommitted: val => card._commitBrightness(val)
        }

        // Chevron derecho (únicamente para Volumen; Brillo no tiene chevron)
        Rectangle {
            id: chevBtn
            visible: card.isVolume
            width: 38
            height: 38
            radius: 14
            clip: true
            color: Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.16)
            opacity: (card.isVolume && !card.isPoolPreview && !card.isFloatingGhost && card.panelRoot && card.panelRoot.morphingVolCardElevated) ? 0 : 1

            readonly property bool _trackGeom: card.isVolume && !card.isPoolPreview && !card.isFloatingGhost && card.visible

            Component.onCompleted: {
                if (_trackGeom) {
                    card.chevronMountChanged(chevBtn, false);
                    Qt.callLater(card.chevronGeomChanged);
                }
            }
            Component.onDestruction: {
                if (card.isVolume && !card.isPoolPreview && !card.isFloatingGhost) {
                    card.chevronMountChanged(chevBtn, true);
                }
            }
            onVisibleChanged: {
                if (card.isVolume && !card.isPoolPreview && !card.isFloatingGhost) {
                    card.chevronMountChanged(chevBtn, !visible);
                }
            }
            onXChanged: if (_trackGeom) card.chevronGeomChanged()
            onYChanged: if (_trackGeom) card.chevronGeomChanged()
            onWidthChanged: if (_trackGeom) card.chevronGeomChanged()
            onHeightChanged: if (_trackGeom) card.chevronGeomChanged()

            Image {
                anchors.centerIn: parent
                width: 16
                height: 16
                source: Theme.iconsPath + "chevron-right.svg"
                sourceSize: Qt.size(16, 16)
                layer.enabled: visible
                layer.effect: MultiEffect {
                    colorization: 1.0
                    colorizationColor: card.accentIconColor
                }
            }

            MouseArea {
                anchors.fill: parent
                enabled: card._controlsInteractive && card.isVolume
                cursorShape: Qt.PointingHandCursor
                onPressed: card._startHold()
                onReleased: card._cancelHold()
                onCanceled: card._cancelHold()
                onClicked: {
                    if (card._holdConsumed) {
                        card._holdConsumed = false;
                        return;
                    }
                    if (card.panelRoot && typeof card.panelRoot.openMorphMenu === "function") {
                        card.panelRoot.openMorphMenu("vol");
                    }
                }
            }
        }
    }

    // Barra de progreso de pulsación larga (3s) recortada limpiamente al radio redondeado
    ClippingRectangle {
        anchors.fill: parent
        radius: card.radius
        z: 15
        color: "transparent"
        visible: card._holdVisual

        Rectangle {
            anchors.left: parent.left
            anchors.bottom: parent.bottom
            height: 3.5
            color: Theme.accent
            width: 0

            NumberAnimation on width {
                running: card._holdVisual && Theme.animationsEnabled && !GamemodeService.gamemodeActive
                from: 0
                to: card.width
                duration: 2720
                easing.type: Easing.Linear
            }
        }
    }

    // Capa de drag & drop en editMode o en cajón de disponibles
    MouseArea {
        anchors.fill: parent
        z: 20
        visible: card.interactive && !card.isFloatingGhost && (card.editMode || card.isPoolPreview)
        preventStealing: visible
        cursorShape: pressed ? Qt.ClosedHandCursor : Qt.OpenHandCursor

        property real _px: 0
        property real _py: 0
        property bool _dragging: false

        onPressed: mouse => {
            _px = mouse.x;
            _py = mouse.y;
            _dragging = false;
        }
        onPositionChanged: mouse => {
            if (!pressed) return;
            var host = card.dragHost ? card.dragHost : (card.panelRoot ? card.panelRoot : card.parent);
            var pt = card.mapToItem(host, mouse.x, mouse.y);
            if (!_dragging && ((mouse.x - _px) * (mouse.x - _px) + (mouse.y - _py) * (mouse.y - _py)) >= 36) {
                _dragging = true;
                if (card.dragController) {
                    card.dragController.beginDrag({
                        kind: card.sliderKind,
                        tileId: card.sliderKind,
                        origin: card.isPoolPreview ? "pool" : "grid",
                        row: card.isPoolPreview ? -1 : card.rowIndex,
                        idx: card.isPoolPreview ? -1 : 0,
                        panelX: pt.x,
                        panelY: pt.y,
                        grabOffsetX: _px,
                        grabOffsetY: _py,
                        width: card.width,
                        height: card.height,
                        compact: false
                    });
                }
            }
            if (_dragging && card.dragController) {
                card.dragController.updateDrag(pt.x, pt.y);
            }
        }
        onReleased: mouse => {
            if (_dragging) {
                _dragging = false;
                var host = card.dragHost ? card.dragHost : (card.panelRoot ? card.panelRoot : card.parent);
                var pt = card.mapToItem(host, mouse.x, mouse.y);
                if (card.dragController) card.dragController.endDrag(pt.x, pt.y);
            } else if (card.isPoolPreview) {
                SidePanelConfig.addSliderRow(card.sliderKind);
            }
        }
        onCanceled: {
            if (_dragging) {
                _dragging = false;
                if (card.dragController) card.dragController.cancelDrag();
            }
        }
    }
}
