// DisplaysManager.qml — vista de gestión de pantallas para la Config App.
// Replica funcionalidad de nwg-piotr/nwg-displays adaptada a la UI de
// Quickshell y al formato Lua de Hyprland 0.55 (require("monitors")).
// Secciones:
//   1. Header + botón recargar
//   2. Mini-canvas drag-drop con rectángulos de monitores a escala
//   3. Lista de monitores (selecciona el activo)
//   4. Form del monitor seleccionado (modo, escala, posición, transform,
//      mirror, VRR, 10-bit, DPMS, habilitado)
//   5. Workspaces (asignación workspace → monitor) — colapsable
//   6. Footer: Aplicar (live via hyprctl) + Guardar (escribe .lua)
//   7. Modal de confirmación 15s con revert (overlay)

import "."

import QtQuick
import QtQuick.Controls
import QtQuick.Effects
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Hyprland
import Quickshell.Widgets
import CripertoShell 1.0

Item {
    id: root

    // ── Estado UI ────────────────────────────────────────────────────────
    property string selectedName: ""
    property real canvasViewScale: 0.085
    property real panOffsetX: 0
    property real panOffsetY: 0
    property bool _isPanning: false
    property point _panStart: Qt.point(0, 0)
    property real _panStartOffsetX: 0
    property real _panStartOffsetY: 0
    property bool _hasAutoCentered: false

    property bool workspacesExpanded: false
    property bool _isDraggingMonitor: false
    property int liveDragX: 0
    property int liveDragY: 0

    // Backup de los .lua antes de aplicar (para revert).
    property string _backupMonitorsLua: ""
    property string _backupWorkspacesLua: ""

    // Confirm modal (Wayland Overlay independiente)
    property bool confirmVisible: false
    property int confirmSeconds: 15

    // Guías magnéticas de alineación activas
    property var activeGuides: []

    // ── Helpers de modelo ────────────────────────────────────────────────
    function _findSelected() {
        for (var i = 0; i < DisplaysState.monitors.length; i++) {
            if (DisplaysState.monitors[i].name === root.selectedName) {
                return DisplaysState.monitors[i];
            }
        }
        return null;
    }

    function _selectFirstIfNeeded() {
        var mons = DisplaysState.monitors;
        if (mons.length === 0) {
            root.selectedName = "";
            return;
        }
        var found = false;
        for (var i = 0; i < mons.length; i++) {
            if (mons[i].name === root.selectedName) {
                found = true;
                break;
            }
        }
        if (!found) {
            root.selectedName = mons[0].name;
        }
        if (!root._hasAutoCentered && mons.length > 0) {
            root.autoCenterCanvas();
        }
    }

    function autoCenterCanvas(force) {
        var mons = DisplaysState.monitors;
        if (!mons || mons.length === 0) return;
        var minX = 999999, minY = 999999, maxX = -999999, maxY = -999999;
        for (var i = 0; i < mons.length; i++) {
            var m = mons[i];
            var w = (m.width || 1920) / Math.max(m.scale || 1, 0.1);
            var h = (m.height || 1080) / Math.max(m.scale || 1, 0.1);
            minX = Math.min(minX, m.x || 0);
            minY = Math.min(minY, m.y || 0);
            maxX = Math.max(maxX, (m.x || 0) + w);
            maxY = Math.max(maxY, (m.y || 0) + h);
        }
        var totalW = (maxX - minX) * root.canvasViewScale;
        var totalH = (maxY - minY) * root.canvasViewScale;
        var fW = (canvasFieldContainer && canvasFieldContainer.width > 0) ? canvasFieldContainer.width : 500;
        var fH = (canvasFieldContainer && canvasFieldContainer.height > 0) ? canvasFieldContainer.height : 220;
        panOffsetX = Math.round((fW - totalW) / 2 - minX * root.canvasViewScale);
        panOffsetY = Math.round((fH - totalH) / 2 - minY * root.canvasViewScale);
        _hasAutoCentered = true;
    }

    function alignSelected(type) {
        var sel = _findSelected();
        if (!sel) return;
        var mons = DisplaysState.monitors;
        if (mons.length <= 1) return;

        var other = null;
        var minDist = 9999999;
        var selW = sel.width / Math.max(sel.scale, 0.1);
        var selH = sel.height / Math.max(sel.scale, 0.1);

        for (var i = 0; i < mons.length; i++) {
            var m = mons[i];
            if (m.name === sel.name) continue;
            var dist = Math.hypot(m.x - sel.x, m.y - sel.y);
            if (dist < minDist) {
                minDist = dist;
                other = m;
            }
        }
        if (!other) return;

        var otherW = other.width / Math.max(other.scale, 0.1);
        var otherH = other.height / Math.max(other.scale, 0.1);
        var newX = sel.x;
        var newY = sel.y;

        if (type === "left") {
            newX = other.x;
        } else if (type === "centerH") {
            newX = Math.round(other.x + (otherW - selW) / 2);
        } else if (type === "right") {
            newX = Math.round(other.x + otherW - selW);
        } else if (type === "top") {
            newY = other.y;
        } else if (type === "centerV") {
            newY = Math.round(other.y + (otherH - selH) / 2);
        } else if (type === "bottom") {
            newY = Math.round(other.y + otherH - selH);
        }

        DisplaysState.setFields(sel.name, { "x": newX, "y": newY });
    }

    function computeSnappedPos(dragName, startX, startY, transX, transY, isShift, isCtrl) {
        var rawX = startX + transX / root.canvasViewScale;
        var rawY = startY + transY / root.canvasViewScale;
        var sel = null;
        var mons = DisplaysState.monitors;
        for (var i = 0; i < mons.length; i++) {
            if (mons[i].name === dragName) { sel = mons[i]; break; }
        }
        if (!sel) return { x: Math.round(rawX), y: Math.round(rawY), guides: [] };

        var selW = sel.width / Math.max(sel.scale, 0.1);
        var selH = sel.height / Math.max(sel.scale, 0.1);
        var resX = rawX;
        var resY = rawY;
        var guides = [];

        var threshold = 40; // tolerancia magnética en píxeles virtuales

        // 0. Snap a los Ejes Cartesianos X=0, Y=0 y Origen (0, 0)
        if (isShift || isCtrl || true) {
            // Eje Vertical X = 0
            if (Math.abs(resX) < threshold) {
                resX = 0;
                guides.push({ isVertical: true, coord: 0 });
            } else if (isShift && Math.abs(resX + selW) < threshold) {
                resX = -selW;
                guides.push({ isVertical: true, coord: 0 });
            } else if (isCtrl && Math.abs(resX + selW / 2) < threshold) {
                resX = -selW / 2;
                guides.push({ isVertical: true, coord: 0 });
            }

            // Eje Horizontal Y = 0
            if (Math.abs(resY) < threshold) {
                resY = 0;
                guides.push({ isVertical: false, coord: 0 });
            } else if (isShift && Math.abs(resY + selH) < threshold) {
                resY = -selH;
                guides.push({ isVertical: false, coord: 0 });
            } else if (isCtrl && Math.abs(resY + selH / 2) < threshold) {
                resY = -selH / 2;
                guides.push({ isVertical: false, coord: 0 });
            }
        }

        for (var j = 0; j < mons.length; j++) {
            var o = mons[j];
            if (o.name === dragName) continue;
            var oW = o.width / Math.max(o.scale, 0.1);
            var oH = o.height / Math.max(o.scale, 0.1);

            // 1. Shift: Snap borde con borde (Edge-to-Edge)
            if (isShift) {
                // Pegar borde izquierdo a borde derecho de O
                if (Math.abs(resX - (o.x + oW)) < threshold) {
                    resX = o.x + oW;
                    guides.push({ isVertical: true, coord: resX });
                }
                // Pegar borde derecho a borde izquierdo de O
                else if (Math.abs(resX + selW - o.x) < threshold) {
                    resX = o.x - selW;
                    guides.push({ isVertical: true, coord: o.x });
                }
                // Pegar borde superior a borde inferior de O
                if (Math.abs(resY - (o.y + oH)) < threshold) {
                    resY = o.y + oH;
                    guides.push({ isVertical: false, coord: resY });
                }
                // Pegar borde inferior a borde superior de O
                else if (Math.abs(resY + selH - o.y) < threshold) {
                    resY = o.y - selH;
                    guides.push({ isVertical: false, coord: o.y });
                }
            }

            // 2. Ctrl: Figma Smart Alignment (Centros y Bordes Axiales)
            if (isCtrl) {
                // Alineación Izquierda
                if (Math.abs(resX - o.x) < threshold) {
                    resX = o.x;
                    guides.push({ isVertical: true, coord: o.x });
                }
                // Alineación Centro Horizontal
                else if (Math.abs((resX + selW / 2) - (o.x + oW / 2)) < threshold) {
                    resX = o.x + (oW - selW) / 2;
                    guides.push({ isVertical: true, coord: o.x + oW / 2 });
                }
                // Alineación Derecha
                else if (Math.abs((resX + selW) - (o.x + oW)) < threshold) {
                    resX = o.x + oW - selW;
                    guides.push({ isVertical: true, coord: o.x + oW });
                }

                // Alineación Superior
                if (Math.abs(resY - o.y) < threshold) {
                    resY = o.y;
                    guides.push({ isVertical: false, coord: o.y });
                }
                // Alineación Centro Vertical
                else if (Math.abs((resY + selH / 2) - (o.y + oH / 2)) < threshold) {
                    resY = o.y + (oH - selH) / 2;
                    guides.push({ isVertical: false, coord: o.y + oH / 2 });
                }
                // Alineación Inferior
                else if (Math.abs((resY + selH) - (o.y + oH)) < threshold) {
                    resY = o.y + oH - selH;
                    guides.push({ isVertical: false, coord: o.y + oH });
                }
            }
        }

        return {
            x: Math.round(resX),
            y: Math.round(resY),
            guides: guides
        };
    }

    // ── Aplicar / Guardar / Revertir ────────────────────────────────────
    function applyLive() {
        _backupMonitorsLua = DisplaysState.readMonitorsLua();
        _backupWorkspacesLua = DisplaysState.readWorkspacesLua();
        DisplaysState.applyAll();
        confirmStart();
    }

    function saveAndApply() {
        _backupMonitorsLua = DisplaysState.readMonitorsLua();
        _backupWorkspacesLua = DisplaysState.readWorkspacesLua();
        DisplaysState.writeMonitorsLua();
        DisplaysState.writeWorkspacesLua();
        DisplaysState.writeSunsetConf();
        DisplaysState.reload();
        confirmStart();
        DisplaysState.refresh();
    }

    function confirmKeep() {
        confirmVisible = false;
        confirmTimer.stop();
        DisplaysState.refresh();
    }

    function confirmRevert() {
        if (_backupMonitorsLua)
            DisplaysState.writeRawMonitorsLua(_backupMonitorsLua);

        if (_backupWorkspacesLua)
            DisplaysState.writeRawWorkspacesLua(_backupWorkspacesLua);

        DisplaysState.reload();
        Qt.callLater(DisplaysState.refresh);
        confirmVisible = false;
        confirmTimer.stop();
    }

    function confirmStart() {
        confirmSeconds = 15;
        confirmVisible = true;
        confirmTimer.restart();
    }

    Component.onCompleted: {
        DisplaysState.checkLuaFilesExist();
        DisplaysState.refresh();
        Qt.callLater(_selectFirstIfNeeded);
    }

    onVisibleChanged: {
        if (visible) {
            DisplaysState.checkLuaFilesExist();
        }
    }

    Connections {
        function onMonitorsLoaded() {
            root._selectFirstIfNeeded();
        }

        target: DisplaysState
    }

    Timer {
        id: confirmTimer

        interval: 1000
        repeat: true
        onTriggered: {
            root.confirmSeconds -= 1;
            if (root.confirmSeconds <= 0)
                root.confirmRevert();
        }
    }

    // ──────────────────────────────────────────────────────────────────────
    // UI
    // ──────────────────────────────────────────────────────────────────────
    Item {
        id: displaysContentContainer

        anchors.fill: parent
        enabled: !DisplaysState.luaFilesMissing
        layer.enabled: DisplaysState.luaFilesMissing && HyprlandConfig.blurEnabled && !GamemodeService.gamemodeActive
        layer.effect: MultiEffect {
            blurEnabled: HyprlandConfig.blurEnabled && !GamemodeService.gamemodeActive
            blur: 1.0
            blurMax: HyprlandConfig.quickshellBlurMax
        }

        Flickable {
        id: scroll

        anchors.fill: parent
        contentHeight: mainCol.implicitHeight
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        interactive: !root._isDraggingMonitor && !root._isPanning
        ScrollBar.vertical: CustomScrollBar { id: vbar }

        ColumnLayout {
            id: mainCol

            x: 10
            width: parent.width - 20 - vbar.reservedSpace
            spacing: 8

            // ── Header ────────────────────────────────────────────────────
            ColumnLayout {
                Layout.fillWidth: true
                Layout.topMargin: 2
                Layout.bottomMargin: 4
                spacing: 2

                Text {
                    text: I18n.t("config.displays.title", "Pantallas")
                    color: Theme.text
                    font.pixelSize: 22
                    font.bold: true
                    font.family: Theme.fontFamilyDisplay
                }

                Text {
                    text: I18n.t("config.displays.subtitle", "Resolución, escala, posición y workspaces")
                    color: Theme.muted
                    font.pixelSize: 12
                    font.family: Theme.fontFamily
                }

            }

            // ── Mini-canvas ───────────────────────────────────────────────
            RowLayout {
                Layout.fillWidth: true
                SectionLabel {
                    label: I18n.t("config.displays.layout", "DISPOSICIÓN")
                    Layout.fillWidth: true
                }
            }

            // ── Toolbar de Alineación Rápida (Figma Style) ─────────────────
            RowLayout {
                Layout.fillWidth: true
                spacing: 8

                Text {
                    text: I18n.t("config.displays.align", "Alineación:")
                    color: Theme.muted
                    font.pixelSize: 10
                    font.family: Theme.fontFamily
                }

                RowLayout {
                    spacing: 4
                    enabled: DisplaysState.monitors.length > 1 && root.selectedName !== ""
                    opacity: enabled ? 1.0 : 0.4

                    // Izquierda
                    Rectangle {
                        width: 28; height: 26; radius: 6
                        color: btnAlLeftMa.pressed ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation * 0.4, Theme.accent.hsvValue, 0.35) : btnAlLeftHov.hovered ? Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.12) : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.06)
                        border.color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.1)
                        border.width: 1
                        scale: btnAlLeftMa.pressed ? 0.92 : 1.0
                        Behavior on scale { enabled: Theme.animationsEnabled; NumberAnimation { duration: 180; easing.type: Easing.OutBack } }
                        Behavior on color { enabled: Theme.animationsEnabled; ColorAnimation { duration: 100 } }
                        HoverHandler { id: btnAlLeftHov }
                        MouseArea { id: btnAlLeftMa; anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: root.alignSelected("left") }
                        Image {
                            anchors.centerIn: parent
                            width: 14; height: 14
                            source: Theme.iconsPath + "align-horizontal-left.svg"
                            sourceSize: Qt.size(14, 14)
                            layer.enabled: true
                            layer.effect: MultiEffect { colorization: 1.0; colorizationColor: parent.parent.enabled ? (btnAlLeftHov.hovered ? Theme.accent : Theme.text) : Theme.muted }
                        }
                    }

                    // Centro H
                    Rectangle {
                        width: 28; height: 26; radius: 6
                        color: btnAlCHMa.pressed ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation * 0.4, Theme.accent.hsvValue, 0.35) : btnAlCHHov.hovered ? Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.12) : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.06)
                        border.color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.1)
                        border.width: 1
                        scale: btnAlCHMa.pressed ? 0.92 : 1.0
                        Behavior on scale { enabled: Theme.animationsEnabled; NumberAnimation { duration: 180; easing.type: Easing.OutBack } }
                        Behavior on color { enabled: Theme.animationsEnabled; ColorAnimation { duration: 100 } }
                        HoverHandler { id: btnAlCHHov }
                        MouseArea { id: btnAlCHMa; anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: root.alignSelected("centerH") }
                        Image {
                            anchors.centerIn: parent
                            width: 14; height: 14
                            source: Theme.iconsPath + "align-horizontal-center.svg"
                            sourceSize: Qt.size(14, 14)
                            layer.enabled: true
                            layer.effect: MultiEffect { colorization: 1.0; colorizationColor: parent.parent.enabled ? (btnAlCHHov.hovered ? Theme.accent : Theme.text) : Theme.muted }
                        }
                    }

                    // Derecha
                    Rectangle {
                        width: 28; height: 26; radius: 6
                        color: btnAlRightMa.pressed ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation * 0.4, Theme.accent.hsvValue, 0.35) : btnAlRightHov.hovered ? Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.12) : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.06)
                        border.color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.1)
                        border.width: 1
                        scale: btnAlRightMa.pressed ? 0.92 : 1.0
                        Behavior on scale { enabled: Theme.animationsEnabled; NumberAnimation { duration: 180; easing.type: Easing.OutBack } }
                        Behavior on color { enabled: Theme.animationsEnabled; ColorAnimation { duration: 100 } }
                        HoverHandler { id: btnAlRightHov }
                        MouseArea { id: btnAlRightMa; anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: root.alignSelected("right") }
                        Image {
                            anchors.centerIn: parent
                            width: 14; height: 14
                            source: Theme.iconsPath + "align-horizontal-right.svg"
                            sourceSize: Qt.size(14, 14)
                            layer.enabled: true
                            layer.effect: MultiEffect { colorization: 1.0; colorizationColor: parent.parent.enabled ? (btnAlRightHov.hovered ? Theme.accent : Theme.text) : Theme.muted }
                        }
                    }

                    // Arriba
                    Rectangle {
                        width: 28; height: 26; radius: 6
                        color: btnAlTopMa.pressed ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation * 0.4, Theme.accent.hsvValue, 0.35) : btnAlTopHov.hovered ? Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.12) : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.06)
                        border.color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.1)
                        border.width: 1
                        scale: btnAlTopMa.pressed ? 0.92 : 1.0
                        Behavior on scale { enabled: Theme.animationsEnabled; NumberAnimation { duration: 180; easing.type: Easing.OutBack } }
                        Behavior on color { enabled: Theme.animationsEnabled; ColorAnimation { duration: 100 } }
                        HoverHandler { id: btnAlTopHov }
                        MouseArea { id: btnAlTopMa; anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: root.alignSelected("top") }
                        Image {
                            anchors.centerIn: parent
                            width: 14; height: 14
                            source: Theme.iconsPath + "align-vertical-top.svg"
                            sourceSize: Qt.size(14, 14)
                            layer.enabled: true
                            layer.effect: MultiEffect { colorization: 1.0; colorizationColor: parent.parent.enabled ? (btnAlTopHov.hovered ? Theme.accent : Theme.text) : Theme.muted }
                        }
                    }

                    // Centro V
                    Rectangle {
                        width: 28; height: 26; radius: 6
                        color: btnAlCVMa.pressed ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation * 0.4, Theme.accent.hsvValue, 0.35) : btnAlCVHov.hovered ? Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.12) : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.06)
                        border.color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.1)
                        border.width: 1
                        scale: btnAlCVMa.pressed ? 0.92 : 1.0
                        Behavior on scale { enabled: Theme.animationsEnabled; NumberAnimation { duration: 180; easing.type: Easing.OutBack } }
                        Behavior on color { enabled: Theme.animationsEnabled; ColorAnimation { duration: 100 } }
                        HoverHandler { id: btnAlCVHov }
                        MouseArea { id: btnAlCVMa; anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: root.alignSelected("centerV") }
                        Image {
                            anchors.centerIn: parent
                            width: 14; height: 14
                            source: Theme.iconsPath + "align-vertical-center.svg"
                            sourceSize: Qt.size(14, 14)
                            layer.enabled: true
                            layer.effect: MultiEffect { colorization: 1.0; colorizationColor: parent.parent.enabled ? (btnAlCVHov.hovered ? Theme.accent : Theme.text) : Theme.muted }
                        }
                    }

                    // Abajo
                    Rectangle {
                        width: 28; height: 26; radius: 6
                        color: btnAlBottomMa.pressed ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation * 0.4, Theme.accent.hsvValue, 0.35) : btnAlBottomHov.hovered ? Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.12) : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.06)
                        border.color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.1)
                        border.width: 1
                        scale: btnAlBottomMa.pressed ? 0.92 : 1.0
                        Behavior on scale { enabled: Theme.animationsEnabled; NumberAnimation { duration: 180; easing.type: Easing.OutBack } }
                        Behavior on color { enabled: Theme.animationsEnabled; ColorAnimation { duration: 100 } }
                        HoverHandler { id: btnAlBottomHov }
                        MouseArea { id: btnAlBottomMa; anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: root.alignSelected("bottom") }
                        Image {
                            anchors.centerIn: parent
                            width: 14; height: 14
                            source: Theme.iconsPath + "align-vertical-bottom.svg"
                            sourceSize: Qt.size(14, 14)
                            layer.enabled: true
                            layer.effect: MultiEffect { colorization: 1.0; colorizationColor: parent.parent.enabled ? (btnAlBottomHov.hovered ? Theme.accent : Theme.text) : Theme.muted }
                        }
                    }
                }

                // Texto indicativo de Atajos (Shift, Ctrl, Clic Medio)
                Text {
                    text: "• " + I18n.t("config.displays.snap_hint", "Shift: Snap | Ctrl: Alinear | Clic Medio: Mover")
                    color: Qt.hsva(Theme.muted.hsvHue, Theme.muted.hsvSaturation, Theme.muted.hsvValue, 0.7)
                    font.pixelSize: 9
                    font.family: Theme.fontFamily
                    Layout.leftMargin: 6
                }

                Item { Layout.fillWidth: true }

                // Botón Centrar Vista (Estilo Kitchen Sink V2 Spring-Action Secondary Button)
                Rectangle {
                    id: btnCenterView

                    implicitWidth: rowCenterViewContent.implicitWidth + 24
                    implicitHeight: 28
                    radius: 8
                    color: btnCenterViewMa.pressed
                        ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation * 0.4, Theme.accent.hsvValue, 0.35)
                        : btnCenterViewHov.hovered
                          ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation * 0.3, Theme.accent.hsvValue, 0.20)
                          : Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation * 0.25, Theme.accent.hsvValue, 0.12)
                    border.color: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.35)
                    border.width: 1

                    scale: btnCenterViewMa.pressed ? 0.94 : 1.0
                    Behavior on color { enabled: Theme.animationsEnabled; ColorAnimation { duration: 100 } }
                    Behavior on scale { enabled: Theme.animationsEnabled; NumberAnimation { duration: 200; easing.type: Easing.OutBack } }

                    HoverHandler { id: btnCenterViewHov }
                    MouseArea {
                        id: btnCenterViewMa
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.autoCenterCanvas(true)
                    }

                    RowLayout {
                        id: rowCenterViewContent
                        anchors.centerIn: parent
                        spacing: 6

                        Image {
                            width: 14; height: 14
                            source: Theme.iconsPath + "center-focus.svg"
                            sourceSize: Qt.size(14, 14)
                            layer.enabled: true
                            layer.effect: MultiEffect {
                                colorization: 1.0
                                colorizationColor: Theme.accent
                            }
                        }

                        Text {
                            text: I18n.t("config.displays.recenter", "Centrar Vista")
                            color: Theme.text
                            font.pixelSize: 11
                            font.bold: true
                            font.family: Theme.fontFamily
                        }
                    }
                }
            }

            // ── Contenedor Canvas 2D ──────────────────────────────────────
            Rectangle {
                id: canvasFieldContainer
                Layout.fillWidth: true
                Layout.preferredHeight: 240
                radius: 12
                color: Qt.hsva(Theme.surface.hsvHue, Theme.surface.hsvSaturation, Math.min(1, Theme.surface.hsvValue + 0.02), 1)
                border.color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.1)
                border.width: 1
                clip: true

                // ── Fondo Grilla Cartesiana 2D ─────────────────────────────
                Canvas {
                    id: gridCanvas
                    anchors.fill: parent

                    property real pX: root.panOffsetX
                    property real pY: root.panOffsetY
                    property real zScale: root.canvasViewScale

                    onPXChanged: requestPaint()
                    onPYChanged: requestPaint()
                    onZScaleChanged: requestPaint()

                    onPaint: {
                        var ctx = getContext("2d");
                        ctx.clearRect(0, 0, width, height);

                        var spacing = 500 * zScale; // 500px virtuales
                        if (spacing < 15) spacing = 1000 * zScale;
                        if (spacing < 15) spacing = 2000 * zScale;

                        // Líneas menores de cuadrícula
                        ctx.lineWidth = 1;
                        ctx.strokeStyle = Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.05);

                        var startGridX = pX % spacing;
                        if (startGridX > 0) startGridX -= spacing;
                        for (var gx = startGridX; gx < width; gx += spacing) {
                            ctx.beginPath();
                            ctx.moveTo(gx, 0);
                            ctx.lineTo(gx, height);
                            ctx.stroke();
                        }

                        var startGridY = pY % spacing;
                        if (startGridY > 0) startGridY -= spacing;
                        for (var gy = startGridY; gy < height; gy += spacing) {
                            ctx.beginPath();
                            ctx.moveTo(0, gy);
                            ctx.lineTo(width, gy);
                            ctx.stroke();
                        }

                        // Eje X = 0 (Línea Vertical Principal)
                        if (pX >= -10 && pX <= width + 10) {
                            ctx.beginPath();
                            ctx.lineWidth = 1.5;
                            ctx.strokeStyle = Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.35);
                            ctx.moveTo(pX, 0);
                            ctx.lineTo(pX, height);
                            ctx.stroke();
                        }

                        // Eje Y = 0 (Línea Horizontal Principal)
                        if (pY >= -10 && pY <= height + 10) {
                            ctx.beginPath();
                            ctx.lineWidth = 1.5;
                            ctx.strokeStyle = Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.35);
                            ctx.moveTo(0, pY);
                            ctx.lineTo(width, pY);
                            ctx.stroke();
                        }
                    }
                }

                // ── Marcador de Origen Cartesiano (0,0) ────────────────────
                Item {
                    id: originMarker
                    x: root.panOffsetX
                    y: root.panOffsetY
                    visible: x >= -40 && x <= parent.width + 40 && y >= -40 && y <= parent.height + 40
                    z: 16

                    Rectangle {
                        width: 8; height: 8; radius: 4
                        anchors.centerIn: parent
                        color: Theme.accent
                        border.color: Theme.surface
                        border.width: 1.5
                    }

                    Rectangle {
                        x: 6; y: 6
                        implicitWidth: originTxt.implicitWidth + 8
                        implicitHeight: 16
                        radius: 4
                        color: Qt.hsva(Theme.surface.hsvHue, Theme.surface.hsvSaturation, Theme.surface.hsvValue, 0.90)
                        border.color: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.5)
                        border.width: 1

                        Text {
                            id: originTxt
                            anchors.centerIn: parent
                            text: "(0, 0)"
                            color: Theme.accent
                            font.pixelSize: 8
                            font.bold: true
                            font.family: Theme.fontFamily
                        }
                    }
                }

                // ── Indicadores en los Extremos de los Ejes Cartesianos ────────
                // Extremo Izquierdo Eje Horizontal (-X)
                Rectangle {
                    visible: root.panOffsetY >= 0 && root.panOffsetY <= parent.height
                    x: 6
                    y: Math.round(root.panOffsetY - height / 2)
                    implicitWidth: 24
                    implicitHeight: 16
                    radius: 4
                    color: Qt.hsva(Theme.surface.hsvHue, Theme.surface.hsvSaturation, Theme.surface.hsvValue, 0.90)
                    border.color: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.45)
                    border.width: 1
                    z: 16

                    Text {
                        anchors.centerIn: parent
                        text: "-X"
                        color: Theme.accent
                        font.pixelSize: 8
                        font.bold: true
                        font.family: Theme.fontFamily
                    }
                }

                // Extremo Derecho Eje Horizontal (+X)
                Rectangle {
                    visible: root.panOffsetY >= 0 && root.panOffsetY <= parent.height
                    x: parent.width - width - 6
                    y: Math.round(root.panOffsetY - height / 2)
                    implicitWidth: 24
                    implicitHeight: 16
                    radius: 4
                    color: Qt.hsva(Theme.surface.hsvHue, Theme.surface.hsvSaturation, Theme.surface.hsvValue, 0.90)
                    border.color: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.45)
                    border.width: 1
                    z: 16

                    Text {
                        anchors.centerIn: parent
                        text: "+X"
                        color: Theme.accent
                        font.pixelSize: 8
                        font.bold: true
                        font.family: Theme.fontFamily
                    }
                }

                // Extremo Superior Eje Vertical (+Y)
                Rectangle {
                    visible: root.panOffsetX >= 0 && root.panOffsetX <= parent.width
                    x: Math.round(root.panOffsetX - width / 2)
                    y: 6
                    implicitWidth: 24
                    implicitHeight: 16
                    radius: 4
                    color: Qt.hsva(Theme.surface.hsvHue, Theme.surface.hsvSaturation, Theme.surface.hsvValue, 0.90)
                    border.color: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.45)
                    border.width: 1
                    z: 16

                    Text {
                        anchors.centerIn: parent
                        text: "+Y"
                        color: Theme.accent
                        font.pixelSize: 8
                        font.bold: true
                        font.family: Theme.fontFamily
                    }
                }

                // Extremo Inferior Eje Vertical (-Y)
                Rectangle {
                    visible: root.panOffsetX >= 0 && root.panOffsetX <= parent.width
                    x: Math.round(root.panOffsetX - width / 2)
                    y: parent.height - height - 6
                    implicitWidth: 24
                    implicitHeight: 16
                    radius: 4
                    color: Qt.hsva(Theme.surface.hsvHue, Theme.surface.hsvSaturation, Theme.surface.hsvValue, 0.90)
                    border.color: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.45)
                    border.width: 1
                    z: 16

                    Text {
                        anchors.centerIn: parent
                        text: "-Y"
                        color: Theme.accent
                        font.pixelSize: 8
                        font.bold: true
                        font.family: Theme.fontFamily
                    }
                }

                // ── Panning MouseArea (Middle Click / Wheel / Drag) ────────
                MouseArea {
                    anchors.fill: parent
                    acceptedButtons: Qt.MiddleButton | Qt.LeftButton
                    cursorShape: root._isPanning ? Qt.ClosedHandCursor : Qt.ArrowCursor

                    onPressed: (mouse) => {
                        if (mouse.button === Qt.MiddleButton || (mouse.modifiers & Qt.SpaceModifier)) {
                            root._isPanning = true;
                            root._panStart = Qt.point(mouse.x, mouse.y);
                            root._panStartOffsetX = root.panOffsetX;
                            root._panStartOffsetY = root.panOffsetY;
                        }
                    }

                    onPositionChanged: (mouse) => {
                        if (root._isPanning) {
                            root.panOffsetX = Math.round(root._panStartOffsetX + (mouse.x - root._panStart.x));
                            root.panOffsetY = Math.round(root._panStartOffsetY + (mouse.y - root._panStart.y));
                        }
                    }

                    onReleased: (mouse) => {
                        root._isPanning = false;
                    }

                    onWheel: (wheel) => {
                        var delta = wheel.angleDelta.y;
                        var zoomStep = delta > 0 ? 0.01 : -0.01;
                        var newScale = Math.max(0.04, Math.min(0.3, root.canvasViewScale + zoomStep));
                        var mouseWorldX = (wheel.x - root.panOffsetX) / root.canvasViewScale;
                        var mouseWorldY = (wheel.y - root.panOffsetY) / root.canvasViewScale;
                        root.canvasViewScale = Math.round(newScale * 1000) / 1000;
                        root.panOffsetX = Math.round(wheel.x - mouseWorldX * root.canvasViewScale);
                        root.panOffsetY = Math.round(wheel.y - mouseWorldY * root.canvasViewScale);
                    }
                }

                // ── Capa de Guías Magnéticas Activas ───────────────────────
                Repeater {
                    model: root.activeGuides

                    delegate: Rectangle {
                        required property var modelData
                        readonly property bool isVert: modelData.isVertical
                        x: isVert ? Math.round(root.panOffsetX + modelData.coord * root.canvasViewScale) : 0
                        y: !isVert ? Math.round(root.panOffsetY + modelData.coord * root.canvasViewScale) : 0
                        width: isVert ? 1.5 : parent.width
                        height: isVert ? parent.height : 1.5
                        color: Theme.accent
                        opacity: 0.8
                        z: 5
                    }
                }

                // ── Capa de Monitores ──────────────────────────────────────
                Item {
                    id: canvasField
                    anchors.fill: parent

                    Repeater {
                        model: DisplaysState.monitors

                        delegate: Rectangle {
                            id: monRect

                            required property var modelData
                            required property int index
                            readonly property bool isSelected: modelData.name === root.selectedName
                            property int _logicalX: modelData.x
                            property int _logicalY: modelData.y
                            property int monVer: DisplaysState.monitorsVersion

                            onMonVerChanged: {
                                if (!dh.active) {
                                    _logicalX = modelData.x;
                                    _logicalY = modelData.y;
                                }
                            }

                            x: Math.round(root.panOffsetX + _logicalX * root.canvasViewScale)
                            y: Math.round(root.panOffsetY + _logicalY * root.canvasViewScale)
                            width: Math.max(60, Math.round((modelData.width / Math.max(modelData.scale, 0.1)) * root.canvasViewScale))
                            height: Math.max(40, Math.round((modelData.height / Math.max(modelData.scale, 0.1)) * root.canvasViewScale))
                            radius: 8
                            color: modelData.disabled ? Qt.hsva(Theme.muted.hsvHue, Theme.muted.hsvSaturation, Theme.muted.hsvValue, 0.18) : isSelected ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.45) : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.18)
                            border.color: isSelected ? Theme.accent : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.35)
                            border.width: isSelected ? 2 : 1
                            z: isSelected ? 10 : 2

                            // ── Indicador de Anclaje de Coordenadas (Esquina Superior Izquierda) ──
                            Item {
                                id: cornerAnchor
                                x: 0
                                y: 0
                                z: 25

                                Rectangle {
                                    width: 10
                                    height: 10
                                    radius: 5
                                    x: -5
                                    y: -5
                                    color: monRect.isSelected ? Theme.accent : Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.6)
                                    border.color: Theme.surface
                                    border.width: 1.5

                                    Rectangle {
                                        anchors.centerIn: parent
                                        width: 4
                                        height: 4
                                        radius: 2
                                        color: Theme.surface
                                    }
                                }

                                Rectangle {
                                    x: 4
                                    y: 4
                                    implicitWidth: cornerTxt.implicitWidth + 10
                                    implicitHeight: 16
                                    radius: 4
                                    color: Qt.hsva(Theme.surface.hsvHue, Theme.surface.hsvSaturation, Theme.surface.hsvValue, 0.92)
                                    border.color: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.5)
                                    border.width: 1
                                    visible: monRect.isSelected || dh.active

                                    RowLayout {
                                        anchors.centerIn: parent
                                        spacing: 3
                                        Text {
                                            text: "⬉"
                                            color: Theme.accent
                                            font.pixelSize: 8
                                            font.bold: true
                                        }
                                        Text {
                                            id: cornerTxt
                                            text: "(" + monRect._logicalX + ", " + monRect._logicalY + ")"
                                            color: Theme.accent
                                            font.pixelSize: 8
                                            font.bold: true
                                            font.family: Theme.fontFamily
                                        }
                                    }
                                }
                            }

                            Column {
                                anchors.centerIn: parent
                                spacing: 2

                                Text {
                                    text: modelData.name
                                    color: Theme.text
                                    font.pixelSize: 11
                                    font.bold: true
                                    font.family: Theme.fontFamily
                                    anchors.horizontalCenter: parent.horizontalCenter
                                }

                                Text {
                                    text: modelData.disabled ? I18n.t("config.displays.disabled_status", "deshabilitada") : (modelData.width + "×" + modelData.height)
                                    color: Theme.muted
                                    font.pixelSize: 9
                                    font.family: Theme.fontFamily
                                    anchors.horizontalCenter: parent.horizontalCenter
                                }
                            }

                            // Drag handler con soporte para Shift (Edge Snap) y Ctrl (Figma Smart Alignment)
                            DragHandler {
                                id: dh

                                property int startLogicalX: 0
                                property int startLogicalY: 0

                                target: null
                                onActiveChanged: {
                                    root._isDraggingMonitor = active;
                                    if (active) {
                                        startLogicalX = monRect.modelData.x;
                                        startLogicalY = monRect.modelData.y;
                                        root.selectedName = monRect.modelData.name;
                                        root.liveDragX = monRect._logicalX;
                                        root.liveDragY = monRect._logicalY;
                                    } else {
                                        root.activeGuides = [];
                                        DisplaysState.setFields(monRect.modelData.name, {
                                            "x": monRect._logicalX,
                                            "y": monRect._logicalY
                                        });
                                    }
                                }

                                onTranslationChanged: {
                                    if (!active) return;

                                    var isShift = (dh.activeModifiers & Qt.ShiftModifier) !== 0;
                                    var isCtrl = (dh.activeModifiers & Qt.ControlModifier) !== 0;

                                    var snapped = root.computeSnappedPos(monRect.modelData.name, startLogicalX, startLogicalY, translation.x, translation.y, isShift, isCtrl);

                                    monRect._logicalX = snapped.x;
                                    monRect._logicalY = snapped.y;
                                    root.liveDragX = snapped.x;
                                    root.liveDragY = snapped.y;
                                    root.activeGuides = snapped.guides;
                                }

                                onCanceled: {
                                    monRect._logicalX = startLogicalX;
                                    monRect._logicalY = startLogicalY;
                                    root._isDraggingMonitor = false;
                                    root.activeGuides = [];
                                }
                            }

                            TapHandler {
                                onTapped: root.selectedName = monRect.modelData.name
                            }

                            Behavior on color {
                                enabled: Theme.animationsEnabled
                                ColorAnimation { duration: 150 }
                            }
                        }
                    }
                }

                // Hint cuando no hay monitores
                Text {
                    anchors.centerIn: parent
                    visible: DisplaysState.monitors.length === 0
                    text: I18n.t("config.displays.no_monitors", "Sin monitores detectados")
                    color: Theme.muted
                    font.pixelSize: 12
                    font.family: Theme.fontFamily
                }
            }

            // ── Controles de Zoom ──────────────────────────────────────────
            RowLayout {
                Layout.fillWidth: true
                spacing: 8

                Text {
                    text: I18n.t("config.displays.zoom", "Zoom") + ":"
                    color: Theme.muted
                    font.pixelSize: 10
                    font.family: Theme.fontFamily
                }

                Item {
                    id: zoomTrack

                    readonly property real zMin: 0.04
                    readonly property real zMax: 0.3
                    readonly property real zNorm: (root.canvasViewScale - zMin) / (zMax - zMin)

                    Layout.fillWidth: true
                    Layout.preferredHeight: 6
                    Layout.topMargin: 7
                    Layout.bottomMargin: 7

                    Rectangle {
                        anchors.fill: parent
                        radius: 3
                        color: Qt.hsva(Theme.muted.hsvHue, Theme.muted.hsvSaturation, Theme.muted.hsvValue, 0.2)
                    }

                    Rectangle {
                        width: Math.max(height, zoomTrack.zNorm * zoomTrack.width)
                        height: parent.height
                        radius: 3
                        color: Theme.accent
                    }

                    Rectangle {
                        id: zoomThumb

                        z: 1
                        width: 6
                        height: 20
                        radius: 3
                        anchors.verticalCenter: parent.verticalCenter
                        x: zoomTrack.zNorm * zoomTrack.width - 3
                        color: Theme.color2
                        scale: zoomDrag.active ? 1.25 : 1

                        DragHandler {
                            id: zoomDrag

                            target: null
                            xAxis.enabled: true
                            yAxis.enabled: false
                            onCentroidChanged: {
                                if (!active)
                                    return ;

                                var nx = Math.max(0, Math.min(zoomTrack.width, centroid.position.x + zoomThumb.x + 3));
                                var raw = zoomTrack.zMin + (nx / zoomTrack.width) * (zoomTrack.zMax - zoomTrack.zMin);
                                root.canvasViewScale = Math.round(raw * 1000) / 1000;
                            }
                        }

                        MouseArea {
                            anchors.fill: parent
                            acceptedButtons: Qt.NoButton
                            cursorShape: Qt.SizeHorCursor
                        }

                        Behavior on scale {
                            enabled: Theme.animationsEnabled
                            NumberAnimation { duration: 100 }
                        }
                    }

                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: (mouse) => {
                            var raw = zoomTrack.zMin + (mouse.x / zoomTrack.width) * (zoomTrack.zMax - zoomTrack.zMin);
                            root.canvasViewScale = Math.round(raw * 1000) / 1000;
                        }
                    }
                }

                Text {
                    text: (root.canvasViewScale * 100).toFixed(0) + "%"
                    color: Theme.text
                    font.pixelSize: 10
                    font.family: Theme.fontFamily
                }
            }

            // ── Lista de monitores ───────────────────────────────────────
            SectionLabel {
                label: I18n.t("config.displays.monitors", "MONITORES")
            }

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 6

                Repeater {
                    model: DisplaysState.monitors

                    delegate: Rectangle {
                        required property var modelData
                        readonly property bool isSelected: modelData.name === root.selectedName

                        Layout.fillWidth: true
                        implicitHeight: 50
                        radius: 10
                        color: isSelected ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.18) : itemMA.containsMouse ? Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.08) : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.04)
                        border.color: isSelected ? Theme.accent : "transparent"
                        border.width: isSelected ? 1 : 0

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 12
                            anchors.rightMargin: 12
                            spacing: 10

                            Image {
                                Layout.alignment: Qt.AlignVCenter
                                width: 20
                                height: 20
                                source: Theme.iconsPath + "monitor.svg"
                                sourceSize: Qt.size(20, 20)
                                layer.enabled: true

                                layer.effect: MultiEffect {
                                    colorization: 1
                                    colorizationColor: modelData.disabled ? Theme.muted : (modelData.focused ? Theme.success : Theme.text)
                                }

                            }

                            ColumnLayout {
                                Layout.fillWidth: true
                                spacing: 1

                                Text {
                                    text: modelData.name + (modelData.focused ? "  •  " + I18n.t("config.displays.focused", "focused") : "")
                                    color: modelData.disabled ? Theme.muted : Theme.text
                                    font.pixelSize: 13
                                    font.bold: true
                                    font.family: Theme.fontFamily
                                    elide: Text.ElideRight
                                    Layout.fillWidth: true
                                }

                                Text {
                                    text: modelData.description || (modelData.make + " " + modelData.model)
                                    color: Theme.muted
                                    font.pixelSize: 10
                                    font.family: Theme.fontFamily
                                    elide: Text.ElideRight
                                    Layout.fillWidth: true
                                }

                            }

                            Text {
                                text: modelData.disabled ? "off" : (modelData.width + "×" + modelData.height + " @ " + modelData.refresh + "Hz")
                                color: Theme.muted
                                font.pixelSize: 10
                                font.family: Theme.fontFamily
                            }

                        }

                        MouseArea {
                            id: itemMA

                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.selectedName = modelData.name
                        }

                        Behavior on color {
                            enabled: Theme.animationsEnabled

                            ColorAnimation {
                                duration: 150
                            }

                        }

                    }

                }

            }

            // ── Form del monitor seleccionado ────────────────────────────
            SectionLabel {
                label: root._findSelected() ? (I18n.t("config.displays.settings", "AJUSTES") + " — " + root._findSelected().name) : I18n.t("config.displays.settings", "AJUSTES")
            }

            Loader {
                Layout.fillWidth: true
                active: root._findSelected() !== null
                sourceComponent: monitorForm
            }

            // ── Gamma ───────────────────────────────────────────────────
            SectionLabel {
                label: I18n.t("config.displays.gamma_section", "Brillo de Pantalla (Gamma)")
            }

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 8

                // Gamma Slider (Unconditional)
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 6

                    RowLayout {
                        Layout.fillWidth: true

                        Text {
                            text: I18n.t("config.displays.sunset_gamma", "Gamma")
                            color: Theme.muted
                            font.pixelSize: 10
                            font.family: Theme.fontFamily
                            Layout.fillWidth: true
                        }

                        Text {
                            text: DisplaysState.sunsetGamma + "%"
                            color: Theme.accent
                            font.pixelSize: 11
                            font.bold: true
                            font.family: Theme.fontFamily
                        }

                    }

                    Item {
                        id: gammaTrack

                        readonly property real gammaMin: 20
                        readonly property real gammaMax: 100
                        readonly property real gammaVal: DisplaysState.sunsetGamma
                        readonly property real gammaNorm: (gammaVal - gammaMin) / (gammaMax - gammaMin)

                        Layout.fillWidth: true
                        Layout.preferredHeight: 6
                        Layout.topMargin: 7
                        Layout.bottomMargin: 7
                        Layout.leftMargin: 8
                        Layout.rightMargin: 8

                        Rectangle {
                            anchors.fill: parent
                            radius: 3
                            color: Qt.hsva(Theme.muted.hsvHue, Theme.muted.hsvSaturation, Theme.muted.hsvValue, 0.16)
                        }

                        Rectangle {
                            width: Math.max(height, gammaTrack.gammaNorm * gammaTrack.width)
                            height: parent.height
                            radius: 3
                            color: Theme.accent
                        }

                        Rectangle {
                            id: gammaThumb

                            z: 1
                            width: 8
                            height: 18
                            radius: 4
                            anchors.verticalCenter: parent.verticalCenter
                            x: gammaTrack.gammaNorm * gammaTrack.width - 4
                            color: Theme.color2
                            scale: gammaDrag.active ? 1.3 : (hGamma.hovered ? 1.15 : 1)

                            HoverHandler {
                                id: hGamma
                            }

                            DragHandler {
                                id: gammaDrag

                                target: null
                                xAxis.enabled: true
                                yAxis.enabled: false
                                onCentroidChanged: {
                                    if (!active)
                                        return ;

                                    var nx = Math.max(0, Math.min(gammaTrack.width, centroid.position.x + gammaThumb.x + 4));
                                    var raw = gammaTrack.gammaMin + (nx / gammaTrack.width) * (gammaTrack.gammaMax - gammaTrack.gammaMin);
                                    DisplaysState.updateGammaLive(raw);
                                }
                                onActiveChanged: {
                                    if (!active) {
                                        var nx = Math.max(0, Math.min(gammaTrack.width, centroid.position.x + gammaThumb.x + 4));
                                        var raw = gammaTrack.gammaMin + (nx / gammaTrack.width) * (gammaTrack.gammaMax - gammaTrack.gammaMin);
                                        DisplaysState.persistGamma(raw);
                                    }
                                }
                            }

                            MouseArea {
                                anchors.fill: parent
                                acceptedButtons: Qt.NoButton
                                cursorShape: Qt.SizeHorCursor
                            }

                            Behavior on scale {
                                enabled: Theme.animationsEnabled

                                NumberAnimation {
                                    duration: 120
                                    easing.type: Easing.OutBack
                                }

                            }

                        }

                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: (mouse) => {
                                var raw = gammaTrack.gammaMin + (mouse.x / gammaTrack.width) * (gammaTrack.gammaMax - gammaTrack.gammaMin);
                                DisplaysState.persistGamma(raw);
                            }
                        }

                    }

                }

                // Temperature Slider (Calibration, Unconditional)
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 6

                    RowLayout {
                        Layout.fillWidth: true

                        Text {
                            text: I18n.t("config.displays.sunset_temp", "Temperatura de Color")
                            color: Theme.muted
                            font.pixelSize: 10
                            font.family: Theme.fontFamily
                            Layout.fillWidth: true
                        }

                        Text {
                            text: DisplaysState.sunsetTemp === 6600 ? I18n.t("config.displays.sunset_temp_identity", "Por defecto") : DisplaysState.sunsetTemp + " K"
                            color: Theme.accent
                            font.pixelSize: 11
                            font.bold: true
                            font.family: Theme.fontFamily
                        }

                    }

                    Item {
                        id: tempTrack

                        readonly property real tempMin: 1000
                        readonly property real tempMax: 10000
                        readonly property real tempVal: DisplaysState.sunsetTemp
                        readonly property real tempNorm: (tempVal - tempMin) / (tempMax - tempMin)
                        readonly property real defaultVal: 6600
                        readonly property real defaultNorm: (defaultVal - tempMin) / (tempMax - tempMin)

                        Layout.fillWidth: true
                        Layout.preferredHeight: 6
                        Layout.topMargin: 7
                        Layout.bottomMargin: 7
                        Layout.leftMargin: 8
                        Layout.rightMargin: 8

                        Rectangle {
                            anchors.fill: parent
                            radius: 3
                            color: Qt.hsva(Theme.muted.hsvHue, Theme.muted.hsvSaturation, Theme.muted.hsvValue, 0.16)
                        }

                        Rectangle {
                            id: tempDefaultTick

                            z: 0
                            width: 2
                            height: 12
                            radius: 1
                            color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.4)
                            anchors.verticalCenter: parent.verticalCenter
                            x: Math.round(tempTrack.defaultNorm * tempTrack.width - width / 2)
                        }

                        Rectangle {
                            width: Math.max(height, tempTrack.tempNorm * tempTrack.width)
                            height: parent.height
                            radius: 3
                            color: Theme.accent
                        }

                        Rectangle {
                            id: tempThumb

                            z: 1
                            width: 8
                            height: 18
                            radius: 4
                            anchors.verticalCenter: parent.verticalCenter
                            x: tempTrack.tempNorm * tempTrack.width - 4
                            color: Theme.color2
                            scale: tempDrag.active ? 1.3 : (hTemp.hovered ? 1.15 : 1)

                            HoverHandler {
                                id: hTemp
                            }

                            DragHandler {
                                id: tempDrag

                                target: null
                                xAxis.enabled: true
                                yAxis.enabled: false
                                onCentroidChanged: {
                                    if (!active)
                                        return ;

                                    var nx = Math.max(0, Math.min(tempTrack.width, centroid.position.x + tempThumb.x + 4));
                                    var raw = tempTrack.tempMin + (nx / tempTrack.width) * (tempTrack.tempMax - tempTrack.tempMin);
                                    DisplaysState.updateTempLive(raw);
                                }
                                onActiveChanged: {
                                    if (!active) {
                                        var nx = Math.max(0, Math.min(tempTrack.width, centroid.position.x + tempThumb.x + 4));
                                        var raw = tempTrack.tempMin + (nx / tempTrack.width) * (tempTrack.tempMax - tempTrack.tempMin);
                                        DisplaysState.persistTemp(raw);
                                    }
                                }
                            }

                            MouseArea {
                                anchors.fill: parent
                                acceptedButtons: Qt.NoButton
                                cursorShape: Qt.SizeHorCursor
                            }

                            Behavior on scale {
                                enabled: Theme.animationsEnabled

                                NumberAnimation {
                                    duration: 120
                                    easing.type: Easing.OutBack
                                }

                            }

                        }

                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: (mouse) => {
                                var raw = tempTrack.tempMin + (mouse.x / tempTrack.width) * (tempTrack.tempMax - tempTrack.tempMin);
                                DisplaysState.persistTemp(raw);
                            }
                        }

                    }

                }

            }

            // ── Hyprsunset ───────────────────────────────────────────────
            SectionLabel {
                label: I18n.t("config.displays.blue_light", "Filtro de Luz Azul (Hyprsunset)")
            }

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 8

                // Enabled Toggle
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 10

                    Text {
                        text: I18n.t("config.displays.sunset_enable", "Filtro de Luz Azul activo")
                        color: Theme.text
                        font.pixelSize: 13
                        font.family: Theme.fontFamily
                        Layout.fillWidth: true
                    }

                    Rectangle {
                        width: 38
                        height: 20
                        radius: 10
                        color: DisplaysState.sunsetEnabled ? Qt.hsva(Theme.success.hsvHue, Theme.success.hsvSaturation, Theme.success.hsvValue, 0.75) : Qt.hsva(Theme.muted.hsvHue, Theme.muted.hsvSaturation, Theme.muted.hsvValue, 0.4)

                        Rectangle {
                            width: 14
                            height: 14
                            radius: 7
                            color: Theme.text
                            anchors.verticalCenter: parent.verticalCenter
                            x: DisplaysState.sunsetEnabled ? parent.width - width - 3 : 3

                            Behavior on x {
                                enabled: Theme.animationsEnabled

                                NumberAnimation {
                                    duration: 200
                                    easing.type: Easing.OutCubic
                                }

                            }

                        }

                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: DisplaysState.sunsetEnabled = !DisplaysState.sunsetEnabled
                        }

                        Behavior on color {
                            enabled: Theme.animationsEnabled

                            ColorAnimation {
                                duration: 200
                            }

                        }

                    }

                }

                // Mode Selector (Manual vs Scheduled)
                RowLayout {
                    Layout.fillWidth: true
                    visible: DisplaysState.sunsetEnabled
                    spacing: 8

                    Text {
                        text: I18n.t("config.displays.sunset_mode", "Modo de funcionamiento")
                        color: Theme.muted
                        font.pixelSize: 10
                        font.family: Theme.fontFamily
                        Layout.fillWidth: true
                    }

                    Rectangle {
                        id: modeSegmentContainer

                        property var segmentRefs: []
                        readonly property int activeIndex: DisplaysState.sunsetScheduled ? 1 : 0
                        property bool isLoaded: false

                        implicitWidth: 240
                        implicitHeight: 28
                        radius: 8
                        color: Qt.hsva(Theme.surface.hsvHue, Theme.surface.hsvSaturation, Theme.surface.hsvValue + 0.04, 0.35)
                        border.color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.08)
                        border.width: 1
                        clip: true

                        Component.onCompleted: {
                            Qt.callLater(function() {
                                modeSegmentContainer.isLoaded = true;
                            });
                        }

                        // Cápsula activa flotante con SpringAnimation
                        Rectangle {
                            id: modeActiveIndicator

                            readonly property var activeRef: modeSegmentContainer.segmentRefs[modeSegmentContainer.activeIndex] ?? null
                            property real idealX: activeRef ? activeRef.x + modeEnumRow.x : 2
                            property real idealWidth: activeRef ? activeRef.width : 0
                            readonly property real leftBound: 2
                            readonly property real rightBound: Math.max(leftBound, parent ? parent.width - 2 : 2)
                            readonly property real visualLeft: Math.max(leftBound, idealX)
                            readonly property real visualRight: Math.min(rightBound, idealX + idealWidth)

                            height: parent.height - 4
                            radius: 6
                            anchors.verticalCenter: parent.verticalCenter
                            color: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.14)
                            border.color: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.25)
                            border.width: 1
                            x: visualLeft
                            width: Math.max(0, visualRight - visualLeft)

                            Behavior on idealX {
                                enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive && modeSegmentContainer.isLoaded

                                SpringAnimation {
                                    spring: 4.5
                                    damping: 0.35
                                    mass: 0.65
                                    epsilon: 0.25
                                }

                            }

                            Behavior on idealWidth {
                                enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive && modeSegmentContainer.isLoaded

                                SpringAnimation {
                                    spring: 4.5
                                    damping: 0.35
                                    mass: 0.65
                                    epsilon: 0.25
                                }

                            }

                        }

                        RowLayout {
                            id: modeEnumRow

                            z: 1
                            anchors.fill: parent
                            anchors.margins: 2
                            spacing: 0

                            // Manual Button
                            Rectangle {
                                id: manualSegBtn

                                Layout.fillWidth: true
                                Layout.fillHeight: true
                                color: "transparent"
                                Component.onCompleted: {
                                    var refs = modeSegmentContainer.segmentRefs.slice();
                                    refs[0] = manualSegBtn;
                                    modeSegmentContainer.segmentRefs = refs;
                                }

                                Text {
                                    anchors.centerIn: parent
                                    text: I18n.t("config.displays.sunset_mode_manual", "Siempre Activo")
                                    color: !DisplaysState.sunsetScheduled ? Theme.accent : Theme.muted

                                    font {
                                        pixelSize: 11
                                        bold: !DisplaysState.sunsetScheduled
                                        family: Theme.fontFamily
                                    }

                                }

                                MouseArea {
                                    anchors.fill: parent
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        DisplaysState.sunsetScheduled = false;
                                    }
                                }

                            }

                            // Scheduled Button
                            Rectangle {
                                id: scheduledSegBtn

                                Layout.fillWidth: true
                                Layout.fillHeight: true
                                color: "transparent"
                                Component.onCompleted: {
                                    var refs = modeSegmentContainer.segmentRefs.slice();
                                    refs[1] = scheduledSegBtn;
                                    modeSegmentContainer.segmentRefs = refs;
                                }

                                Text {
                                    anchors.centerIn: parent
                                    text: I18n.t("config.displays.sunset_mode_scheduled", "Programado")
                                    color: DisplaysState.sunsetScheduled ? Theme.accent : Theme.muted

                                    font {
                                        pixelSize: 11
                                        bold: DisplaysState.sunsetScheduled
                                        family: Theme.fontFamily
                                    }

                                }

                                MouseArea {
                                    anchors.fill: parent
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        DisplaysState.sunsetScheduled = true;
                                    }
                                }

                            }

                        }

                    }

                }

                // Time configuration section
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 8
                    visible: DisplaysState.sunsetEnabled && DisplaysState.sunsetScheduled

                    Connections {
                        function onSunsetStartHourChanged() {
                            startHrInput.text = String(DisplaysState.sunsetStartHour);
                        }

                        function onSunsetStartMinChanged() {
                            startMinInput.text = String(DisplaysState.sunsetStartMin).length < 2 ? "0" + String(DisplaysState.sunsetStartMin) : String(DisplaysState.sunsetStartMin);
                        }

                        function onSunsetEndHourChanged() {
                            endHrInput.text = String(DisplaysState.sunsetEndHour);
                        }

                        function onSunsetEndMinChanged() {
                            endMinInput.text = String(DisplaysState.sunsetEndMin).length < 2 ? "0" + String(DisplaysState.sunsetEndMin) : String(DisplaysState.sunsetEndMin);
                        }

                        target: DisplaysState
                    }

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 12

                        // Hora de Inicio (Noche)
                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 4

                            Text {
                                text: I18n.t("config.displays.sunset_start", "Hora de Inicio (Noche)")
                                color: Theme.muted
                                font.pixelSize: 10
                                font.family: Theme.fontFamily
                            }

                            RowLayout {
                                spacing: 4

                                Rectangle {
                                    implicitWidth: 50
                                    implicitHeight: 30
                                    radius: 8
                                    color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.06)
                                    border.color: startHrInput.activeFocus ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.55) : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.1)
                                    border.width: 1

                                    TextField {
                                        MouseArea {
                                            anchors.fill: parent
                                            acceptedButtons: Qt.RightButton
                                            onClicked: (mouse) => {
                                                if (mouse.button === Qt.RightButton) {
                                                    sharedContextMenu.open(parent)
                                                }
                                            }
                                        }
                                        id: startHrInput

                                        anchors.fill: parent
                                        anchors.margins: 2
                                        horizontalAlignment: TextInput.AlignHCenter
                                        verticalAlignment: TextInput.AlignVCenter
                                        color: Theme.text
                                        font.pixelSize: 12
                                        font.family: Theme.fontFamily
                                        text: String(DisplaysState.sunsetStartHour)
                                        onEditingFinished: DisplaysState.sunsetStartHour = parseInt(text, 10) || 0
                                        selectByMouse: true
                                        CustomTextCursor {}

                                        background: Item {
                                        }

                                        validator: IntValidator {
                                            bottom: 0
                                            top: 23
                                        }

                                    }

                                }

                                Text {
                                    font.family: Theme.fontFamily
                                    text: ":"
                                    color: Theme.muted
                                    font.bold: true
                                }

                                Rectangle {
                                    implicitWidth: 50
                                    implicitHeight: 30
                                    radius: 8
                                    color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.06)
                                    border.color: startMinInput.activeFocus ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.55) : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.1)
                                    border.width: 1

                                    TextField {
                                        MouseArea {
                                            anchors.fill: parent
                                            acceptedButtons: Qt.RightButton
                                            onClicked: (mouse) => {
                                                if (mouse.button === Qt.RightButton) {
                                                    sharedContextMenu.open(parent)
                                                }
                                            }
                                        }
                                        id: startMinInput

                                        anchors.fill: parent
                                        anchors.margins: 2
                                        horizontalAlignment: TextInput.AlignHCenter
                                        verticalAlignment: TextInput.AlignVCenter
                                        color: Theme.text
                                        font.pixelSize: 12
                                        font.family: Theme.fontFamily
                                        text: String(DisplaysState.sunsetStartMin).length < 2 ? "0" + String(DisplaysState.sunsetStartMin) : String(DisplaysState.sunsetStartMin)
                                        onEditingFinished: DisplaysState.sunsetStartMin = parseInt(text, 10) || 0
                                        selectByMouse: true
                                        CustomTextCursor {}

                                        background: Item {
                                        }

                                        validator: IntValidator {
                                            bottom: 0
                                            top: 59
                                        }

                                    }

                                }

                            }

                        }

                        // Hora de Fin (Día)
                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 4

                            Text {
                                text: I18n.t("config.displays.sunset_end", "Hora de Fin (Día)")
                                color: Theme.muted
                                font.pixelSize: 10
                                font.family: Theme.fontFamily
                            }

                            RowLayout {
                                spacing: 4

                                Rectangle {
                                    implicitWidth: 50
                                    implicitHeight: 30
                                    radius: 8
                                    color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.06)
                                    border.color: endHrInput.activeFocus ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.55) : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.1)
                                    border.width: 1

                                    TextField {
                                        MouseArea {
                                            anchors.fill: parent
                                            acceptedButtons: Qt.RightButton
                                            onClicked: (mouse) => {
                                                if (mouse.button === Qt.RightButton) {
                                                    sharedContextMenu.open(parent)
                                                }
                                            }
                                        }
                                        id: endHrInput

                                        anchors.fill: parent
                                        anchors.margins: 2
                                        horizontalAlignment: TextInput.AlignHCenter
                                        verticalAlignment: TextInput.AlignVCenter
                                        color: Theme.text
                                        font.pixelSize: 12
                                        font.family: Theme.fontFamily
                                        text: String(DisplaysState.sunsetEndHour)
                                        onEditingFinished: DisplaysState.sunsetEndHour = parseInt(text, 10) || 0
                                        selectByMouse: true
                                        CustomTextCursor {}

                                        background: Item {
                                        }

                                        validator: IntValidator {
                                            bottom: 0
                                            top: 23
                                        }

                                    }

                                }

                                Text {
                                    font.family: Theme.fontFamily
                                    text: ":"
                                    color: Theme.muted
                                    font.bold: true
                                }

                                Rectangle {
                                    implicitWidth: 50
                                    implicitHeight: 30
                                    radius: 8
                                    color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.06)
                                    border.color: endMinInput.activeFocus ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.55) : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.1)
                                    border.width: 1

                                    TextField {
                                        MouseArea {
                                            anchors.fill: parent
                                            acceptedButtons: Qt.RightButton
                                            onClicked: (mouse) => {
                                                if (mouse.button === Qt.RightButton) {
                                                    sharedContextMenu.open(parent)
                                                }
                                            }
                                        }
                                        id: endMinInput

                                        anchors.fill: parent
                                        anchors.margins: 2
                                        horizontalAlignment: TextInput.AlignHCenter
                                        verticalAlignment: TextInput.AlignVCenter
                                        color: Theme.text
                                        font.pixelSize: 12
                                        font.family: Theme.fontFamily
                                        text: String(DisplaysState.sunsetEndMin).length < 2 ? "0" + String(DisplaysState.sunsetEndMin) : String(DisplaysState.sunsetEndMin)
                                        onEditingFinished: DisplaysState.sunsetEndMin = parseInt(text, 10) || 0
                                        selectByMouse: true
                                        CustomTextCursor {}

                                        background: Item {
                                        }

                                        validator: IntValidator {
                                            bottom: 0
                                            top: 59
                                        }

                                    }

                                }

                            }

                        }

                    }

                }

                // Temperature Slider (Scheduled/Night)
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 6
                    visible: DisplaysState.sunsetEnabled && DisplaysState.sunsetScheduled

                    RowLayout {
                        Layout.fillWidth: true

                        Text {
                            text: I18n.t("config.displays.sunset_temp_night", "Temperatura de Color (Noche)")
                            color: Theme.muted
                            font.pixelSize: 10
                            font.family: Theme.fontFamily
                            Layout.fillWidth: true
                        }

                        Text {
                            text: DisplaysState.sunsetNightTemp + " K"
                            color: Theme.accent
                            font.pixelSize: 11
                            font.bold: true
                            font.family: Theme.fontFamily
                        }

                    }

                    Item {
                        id: tempNightTrack

                        readonly property real tempMin: 1000
                        readonly property real tempMax: 10000
                        readonly property real tempVal: DisplaysState.sunsetNightTemp
                        readonly property real tempNorm: (tempVal - tempMin) / (tempMax - tempMin)
                        readonly property real defaultVal: 3500
                        readonly property real defaultNorm: (defaultVal - tempMin) / (tempMax - tempMin)

                        Layout.fillWidth: true
                        Layout.preferredHeight: 6
                        Layout.topMargin: 7
                        Layout.bottomMargin: 7
                        Layout.leftMargin: 8
                        Layout.rightMargin: 8

                        Rectangle {
                            anchors.fill: parent
                            radius: 3
                            color: Qt.hsva(Theme.muted.hsvHue, Theme.muted.hsvSaturation, Theme.muted.hsvValue, 0.16)
                        }

                        Rectangle {
                            id: tempNightDefaultTick

                            z: 0
                            width: 2
                            height: 12
                            radius: 1
                            color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.4)
                            anchors.verticalCenter: parent.verticalCenter
                            x: Math.round(tempNightTrack.defaultNorm * tempNightTrack.width - width / 2)
                        }

                        Rectangle {
                            width: Math.max(height, tempNightTrack.tempNorm * tempNightTrack.width)
                            height: parent.height
                            radius: 3
                            color: Theme.accent
                        }

                        Rectangle {
                            id: tempNightThumb

                            z: 1
                            width: 8
                            height: 18
                            radius: 4
                            anchors.verticalCenter: parent.verticalCenter
                            x: tempNightTrack.tempNorm * tempNightTrack.width - 4
                            color: Theme.color2
                            scale: tempNightDrag.active ? 1.3 : (hTempNight.hovered ? 1.15 : 1)

                            HoverHandler {
                                id: hTempNight
                            }

                            DragHandler {
                                id: tempNightDrag

                                target: null
                                xAxis.enabled: true
                                yAxis.enabled: false
                                onCentroidChanged: {
                                    if (!active)
                                        return ;

                                    var nx = Math.max(0, Math.min(tempNightTrack.width, centroid.position.x + tempNightThumb.x + 4));
                                    var raw = tempNightTrack.tempMin + (nx / tempNightTrack.width) * (tempNightTrack.tempMax - tempNightTrack.tempMin);
                                    DisplaysState.updateNightTempLive(raw);
                                }
                                onActiveChanged: {
                                    if (!active) {
                                        var nx = Math.max(0, Math.min(tempNightTrack.width, centroid.position.x + tempNightThumb.x + 4));
                                        var raw = tempNightTrack.tempMin + (nx / tempNightTrack.width) * (tempNightTrack.tempMax - tempNightTrack.tempMin);
                                        DisplaysState.persistNightTemp(raw);
                                    }
                                }
                            }

                            MouseArea {
                                anchors.fill: parent
                                acceptedButtons: Qt.NoButton
                                cursorShape: Qt.SizeHorCursor
                            }

                            Behavior on scale {
                                enabled: Theme.animationsEnabled

                                NumberAnimation {
                                    duration: 120
                                    easing.type: Easing.OutBack
                                }

                            }

                        }

                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: (mouse) => {
                                var raw = tempNightTrack.tempMin + (mouse.x / tempNightTrack.width) * (tempNightTrack.tempMax - tempNightTrack.tempMin);
                                DisplaysState.persistNightTemp(raw);
                            }
                        }

                    }

                }

                // ── Slider de temperatura del filtro azul (modo Siempre Activo) ──
                // Visible solo cuando: filtro habilitado Y modo no-scheduled
                // Rango: 1000 K → sunsetTemp (calibración de arriba, tonos fríos excluidos)
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 6
                    visible: DisplaysState.sunsetEnabled && !DisplaysState.sunsetScheduled

                    // Separador sutil
                    Rectangle {
                        Layout.fillWidth: true
                        Layout.topMargin: 2
                        Layout.bottomMargin: 2
                        height: 1
                        color: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.15)
                    }

                    RowLayout {
                        Layout.fillWidth: true

                        Text {
                            text: I18n.t("config.displays.sunset_filter_temp", "Temperatura del Filtro Azul")
                            color: Theme.muted
                            font.pixelSize: 10
                            font.family: Theme.fontFamily
                            Layout.fillWidth: true
                        }

                        Text {
                            // Mostrar valor en K, con indicador de warmth relativo
                            text: DisplaysState.sunsetFilterTemp + " K"
                            color: Theme.accent
                            font.pixelSize: 11
                            font.bold: true
                            font.family: Theme.fontFamily
                        }

                    }

                    Item {
                        id: tempFilterTrack

                        // Máximo dinámico: siempre el valor exacto del slider de calibración
                        readonly property real tempMin: 1000
                        readonly property real tempMax: DisplaysState.sunsetTemp
                        readonly property real tempVal: Math.min(DisplaysState.sunsetFilterTemp, tempMax)
                        readonly property real tempNorm: (tempVal - tempMin) / Math.max(1, tempMax - tempMin)

                        Layout.fillWidth: true
                        Layout.preferredHeight: 6
                        Layout.topMargin: 7
                        Layout.bottomMargin: 7
                        Layout.leftMargin: 8
                        Layout.rightMargin: 8

                        // Auto-clamp cuando el máximo baja por el slider de calibración
                        Connections {
                            function onSunsetTempChanged() {
                                if (DisplaysState.sunsetFilterTemp > DisplaysState.sunsetTemp)
                                    DisplaysState.persistFilterTemp(DisplaysState.sunsetTemp);

                            }

                            target: DisplaysState
                        }

                        // Fondo del track
                        Rectangle {
                            anchors.fill: parent
                            radius: 3
                            color: Qt.hsva(Theme.muted.hsvHue, Theme.muted.hsvSaturation, Theme.muted.hsvValue, 0.16)
                        }

                        // Fill activo
                        Rectangle {
                            width: Math.max(height, tempFilterTrack.tempNorm * tempFilterTrack.width)
                            height: parent.height
                            radius: 3
                            color: Theme.accent
                        }

                        Rectangle {
                            id: tempFilterThumb

                            z: 1
                            width: 8
                            height: 18
                            radius: 4
                            anchors.verticalCenter: parent.verticalCenter
                            x: tempFilterTrack.tempNorm * tempFilterTrack.width - 4
                            color: Theme.color2
                            scale: tempFilterDrag.active ? 1.3 : (hTempFilter.hovered ? 1.15 : 1)

                            HoverHandler {
                                id: hTempFilter
                            }

                            DragHandler {
                                id: tempFilterDrag

                                target: null
                                xAxis.enabled: true
                                yAxis.enabled: false
                                onCentroidChanged: {
                                    if (!active)
                                        return ;

                                    var nx = Math.max(0, Math.min(tempFilterTrack.width, centroid.position.x + tempFilterThumb.x + 4));
                                    var raw = tempFilterTrack.tempMin + (nx / tempFilterTrack.width) * (tempFilterTrack.tempMax - tempFilterTrack.tempMin);
                                    DisplaysState.updateFilterTempLive(raw);
                                }
                                onActiveChanged: {
                                    if (!active) {
                                        var nx = Math.max(0, Math.min(tempFilterTrack.width, centroid.position.x + tempFilterThumb.x + 4));
                                        var raw = tempFilterTrack.tempMin + (nx / tempFilterTrack.width) * (tempFilterTrack.tempMax - tempFilterTrack.tempMin);
                                        DisplaysState.persistFilterTemp(raw);
                                    }
                                }
                            }

                            MouseArea {
                                anchors.fill: parent
                                acceptedButtons: Qt.NoButton
                                cursorShape: Qt.SizeHorCursor
                            }

                            Behavior on scale {
                                enabled: Theme.animationsEnabled

                                NumberAnimation {
                                    duration: 120
                                    easing.type: Easing.OutBack
                                }

                            }

                        }

                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: (mouse) => {
                                var raw = tempFilterTrack.tempMin + (mouse.x / tempFilterTrack.width) * (tempFilterTrack.tempMax - tempFilterTrack.tempMin);
                                DisplaysState.persistFilterTemp(raw);
                            }
                        }

                    }

                }

            }

            // ── Workspaces ───────────────────────────────────────────────
            RowLayout {
                Layout.fillWidth: true
                Layout.topMargin: 6
                spacing: 8

                Rectangle {
                    Layout.fillWidth: true
                    height: 1
                    color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.1)
                }

                Rectangle {
                    radius: 6
                    color: wsToggleMA.containsMouse ? Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.12) : "transparent"
                    implicitWidth: wsToggleRow.implicitWidth + 14
                    implicitHeight: 22

                    RowLayout {
                        id: wsToggleRow

                        anchors.centerIn: parent
                        spacing: 4

                        Text {
                            text: I18n.t("config.displays.workspaces", "WORKSPACES")
                            color: Theme.muted
                            font.pixelSize: 9
                            font.bold: true
                            font.capitalization: Font.AllUppercase
                            font.letterSpacing: 1.5
                            font.family: Theme.fontFamily
                        }

                        Image {
                            width: 12
                            height: 12
                            source: Theme.iconsPath + "chevron-down.svg"
                            sourceSize: Qt.size(12, 12)
                            rotation: root.workspacesExpanded ? 180 : 0
                            layer.enabled: true

                            Behavior on rotation {
                                enabled: Theme.animationsEnabled

                                NumberAnimation {
                                    duration: 280
                                    easing.type: Easing.OutCubic
                                }

                            }

                            layer.effect: MultiEffect {
                                colorization: 1
                                colorizationColor: Theme.muted
                            }

                        }

                    }

                    MouseArea {
                        id: wsToggleMA

                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.workspacesExpanded = !root.workspacesExpanded
                    }

                    Behavior on color {
                        enabled: Theme.animationsEnabled

                        ColorAnimation {
                            duration: 120
                        }

                    }

                }

                Rectangle {
                    Layout.fillWidth: true
                    height: 1
                    color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.1)
                }

            }

            Item {
                id: wsWrapper

                Layout.fillWidth: true
                implicitHeight: root.workspacesExpanded ? wsContent.implicitHeight : 0
                clip: true

                ColumnLayout {
                    id: wsContent

                    width: parent.width
                    spacing: 4

                    Repeater {
                        model: DisplaysState.workspaceRules.length

                        delegate: ColumnLayout {
                            id: wsDelegate

                            required property int index
                            readonly property int wsIndex: index
                            property bool detailsOpen: false
                            readonly property var wsRule: {
                                var v = DisplaysState.workspacesVersion;
                                return DisplaysState.workspaceRules[index] ?? {
                                    "id": index + 1,
                                    "monitor": "",
                                    "isDefault": false,
                                    "persistent": false,
                                    "onCreatedEmpty": "",
                                    "defaultName": "",
                                    "borderOverride": 0,
                                    "borderSize": -1,
                                    "gapsIn": -1,
                                    "gapsOut": -1
                                };
                            }

                            Layout.fillWidth: true
                            spacing: 4

                            RowLayout {
                                id: wsRow

                                readonly property int wsIndex: wsDelegate.wsIndex
                                readonly property var wsRule: wsDelegate.wsRule

                                Layout.fillWidth: true
                                spacing: 8

                                Text {
                                    text: "WS " + wsRow.wsRule.id
                                    color: Theme.text
                                    font.pixelSize: 12
                                    font.bold: true
                                    font.family: Theme.fontFamily
                                    Layout.preferredWidth: 50
                                }

                                // Enum-style segmented bar para selección de monitor
                                Rectangle {
                                    id: wsEnumContainer

                                    readonly property var wsMonitorValues: {
                                        var vals = [];
                                        for (var i = 0; i < DisplaysState.monitorNames.length; i++) vals.push(DisplaysState.monitorNames[i])
                                        var curMon = wsRow.wsRule.monitor || "";
                                        if (curMon && vals.indexOf(curMon) < 0) vals.push(curMon);
                                        vals.push("");
                                        return vals;
                                    }
                                    readonly property var wsMonitorLabels: {
                                        var lbls = [];
                                        for (var i = 0; i < wsMonitorValues.length - 1; i++) {
                                            var v = wsMonitorValues[i];
                                            lbls.push(v === "FALLBACK" ? "Fallback" : v);
                                        }
                                        lbls.push(I18n.t("config.displays.none", "ninguno"));
                                        return lbls;
                                    }
                                    property var segmentRefs: []
                                    readonly property int activeIndex: {
                                        var v = DisplaysState.workspacesVersion;
                                        var mon = wsRow.wsRule.monitor || "";
                                        return wsMonitorValues.indexOf(mon);
                                    }
                                    property bool isLoaded: false

                                    Layout.fillWidth: true
                                    implicitHeight: 32
                                    radius: 10
                                    color: Qt.hsva(Theme.surface.hsvHue, Theme.surface.hsvSaturation, Theme.surface.hsvValue + 0.04, 0.35)
                                    border.color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.08)
                                    border.width: 1
                                    clip: true

                                    Component.onCompleted: {
                                        Qt.callLater(function() {
                                            wsEnumContainer.isLoaded = true;
                                        });
                                    }

                                    // Cápsula activa flotante con SpringAnimation
                                    Rectangle {
                                        id: wsActiveIndicator

                                        readonly property var activeRef: wsEnumContainer.segmentRefs[wsEnumContainer.activeIndex] ?? null
                                        property real idealX: activeRef ? activeRef.x + wsEnumRow.x : 2
                                        property real idealWidth: activeRef ? activeRef.width : 0
                                        readonly property real leftBound: 2
                                        readonly property real rightBound: Math.max(leftBound, parent ? parent.width - 2 : 2)
                                        readonly property real visualLeft: Math.max(leftBound, idealX)
                                        readonly property real visualRight: Math.min(rightBound, idealX + idealWidth)

                                        height: parent.height - 4
                                        radius: 8
                                        anchors.verticalCenter: parent.verticalCenter
                                        color: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.14)
                                        border.color: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.25)
                                        border.width: 1
                                        x: visualLeft
                                        width: Math.max(0, visualRight - visualLeft)

                                        Behavior on idealX {
                                            enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive && wsEnumContainer.isLoaded

                                            SpringAnimation {
                                                spring: 8.5
                                                damping: 0.90
                                                mass: 0.45
                                                epsilon: 0.35
                                            }

                                        }

                                        Behavior on idealWidth {
                                            enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive && wsEnumContainer.isLoaded

                                            SpringAnimation {
                                                spring: 8.5
                                                damping: 0.90
                                                mass: 0.45
                                                epsilon: 0.35
                                            }

                                        }

                                    }

                                    RowLayout {
                                        id: wsEnumRow

                                        z: 1
                                        anchors.fill: parent
                                        anchors.margins: 2
                                        spacing: 4

                                        Repeater {
                                            model: wsEnumContainer.wsMonitorValues

                                            delegate: Rectangle {
                                                id: wsSegBtn

                                                required property var modelData
                                                required property int index
                                                readonly property bool selected: {
                                                    var v = DisplaysState.workspacesVersion;
                                                    var currentMon = wsRow.wsRule.monitor || "";
                                                    return currentMon === modelData;
                                                }

                                                Layout.fillWidth: true
                                                Layout.fillHeight: true
                                                color: "transparent"
                                                Component.onCompleted: {
                                                    var refs = wsEnumContainer.segmentRefs.slice();
                                                    refs[index] = wsSegBtn;
                                                    wsEnumContainer.segmentRefs = refs;
                                                }

                                                Text {
                                                    anchors.centerIn: parent
                                                    text: wsEnumContainer.wsMonitorLabels[index] || modelData
                                                    color: wsSegBtn.selected ? Theme.accent : Theme.muted

                                                    font {
                                                        pixelSize: 10
                                                        bold: wsSegBtn.selected
                                                        family: Theme.fontFamily
                                                    }

                                                    Behavior on color {
                                                        enabled: Theme.animationsEnabled

                                                        ColorAnimation {
                                                            duration: 120
                                                        }

                                                    }

                                                }

                                                MouseArea {
                                                    anchors.fill: parent
                                                    cursorShape: Qt.PointingHandCursor
                                                    onClicked: {
                                                        DisplaysState.setWorkspaceRule(wsRow.wsIndex, "monitor", modelData);
                                                    }
                                                }

                                            }

                                        }

                                    }

                                }

                                // Default checkbox
                                RowLayout {
                                    spacing: 4

                                    Rectangle {
                                        width: 16
                                        height: 16
                                        radius: 4
                                        color: {
                                            var v = DisplaysState.workspacesVersion;
                                            return wsRow.wsRule.isDefault ? Theme.accent : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.1);
                                        }
                                        border.color: {
                                            var v = DisplaysState.workspacesVersion;
                                            return wsRow.wsRule.isDefault ? Theme.accent : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.3);
                                        }
                                        border.width: 1

                                        MouseArea {
                                            anchors.fill: parent
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: {
                                                DisplaysState.setWorkspaceRule(wsRow.wsIndex, "isDefault", !wsRow.wsRule.isDefault);
                                            }
                                        }

                                        Text {
                                            font.family: Theme.fontFamily
                                            visible: {
                                                var v = DisplaysState.workspacesVersion;
                                                return wsRow.wsRule.isDefault;
                                            }
                                            anchors.centerIn: parent
                                            text: "✓"
                                            color: Theme.surface
                                            font.pixelSize: 11
                                            font.bold: true
                                        }

                                    }

                                    Text {
                                        text: I18n.t("config.displays.default", "default")
                                        color: Theme.muted
                                        font.pixelSize: 10
                                        font.family: Theme.fontFamily
                                    }

                                }

                                // Botón Ajustes avanzados
                                Rectangle {
                                    implicitWidth: wsAdvTxt.implicitWidth + 16
                                    implicitHeight: 26
                                    radius: 6
                                    color: wsDelegate.detailsOpen ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.2) : (wsAdvHov.containsMouse ? Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.1) : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.05))
                                    border.color: wsDelegate.detailsOpen ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.4) : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.1)
                                    border.width: 1

                                    HoverHandler {
                                        id: wsAdvHov
                                    }

                                    Text {
                                        id: wsAdvTxt
                                        anchors.centerIn: parent
                                        text: (wsDelegate.detailsOpen ? "▲ " : "▼ ") + I18n.t("config.displays.ws_advanced", "Ajustes")
                                        color: wsDelegate.detailsOpen ? Theme.accent : Theme.muted
                                        font.pixelSize: 10
                                        font.bold: wsDelegate.detailsOpen
                                        font.family: Theme.fontFamily
                                    }

                                    MouseArea {
                                        anchors.fill: parent
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: wsDelegate.detailsOpen = !wsDelegate.detailsOpen
                                    }
                                }

                            }

                            // Sub-card expandible con ajustes avanzados
                            Item {
                                Layout.fillWidth: true
                                implicitHeight: wsDelegate.detailsOpen ? wsSubCard.implicitHeight : 0
                                clip: true

                                Behavior on implicitHeight {
                                    enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive

                                    NumberAnimation {
                                        duration: 180
                                        easing.type: Easing.OutCubic
                                    }
                                }

                                Rectangle {
                                    id: wsSubCard

                                    anchors.left: parent.left
                                    anchors.right: parent.right
                                    anchors.top: parent.top
                                    anchors.leftMargin: 20
                                    anchors.rightMargin: 4
                                    implicitHeight: wsSubCol.implicitHeight + 16
                                    radius: 8
                                    color: Qt.hsva(Theme.surface.hsvHue, Theme.surface.hsvSaturation, Theme.surface.hsvValue + 0.02, 0.7)
                                    border.color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.08)
                                    border.width: 1

                                    ColumnLayout {
                                        id: wsSubCol

                                        anchors.fill: parent
                                        anchors.margins: 10
                                        spacing: 8

                                        // Fila 1: Persistent + Nombre
                                        RowLayout {
                                            Layout.fillWidth: true
                                            spacing: 12

                                            // Persistent toggle
                                            RowLayout {
                                                spacing: 6

                                                Rectangle {
                                                    width: 32
                                                    height: 18
                                                    radius: 9
                                                    color: wsDelegate.wsRule.persistent ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.8) : Qt.hsva(Theme.muted.hsvHue, Theme.muted.hsvSaturation, Theme.muted.hsvValue, 0.35)

                                                    Rectangle {
                                                        width: 12
                                                        height: 12
                                                        radius: 6
                                                        color: Theme.text
                                                        anchors.verticalCenter: parent.verticalCenter
                                                        x: wsDelegate.wsRule.persistent ? parent.width - width - 3 : 3

                                                        Behavior on x {
                                                            enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                                                            NumberAnimation {
                                                                duration: 150
                                                                easing.type: Easing.OutCubic
                                                            }
                                                        }
                                                    }

                                                    MouseArea {
                                                        anchors.fill: parent
                                                        cursorShape: Qt.PointingHandCursor
                                                        onClicked: DisplaysState.setWorkspaceRule(wsDelegate.wsIndex, "persistent", !wsDelegate.wsRule.persistent)
                                                    }
                                                }

                                                Text {
                                                    text: I18n.t("config.displays.ws_persistent", "Persistente")
                                                    color: Theme.text
                                                    font.pixelSize: 11
                                                    font.family: Theme.fontFamily
                                                }
                                            }

                                            // Custom name text input
                                            RowLayout {
                                                Layout.fillWidth: true
                                                spacing: 6

                                                Text {
                                                    text: I18n.t("config.displays.ws_default_name", "Nombre") + ":"
                                                    color: Theme.muted
                                                    font.pixelSize: 11
                                                    font.family: Theme.fontFamily
                                                }

                                                Rectangle {
                                                    Layout.fillWidth: true
                                                    Layout.preferredHeight: 26
                                                    radius: 6
                                                    color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.06)
                                                    border.color: wsNameInput.activeFocus ? Theme.accent : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.1)
                                                    border.width: 1

                                                    TextInput {
                                                        id: wsNameInput
                                                        anchors.fill: parent
                                                        anchors.leftMargin: 8
                                                        anchors.rightMargin: 8
                                                        verticalAlignment: TextInput.AlignVCenter
                                                        font.pixelSize: 11
                                                        font.family: Theme.fontFamily
                                                        color: Theme.text
                                                        text: wsDelegate.wsRule.defaultName || ""
                                                        CustomTextCursor {}
                                                        onTextEdited: DisplaysState.setWorkspaceRule(wsDelegate.wsIndex, "defaultName", text)
                                                    }
                                                }
                                            }
                                        }

                                        // Fila 2: on-created-empty command
                                        RowLayout {
                                            Layout.fillWidth: true
                                            spacing: 6

                                            Text {
                                                text: I18n.t("config.displays.ws_on_created", "Comando al abrir") + ":"
                                                color: Theme.muted
                                                font.pixelSize: 11
                                                font.family: Theme.fontFamily
                                            }

                                            Rectangle {
                                                Layout.fillWidth: true
                                                Layout.preferredHeight: 26
                                                radius: 6
                                                color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.06)
                                                border.color: wsCmdInput.activeFocus ? Theme.accent : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.1)
                                                border.width: 1

                                                TextInput {
                                                    id: wsCmdInput
                                                    anchors.fill: parent
                                                    anchors.leftMargin: 8
                                                    anchors.rightMargin: 8
                                                    verticalAlignment: TextInput.AlignVCenter
                                                    font.pixelSize: 11
                                                    font.family: Theme.fontFamily
                                                    color: Theme.text
                                                    text: wsDelegate.wsRule.onCreatedEmpty || ""
                                                    CustomTextCursor {}
                                                    onTextEdited: DisplaysState.setWorkspaceRule(wsDelegate.wsIndex, "onCreatedEmpty", text)
                                                }
                                            }
                                        }

                                        // Fila 3: Border override & Gaps override
                                        RowLayout {
                                            Layout.fillWidth: true
                                            spacing: 12

                                            // Border override 3-state
                                            RowLayout {
                                                spacing: 6

                                                Text {
                                                    text: I18n.t("config.displays.ws_border_override", "Borde") + ":"
                                                    color: Theme.muted
                                                    font.pixelSize: 11
                                                    font.family: Theme.fontFamily
                                                }

                                                Rectangle {
                                                    id: wsBorderTriState
                                                    implicitWidth: 160
                                                    implicitHeight: 24
                                                    radius: 6
                                                    color: Qt.hsva(Theme.surface.hsvHue, Theme.surface.hsvSaturation, Theme.surface.hsvValue + 0.05, 0.35)
                                                    border.color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.08)
                                                    border.width: 1

                                                    RowLayout {
                                                        anchors.fill: parent
                                                        spacing: 2
                                                        anchors.margins: 2

                                                        Repeater {
                                                            model: [
                                                                { val: 0, lbl: I18n.t("config.displays.ws_border_global", "Global") },
                                                                { val: 1, lbl: I18n.t("config.displays.ws_border_on", "Borde") },
                                                                { val: 2, lbl: I18n.t("config.displays.ws_border_off", "Sin") }
                                                            ]

                                                            delegate: Rectangle {
                                                                required property var modelData
                                                                readonly property bool active: (wsDelegate.wsRule.borderOverride || 0) === modelData.val
                                                                Layout.fillWidth: true
                                                                Layout.fillHeight: true
                                                                radius: 4
                                                                color: active ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.22) : "transparent"

                                                                Text {
                                                                    anchors.centerIn: parent
                                                                    text: parent.modelData.lbl
                                                                    color: parent.active ? Theme.accent : Theme.muted
                                                                    font.pixelSize: 10
                                                                    font.bold: parent.active
                                                                    font.family: Theme.fontFamily
                                                                }

                                                                MouseArea {
                                                                    anchors.fill: parent
                                                                    cursorShape: Qt.PointingHandCursor
                                                                    onClicked: DisplaysState.setWorkspaceRule(wsDelegate.wsIndex, "borderOverride", parent.modelData.val)
                                                                }
                                                            }
                                                        }
                                                    }
                                                }
                                            }

                                            // Gaps in & out
                                            RowLayout {
                                                spacing: 4

                                                Text {
                                                    text: "Gaps (In/Out):"
                                                    color: Theme.muted
                                                    font.pixelSize: 11
                                                    font.family: Theme.fontFamily
                                                }

                                                Rectangle {
                                                    implicitWidth: 44
                                                    implicitHeight: 24
                                                    radius: 6
                                                    color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.06)
                                                    border.color: gapsInInput.activeFocus ? Theme.accent : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.1)
                                                    border.width: 1

                                                    TextInput {
                                                        id: gapsInInput
                                                        anchors.fill: parent
                                                        horizontalAlignment: TextInput.AlignHCenter
                                                        verticalAlignment: TextInput.AlignVCenter
                                                        font.pixelSize: 11
                                                        font.family: Theme.fontFamily
                                                        color: Theme.text
                                                        text: (wsDelegate.wsRule.gapsIn >= 0) ? String(wsDelegate.wsRule.gapsIn) : ""
                                                        CustomTextCursor {}
                                                        onTextEdited: {
                                                            var n = text.trim() === "" ? -1 : parseInt(text, 10);
                                                            DisplaysState.setWorkspaceRule(wsDelegate.wsIndex, "gapsIn", isNaN(n) ? -1 : n);
                                                        }
                                                    }
                                                }

                                                Rectangle {
                                                    implicitWidth: 44
                                                    implicitHeight: 24
                                                    radius: 6
                                                    color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.06)
                                                    border.color: gapsOutInput.activeFocus ? Theme.accent : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.1)
                                                    border.width: 1

                                                    TextInput {
                                                        id: gapsOutInput
                                                        anchors.fill: parent
                                                        horizontalAlignment: TextInput.AlignHCenter
                                                        verticalAlignment: TextInput.AlignVCenter
                                                        font.pixelSize: 11
                                                        font.family: Theme.fontFamily
                                                        color: Theme.text
                                                        text: (wsDelegate.wsRule.gapsOut >= 0) ? String(wsDelegate.wsRule.gapsOut) : ""
                                                        CustomTextCursor {}
                                                        onTextEdited: {
                                                            var n = text.trim() === "" ? -1 : parseInt(text, 10);
                                                            DisplaysState.setWorkspaceRule(wsDelegate.wsIndex, "gapsOut", isNaN(n) ? -1 : n);
                                                        }
                                                    }
                                                }
                                            }
                                        }
                                    }
                                }
                            }
                        }

                    }

                    RowLayout {
                        Layout.fillWidth: true
                        Layout.topMargin: 6
                        spacing: 8

                        Rectangle {
                            Layout.preferredHeight: 28
                            Layout.fillWidth: true
                            radius: 8
                            color: addWsMA.containsMouse ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.20) : Qt.hsva(Theme.surface.hsvHue, Theme.surface.hsvSaturation, Theme.surface.hsvValue + 0.04, 0.35)
                            border.color: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.3)
                            border.width: 1

                            Text {
                                anchors.centerIn: parent
                                text: "+ " + I18n.t("config.displays.add_workspace", "Agregar Workspace")
                                color: Theme.accent
                                font.pixelSize: 11
                                font.bold: true
                                font.family: Theme.fontFamily
                            }

                            MouseArea {
                                id: addWsMA
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: DisplaysState.addWorkspace(root.selectedName || "")
                            }
                        }

                        Rectangle {
                            Layout.preferredHeight: 28
                            Layout.preferredWidth: 140
                            radius: 8
                            visible: DisplaysState.workspaceRules.length > 1
                            color: removeWsMA.containsMouse ? Qt.hsva(Theme.danger.hsvHue, Theme.danger.hsvSaturation, Theme.danger.hsvValue, 0.20) : Qt.hsva(Theme.surface.hsvHue, Theme.surface.hsvSaturation, Theme.surface.hsvValue + 0.04, 0.35)
                            border.color: Qt.hsva(Theme.danger.hsvHue, Theme.danger.hsvSaturation, Theme.danger.hsvValue, 0.3)
                            border.width: 1

                            Text {
                                anchors.centerIn: parent
                                text: "- " + I18n.t("config.displays.remove_workspace", "Quitar último")
                                color: Theme.danger
                                font.pixelSize: 11
                                font.bold: true
                                font.family: Theme.fontFamily
                            }

                            MouseArea {
                                id: removeWsMA
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: DisplaysState.removeWorkspace()
                            }
                        }
                    }
                    // ColumnLayout wsContent

                }
                // Item wsWrapper

                Behavior on implicitHeight {
                    enabled: Theme.animationsEnabled

                    NumberAnimation {
                        duration: 220
                        easing.type: Easing.OutCubic
                    }

                }

            }

            // Espaciador inferior para no solapar con el dock flotante de Aplicar/Cancelar
            Item {
                Layout.fillWidth: true
                Layout.preferredHeight: 72
            }

        }



    }

    // ── Dock flotante de Aplicar y Cancelar (anclado a la esquina inferior derecha) ──
    Rectangle {
        id: floatingActionDock

        z: 100
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        anchors.rightMargin: 24
        anchors.bottomMargin: 20

        implicitWidth: dockRow.implicitWidth + 16
        implicitHeight: dockRow.implicitHeight + 12
        radius: 12

        // Fondo 100% opaco para tapar limpiamente el contenido que pase por debajo
        color: Qt.hsva(Theme.surface.hsvHue,
                       Math.min(1, Theme.surface.hsvSaturation),
                       Math.min(1, Theme.surface.hsvValue + 0.08),
                       1.0)
        border.width: 1
        border.color: DisplaysState.hasChanges
            ? Theme.accent
            : Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.18)

        // Sombra proyectada (drop shadow) limpia hacia abajo, SIN desenfocar el dock ni su texto
        layer.enabled: true
        layer.effect: MultiEffect {
            shadowEnabled: true
            shadowColor: "#90000000"
            shadowBlur: 0.6
            shadowVerticalOffset: 4
            shadowHorizontalOffset: 0
        }

        Behavior on border.color {
            enabled: Theme.animationsEnabled
            ColorAnimation { duration: 150 }
        }

        Behavior on implicitWidth {
            enabled: Theme.animationsEnabled
            NumberAnimation { duration: 180; easing.type: Easing.OutCubic }
        }

        MouseArea {
            anchors.fill: parent
            // Absorbe clics para evitar interactuar con el scroll subyacente
        }

        RowLayout {
            id: dockRow

            anchors.centerIn: parent
            spacing: 8

            // Botón Cancelar (solo si hay cambios pendientes)
            Rectangle {
                id: cancelBtn

                visible: DisplaysState.hasChanges
                implicitWidth: cancelRow.implicitWidth + 24
                implicitHeight: 34
                radius: 8
                color: cancelMA.pressed
                    ? Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.22)
                    : cancelHov.hovered
                        ? Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.15)
                        : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.08)
                border.width: 1
                border.color: Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.15)
                scale: cancelMA.pressed ? 0.94 : 1

                HoverHandler {
                    id: cancelHov
                }

                RowLayout {
                    id: cancelRow

                    anchors.centerIn: parent
                    spacing: 6

                    Image {
                        source: Theme.iconsPath + "x.svg"
                        sourceSize: Qt.size(13, 13)
                        Layout.preferredWidth: 13
                        Layout.preferredHeight: 13
                        layer.enabled: true
                        layer.effect: MultiEffect {
                            colorization: 1
                            colorizationColor: Theme.muted
                        }
                    }

                    Text {
                        id: cancelTxt

                        text: I18n.t("config.displays.cancel", "Cancelar")
                        color: Theme.text
                        font.pixelSize: 12
                        font.bold: true
                        font.family: Theme.fontFamily
                    }

                }

                MouseArea {
                    id: cancelMA

                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: DisplaysState.refresh()
                }

                Behavior on color {
                    enabled: Theme.animationsEnabled
                    ColorAnimation { duration: 80 }
                }

                Behavior on scale {
                    enabled: Theme.animationsEnabled
                    NumberAnimation { duration: 80; easing.type: Easing.OutCubic }
                }

            }

            // Botón Aplicar
            Rectangle {
                id: saveBtn

                implicitWidth: saveContentRow.implicitWidth + 26
                implicitHeight: 34
                radius: 8
                color: saveMA.pressed
                    ? (DisplaysState.hasChanges
                        ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Math.min(1, Theme.accent.hsvValue + 0.15), 1.0)
                        : Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.35))
                    : saveHov.hovered
                        ? (DisplaysState.hasChanges
                            ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Math.min(1, Theme.accent.hsvValue + 0.08), 1.0)
                            : Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.25))
                        : (DisplaysState.hasChanges
                            ? Theme.accent
                            : Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.18))
                border.width: 1
                border.color: DisplaysState.hasChanges
                    ? Theme.accent
                    : Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.4)
                scale: saveMA.pressed ? 0.94 : 1

                HoverHandler {
                    id: saveHov
                }

                RowLayout {
                    id: saveContentRow

                    anchors.centerIn: parent
                    spacing: 6

                    Text {
                        id: saveTxt

                        text: I18n.t("config.displays.apply", "Aplicar")
                        color: DisplaysState.hasChanges
                            ? (Theme.contrastRatio(Theme.accent, "#000000") > Theme.contrastRatio(Theme.accent, "#ffffff") ? "#000000" : "#ffffff")
                            : Theme.accent
                        font.pixelSize: 12
                        font.bold: true
                        font.family: Theme.fontFamily
                    }

                    Rectangle {
                        visible: DisplaysState.hasChanges
                        Layout.preferredWidth: 6
                        Layout.preferredHeight: 6
                        radius: 3
                        color: Theme.contrastRatio(Theme.accent, "#000000") > Theme.contrastRatio(Theme.accent, "#ffffff") ? "#000000" : "#ffffff"
                    }

                }

                MouseArea {
                    id: saveMA

                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.saveAndApply()
                }

                Behavior on color {
                    enabled: Theme.animationsEnabled
                    ColorAnimation { duration: 80 }
                }

                Behavior on scale {
                    enabled: Theme.animationsEnabled
                    NumberAnimation { duration: 80; easing.type: Easing.OutCubic }
                }

            }

        }

    }

    } // Item displaysContentContainer

    // ── Overlay de regeneración cuando faltan monitors.lua / workspaces.lua ──
    Item {
        id: missingLuaOverlay

        anchors.fill: parent
        z: 200
        visible: DisplaysState.luaFilesMissing

        MouseArea {
            anchors.fill: parent
            acceptedButtons: Qt.AllButtons
            hoverEnabled: true
            onWheel: (wheel) => {
                wheel.accepted = true;
            }
        }

        Rectangle {
            id: genLuaBtn

            anchors.centerIn: parent
            width: Math.min(360, parent.width - 48)
            implicitHeight: Math.max(50, genBtnText.implicitHeight + 24)
            radius: 10
            color: genLuaMa.pressed
                ? Qt.hsva(Theme.warning.hsvHue, Theme.warning.hsvSaturation, Math.min(1, Theme.warning.hsvValue + 0.15), 0.60)
                : genLuaHov.hovered
                    ? Qt.hsva(Theme.warning.hsvHue, Theme.warning.hsvSaturation, Theme.warning.hsvValue, 0.42)
                    : Qt.hsva(Theme.warning.hsvHue, Theme.warning.hsvSaturation, Theme.warning.hsvValue, 0.28)
            border.width: 1
            border.color: genLuaHov.hovered
                ? Qt.hsva(Theme.warning.hsvHue, Theme.warning.hsvSaturation, Theme.warning.hsvValue, 0.75)
                : Qt.hsva(Theme.warning.hsvHue, Theme.warning.hsvSaturation, Theme.warning.hsvValue, 0.50)
            scale: genLuaMa.pressed ? 0.94 : 1.0

            HoverHandler {
                id: genLuaHov
            }

            Text {
                id: genBtnText

                anchors {
                    left: parent.left
                    right: parent.right
                    verticalCenter: parent.verticalCenter
                    leftMargin: 16
                    rightMargin: 16
                }
                text: I18n.t("config.displays.generate_lua_files", "Generar archivos monitors.lua y workspaces.lua")
                color: Theme.warning
                wrapMode: Text.WordWrap
                maximumLineCount: 2
                elide: Text.ElideRight
                horizontalAlignment: Text.AlignHCenter
                verticalAlignment: Text.AlignVCenter

                font {
                    family: Theme.fontFamily
                    pixelSize: Theme.fontSizeBody + 1
                    bold: true
                }
            }

            MouseArea {
                id: genLuaMa

                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                onClicked: DisplaysState.generateDefaultLuaFiles()
            }

            Behavior on color {
                enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                ColorAnimation { duration: 80 }
            }

            Behavior on border.color {
                enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                ColorAnimation { duration: 80 }
            }

            Behavior on scale {
                enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                NumberAnimation { duration: 80; easing.type: Easing.OutCubic }
            }
        }
    }

    Component {
        id: monitorForm

        ColumnLayout {
            readonly property var sel: {
                DisplaysState.monitorsVersion;
                var found = root._findSelected();
                return found ? Object.assign({
                }, found) : null;
            }

            // Helper local
            function _set(key, value) {
                if (sel)
                    DisplaysState.setField(sel.name, key, value);

            }

            spacing: 8

            // ── Habilitado ────────────────────────────────────────────
            RowLayout {
                Layout.fillWidth: true
                spacing: 10

                Text {
                    text: I18n.t("config.displays.enabled", "Habilitada")
                    color: Theme.text
                    font.pixelSize: 13
                    font.family: Theme.fontFamily
                    Layout.fillWidth: true
                }

                Rectangle {
                    width: 38
                    height: 20
                    radius: 10
                    color: sel && !sel.disabled ? Qt.hsva(Theme.success.hsvHue, Theme.success.hsvSaturation, Theme.success.hsvValue, 0.75) : Qt.hsva(Theme.muted.hsvHue, Theme.muted.hsvSaturation, Theme.muted.hsvValue, 0.4)

                    Rectangle {
                        width: 14
                        height: 14
                        radius: 7
                        color: Theme.text
                        anchors.verticalCenter: parent.verticalCenter
                        x: (sel && !sel.disabled) ? parent.width - width - 3 : 3

                        Behavior on x {
                            enabled: Theme.animationsEnabled

                            NumberAnimation {
                                duration: 200
                                easing.type: Easing.OutCubic
                            }

                        }

                    }

                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            if (sel)
                                _set("disabled", !sel.disabled);

                        }
                    }

                    Behavior on color {
                        enabled: Theme.animationsEnabled

                        ColorAnimation {
                            duration: 200
                        }

                    }

                }

            }

            // ── Identificar por descripción (EDID) ────────────────────
            RowLayout {
                Layout.fillWidth: true
                spacing: 10
                visible: sel && !sel.disabled && !!sel.description

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 1

                    Text {
                        text: I18n.t("config.displays.identify_by_desc", "Identificar por descripción (EDID)")
                        color: Theme.text
                        font.pixelSize: 12
                        font.family: Theme.fontFamily
                    }

                    Text {
                        text: sel ? sel.description : ""
                        color: Theme.muted
                        font.pixelSize: 10
                        font.family: Theme.fontFamily
                        elide: Text.ElideRight
                        Layout.fillWidth: true
                    }
                }

                Rectangle {
                    width: 38
                    height: 20
                    radius: 10
                    color: sel && sel.identifyByDescription ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.75) : Qt.hsva(Theme.muted.hsvHue, Theme.muted.hsvSaturation, Theme.muted.hsvValue, 0.4)

                    Rectangle {
                        width: 14
                        height: 14
                        radius: 7
                        color: Theme.text
                        anchors.verticalCenter: parent.verticalCenter
                        x: (sel && sel.identifyByDescription) ? parent.width - width - 3 : 3

                        Behavior on x {
                            enabled: Theme.animationsEnabled

                            NumberAnimation {
                                duration: 200
                                easing.type: Easing.OutCubic
                            }
                        }
                    }

                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            if (sel)
                                _set("identifyByDescription", !sel.identifyByDescription);
                        }
                    }

                    Behavior on color {
                        enabled: Theme.animationsEnabled

                        ColorAnimation {
                            duration: 200
                        }
                    }
                }
            }

            // ── Modo (resolución@refresh) — estilo combobox SchemaForm ─────
            ColumnLayout {
                id: modeSec

                property bool dropOpen: false

                Layout.fillWidth: true
                spacing: 4
                visible: sel && !sel.disabled

                Text {
                    text: I18n.t("config.displays.mode", "Modo")
                    color: Theme.muted

                    font {
                        pixelSize: 11
                        family: Theme.fontFamily
                        capitalization: Font.AllUppercase
                        letterSpacing: 0.8
                    }

                }

                // Trigger — muestra el modo activo, abre la lista al hacer click
                Rectangle {
                    id: modeTriggerBtn

                    Layout.fillWidth: true
                    implicitHeight: 38
                    radius: 8
                    color: modeTriggerHov.hovered ? Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.08) : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.04)
                    border.color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.1)
                    border.width: 1

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 12
                        anchors.rightMargin: 12

                        Text {
                            Layout.fillWidth: true
                            text: sel ? (sel.width + "×" + sel.height + " @ " + sel.refresh.toFixed(2) + " Hz") : "—"
                            color: Theme.text
                            elide: Text.ElideRight

                            font {
                                family: Theme.fontFamily
                                pixelSize: 13
                            }

                        }

                        Image {
                            width: 14
                            height: 14
                            sourceSize: Qt.size(14, 14)
                            source: Theme.iconsPath + "chevron-down.svg"
                            rotation: modeSec.dropOpen ? 180 : 0
                            layer.enabled: true

                            Behavior on rotation {
                                enabled: Theme.animationsEnabled

                                NumberAnimation {
                                    duration: 150
                                    easing.type: Easing.InOutQuad
                                }

                            }

                            layer.effect: MultiEffect {
                                colorization: 1
                                colorizationColor: Theme.muted
                            }

                        }

                    }

                    HoverHandler {
                        id: modeTriggerHov
                    }

                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: modeSec.dropOpen = !modeSec.dropOpen
                    }

                    Behavior on color {
                        enabled: Theme.animationsEnabled

                        ColorAnimation {
                            duration: 100
                        }

                    }

                }

                // Panel desplegable estilo combobox
                Rectangle {
                    id: modeDropRect

                    Layout.fillWidth: true
                    clip: true
                    Layout.preferredHeight: (modeSec.dropOpen && !!sel && (sel.availableModes || []).length > 0) ? Math.min(180, modeListCol.implicitHeight) : 0
                    radius: 8
                    color: Qt.hsva(Theme.surface.hsvHue, Theme.surface.hsvSaturation, Math.min(1, Theme.surface.hsvValue + 0.05), 1)
                    border.color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.1)
                    border.width: modeSec.dropOpen ? 1 : 0
                    z: 10

                    Flickable {
                        anchors.fill: parent
                        clip: true
                        contentHeight: modeListCol.implicitHeight
                        boundsBehavior: Flickable.StopAtBounds
                        ScrollBar.vertical: CustomScrollBar { id: dropSb; thickness: 6; alwaysOn: true; thumbOpacity: 0.6 }

                        ColumnLayout {
                            id: modeListCol

                            x: 10
                            width: parent.width - 16 - dropSb.reservedSpace
                            spacing: 0

                            Repeater {
                                model: sel ? sel.availableModes : []

                                delegate: Item {
                                    required property var modelData
                                    readonly property bool active: sel && modelData.w === sel.width && modelData.h === sel.height && Math.abs(modelData.r - sel.refresh) < 0.05

                                    Layout.preferredHeight: 34
                                    Layout.fillWidth: true

                                    // GTK4 Adwaita-style hover: accent pill con margen horizontal y borde
                                    Rectangle {
                                        radius: 6
                                        color: modeItemMA.containsMouse ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.12) : "transparent"
                                        border.color: modeItemMA.containsMouse ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.4) : "transparent"
                                        border.width: 1

                                        anchors {
                                            fill: parent
                                            leftMargin: 4
                                            rightMargin: 4
                                            topMargin: 2
                                            bottomMargin: 2
                                        }

                                        Behavior on color {
                                            ColorAnimation {
                                                duration: 80
                                            }

                                        }

                                        Behavior on border.color {
                                            ColorAnimation {
                                                duration: 80
                                            }

                                        }

                                    }

                                    Text {
                                        anchors.fill: parent
                                        anchors.leftMargin: 16
                                        verticalAlignment: Text.AlignVCenter
                                        text: modelData.w + "×" + modelData.h + " @ " + modelData.r.toFixed(2) + " Hz"
                                        color: modeItemMA.containsMouse ? Theme.accent : Theme.text
                                        elide: Text.ElideRight

                                        font {
                                            family: Theme.fontFamily
                                            pixelSize: 13
                                        }

                                    }

                                    // Active indicator dot (estilo SchemaForm combobox)
                                    Rectangle {
                                        anchors.right: parent.right
                                        anchors.rightMargin: 16
                                        anchors.verticalCenter: parent.verticalCenter
                                        width: 8
                                        height: 8
                                        radius: 4
                                        color: Theme.accent
                                        visible: active
                                    }

                                    MouseArea {
                                        id: modeItemMA

                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: {
                                            _set("width", modelData.w);
                                            _set("height", modelData.h);
                                            _set("refresh", modelData.r);
                                            modeSec.dropOpen = false;
                                        }
                                    }

                                }

                            }

                        }



                    }

                    Behavior on Layout.preferredHeight {
                        enabled: Theme.animationsEnabled

                        NumberAnimation {
                            duration: 180
                            easing.type: Easing.OutCubic
                        }

                    }

                }

            }

            // ── Escala ─────────────────────────────────────────────────
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 6
                visible: sel && !sel.disabled

                RowLayout {
                    Layout.fillWidth: true

                    Text {
                        text: I18n.t("config.displays.scale", "Escala")
                        color: Theme.muted
                        font.pixelSize: 10
                        font.family: Theme.fontFamily
                        Layout.fillWidth: true
                    }

                    Text {
                        text: sel ? sel.scale.toFixed(2) : ""
                        color: Theme.accent
                        font.pixelSize: 11
                        font.bold: true
                        font.family: Theme.fontFamily
                    }

                }

                // Slider estilo kitchen-sink
                Item {
                    id: scaleTrack

                    readonly property real scaleMin: 0.5
                    readonly property real scaleMax: 3
                    readonly property real scaleVal: sel ? sel.scale : 1
                    readonly property real scaleNorm: (scaleVal - scaleMin) / (scaleMax - scaleMin)

                    Layout.fillWidth: true
                    Layout.preferredHeight: 6
                    Layout.topMargin: 7
                    Layout.bottomMargin: 7
                    Layout.leftMargin: 8
                    Layout.rightMargin: 8

                    Rectangle {
                        anchors.fill: parent
                        radius: 3
                        color: Qt.hsva(Theme.muted.hsvHue, Theme.muted.hsvSaturation, Theme.muted.hsvValue, 0.16)
                    }

                    Rectangle {
                        width: Math.max(height, scaleTrack.scaleNorm * scaleTrack.width)
                        height: parent.height
                        radius: 3
                        color: Theme.accent
                    }

                    Rectangle {
                        id: scaleThumb

                        z: 1
                        width: 8
                        height: 18
                        radius: 4
                        anchors.verticalCenter: parent.verticalCenter
                        x: scaleTrack.scaleNorm * scaleTrack.width - 4
                        color: Theme.color2
                        scale: scaleDrag.active ? 1.3 : (hScale.hovered ? 1.15 : 1)

                        HoverHandler {
                            id: hScale
                        }

                        DragHandler {
                            id: scaleDrag

                            target: null
                            xAxis.enabled: true
                            yAxis.enabled: false
                            onCentroidChanged: {
                                if (!active)
                                    return ;

                                var nx = Math.max(0, Math.min(scaleTrack.width, centroid.position.x + scaleThumb.x + 4));
                                var raw = scaleTrack.scaleMin + (nx / scaleTrack.width) * (scaleTrack.scaleMax - scaleTrack.scaleMin);
                                if (sel)
                                    _set("scale", Math.round(raw * 20) / 20);

                            }
                        }

                        MouseArea {
                            anchors.fill: parent
                            acceptedButtons: Qt.NoButton
                            cursorShape: Qt.SizeHorCursor
                        }

                        Behavior on scale {
                            enabled: Theme.animationsEnabled

                            NumberAnimation {
                                duration: 120
                                easing.type: Easing.OutBack
                            }

                        }

                    }

                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: (mouse) => {
                            var raw = scaleTrack.scaleMin + (mouse.x / scaleTrack.width) * (scaleTrack.scaleMax - scaleTrack.scaleMin);
                            if (sel)
                                _set("scale", Math.round(raw * 20) / 20);

                        }
                    }

                }

            }

            // ── Posición ───────────────────────────────────────────────
            RowLayout {
                Layout.fillWidth: true
                spacing: 6
                visible: sel && !sel.disabled

                Text {
                    text: I18n.t("config.displays.position", "Posición")
                    color: Theme.muted
                    font.pixelSize: 10
                    font.family: Theme.fontFamily
                    Layout.preferredWidth: 70
                }

                Text {
                    font.family: Theme.fontFamily
                    text: "X"
                    color: Theme.muted
                    font.pixelSize: 10
                }

                Rectangle {
                    Layout.preferredWidth: 80
                    Layout.preferredHeight: 30
                    radius: 8
                    color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.06)
                    border.color: xInput.activeFocus ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.55) : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.1)
                    border.width: 1

                    TextField {
                        id: xInput

                        MouseArea {
                            anchors.fill: parent
                            acceptedButtons: Qt.RightButton
                            onClicked: (mouse) => {
                                if (mouse.button === Qt.RightButton) {
                                    sharedContextMenu.open(parent)
                                }
                            }
                        }

                        anchors.fill: parent
                        anchors.margins: 2
                        horizontalAlignment: TextInput.AlignHCenter
                        verticalAlignment: TextInput.AlignVCenter
                        color: Theme.text
                        font.pixelSize: 12
                        font.family: Theme.fontFamily
                        text: (root._isDraggingMonitor && sel && sel.name === root.selectedName) ? String(root.liveDragX) : (sel ? String(sel.x) : "0")
                        onEditingFinished: {
                            if (sel)
                                _set("x", parseInt(text, 10) || 0);
                        }
                        selectByMouse: true
                        CustomTextCursor {}

                        background: Item {}

                        validator: IntValidator {
                            bottom: -10000
                            top: 10000
                        }
                    }

                    Behavior on border.color {
                        enabled: Theme.animationsEnabled

                        ColorAnimation {
                            duration: 120
                        }
                    }
                }

                Text {
                    font.family: Theme.fontFamily
                    text: "Y"
                    color: Theme.muted
                    font.pixelSize: 10
                }

                Rectangle {
                    Layout.preferredWidth: 80
                    Layout.preferredHeight: 30
                    radius: 8
                    color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.06)
                    border.color: yInput.activeFocus ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.55) : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.1)
                    border.width: 1

                    TextField {
                        id: yInput

                        MouseArea {
                            anchors.fill: parent
                            acceptedButtons: Qt.RightButton
                            onClicked: (mouse) => {
                                if (mouse.button === Qt.RightButton) {
                                    sharedContextMenu.open(parent)
                                }
                            }
                        }

                        anchors.fill: parent
                        anchors.margins: 2
                        horizontalAlignment: TextInput.AlignHCenter
                        verticalAlignment: TextInput.AlignVCenter
                        color: Theme.text
                        font.pixelSize: 12
                        font.family: Theme.fontFamily
                        text: (root._isDraggingMonitor && sel && sel.name === root.selectedName) ? String(root.liveDragY) : (sel ? String(sel.y) : "0")
                        onEditingFinished: {
                            if (sel)
                                _set("y", parseInt(text, 10) || 0);
                        }
                        selectByMouse: true
                        CustomTextCursor {}

                        background: Item {}

                        validator: IntValidator {
                            bottom: -10000
                            top: 10000
                        }
                    }

                    Behavior on border.color {
                        enabled: Theme.animationsEnabled

                        ColorAnimation {
                            duration: 120
                        }
                    }

                }

            }

            // ── Transform ──────────────────────────────────────────────
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 4
                visible: sel && !sel.disabled

                Text {
                    text: I18n.t("config.displays.transform", "Transformación")
                    color: Theme.muted
                    font.pixelSize: 10
                    font.family: Theme.fontFamily
                }

                Rectangle {
                    id: transformEnumContainer

                    readonly property var transformValues: ["normal", "90", "180", "270", "flipped", "flipped-90", "flipped-180", "flipped-270"]
                    readonly property var transformLabels: [I18n.t("config.displays.transform_normal", "Normal"), I18n.t("config.displays.transform_90", "90°"), I18n.t("config.displays.transform_180", "180°"), I18n.t("config.displays.transform_270", "270°"), I18n.t("config.displays.transform_flipped", "Volteado"), I18n.t("config.displays.transform_flipped_90", "Volteado 90°"), I18n.t("config.displays.transform_flipped_180", "Volteado 180°"), I18n.t("config.displays.transform_flipped_270", "Volteado 270°")]
                    property var segmentRefs: []
                    property int _animVersion: 0
                    readonly property int activeIndex: {
                        var v = _animVersion;
                        if (!sel)
                            return -1;

                        return transformValues.indexOf(sel.transform);
                    }
                    property bool isLoaded: false

                    Layout.fillWidth: true
                    implicitHeight: 32
                    radius: 10
                    color: Qt.hsva(Theme.surface.hsvHue, Theme.surface.hsvSaturation, Theme.surface.hsvValue + 0.04, 0.35)
                    border.color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.08)
                    border.width: 1
                    clip: true

                    Component.onCompleted: {
                        Qt.callLater(function() {
                            transformEnumContainer.isLoaded = true;
                        });
                    }

                    // Cápsula activa flotante con SpringAnimation elástica y efecto squash en bordes
                    Rectangle {
                        id: transformActiveIndicator

                        readonly property var activeRef: transformEnumContainer.segmentRefs[transformEnumContainer.activeIndex] ?? null
                        property real idealX: activeRef ? activeRef.x + transformEnumRow.x : 2
                        property real idealWidth: activeRef ? activeRef.width : 0
                        readonly property real leftBound: 2
                        readonly property real rightBound: Math.max(leftBound, parent ? parent.width - 2 : 2)
                        readonly property real visualLeft: Math.max(leftBound, idealX)
                        readonly property real visualRight: Math.min(rightBound, idealX + idealWidth)

                        height: parent.height - 4
                        radius: 8
                        anchors.verticalCenter: parent.verticalCenter
                        color: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.14)
                        border.color: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.25)
                        border.width: 1
                        x: visualLeft
                        width: Math.max(0, visualRight - visualLeft)

                        Behavior on idealX {
                            enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive && transformEnumContainer.isLoaded

                            SpringAnimation {
                                spring: 4.5
                                damping: 0.35
                                mass: 0.65
                                epsilon: 0.25
                            }

                        }

                        Behavior on idealWidth {
                            enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive && transformEnumContainer.isLoaded

                            SpringAnimation {
                                spring: 4.5
                                damping: 0.35
                                mass: 0.65
                                epsilon: 0.25
                            }

                        }

                    }

                    RowLayout {
                        id: transformEnumRow

                        z: 1
                        anchors.fill: parent
                        anchors.margins: 2
                        spacing: 4

                        Repeater {
                            model: transformEnumContainer.transformValues

                            delegate: Rectangle {
                                id: transformSegBtn

                                required property var modelData
                                required property int index
                                readonly property bool selected: sel && sel.transform === modelData

                                Layout.fillWidth: true
                                Layout.fillHeight: true
                                color: "transparent"
                                Component.onCompleted: {
                                    var refs = transformEnumContainer.segmentRefs.slice();
                                    refs[index] = transformSegBtn;
                                    transformEnumContainer.segmentRefs = refs;
                                }

                                Item {
                                    id: transformTextClip

                                    readonly property bool overflows: transformSegLbl.implicitWidth > width
                                    readonly property real gap: 24
                                    readonly property real stride: transformSegLbl.implicitWidth + gap
                                    property real offset: 0

                                    height: parent.height
                                    clip: true

                                    anchors {
                                        left: parent.left
                                        right: parent.right
                                        verticalCenter: parent.verticalCenter
                                        leftMargin: 6
                                        rightMargin: 6
                                    }

                                    Text {
                                        id: transformSegLbl

                                        x: transformTextClip.overflows ? transformTextClip.offset : (parent.width - implicitWidth) / 2
                                        anchors.verticalCenter: parent.verticalCenter
                                        text: transformEnumContainer.transformLabels[index] || modelData
                                        color: transformSegBtn.selected ? Theme.accent : Theme.muted
                                        onTextChanged: transformTextClip.offset = 0

                                        font {
                                            pixelSize: 11
                                            bold: transformSegBtn.selected
                                            family: Theme.fontFamily
                                        }

                                        Behavior on color {
                                            enabled: Theme.animationsEnabled

                                            ColorAnimation {
                                                duration: 120
                                            }

                                        }

                                    }

                                    // Duplicate text for marquee overflow scrolling
                                    Text {
                                        x: transformTextClip.offset + transformTextClip.stride
                                        anchors.verticalCenter: parent.verticalCenter
                                        visible: transformTextClip.overflows
                                        text: transformSegLbl.text
                                        color: transformSegLbl.color
                                        font: transformSegLbl.font
                                    }

                                    SequentialAnimation on offset {
                                        running: transformTextClip.overflows
                                        loops: GamemodeService.gamemodeActive ? 0 : Animation.Infinite

                                        PauseAnimation {
                                            duration: 1500
                                        }

                                        NumberAnimation {
                                            from: 0
                                            to: -transformTextClip.stride
                                            duration: transformTextClip.stride * 16
                                            easing.type: Easing.Linear
                                        }

                                    }

                                }

                                MouseArea {
                                    anchors.fill: parent
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        _set("transform", modelData);
                                        transformEnumContainer._animVersion++;
                                    }
                                }

                            }

                        }

                    }

                }

            }

            // ── Mirror ─────────────────────────────────────────────────
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 4
                visible: sel && !sel.disabled && DisplaysState.monitors.length > 1

                Text {
                    text: I18n.t("config.displays.mirror", "Espejo de")
                    color: Theme.muted
                    font.pixelSize: 10
                    font.family: Theme.fontFamily
                }

                Flow {
                    Layout.fillWidth: true
                    spacing: 6

                    // Pill "ninguno"
                    Rectangle {
                        id: mNoneBtn

                        readonly property bool active: sel && !sel.mirror

                        implicitWidth: mNoneTxt.implicitWidth + 20
                        implicitHeight: 30
                        radius: 8
                        color: mNoneMA.pressed ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Math.min(1, Theme.accent.hsvValue + 0.18), active ? 0.65 : 0.35) : mNoneHov.containsMouse ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, active ? 0.42 : 0.2) : Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, active ? 0.28 : 0.08)
                        scale: mNoneMA.pressed ? 0.94 : 1

                        HoverHandler {
                            id: mNoneHov
                        }

                        Text {
                            id: mNoneTxt

                            anchors.centerIn: parent
                            text: I18n.t("config.displays.none", "ninguno")
                            color: mNoneBtn.active ? Theme.accent : Theme.muted
                            font.pixelSize: 10
                            font.bold: mNoneBtn.active
                            font.family: Theme.fontFamily
                        }

                        MouseArea {
                            id: mNoneMA

                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: _set("mirror", "")
                        }

                        Behavior on color {
                            enabled: Theme.animationsEnabled

                            ColorAnimation {
                                duration: 80
                            }

                        }

                        Behavior on scale {
                            enabled: Theme.animationsEnabled

                            NumberAnimation {
                                duration: 80
                                easing.type: Easing.OutCubic
                            }

                        }

                    }

                    Repeater {
                        model: DisplaysState.monitors.filter((m) => {
                            return m.name !== (sel ? sel.name : "");
                        })

                        delegate: Rectangle {
                            id: mirrorMonBtn

                            required property var modelData
                            readonly property bool active: sel && sel.mirror === modelData.name

                            implicitWidth: mTxt.implicitWidth + 20
                            implicitHeight: 30
                            radius: 8
                            color: mirrorMonMA.pressed ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Math.min(1, Theme.accent.hsvValue + 0.18), active ? 0.65 : 0.35) : mirrorMonHov.containsMouse ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, active ? 0.42 : 0.2) : Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, active ? 0.28 : 0.08)
                            scale: mirrorMonMA.pressed ? 0.94 : 1

                            HoverHandler {
                                id: mirrorMonHov
                            }

                            Text {
                                id: mTxt

                                anchors.centerIn: parent
                                text: modelData.name
                                color: mirrorMonBtn.active ? Theme.accent : Theme.muted
                                font.pixelSize: 10
                                font.bold: mirrorMonBtn.active
                                font.family: Theme.fontFamily
                            }

                            MouseArea {
                                id: mirrorMonMA

                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: _set("mirror", modelData.name)
                            }

                            Behavior on color {
                                enabled: Theme.animationsEnabled

                                ColorAnimation {
                                    duration: 80
                                }

                            }

                            Behavior on scale {
                                enabled: Theme.animationsEnabled

                                NumberAnimation {
                                    duration: 80
                                    easing.type: Easing.OutCubic
                                }

                            }

                        }

                    }

                }

            }

            // ── Frecuencia Variable (VRR) ──────────────────────────────
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 4
                visible: sel && !sel.disabled

                Text {
                    text: I18n.t("config.displays.vrr_title", "VRR (Adaptive Sync)")
                    color: Theme.muted
                    font.pixelSize: 10
                    font.family: Theme.fontFamily
                }

                Rectangle {
                    id: vrrEnumContainer

                    readonly property var vrrValues: [0, 1, 2, 3]
                    readonly property var vrrLabels: [
                        I18n.t("config.displays.vrr_off", "Desactivado"),
                        I18n.t("config.displays.vrr_on", "Activado"),
                        I18n.t("config.displays.vrr_fullscreen", "Fullscreen"),
                        I18n.t("config.displays.vrr_gaming", "Gaming")
                    ]
                    property var segmentRefs: []
                    property int _animVersion: 0
                    readonly property int activeIndex: {
                        var v = _animVersion;
                        if (!sel)
                            return 0;
                        var cur = (typeof sel.vrrMode === "number") ? sel.vrrMode : (sel.vrr ? 1 : 0);
                        return vrrValues.indexOf(cur);
                    }
                    property bool isLoaded: false

                    Layout.fillWidth: true
                    implicitHeight: 32
                    radius: 10
                    color: Qt.hsva(Theme.surface.hsvHue, Theme.surface.hsvSaturation, Theme.surface.hsvValue + 0.04, 0.35)
                    border.color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.08)
                    border.width: 1
                    clip: true

                    Component.onCompleted: {
                        Qt.callLater(function() {
                            vrrEnumContainer.isLoaded = true;
                        });
                    }

                    Rectangle {
                        id: vrrActiveIndicator

                        readonly property var activeRef: vrrEnumContainer.segmentRefs[vrrEnumContainer.activeIndex] ?? null
                        property real idealX: activeRef ? activeRef.x + vrrEnumRow.x : 2
                        property real idealWidth: activeRef ? activeRef.width : 0
                        readonly property real leftBound: 2
                        readonly property real rightBound: Math.max(leftBound, parent ? parent.width - 2 : 2)
                        readonly property real visualLeft: Math.max(leftBound, idealX)
                        readonly property real visualRight: Math.min(rightBound, idealX + idealWidth)

                        height: parent.height - 4
                        radius: 8
                        anchors.verticalCenter: parent.verticalCenter
                        color: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.14)
                        border.color: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.25)
                        border.width: 1
                        x: visualLeft
                        width: Math.max(0, visualRight - visualLeft)

                        Behavior on idealX {
                            enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive && vrrEnumContainer.isLoaded

                            SpringAnimation {
                                spring: 8.5
                                damping: 0.90
                                mass: 0.45
                                epsilon: 0.35
                            }
                        }

                        Behavior on idealWidth {
                            enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive && vrrEnumContainer.isLoaded

                            SpringAnimation {
                                spring: 8.5
                                damping: 0.90
                                mass: 0.45
                                epsilon: 0.35
                            }
                        }
                    }

                    RowLayout {
                        id: vrrEnumRow

                        z: 1
                        anchors.fill: parent
                        anchors.margins: 2
                        spacing: 4

                        Repeater {
                            model: vrrEnumContainer.vrrValues

                            delegate: Rectangle {
                                id: vrrSegBtn

                                required property var modelData
                                required property int index
                                readonly property bool selected: {
                                    if (!sel) return false;
                                    var cur = (typeof sel.vrrMode === "number") ? sel.vrrMode : (sel.vrr ? 1 : 0);
                                    return cur === modelData;
                                }

                                Layout.fillWidth: true
                                Layout.fillHeight: true
                                color: "transparent"
                                Component.onCompleted: {
                                    var refs = vrrEnumContainer.segmentRefs.slice();
                                    refs[index] = vrrSegBtn;
                                    vrrEnumContainer.segmentRefs = refs;
                                }

                                Text {
                                    anchors.centerIn: parent
                                    text: vrrEnumContainer.vrrLabels[index] || String(modelData)
                                    color: vrrSegBtn.selected ? Theme.accent : Theme.muted
                                    font {
                                        pixelSize: 11
                                        bold: vrrSegBtn.selected
                                        family: Theme.fontFamily
                                    }

                                    Behavior on color {
                                        enabled: Theme.animationsEnabled
                                        ColorAnimation { duration: 120 }
                                    }
                                }

                                MouseArea {
                                    anchors.fill: parent
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        _set("vrrMode", modelData);
                                        vrrEnumContainer._animVersion++;
                                    }
                                }
                            }
                        }
                    }
                }
            }

            // ── Profundidad de Color y DPMS ────────────────────────────
            RowLayout {
                Layout.fillWidth: true
                spacing: 16
                visible: sel && !sel.disabled

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 4

                    Text {
                        text: I18n.t("config.displays.bitdepth_title", "Profundidad de Color")
                        color: Theme.muted
                        font.pixelSize: 10
                        font.family: Theme.fontFamily
                    }

                    Rectangle {
                        id: bitdepthEnumContainer

                        readonly property var bitdepthValues: ["auto", "8", "10"]
                        readonly property var bitdepthLabels: [
                            I18n.t("config.displays.bitdepth_auto", "Auto"),
                            I18n.t("config.displays.bitdepth_8", "8-bit"),
                            I18n.t("config.displays.bitdepth_10", "10-bit")
                        ]
                        property var segmentRefs: []
                        property int _animVersion: 0
                        readonly property int activeIndex: {
                            var v = _animVersion;
                            if (!sel) return 0;
                            var cur = String(sel.bitdepth || "auto");
                            if (cur === "true" || cur === "10") cur = "10";
                            else if (cur === "8") cur = "8";
                            else cur = "auto";
                            return bitdepthValues.indexOf(cur);
                        }
                        property bool isLoaded: false

                        Layout.fillWidth: true
                        implicitHeight: 32
                        radius: 10
                        color: Qt.hsva(Theme.surface.hsvHue, Theme.surface.hsvSaturation, Theme.surface.hsvValue + 0.04, 0.35)
                        border.color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.08)
                        border.width: 1
                        clip: true

                        Component.onCompleted: {
                            Qt.callLater(function() {
                                bitdepthEnumContainer.isLoaded = true;
                            });
                        }

                        Rectangle {
                            id: bitdepthActiveIndicator

                            readonly property var activeRef: bitdepthEnumContainer.segmentRefs[bitdepthEnumContainer.activeIndex] ?? null
                            property real idealX: activeRef ? activeRef.x + bitdepthEnumRow.x : 2
                            property real idealWidth: activeRef ? activeRef.width : 0
                            readonly property real leftBound: 2
                            readonly property real rightBound: Math.max(leftBound, parent ? parent.width - 2 : 2)
                            readonly property real visualLeft: Math.max(leftBound, idealX)
                            readonly property real visualRight: Math.min(rightBound, idealX + idealWidth)

                            height: parent.height - 4
                            radius: 8
                            anchors.verticalCenter: parent.verticalCenter
                            color: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.14)
                            border.color: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.25)
                            border.width: 1
                            x: visualLeft
                            width: Math.max(0, visualRight - visualLeft)

                            Behavior on idealX {
                                enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive && bitdepthEnumContainer.isLoaded

                                SpringAnimation {
                                    spring: 8.5
                                    damping: 0.90
                                    mass: 0.45
                                    epsilon: 0.35
                                }
                            }

                            Behavior on idealWidth {
                                enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive && bitdepthEnumContainer.isLoaded

                                SpringAnimation {
                                    spring: 8.5
                                    damping: 0.90
                                    mass: 0.45
                                    epsilon: 0.35
                                }
                            }
                        }

                        RowLayout {
                            id: bitdepthEnumRow

                            z: 1
                            anchors.fill: parent
                            anchors.margins: 2
                            spacing: 4

                            Repeater {
                                model: bitdepthEnumContainer.bitdepthValues

                                delegate: Rectangle {
                                    id: bitdepthSegBtn

                                    required property var modelData
                                    required property int index
                                    readonly property bool selected: {
                                        if (!sel) return false;
                                        var cur = String(sel.bitdepth || "auto");
                                        if (cur === "true" || cur === "10") cur = "10";
                                        else if (cur === "8") cur = "8";
                                        else cur = "auto";
                                        return cur === modelData;
                                    }

                                    Layout.fillWidth: true
                                    Layout.fillHeight: true
                                    color: "transparent"
                                    Component.onCompleted: {
                                        var refs = bitdepthEnumContainer.segmentRefs.slice();
                                        refs[index] = bitdepthSegBtn;
                                        bitdepthEnumContainer.segmentRefs = refs;
                                    }

                                    Text {
                                        anchors.centerIn: parent
                                        text: bitdepthEnumContainer.bitdepthLabels[index] || modelData
                                        color: bitdepthSegBtn.selected ? Theme.accent : Theme.muted
                                        font {
                                            pixelSize: 11
                                            bold: bitdepthSegBtn.selected
                                            family: Theme.fontFamily
                                        }

                                        Behavior on color {
                                            enabled: Theme.animationsEnabled
                                            ColorAnimation { duration: 120 }
                                        }
                                    }

                                    MouseArea {
                                        anchors.fill: parent
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: {
                                            _set("bitdepth", modelData);
                                            bitdepthEnumContainer._animVersion++;
                                        }
                                    }
                                }
                            }
                        }
                    }
                }

                TogglePill {
                    Layout.alignment: Qt.AlignBottom
                    label: "DPMS"
                    checked: sel ? sel.dpms : true
                    onToggled: _set("dpms", !checked)
                }
            }

            // ── Gestión de Color y HDR (Expander) ──────────────────────
            ColumnLayout {
                id: hdrExpanderSec

                property bool expanded: false
                Layout.fillWidth: true
                spacing: 8
                visible: sel && !sel.disabled

                Rectangle {
                    Layout.fillWidth: true
                    implicitHeight: 34
                    radius: 8
                    color: hdrExpMA.containsMouse ? Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.08) : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.04)
                    border.color: hdrExpanderSec.expanded ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.35) : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.1)
                    border.width: 1

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 12
                        anchors.rightMargin: 12

                        Text {
                            text: I18n.t("config.displays.color_hdr_section", "Gestión de Color y HDR")
                            color: hdrExpanderSec.expanded ? Theme.accent : Theme.text
                            font.pixelSize: 12
                            font.bold: true
                            font.family: Theme.fontFamily
                            Layout.fillWidth: true
                        }

                        Text {
                            text: (sel && sel.colorManagement) ? String(sel.colorManagement).toUpperCase() : "AUTO"
                            color: Theme.muted
                            font.pixelSize: 10
                            font.bold: true
                            font.family: Theme.fontFamily
                        }

                        Image {
                            width: 12
                            height: 12
                            sourceSize: Qt.size(12, 12)
                            source: Theme.iconsPath + "chevron-down.svg"
                            rotation: hdrExpanderSec.expanded ? 180 : 0
                            layer.enabled: true

                            Behavior on rotation {
                                enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                                NumberAnimation {
                                    duration: 150
                                    easing.type: Easing.InOutQuad
                                }
                            }

                            layer.effect: MultiEffect {
                                colorization: 1
                                colorizationColor: hdrExpanderSec.expanded ? Theme.accent : Theme.muted
                            }
                        }
                    }

                    MouseArea {
                        id: hdrExpMA
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: hdrExpanderSec.expanded = !hdrExpanderSec.expanded
                    }
                }

                Item {
                    Layout.fillWidth: true
                    implicitHeight: hdrExpanderSec.expanded ? hdrContentCol.implicitHeight : 0
                    clip: true

                    Behavior on implicitHeight {
                        enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                        NumberAnimation {
                            duration: 200
                            easing.type: Easing.OutCubic
                        }
                    }

                    ColumnLayout {
                        id: hdrContentCol

                        width: parent.width
                        spacing: 12

                        // Selector de espacio de color
                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 4

                            Text {
                                text: I18n.t("config.displays.cm_mode", "Espacio de Color")
                                color: Theme.muted
                                font.pixelSize: 10
                                font.family: Theme.fontFamily
                            }

                            Flow {
                                Layout.fillWidth: true
                                spacing: 6

                                Repeater {
                                    model: [
                                        { val: "", lbl: "Auto" },
                                        { val: "srgb", lbl: "sRGB" },
                                        { val: "adobe", lbl: "Adobe" },
                                        { val: "wide", lbl: "Wide" },
                                        { val: "edid", lbl: "EDID" },
                                        { val: "hdr", lbl: "HDR" },
                                        { val: "hdredid", lbl: "HDR (EDID)" }
                                    ]

                                    delegate: Rectangle {
                                        id: cmPillBtn
                                        required property var modelData
                                        readonly property bool active: (sel ? (sel.colorManagement || "") : "") === modelData.val

                                        implicitWidth: cmPillTxt.implicitWidth + 18
                                        implicitHeight: 28
                                        radius: 7
                                        color: cmPillMA.pressed ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Math.min(1, Theme.accent.hsvValue + 0.18), active ? 0.65 : 0.35) : cmPillHov.containsMouse ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, active ? 0.42 : 0.2) : Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, active ? 0.28 : 0.08)
                                        scale: cmPillMA.pressed ? 0.94 : 1

                                        HoverHandler { id: cmPillHov }

                                        Text {
                                            id: cmPillTxt
                                            anchors.centerIn: parent
                                            text: parent.modelData.lbl
                                            color: cmPillBtn.active ? Theme.accent : Theme.muted
                                            font.pixelSize: 10
                                            font.bold: cmPillBtn.active
                                            font.family: Theme.fontFamily
                                        }

                                        MouseArea {
                                            id: cmPillMA
                                            anchors.fill: parent
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: _set("colorManagement", parent.modelData.val)
                                        }

                                        Behavior on color {
                                            enabled: Theme.animationsEnabled
                                            ColorAnimation { duration: 80 }
                                        }

                                        Behavior on scale {
                                            enabled: Theme.animationsEnabled
                                            NumberAnimation { duration: 80; easing.type: Easing.OutCubic }
                                        }
                                    }
                                }
                            }
                        }

                        // SDR Brightness Slider
                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 4

                            RowLayout {
                                Layout.fillWidth: true

                                Text {
                                    text: I18n.t("config.displays.sdr_brightness", "Brillo SDR en HDR")
                                    color: Theme.muted
                                    font.pixelSize: 10
                                    font.family: Theme.fontFamily
                                    Layout.fillWidth: true
                                }

                                Text {
                                    text: sel ? (typeof sel.sdrBrightness === "number" ? sel.sdrBrightness.toFixed(2) : "1.00") : "1.00"
                                    color: Theme.accent
                                    font.pixelSize: 11
                                    font.bold: true
                                    font.family: Theme.fontFamily
                                }
                            }

                            Item {
                                id: sdrBTrack
                                readonly property real sdrBMin: 0.0
                                readonly property real sdrBMax: 2.0
                                readonly property real sdrBVal: sel ? (typeof sel.sdrBrightness === "number" ? sel.sdrBrightness : 1.0) : 1.0
                                readonly property real sdrBNorm: Math.max(0, Math.min(1, (sdrBVal - sdrBMin) / (sdrBMax - sdrBMin)))

                                Layout.fillWidth: true
                                Layout.preferredHeight: 6
                                Layout.topMargin: 4
                                Layout.bottomMargin: 4
                                Layout.leftMargin: 8
                                Layout.rightMargin: 8

                                Rectangle {
                                    anchors.fill: parent
                                    radius: 3
                                    color: Qt.hsva(Theme.muted.hsvHue, Theme.muted.hsvSaturation, Theme.muted.hsvValue, 0.16)
                                }

                                Rectangle {
                                    width: Math.max(height, sdrBTrack.sdrBNorm * sdrBTrack.width)
                                    height: parent.height
                                    radius: 3
                                    color: Theme.accent
                                }

                                Rectangle {
                                    id: sdrBThumb
                                    z: 1
                                    width: 8
                                    height: 18
                                    radius: 4
                                    anchors.verticalCenter: parent.verticalCenter
                                    x: sdrBTrack.sdrBNorm * sdrBTrack.width - 4
                                    color: Theme.color2
                                    scale: sdrBDrag.active ? 1.3 : (sdrBHov.hovered ? 1.15 : 1)

                                    HoverHandler { id: sdrBHov }

                                    DragHandler {
                                        id: sdrBDrag
                                        target: null
                                        xAxis.enabled: true
                                        yAxis.enabled: false
                                        onCentroidChanged: {
                                            if (!active) return;
                                            var nx = Math.max(0, Math.min(sdrBTrack.width, centroid.position.x + sdrBThumb.x + 4));
                                            var raw = sdrBTrack.sdrBMin + (nx / sdrBTrack.width) * (sdrBTrack.sdrBMax - sdrBTrack.sdrBMin);
                                            if (sel)
                                                _set("sdrBrightness", Math.round(raw * 20) / 20);
                                        }
                                    }

                                    MouseArea {
                                        anchors.fill: parent
                                        acceptedButtons: Qt.NoButton
                                        cursorShape: Qt.SizeHorCursor
                                    }

                                    Behavior on scale {
                                        enabled: Theme.animationsEnabled
                                        NumberAnimation { duration: 120; easing.type: Easing.OutBack }
                                    }
                                }

                                MouseArea {
                                    anchors.fill: parent
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: (mouse) => {
                                        var raw = sdrBTrack.sdrBMin + (mouse.x / sdrBTrack.width) * (sdrBTrack.sdrBMax - sdrBTrack.sdrBMin);
                                        if (sel)
                                            _set("sdrBrightness", Math.round(raw * 20) / 20);
                                    }
                                }
                            }
                        }

                        // SDR Saturation Slider
                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 4

                            RowLayout {
                                Layout.fillWidth: true

                                Text {
                                    text: I18n.t("config.displays.sdr_saturation", "Saturación SDR en HDR")
                                    color: Theme.muted
                                    font.pixelSize: 10
                                    font.family: Theme.fontFamily
                                    Layout.fillWidth: true
                                }

                                Text {
                                    text: sel ? (typeof sel.sdrSaturation === "number" ? sel.sdrSaturation.toFixed(2) : "1.00") : "1.00"
                                    color: Theme.accent
                                    font.pixelSize: 11
                                    font.bold: true
                                    font.family: Theme.fontFamily
                                }
                            }

                            Item {
                                id: sdrSTrack
                                readonly property real sdrSMin: 0.0
                                readonly property real sdrSMax: 2.0
                                readonly property real sdrSVal: sel ? (typeof sel.sdrSaturation === "number" ? sel.sdrSaturation : 1.0) : 1.0
                                readonly property real sdrSNorm: Math.max(0, Math.min(1, (sdrSVal - sdrSMin) / (sdrSMax - sdrSMin)))

                                Layout.fillWidth: true
                                Layout.preferredHeight: 6
                                Layout.topMargin: 4
                                Layout.bottomMargin: 4
                                Layout.leftMargin: 8
                                Layout.rightMargin: 8

                                Rectangle {
                                    anchors.fill: parent
                                    radius: 3
                                    color: Qt.hsva(Theme.muted.hsvHue, Theme.muted.hsvSaturation, Theme.muted.hsvValue, 0.16)
                                }

                                Rectangle {
                                    width: Math.max(height, sdrSTrack.sdrSNorm * sdrSTrack.width)
                                    height: parent.height
                                    radius: 3
                                    color: Theme.accent
                                }

                                Rectangle {
                                    id: sdrSThumb
                                    z: 1
                                    width: 8
                                    height: 18
                                    radius: 4
                                    anchors.verticalCenter: parent.verticalCenter
                                    x: sdrSTrack.sdrSNorm * sdrSTrack.width - 4
                                    color: Theme.color2
                                    scale: sdrSDrag.active ? 1.3 : (sdrSHov.hovered ? 1.15 : 1)

                                    HoverHandler { id: sdrSHov }

                                    DragHandler {
                                        id: sdrSDrag
                                        target: null
                                        xAxis.enabled: true
                                        yAxis.enabled: false
                                        onCentroidChanged: {
                                            if (!active) return;
                                            var nx = Math.max(0, Math.min(sdrSTrack.width, centroid.position.x + sdrSThumb.x + 4));
                                            var raw = sdrSTrack.sdrSMin + (nx / sdrSTrack.width) * (sdrSTrack.sdrSMax - sdrSTrack.sdrSMin);
                                            if (sel)
                                                _set("sdrSaturation", Math.round(raw * 20) / 20);
                                        }
                                    }

                                    MouseArea {
                                        anchors.fill: parent
                                        acceptedButtons: Qt.NoButton
                                        cursorShape: Qt.SizeHorCursor
                                    }

                                    Behavior on scale {
                                        enabled: Theme.animationsEnabled
                                        NumberAnimation { duration: 120; easing.type: Easing.OutBack }
                                    }
                                }

                                MouseArea {
                                    anchors.fill: parent
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: (mouse) => {
                                        var raw = sdrSTrack.sdrSMin + (mouse.x / sdrSTrack.width) * (sdrSTrack.sdrSMax - sdrSTrack.sdrSMin);
                                        if (sel)
                                            _set("sdrSaturation", Math.round(raw * 20) / 20);
                                    }
                                }
                            }
                        }

                        // Botón Safe Defaults
                        Rectangle {
                            Layout.alignment: Qt.AlignRight
                            implicitWidth: safeDefTxt.implicitWidth + 20
                            implicitHeight: 28
                            radius: 7
                            color: safeDefMA.pressed ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.3) : safeDefHov.containsMouse ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.18) : Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.08)
                            border.color: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.25)
                            border.width: 1

                            HoverHandler { id: safeDefHov }

                            Text {
                                id: safeDefTxt
                                anchors.centerIn: parent
                                text: I18n.t("config.displays.safe_defaults", "Valores seguros")
                                color: Theme.accent
                                font.pixelSize: 10
                                font.bold: true
                                font.family: Theme.fontFamily
                            }

                            MouseArea {
                                id: safeDefMA
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    if (sel) {
                                        _set("sdrBrightness", 0.5);
                                        _set("sdrSaturation", 1.0);
                                    }
                                }
                            }
                        }
                    }
                }
            }

        }

    }

    // ──────────────────────────────────────────────────────────────────────
    // Confirm Dialog — Capa Wayland Overlay Independiente (SudoAskDialog style)
    // ──────────────────────────────────────────────────────────────────────
    PanelWindow {
        id: confirmOverlayWindow

        visible: root.confirmVisible
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.keyboardFocus: root.confirmVisible ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
        WlrLayershell.namespace: "qs-confirm-displays"
        exclusionMode: ExclusionMode.Ignore
        color: "#60000000"

        anchors {
            top: true
            bottom: true
            left: true
            right: true
        }

        // Atajos de teclado para accesibilidad
        Item {
            anchors.fill: parent
            focus: root.confirmVisible
            Keys.onEscapePressed: root.confirmRevert()
            Keys.onReturnPressed: root.confirmKeep()
            Keys.onEnterPressed: root.confirmKeep()
            Keys.onSpacePressed: root.confirmKeep()
        }

        // Bloquea clicks subyacentes
        MouseArea {
            anchors.fill: parent
            acceptedButtons: Qt.AllButtons
            onClicked: {}
        }

        // Card Flotante Elevada (Estilo SudoAskDialog)
        Item {
            id: confirmCard

            width: Math.min(480, parent.width * 0.9)
            height: confirmCardCol.implicitHeight + 32
            x: (parent.width - width) / 2
            y: (parent.height - height) / 2

            MouseArea {
                anchors.fill: parent
                z: -1
            }

            Rectangle {
                anchors.fill: parent
                radius: 16
                color: Qt.hsva(Theme.surface.hsvHue, Math.min(1, Theme.surface.hsvSaturation), Math.min(1, Theme.surface.hsvValue + 0.05), GamemodeService.gamemodeActive ? 1.0 : 0.90)
                layer.enabled: true

                layer.effect: MultiEffect {
                    shadowEnabled: true
                    shadowColor: "#D0000000"
                    shadowBlur: 0.8
                    shadowVerticalOffset: 12
                    shadowHorizontalOffset: 0
                }

                // Rastreador de Mouse para el brillo de fondo dinámico (Mouse Tracker Glow)
                MouseArea {
                    id: globalMouseTracker
                    anchors.fill: parent
                    hoverEnabled: true
                    propagateComposedEvents: true
                    acceptedButtons: Qt.NoButton
                }

                // Círculo de glow suave que sigue al cursor
                Rectangle {
                    z: -1
                    width: 320; height: 320; radius: 160
                    x: globalMouseTracker.mouseX - 160
                    y: globalMouseTracker.mouseY - 160
                    color: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.04)
                    opacity: globalMouseTracker.containsMouse ? 1 : 0
                    Behavior on opacity {
                        enabled: Theme.animationsEnabled
                        NumberAnimation { duration: 300 }
                    }
                    layer.enabled: true
                    layer.effect: MultiEffect {
                        blurEnabled: true
                        blur: 0.9
                    }
                }
            }

            ColumnLayout {
                id: confirmCardCol

                spacing: 16
                anchors {
                    top: parent.top
                    left: parent.left
                    right: parent.right
                    margins: 16
                }

                // Header con Ícono, Título y Countdown Badge
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 12

                    Rectangle {
                        width: 36; height: 36; radius: 10
                        color: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.15)
                        border.color: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.3)
                        border.width: 1

                        Image {
                            anchors.centerIn: parent
                            width: 20; height: 20
                            source: Theme.iconsPath + "monitor.svg"
                            sourceSize: Qt.size(20, 20)
                            layer.enabled: true
                            layer.effect: MultiEffect {
                                colorization: 1
                                colorizationColor: Theme.accent
                            }
                        }
                    }

                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 2

                        Text {
                            text: I18n.t("config.displays.keep_changes", "¿Mantener los cambios?")
                            color: Theme.text
                            font.pixelSize: 15
                            font.bold: true
                            font.family: Theme.fontFamilyDisplay
                        }

                        Text {
                            text: I18n.t("config.displays.revert_auto_desc", "Se revertirán automáticamente si no confirmas.")
                            color: Theme.muted
                            font.pixelSize: 11
                            font.family: Theme.fontFamily
                        }
                    }

                    // Bento Countdown Badge Pill
                    Rectangle {
                        implicitWidth: countdownBadgeTxt.implicitWidth + 14
                        implicitHeight: 24
                        radius: 8
                        color: root.confirmSeconds <= 5
                            ? Qt.hsva(Theme.danger.hsvHue, Theme.danger.hsvSaturation, Theme.danger.hsvValue, 0.2)
                            : Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.15)
                        border.color: root.confirmSeconds <= 5 ? Theme.danger : Theme.accent
                        border.width: 1

                        Text {
                            id: countdownBadgeTxt
                            anchors.centerIn: parent
                            text: root.confirmSeconds + " s"
                            color: root.confirmSeconds <= 5 ? Theme.danger : Theme.accent
                            font.pixelSize: 11
                            font.bold: true
                            font.family: Theme.fontFamily
                        }
                    }
                }

                // Barra de Progreso de Tiempo (15s a 0s)
                Rectangle {
                    Layout.fillWidth: true
                    height: 3
                    radius: 1.5
                    color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.08)

                    Rectangle {
                        height: parent.height
                        radius: 1.5
                        width: Math.max(0, Math.min(parent.width, parent.width * (root.confirmSeconds / 15.0)))
                        color: root.confirmSeconds <= 5 ? Theme.danger : Theme.accent

                        Behavior on width {
                            enabled: Theme.animationsEnabled
                            NumberAnimation { duration: 900 }
                        }
                        Behavior on color {
                            enabled: Theme.animationsEnabled
                            ColorAnimation { duration: 250 }
                        }
                    }
                }

                // Botones de Acción Estilo SudoAskDialog (Spring Buttons)
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 8

                    // Revertir (Secondary Spring Button idéntico a SudoAskDialog)
                    Rectangle {
                        id: btnRevert
                        Layout.fillWidth: true
                        implicitHeight: 36
                        radius: 10
                        color: revertMa.pressed
                            ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation * 0.25, Math.min(1, Theme.accent.hsvValue + 0.10), 0.28)
                            : revertHov.containsMouse
                              ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation * 0.25, Theme.accent.hsvValue, 0.18)
                              : Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation * 0.25, Theme.accent.hsvValue, 0.10)

                        scale: revertMa.pressed ? 0.94 : 1.0

                        Behavior on color {
                            enabled: Theme.animationsEnabled
                            ColorAnimation { duration: 100 }
                        }
                        Behavior on scale {
                            enabled: Theme.animationsEnabled
                            NumberAnimation { duration: 200; easing.type: Easing.OutBack }
                        }

                        HoverHandler { id: revertHov }

                        Text {
                            anchors.centerIn: parent
                            text: I18n.t("config.displays.revert", "Revertir") + " (Esc)"
                            color: revertHov.containsMouse ? Theme.text : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation * 0.3, Theme.text.hsvValue, 0.85)
                            font {
                                pixelSize: 13
                                bold: true
                                family: Theme.fontFamily
                            }
                            Behavior on color {
                                enabled: Theme.animationsEnabled
                                ColorAnimation { duration: 100 }
                            }
                        }

                        MouseArea {
                            id: revertMa
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.confirmRevert()
                        }
                    }

                    // Mantener (Primary Spring Button idéntico a SudoAskDialog)
                    Rectangle {
                        id: btnKeep
                        Layout.fillWidth: true
                        implicitHeight: 36
                        radius: 10
                        color: keepMa.pressed
                            ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Math.min(1, Theme.accent.hsvValue + 0.15), 0.55)
                            : keepHov.containsMouse
                              ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.40)
                              : Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.24)

                        scale: keepMa.pressed ? 0.92 : 1.0

                        Behavior on color {
                            enabled: Theme.animationsEnabled
                            ColorAnimation { duration: 100 }
                        }
                        Behavior on scale {
                            enabled: Theme.animationsEnabled
                            NumberAnimation { duration: 250; easing.type: Easing.OutBack }
                        }

                        HoverHandler { id: keepHov }

                        Text {
                            anchors.centerIn: parent
                            text: I18n.t("config.displays.keep", "Mantener") + " (Enter)"
                            color: Theme.accent
                            font {
                                pixelSize: 13
                                bold: true
                                family: Theme.fontFamily
                            }
                        }

                        MouseArea {
                            id: keepMa
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.confirmKeep()
                        }
                    }
                }
            }
        }
    }

    component SectionLabel: RowLayout {
        id: secLbl

        property string label: ""

        Layout.fillWidth: true
        Layout.topMargin: 4
        spacing: 8

        Rectangle {
            Layout.fillWidth: true
            height: 1
            color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.1)
        }

        Text {
            text: secLbl.label
            color: Theme.muted
            font.pixelSize: 9
            font.bold: true
            font.family: Theme.fontFamily
            font.capitalization: Font.AllUppercase
            font.letterSpacing: 1.5
        }

        Rectangle {
            Layout.fillWidth: true
            height: 1
            color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.1)
        }

    }

    // TogglePill auxiliar (label + mini-switch).
    component TogglePill: RowLayout {
        id: tp

        property string label: ""
        property bool checked: false

        signal toggled()

        spacing: 6

        Text {
            text: tp.label
            color: Theme.text
            font.pixelSize: 11
            font.family: Theme.fontFamily
        }

        Rectangle {
            id: tpTrack

            width: 32
            height: 18
            radius: 9
            color: tp.checked ? Qt.hsva(Theme.success.hsvHue, Theme.success.hsvSaturation, Theme.success.hsvValue, 0.75) : Qt.hsva(Theme.muted.hsvHue, Theme.muted.hsvSaturation, Theme.muted.hsvValue, 0.4)

            Rectangle {
                width: 12
                height: 12
                radius: 6
                color: Theme.text
                anchors.verticalCenter: parent.verticalCenter
                x: tp.checked ? tpTrack.width - width - 3 : 3

                Behavior on x {
                    enabled: Theme.animationsEnabled

                    NumberAnimation {
                        duration: 200
                        easing.type: Easing.OutCubic
                    }

                }

            }

            MouseArea {
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                onClicked: tp.toggled()
            }

            Behavior on color {
                enabled: Theme.animationsEnabled

                ColorAnimation {
                    duration: 200
                }

            }

        }

    }

    ContextMenu {
        id: sharedContextMenu
    }
}
