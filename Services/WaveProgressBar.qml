// WaveProgressBar.qml — Reemplaza la parte recorrida del slider de progreso
// por una onda sinusoidal estilo Android. Cuando playing=false la amplitud
// hace lerp a 0 y queda recta. El borde izquierdo y derecho hacen taper para
// pegarse limpio con la tapa redondeada y con el thumb.

import QtQuick
import quickshell 1.0
import QtQuick.Shapes

Item {
    id: root

    // ── API ──────────────────────────────────────────────────────────────────
    property color color:        "white"
    property bool  playing:      false   // anima onda solo cuando true
    property bool  dragging:     false   // congela onda mientras scrubeás
    property real  amplitudeMax: 2.0     // px, cresta max
    property real  wavelength:   22      // px por ciclo
    property real  strokeWidth:  3
    property real  cycleMs:      1400    // ms para barrer 2π
    property real  taperEdge:    8       // px de fade en bordes

    implicitHeight: 14

    // ── Estado interno ───────────────────────────────────────────────────────
    property real phase: 0
    property real amplitude: (playing && !dragging) ? amplitudeMax : 0
    Behavior on amplitude {
        enabled: !GamemodeService.gamemodeActive
         NumberAnimation { duration: 280; easing.type: Easing.OutCubic } }

    // Avance de fase con timer — sobrevive a pause/resume sin saltos visibles.
    Timer {
        id: phaseTimer
        interval: 16
        repeat:   true
        running:  root.playing && !root.dragging && root.visible && root.opacity > 0.01 && root.amplitude > 0.01 && (root.Window.window ? root.Window.window.visible : false)
        onTriggered: {
            var step = (2 * Math.PI) * (16 / root.cycleMs)
            root.phase = (root.phase + step) % (2 * Math.PI)
        }
    }

    // ── Polyline samples ─────────────────────────────────────────────────────
    function buildPoints() {
        var pts = []
        var w = width
        if (w <= 0) return pts
        var midY = height / 2

        // Optimización: si no es visible, está en pausa o se está arrastrando, evitar cálculos y retornar línea recta
        if (root.opacity <= 0.01 || !root.visible || !phaseTimer.running) {
            pts.push(Qt.point(0, midY))
            pts.push(Qt.point(w, midY))
            return pts
        }

        var amp  = amplitude
        var wl   = Math.max(1, wavelength)
        var step = Math.max(1.5, wl / 14)
        var shortFactor = w < 30 ? (w / 30) : 1
        for (var x = 0; x <= w; x += step) {
            var tL = Math.min(1, x / taperEdge)
            var tR = Math.min(1, (w - x) / taperEdge)
            var localAmp = amp * Math.min(tL, tR) * shortFactor
            var y = midY + Math.sin(x / wl * 2 * Math.PI + phase) * localAmp
            pts.push(Qt.point(x, y))
        }
        var last = pts.length ? pts[pts.length - 1] : null
        if (!last || last.x < w) pts.push(Qt.point(w, midY))
        return pts
    }

    Shape {
        anchors.fill: parent
        antialiasing: true
        preferredRendererType: Shape.CurveRenderer

        ShapePath {
            strokeColor: root.color
            fillColor:   "transparent"
            strokeWidth: root.strokeWidth
            capStyle:    ShapePath.RoundCap
            joinStyle:   ShapePath.RoundJoin

            PathPolyline {
                path: {
                    void root.phase
                    void root.amplitude
                    void root.width
                    void root.height
                    return root.buildPoints()
                }
            }
        }
    }
}
