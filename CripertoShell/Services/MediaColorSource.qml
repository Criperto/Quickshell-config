// ─────────────────────────────────────────────────────────────────────────────
// MediaColorSource.qml  —  Extractor único de color de portada
//
// Componente global (instanciado una vez en shell.qml). Antes vivía dentro
// del PanelWindow del MainPanel, lo que con multimonitor lo duplicaba: cada
// monitor pintaba el mismo Canvas.
//
// Responsabilidades:
//   • Selecciona el reproductor MPRIS activo (MediaPrefs.pick)
//   • Pinta un Canvas 50×50 con la portada y escribe color promedio en MediaColors
// ─────────────────────────────────────────────────────────────────────────────

import QtQuick
import Quickshell
import Quickshell.Services.Mpris
import CripertoShell 1.0
// IMPORTANTE: Canvas necesita estar en un scene graph activo pa pintar.
// `visible: false` o vivir como hijo directo de ShellRoot lo cullea — no paint.
// Por eso se instancia adentro de un PanelWindow vía Loader (gateado a screen
// primario en MainPanel), con opacity:0 + offscreen pero visible:true.
Item {
    id: root
    width:   50
    height:  50
    opacity: 0
    x:       -1000
    y:       -1000

    // Selector de reproductor activo (mismo criterio que MainPanel y otros)
    property MprisPlayer player: MediaPrefs.pick(Mpris.players.values)
    readonly property bool hasCover: player !== null && (player.trackArtUrl || "") !== ""

    // ── Extractor de color ────────────────────────────────────────────────────
    Canvas {
        id:           colorExtractor
        anchors.fill: parent
        renderTarget: Canvas.Image

        property string _loadedUrl: ""

        function refresh() {
            Qt.callLater(function() {
                if (!root.hasCover) return
                var url = root.player ? (root.player.trackArtUrl || "") : ""
                if (!url) return
                if (isImageLoaded(url)) {
                    requestPaint()
                } else {
                    if (_loadedUrl !== "" && _loadedUrl !== url) {
                        try { colorExtractor.unloadImage(_loadedUrl) } catch(e) {}
                    }
                    _loadedUrl = url
                    loadImage(url)
                }
            })
        }

        // Disparar paint cuando el Canvas tenga scene graph (initial mount).
        // Sin esto, si player ya existía al crear el componente, ningún signal
        // dispara refresh() y nunca se pinta.
        onAvailableChanged: if (available) refresh()
        Component.onCompleted: Qt.callLater(refresh)

        onImageLoaded: requestPaint()

        onPaint: {
            if (!root.hasCover) return
            var url = root.player ? (root.player.trackArtUrl || "") : ""
            if (!url || !isImageLoaded(url)) return

            var ctx = getContext("2d")
            ctx.clearRect(0, 0, width, height)
            ctx.drawImage(url, 0, 0, width, height)
            var data = ctx.getImageData(0, 0, width, height)
            if (!data || !data.data || data.data.length === 0) return

            var px = data.data, count = px.length / 4

            // 18 hue buckets (20 degrees each)
            var buckets = [];
            for (var k = 0; k < 18; k++) {
                buckets.push({ count: 0, r: 0, g: 0, b: 0, s: 0, v: 0 });
            }

            var totalR = 0, totalG = 0, totalB = 0;
            var vibrantCount = 0;

            for (var i = 0; i < px.length; i += 4) {
                var pr = px[i] / 255;
                var pg = px[i + 1] / 255;
                var pb = px[i + 2] / 255;

                totalR += pr;
                totalG += pg;
                totalB += pb;

                // RGB to HSV
                var max = Math.max(pr, pg, pb), min = Math.min(pr, pg, pb);
                var h = 0, s = 0, v = max, d = max - min;
                s = (max === 0) ? 0 : d / max;
                if (max !== min) {
                    if      (max === pr) h = (pg - pb) / d + (pg < pb ? 6 : 0);
                    else if (max === pg) h = (pb - pr) / d + 2;
                    else                 h = (pr - pg) / d + 4;
                    h /= 6;
                }

                // Filter out neutral pixels (too dark, too light, or desaturated)
                if (s > 0.15 && v > 0.15 && v < 0.95) {
                    var idx = Math.floor(h * 18) % 18;
                    var bkt = buckets[idx];
                    bkt.count++;
                    bkt.r += pr;
                    bkt.g += pg;
                    bkt.b += pb;
                    bkt.s += s;
                    bkt.v += v;
                    vibrantCount++;
                }
            }

            var finalH = 0, finalS = 0, finalV = 0.8;
            var hasColor = false;

            // Require at least 5% of pixels to be vibrant to avoid color hijacking on mostly monochrome covers
            var vibrantRatio = vibrantCount / count;

            if (vibrantCount > 0 && vibrantRatio >= 0.05) {
                var bestBkt = null;
                var maxScore = -1;
                for (var j = 0; j < 18; j++) {
                    var b = buckets[j];
                    if (b.count > 0) {
                        var avgS = b.s / b.count;
                        var avgV = b.v / b.count;
                        // Score formula: population * saturation^2 * value
                        var score = b.count * avgS * avgS * avgV;
                        if (score > maxScore) {
                            maxScore = score;
                            bestBkt = b;
                        }
                    }
                }

                if (bestBkt) {
                    var br = bestBkt.r / bestBkt.count;
                    var bg = bestBkt.g / bestBkt.count;
                    var bb = bestBkt.b / bestBkt.count;

                    // Convert best bucket average RGB to HSV
                    var bMax = Math.max(br, bg, bb), bMin = Math.min(br, bg, bb);
                    var bh = 0, bs = 0, bv = bMax, bd = bMax - bMin;
                    bs = (bMax === 0) ? 0 : bd / bMax;
                    if (bMax !== bMin) {
                        if      (bMax === br) bh = (bg - bb) / bd + (bg < bb ? 6 : 0);
                        else if (bMax === bg) bh = (bb - br) / bd + 2;
                        else                  bh = (br - bg) / bd + 4;
                        bh /= 6;
                    }

                    finalH = bh;
                    // Proportional saturation scaling to preserve monochrome/pastel look
                    finalS = Math.min(0.9, bs * 1.25);
                    // Guaranteed minimum brightness for readability
                    finalV = Math.min(0.95, Math.max(0.7, bv + 0.2));
                    hasColor = true;
                }
            }

            if (!hasColor) {
                // Fallback for monochrome / black and white images
                var avgR = totalR / count;
                var avgG = totalG / count;
                var avgB = totalB / count;

                var fMax = Math.max(avgR, avgG, avgB), fMin = Math.min(avgR, avgG, avgB);
                var fh = 0, fs = 0, fv = fMax, fd = fMax - fMin;
                fs = (fMax === 0) ? 0 : fd / fMax;
                if (fMax !== fMin) {
                    if      (fMax === avgR) fh = (avgG - avgB) / fd + (avgG < avgB ? 6 : 0);
                    else if (fMax === avgG) fh = (avgB - avgR) / fd + 2;
                    else                    fh = (avgR - avgG) / fd + 4;
                    fh /= 6;
                }

                finalH = fh;
                finalS = fs; // Keep low/zero saturation for true monochrome
                finalV = Math.min(0.95, Math.max(0.7, fv + 0.1)); // Ensure readable brightness
            }

            MediaColors.accentColor = Qt.hsva(finalH, finalS, finalV, 1)
        }
    }

    Connections {
        target:  root.player
        enabled: root.player !== null
        ignoreUnknownSignals: true
        function onTrackArtUrlChanged() { colorExtractor.refresh() }
        function onTrackTitleChanged()  { colorExtractor.refresh() }
    }

    onHasCoverChanged: colorExtractor.refresh()
}
