import QtQuick
import quickshell 1.0
import "."
import "SpellLogic.js" as SpellLogic

Item {
    id: root

    property var textItem: null
    property var ranges: []
    property bool active: true
    property color waveColor: Theme.color3

    anchors.fill: textItem ? textItem : parent
    visible: active && ranges && ranges.length > 0
    z: 2

    // Evitar interceptar eventos de ratón
    enabled: false

    function requestUpdate() {
        if (waveCanvas && waveCanvas.available) {
            waveCanvas.requestPaint();
        }
    }

    Timer {
        id: repaintDelayTimer
        interval: 60
        repeat: false
        onTriggered: root.requestUpdate()
    }

    onVisibleChanged: {
        if (visible) {
            requestUpdate();
            repaintDelayTimer.restart();
        }
    }

    onRangesChanged: {
        requestUpdate();
        if (visible) repaintDelayTimer.restart();
    }
    onActiveChanged: requestUpdate()
    onWaveColorChanged: requestUpdate()
    onWidthChanged: {
        requestUpdate();
        if (visible) repaintDelayTimer.restart();
    }
    onHeightChanged: {
        requestUpdate();
        if (visible) repaintDelayTimer.restart();
    }

    Canvas {
        id: waveCanvas
        anchors.fill: parent
        renderTarget: Canvas.Image
        antialiasing: true

        onAvailableChanged: {
            if (available && root.visible) {
                root.requestUpdate();
                repaintDelayTimer.restart();
            }
        }

        onPaint: {
            var ctx = getContext("2d");
            ctx.clearRect(0, 0, width, height);

            if (!root.active || !root.ranges || root.ranges.length === 0 || !root.textItem) {
                return;
            }

            var posToRect = function(pos) {
                if (root.textItem && typeof root.textItem.positionToRectangle === "function") {
                    return root.textItem.positionToRectangle(pos);
                }
                return null;
            };

            ctx.save();
            ctx.strokeStyle = root.waveColor;
            ctx.lineWidth = 1.35;
            ctx.lineCap = "round";
            ctx.lineJoin = "round";

            var step = 3.5;
            var amp = 1.5;

            for (var i = 0; i < root.ranges.length; i++) {
                var r = root.ranges[i];
                if (!r || r.start === undefined || r.end === undefined || r.start >= r.end) continue;

                var segments = SpellLogic.calculateWaveSegments(posToRect, r.start, r.end);
                for (var s = 0; s < segments.length; s++) {
                    var seg = segments[s];
                    if (!seg || seg.width <= 0) continue;

                    var startX = seg.x;
                    var endX = seg.x + seg.width;
                    var baseLineY = seg.y - 1; // Un pixel sobre el fondo inferior del glifo

                    ctx.beginPath();
                    ctx.moveTo(startX, baseLineY);

                    var curX = startX;
                    var up = true;
                    while (curX < endX) {
                        var nextX = Math.min(endX, curX + step);
                        var targetY = up ? (baseLineY - amp) : (baseLineY + amp);
                        ctx.lineTo(nextX, targetY);
                        curX = nextX;
                        up = !up;
                    }
                    ctx.stroke();
                }
            }
            ctx.restore();
        }
    }
}
