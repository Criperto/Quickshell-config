import QtQuick
import QtQuick.Layouts
import QtQuick.Effects
import CripertoShell 1.0

ColumnLayout {
    id: canvasRoot

    property string selectedName: ""
    property real canvasViewScale: 0.085
    property real panOffsetX: 0
    property real panOffsetY: 0
    property bool isPanning: false
    property point _panStart: Qt.point(0, 0)
    property real _panStartOffsetX: 0
    property real _panStartOffsetY: 0
    property bool hasAutoCentered: false

    property bool isDraggingMonitor: false
    property int liveDragX: 0
    property int liveDragY: 0
    property var activeGuides: []

    signal monitorSelected(string name)

    Layout.fillWidth: true
    spacing: 8

    function _findSelected() {
        for (var i = 0; i < DisplaysState.monitors.length; i++) {
            if (DisplaysState.monitors[i].name === canvasRoot.selectedName)
                return DisplaysState.monitors[i];
        }
        return null;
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
        var totalW = (maxX - minX) * canvasRoot.canvasViewScale;
        var totalH = (maxY - minY) * canvasRoot.canvasViewScale;
        var fW = (canvasFieldContainer && canvasFieldContainer.width > 0) ? canvasFieldContainer.width : 500;
        var fH = (canvasFieldContainer && canvasFieldContainer.height > 0) ? canvasFieldContainer.height : 220;
        panOffsetX = Math.round((fW - totalW) / 2 - minX * canvasRoot.canvasViewScale);
        panOffsetY = Math.round((fH - totalH) / 2 - minY * canvasRoot.canvasViewScale);
        hasAutoCentered = true;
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

        if (type === "left") newX = other.x;
        else if (type === "centerH") newX = Math.round(other.x + (otherW - selW) / 2);
        else if (type === "right") newX = Math.round(other.x + otherW - selW);
        else if (type === "top") newY = other.y;
        else if (type === "centerV") newY = Math.round(other.y + (otherH - selH) / 2);
        else if (type === "bottom") newY = Math.round(other.y + otherH - selH);

        DisplaysState.setFields(sel.name, { "x": newX, "y": newY });
    }

    function computeSnappedPos(dragName, startX, startY, transX, transY, isShift, isCtrl) {
        var rawX = startX + transX / canvasRoot.canvasViewScale;
        var rawY = startY + transY / canvasRoot.canvasViewScale;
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
        var threshold = 40;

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

        for (var j = 0; j < mons.length; j++) {
            var o = mons[j];
            if (o.name === dragName) continue;
            var oW = o.width / Math.max(o.scale, 0.1);
            var oH = o.height / Math.max(o.scale, 0.1);

            if (isShift) {
                if (Math.abs(resX - (o.x + oW)) < threshold) {
                    resX = o.x + oW;
                    guides.push({ isVertical: true, coord: resX });
                } else if (Math.abs(resX + selW - o.x) < threshold) {
                    resX = o.x - selW;
                    guides.push({ isVertical: true, coord: o.x });
                }
                if (Math.abs(resY - (o.y + oH)) < threshold) {
                    resY = o.y + oH;
                    guides.push({ isVertical: false, coord: resY });
                } else if (Math.abs(resY + selH - o.y) < threshold) {
                    resY = o.y - selH;
                    guides.push({ isVertical: false, coord: o.y });
                }
            }

            if (isCtrl) {
                if (Math.abs(resX - o.x) < threshold) {
                    resX = o.x;
                    guides.push({ isVertical: true, coord: o.x });
                } else if (Math.abs((resX + selW / 2) - (o.x + oW / 2)) < threshold) {
                    resX = o.x + (oW - selW) / 2;
                    guides.push({ isVertical: true, coord: o.x + oW / 2 });
                } else if (Math.abs((resX + selW) - (o.x + oW)) < threshold) {
                    resX = o.x + oW - selW;
                    guides.push({ isVertical: true, coord: o.x + oW });
                }

                if (Math.abs(resY - o.y) < threshold) {
                    resY = o.y;
                    guides.push({ isVertical: false, coord: o.y });
                } else if (Math.abs((resY + selH / 2) - (o.y + oH / 2)) < threshold) {
                    resY = o.y + (oH - selH) / 2;
                    guides.push({ isVertical: false, coord: o.y + oH / 2 });
                } else if (Math.abs((resY + selH) - (o.y + oH)) < threshold) {
                    resY = o.y + oH - selH;
                    guides.push({ isVertical: false, coord: o.y + oH });
                }
            }
        }

        return { x: Math.round(resX), y: Math.round(resY), guides: guides };
    }

    RowLayout {
        Layout.fillWidth: true
        SettingsHeader {
            centered: true; topSpacing: 4; bottomSpacing: 0; lineAlpha: 0.1
            title: I18n.t("config.displays.layout", "DISPOSICIÓN")
            Layout.fillWidth: true
        }
    }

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
            enabled: DisplaysState.monitors.length > 1 && canvasRoot.selectedName !== ""

            Repeater {
                model: [
                    { mode: "left",    icon: "align-horizontal-left.svg" },
                    { mode: "centerH", icon: "align-horizontal-center.svg" },
                    { mode: "right",   icon: "align-horizontal-right.svg" },
                    { mode: "top",     icon: "align-vertical-top.svg" },
                    { mode: "centerV", icon: "align-vertical-center.svg" },
                    { mode: "bottom",  icon: "align-vertical-bottom.svg" }
                ]

                delegate: SettingsActionButton {
                    required property var modelData
                    implicitWidth: 28
                    implicitHeight: 26
                    iconSize: 14
                    iconSource: Theme.iconsPath + modelData.icon
                    btnColor: Theme.accent
                    textColor: hovered ? Theme.accent : Theme.text
                    active: DisplaysState.monitors.length > 1 && canvasRoot.selectedName !== ""
                    onClicked: canvasRoot.alignSelected(modelData.mode)
                }
            }
        }

        Text {
            text: "• " + I18n.t("config.displays.snap_hint", "Shift: Snap | Ctrl: Alinear | Clic Medio: Mover")
            color: Qt.hsva(Theme.muted.hsvHue, Theme.muted.hsvSaturation, Theme.muted.hsvValue, 0.7)
            font.pixelSize: 9
            font.family: Theme.fontFamily
            Layout.leftMargin: 6
        }

        Item { Layout.fillWidth: true }

        SettingsActionButton {
            text: I18n.t("config.displays.recenter", "Centrar Vista")
            iconSource: Theme.iconsPath + "center-focus.svg"
            iconSize: 14
            btnColor: Theme.accent
            textColor: Theme.text
            implicitHeight: 28
            fontSize: 11
            horizontalPadding: 24
            onClicked: canvasRoot.autoCenterCanvas(true)
        }
    }

    Rectangle {
        id: canvasFieldContainer
        Layout.fillWidth: true
        Layout.preferredHeight: 240
        radius: 12
        color: Qt.hsva(Theme.surface.hsvHue, Theme.surface.hsvSaturation, Math.min(1, Theme.surface.hsvValue + 0.02), 1)
        border.color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.1)
        border.width: 1
        clip: true

        Canvas {
            id: gridCanvas
            anchors.fill: parent

            property real pX: canvasRoot.panOffsetX
            property real pY: canvasRoot.panOffsetY
            property real zScale: canvasRoot.canvasViewScale

            onPXChanged: requestPaint()
            onPYChanged: requestPaint()
            onZScaleChanged: requestPaint()

            onPaint: {
                var ctx = getContext("2d");
                ctx.clearRect(0, 0, width, height);

                var spacing = 500 * zScale;
                if (spacing < 15) spacing = 1000 * zScale;
                if (spacing < 15) spacing = 2000 * zScale;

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

                if (pX >= -10 && pX <= width + 10) {
                    ctx.beginPath();
                    ctx.lineWidth = 1.5;
                    ctx.strokeStyle = Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.35);
                    ctx.moveTo(pX, 0);
                    ctx.lineTo(pX, height);
                    ctx.stroke();
                }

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

        Item {
            x: canvasRoot.panOffsetX
            y: canvasRoot.panOffsetY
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

        Repeater {
            model: [
                { label: "-X", horiz: true,  pos: "start" },
                { label: "+X", horiz: true,  pos: "end"   },
                { label: "+Y", horiz: false, pos: "start" },
                { label: "-Y", horiz: false, pos: "end"   }
            ]
            delegate: Rectangle {
                required property var modelData
                visible: modelData.horiz
                    ? (canvasRoot.panOffsetY >= 0 && canvasRoot.panOffsetY <= parent.height)
                    : (canvasRoot.panOffsetX >= 0 && canvasRoot.panOffsetX <= parent.width)
                x: modelData.horiz
                    ? (modelData.pos === "start" ? 6 : parent.width - width - 6)
                    : Math.round(canvasRoot.panOffsetX - width / 2)
                y: modelData.horiz
                    ? Math.round(canvasRoot.panOffsetY - height / 2)
                    : (modelData.pos === "start" ? 6 : parent.height - height - 6)
                implicitWidth: 24
                implicitHeight: 16
                radius: 4
                color: Qt.hsva(Theme.surface.hsvHue, Theme.surface.hsvSaturation, Theme.surface.hsvValue, 0.90)
                border.color: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.45)
                border.width: 1
                z: 16

                Text {
                    anchors.centerIn: parent
                    text: modelData.label
                    color: Theme.accent
                    font.pixelSize: 8
                    font.bold: true
                    font.family: Theme.fontFamily
                }
            }
        }

        MouseArea {
            anchors.fill: parent
            acceptedButtons: Qt.MiddleButton | Qt.LeftButton
            cursorShape: canvasRoot.isPanning ? Qt.ClosedHandCursor : Qt.ArrowCursor

            onPressed: (mouse) => {
                if (mouse.button === Qt.MiddleButton || (mouse.modifiers & Qt.SpaceModifier)) {
                    canvasRoot.isPanning = true;
                    canvasRoot._panStart = Qt.point(mouse.x, mouse.y);
                    canvasRoot._panStartOffsetX = canvasRoot.panOffsetX;
                    canvasRoot._panStartOffsetY = canvasRoot.panOffsetY;
                }
            }
            onPositionChanged: (mouse) => {
                if (canvasRoot.isPanning) {
                    canvasRoot.panOffsetX = Math.round(canvasRoot._panStartOffsetX + (mouse.x - canvasRoot._panStart.x));
                    canvasRoot.panOffsetY = Math.round(canvasRoot._panStartOffsetY + (mouse.y - canvasRoot._panStart.y));
                }
            }
            onReleased: () => { canvasRoot.isPanning = false; }
            onWheel: (wheel) => {
                var delta = wheel.angleDelta.y;
                if (delta === 0) {
                    wheel.accepted = false;
                    return;
                }
                var zoomStep = delta > 0 ? 0.01 : -0.01;
                var newScale = Math.max(0.04, Math.min(0.3, canvasRoot.canvasViewScale + zoomStep));
                var roundedScale = Math.round(newScale * 1000) / 1000;
                if (roundedScale === canvasRoot.canvasViewScale) {
                    wheel.accepted = false;
                    return;
                }
                var mouseWorldX = (wheel.x - canvasRoot.panOffsetX) / canvasRoot.canvasViewScale;
                var mouseWorldY = (wheel.y - canvasRoot.panOffsetY) / canvasRoot.canvasViewScale;
                canvasRoot.canvasViewScale = roundedScale;
                canvasRoot.panOffsetX = Math.round(wheel.x - mouseWorldX * canvasRoot.canvasViewScale);
                canvasRoot.panOffsetY = Math.round(wheel.y - mouseWorldY * canvasRoot.canvasViewScale);
                wheel.accepted = true;
            }
        }

        Repeater {
            model: canvasRoot.activeGuides
            delegate: Rectangle {
                required property var modelData
                readonly property bool isVert: modelData.isVertical
                x: isVert ? Math.round(canvasRoot.panOffsetX + modelData.coord * canvasRoot.canvasViewScale) : 0
                y: !isVert ? Math.round(canvasRoot.panOffsetY + modelData.coord * canvasRoot.canvasViewScale) : 0
                width: isVert ? 1.5 : parent.width
                height: isVert ? parent.height : 1.5
                color: Theme.accent
                opacity: 0.8
                z: 5
            }
        }

        Item {
            id: canvasField
            anchors.fill: parent

            Repeater {
                model: DisplaysState.monitors

                delegate: Rectangle {
                    id: monRect
                    required property var modelData
                    required property int index
                    readonly property bool isSelected: modelData.name === canvasRoot.selectedName
                    property int _logicalX: modelData.x
                    property int _logicalY: modelData.y
                    property int monVer: DisplaysState.monitorsVersion

                    onMonVerChanged: {
                        if (!dh.active) {
                            _logicalX = modelData.x;
                            _logicalY = modelData.y;
                        }
                    }

                    x: Math.round(canvasRoot.panOffsetX + _logicalX * canvasRoot.canvasViewScale)
                    y: Math.round(canvasRoot.panOffsetY + _logicalY * canvasRoot.canvasViewScale)
                    width: Math.max(60, Math.round((modelData.width / Math.max(modelData.scale, 0.1)) * canvasRoot.canvasViewScale))
                    height: Math.max(40, Math.round((modelData.height / Math.max(modelData.scale, 0.1)) * canvasRoot.canvasViewScale))
                    radius: 8
                    color: modelData.disabled
                        ? Qt.hsva(Theme.muted.hsvHue, Theme.muted.hsvSaturation, Theme.muted.hsvValue, 0.18)
                        : isSelected
                            ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.45)
                            : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.18)
                    border.color: isSelected ? Theme.accent : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.35)
                    border.width: isSelected ? 2 : 1
                    z: isSelected ? 10 : 2

                    Item {
                        x: 0; y: 0; z: 25
                        Rectangle {
                            width: 10; height: 10; radius: 5; x: -5; y: -5
                            color: monRect.isSelected ? Theme.accent : Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.6)
                            border.color: Theme.surface; border.width: 1.5
                            Rectangle {
                                anchors.centerIn: parent; width: 4; height: 4; radius: 2; color: Theme.surface
                            }
                        }
                        Rectangle {
                            x: 4; y: 4
                            implicitWidth: cornerTxt.implicitWidth + 10; implicitHeight: 16; radius: 4
                            color: Qt.hsva(Theme.surface.hsvHue, Theme.surface.hsvSaturation, Theme.surface.hsvValue, 0.92)
                            border.color: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.5)
                            border.width: 1
                            visible: monRect.isSelected || dh.active

                            RowLayout {
                                anchors.centerIn: parent; spacing: 3
                                Text { text: "⬉"; color: Theme.accent; font.pixelSize: 8; font.bold: true; font.family: Theme.fontFamily }
                                Text {
                                    id: cornerTxt
                                    text: "(" + monRect._logicalX + ", " + monRect._logicalY + ")"
                                    color: Theme.accent; font.pixelSize: 8; font.bold: true; font.family: Theme.fontFamily
                                }
                            }
                        }
                    }

                    Column {
                        anchors.centerIn: parent; spacing: 2
                        Text {
                            text: modelData.name; color: Theme.text
                            font.pixelSize: 11; font.bold: true; font.family: Theme.fontFamily
                            anchors.horizontalCenter: parent.horizontalCenter
                        }
                        Text {
                            text: modelData.disabled ? I18n.t("config.displays.disabled_status", "deshabilitada") : (modelData.width + "×" + modelData.height)
                            color: Theme.muted; font.pixelSize: 9; font.family: Theme.fontFamily
                            anchors.horizontalCenter: parent.horizontalCenter
                        }
                    }

                    DragHandler {
                        id: dh
                        property int startLogicalX: 0
                        property int startLogicalY: 0
                        target: null
                        onActiveChanged: {
                            canvasRoot.isDraggingMonitor = active;
                            if (active) {
                                startLogicalX = monRect.modelData.x;
                                startLogicalY = monRect.modelData.y;
                                canvasRoot.monitorSelected(monRect.modelData.name);
                                canvasRoot.liveDragX = monRect._logicalX;
                                canvasRoot.liveDragY = monRect._logicalY;
                            } else {
                                canvasRoot.activeGuides = [];
                                DisplaysState.setFields(monRect.modelData.name, { "x": monRect._logicalX, "y": monRect._logicalY });
                            }
                        }
                        onTranslationChanged: {
                            if (!active) return;
                            var isShift = (dh.activeModifiers & Qt.ShiftModifier) !== 0;
                            var isCtrl = (dh.activeModifiers & Qt.ControlModifier) !== 0;
                            var snapped = canvasRoot.computeSnappedPos(monRect.modelData.name, startLogicalX, startLogicalY, translation.x, translation.y, isShift, isCtrl);
                            monRect._logicalX = snapped.x;
                            monRect._logicalY = snapped.y;
                            canvasRoot.liveDragX = snapped.x;
                            canvasRoot.liveDragY = snapped.y;
                            canvasRoot.activeGuides = snapped.guides;
                        }
                        onCanceled: {
                            monRect._logicalX = startLogicalX;
                            monRect._logicalY = startLogicalY;
                            canvasRoot.isDraggingMonitor = false;
                            canvasRoot.activeGuides = [];
                        }
                    }

                    TapHandler { onTapped: canvasRoot.monitorSelected(monRect.modelData.name) }

                    Behavior on color {
                        enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                        ColorAnimation { duration: 150 }
                    }
                }
            }
        }

        Text {
            anchors.centerIn: parent
            visible: DisplaysState.monitors.length === 0
            text: I18n.t("config.displays.no_monitors", "Sin monitores detectados")
            color: Theme.muted; font.pixelSize: 12; font.family: Theme.fontFamily
        }
    }

    RowLayout {
        Layout.fillWidth: true
        spacing: 8

        Text {
            text: I18n.t("config.displays.zoom", "Zoom") + ":"
            color: Theme.muted; font.pixelSize: 10; font.family: Theme.fontFamily
        }

        Item {
            id: zoomTrack
            readonly property real zMin: 0.04
            readonly property real zMax: 0.3
            readonly property real zNorm: (canvasRoot.canvasViewScale - zMin) / (zMax - zMin)

            Layout.fillWidth: true; Layout.preferredHeight: 6; Layout.topMargin: 7; Layout.bottomMargin: 7

            Rectangle {
                anchors.fill: parent; radius: 3
                color: Qt.hsva(Theme.muted.hsvHue, Theme.muted.hsvSaturation, Theme.muted.hsvValue, 0.2)
            }
            Rectangle {
                width: Math.max(height, zoomTrack.zNorm * zoomTrack.width); height: parent.height; radius: 3; color: Theme.accent
            }
            Rectangle {
                id: zoomThumb
                z: 1; width: 6; height: 20; radius: 3; anchors.verticalCenter: parent.verticalCenter
                x: zoomTrack.zNorm * zoomTrack.width - 3; color: Theme.color2
                scale: zoomDrag.active ? 1.25 : 1

                DragHandler {
                    id: zoomDrag
                    target: null; xAxis.enabled: true; yAxis.enabled: false
                    onCentroidChanged: {
                        if (!active) return;
                        var nx = Math.max(0, Math.min(zoomTrack.width, centroid.position.x + zoomThumb.x + 3));
                        var raw = zoomTrack.zMin + (nx / zoomTrack.width) * (zoomTrack.zMax - zoomTrack.zMin);
                        canvasRoot.canvasViewScale = Math.round(raw * 1000) / 1000;
                    }
                }
                MouseArea { anchors.fill: parent; acceptedButtons: Qt.NoButton; cursorShape: Qt.SizeHorCursor }
                Behavior on scale { enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive; NumberAnimation { duration: 100 } }
            }
            MouseArea {
                anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                onClicked: (mouse) => {
                    var raw = zoomTrack.zMin + (mouse.x / zoomTrack.width) * (zoomTrack.zMax - zoomTrack.zMin);
                    canvasRoot.canvasViewScale = Math.round(raw * 1000) / 1000;
                }
            }
        }

        Text {
            text: (canvasRoot.canvasViewScale * 100).toFixed(0) + "%"
            color: Theme.text; font.pixelSize: 10; font.family: Theme.fontFamily
        }
    }

    SettingsHeader {
        centered: true; topSpacing: 4; bottomSpacing: 0; lineAlpha: 0.1
        title: I18n.t("config.displays.monitors", "MONITORES")
    }

    ColumnLayout {
        Layout.fillWidth: true
        spacing: 6

        Repeater {
            model: DisplaysState.monitors

            delegate: Rectangle {
                required property var modelData
                readonly property bool isSelected: modelData.name === canvasRoot.selectedName

                Layout.fillWidth: true; implicitHeight: 50; radius: 10
                color: isSelected
                    ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.18)
                    : itemMA.containsMouse
                        ? Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.08)
                        : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.04)
                border.color: isSelected ? Theme.accent : "transparent"
                border.width: isSelected ? 1 : 0

                RowLayout {
                    anchors.fill: parent; anchors.leftMargin: 12; anchors.rightMargin: 12; spacing: 10

                    Image {
                        Layout.alignment: Qt.AlignVCenter; width: 20; height: 20
                        source: Theme.iconsPath + "monitor.svg"; sourceSize: Qt.size(20, 20)
                        layer.enabled: true
                        layer.effect: MultiEffect {
                            colorization: 1
                            colorizationColor: modelData.disabled ? Theme.muted : (modelData.focused ? Theme.success : Theme.text)
                        }
                    }

                    ColumnLayout {
                        Layout.fillWidth: true; spacing: 1
                        Text {
                            text: modelData.name + (modelData.focused ? "  •  " + I18n.t("config.displays.focused", "focused") : "")
                            color: modelData.disabled ? Theme.muted : Theme.text
                            font.pixelSize: 13; font.bold: true; font.family: Theme.fontFamily
                            elide: Text.ElideRight; Layout.fillWidth: true
                        }
                        Text {
                            text: modelData.description || (modelData.make + " " + modelData.model)
                            color: Theme.muted; font.pixelSize: 10; font.family: Theme.fontFamily
                            elide: Text.ElideRight; Layout.fillWidth: true
                        }
                    }

                    Text {
                        text: modelData.disabled ? "off" : (modelData.width + "×" + modelData.height + " @ " + modelData.refresh + "Hz")
                        color: Theme.muted; font.pixelSize: 10; font.family: Theme.fontFamily
                    }
                }

                MouseArea {
                    id: itemMA
                    anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                    onClicked: canvasRoot.monitorSelected(modelData.name)
                }

                Behavior on color { enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive; ColorAnimation { duration: 150 } }
            }
        }
    }

    ColumnLayout {
        Layout.fillWidth: true
        spacing: 6
        visible: DisplaysState.disconnectedProfiles.length > 0

        SettingsHeader {
            centered: true; topSpacing: 4; bottomSpacing: 0; lineAlpha: 0.1
            title: I18n.t("config.displays.saved_profiles", "PERFILES GUARDADOS")
        }

        Repeater {
            model: DisplaysState.disconnectedProfiles

            delegate: Rectangle {
                required property var modelData

                Layout.fillWidth: true; implicitHeight: 50; radius: 10
                color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.03)
                border.color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.08)
                border.width: 1

                RowLayout {
                    anchors.fill: parent; anchors.leftMargin: 12; anchors.rightMargin: 12; spacing: 10

                    Image {
                        Layout.alignment: Qt.AlignVCenter; width: 20; height: 20
                        source: Theme.iconsPath + "monitor.svg"; sourceSize: Qt.size(20, 20)
                        layer.enabled: true
                        layer.effect: MultiEffect {
                            colorization: 1
                            colorizationColor: Theme.muted
                        }
                    }

                    ColumnLayout {
                        Layout.fillWidth: true; spacing: 1
                        Text {
                            text: (modelData.lastPort ? (modelData.lastPort + "  •  ") : "") + (modelData.effectiveDescription || modelData.description || modelData.profileKey)
                            color: Theme.text
                            font.pixelSize: 12; font.bold: true; font.family: Theme.fontFamily
                            elide: Text.ElideRight; Layout.fillWidth: true
                        }
                        Text {
                            text: modelData.disabled
                                ? I18n.t("config.displays.disabled_status", "deshabilitada")
                                : (modelData.width + "×" + modelData.height + " @ " + modelData.refresh + "Hz")
                            color: Theme.muted; font.pixelSize: 10; font.family: Theme.fontFamily
                            elide: Text.ElideRight; Layout.fillWidth: true
                        }
                    }

                    SettingsActionButton {
                        implicitHeight: 28
                        fontSize: 10
                        horizontalPadding: 14
                        iconSource: Theme.iconsPath + "delete.svg"
                        iconSize: 12
                        text: I18n.t("config.displays.forget_profile", "Olvidar")
                        btnColor: Theme.danger
                        onClicked: DisplaysState.forgetMonitorProfile(modelData.profileKey)
                    }
                }
            }
        }
    }
}
