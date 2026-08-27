// ─────────────────────────────────────────────────────────────────────────────
// LockMediaPlayer.qml — Reproductor MPRIS (Morphing Físico Unificado con SpringAnimation)
// ─────────────────────────────────────────────────────────────────────────────
import QtQuick
import QtQuick.Layouts
import QtQuick.Effects
import Quickshell
import Quickshell.Widgets
import Quickshell.Services.Mpris
import quickshell 1.0

Item {
    id: root

    property real scaleFactor: 1.0
    property string wallpaperPath: ""
    property Item wallpaperRef: null
    property Item boxRef: null
    property bool mediaExpanded: false

    property MprisPlayer player: MediaPrefs.pick(Mpris.players.values)
    readonly property bool hasPlayer: player !== null
    readonly property bool hasCover: hasPlayer && (player.trackArtUrl || "") !== ""

    readonly property color mediaAccent: hasCover ? MediaColors.accentColor : Theme.accent
    readonly property color mediaIconText: MediaColors.textOn(mediaAccent)
    readonly property color compactIconText: MediaColors.textOn(Theme.color2)

    readonly property real compactWidth: Math.min(parent ? parent.width * 0.95 : 600, Math.round(600 * root.scaleFactor))
    readonly property real compactHeight: Math.round(90 * root.scaleFactor)
    readonly property real compactCoverSize: Math.round(60 * root.scaleFactor)

    readonly property real expandedWidth: Math.min(parent ? parent.width * 0.95 : 600, Math.round(600 * root.scaleFactor))
    readonly property real expandedHeight: Math.min(parent ? parent.height * 0.88 : 810, Math.round(810 * root.scaleFactor))
    readonly property real expandedCoverSize: Math.round(Math.min(expandedWidth - 56 * root.scaleFactor, 544 * root.scaleFactor))

    // ── Extractor de Color de Portada (Canvas) ──
    Canvas {
        id: colorExtractor
        x: -1000
        y: -1000
        opacity: 0
        width: 50; height: 50
        renderTarget: Canvas.Image

        function refresh() {
            Qt.callLater(function() {
                if (!root.hasCover) return
                var url = root.player ? (root.player.trackArtUrl || "") : ""
                if (!url) return
                if (isImageLoaded(url)) requestPaint()
                else loadImage(url)
            })
        }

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
            var buckets = [];
            for (var k = 0; k < 18; k++) buckets.push({ count: 0, r: 0, g: 0, b: 0, s: 0, v: 0 });

            var totalR = 0, totalG = 0, totalB = 0;
            var vibrantCount = 0;

            for (var i = 0; i < px.length; i += 4) {
                var pr = px[i] / 255, pg = px[i + 1] / 255, pb = px[i + 2] / 255;
                totalR += pr; totalG += pg; totalB += pb;
                var max = Math.max(pr, pg, pb), min = Math.min(pr, pg, pb);
                var h = 0, s = 0, v = max, d = max - min;
                s = (max === 0) ? 0 : d / max;
                if (max !== min) {
                    if      (max === pr) h = (pg - pb) / d + (pg < pb ? 6 : 0);
                    else if (max === pg) h = (pb - pr) / d + 2;
                    else                 h = (pr - pg) / d + 4;
                    h /= 6;
                }
                if (s > 0.15 && v > 0.15 && v < 0.95) {
                    var idx = Math.floor(h * 18) % 18;
                    buckets[idx].count++;
                    buckets[idx].r += pr; buckets[idx].g += pg; buckets[idx].b += pb;
                    buckets[idx].s += s;  buckets[idx].v += v;
                    vibrantCount++;
                }
            }

            var finalH = 0, finalS = 0, finalV = 0.8;
            var hasColor = false;
            var vibrantRatio = vibrantCount / count;

            if (vibrantCount > 0 && vibrantRatio >= 0.05) {
                var bestBkt = null, maxScore = -1;
                for (var j = 0; j < 18; j++) {
                    var b = buckets[j];
                    if (b.count > 0) {
                        var avgS = b.s / b.count, avgV = b.v / b.count;
                        var score = b.count * avgS * avgS * avgV;
                        if (score > maxScore) { maxScore = score; bestBkt = b; }
                    }
                }
                if (bestBkt) {
                    var br = bestBkt.r / bestBkt.count, bg = bestBkt.g / bestBkt.count, bb = bestBkt.b / bestBkt.count;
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
                    finalS = Math.min(0.9, bs * 1.25);
                    finalV = Math.min(0.95, Math.max(0.7, bv + 0.2));
                    hasColor = true;
                }
            }

            if (!hasColor) {
                var avgR = totalR / count, avgG = totalG / count, avgB = totalB / count;
                var fMax = Math.max(avgR, avgG, avgB), fMin = Math.min(avgR, avgG, avgB);
                var fh = 0, fs = 0, fv = fMax, fd = fMax - fMin;
                fs = (fMax === 0) ? 0 : fd / fMax;
                if (fMax !== fMin) {
                    if      (fMax === avgR) fh = (avgG - avgB) / fd + (avgG < avgB ? 6 : 0);
                    else if (fMax === avgG) fh = (avgB - avgR) / fd + 2;
                    else                    fh = (avgR - avgG) / fd + 4;
                    fh /= 6;
                }
                finalH = fh; finalS = fs;
                finalV = Math.min(0.95, Math.max(0.7, fv + 0.1));
            }

            MediaColors.accentColor = Qt.hsva(finalH, finalS, finalV, 1)
        }
    }

    Connections {
        target: root.player
        enabled: root.hasPlayer
        function onTrackArtUrlChanged() { colorExtractor.refresh() }
        function onTrackTitleChanged()  { colorExtractor.refresh() }
    }

    // ── ZONA DE DESCARTE (Cierra el reproductor expandido al hacer click afuera) ──
    MouseArea {
        anchors.fill: parent
        z: 5
        visible: root.mediaExpanded
        enabled: root.mediaExpanded
        onClicked: root.mediaExpanded = false
    }

    // ── CONTENEDOR ÚNICO MORFABLE CON EXPANSIÓN HACIA ARRIBA (playerCard) ──
    Item {
        id: playerCard
        z: 6

        readonly property real compactX: (parent.width - width) / 2
        readonly property real compactY: (parent.height - Math.round(370 * root.scaleFactor)) / 2 + Math.round(370 * root.scaleFactor) + Math.round(100 * root.scaleFactor)
        readonly property real compactBottom: compactY + root.compactHeight

        readonly property real expandedX: (parent.width - width) / 2
        readonly property real expandedY: (parent.height - root.expandedHeight) / 2 - Math.round(30 * root.scaleFactor)
        readonly property real expandedBottom: expandedY + root.expandedHeight

        // Control de bottom para que la tarjeta crezca naturalmente hacia arriba
        property real currentBottom: root.mediaExpanded ? expandedBottom : compactBottom

        x: root.mediaExpanded ? expandedX : compactX
        y: currentBottom - height
        width: root.mediaExpanded ? root.expandedWidth : root.compactWidth
        height: root.mediaExpanded ? root.expandedHeight : root.compactHeight

        visible: root.hasPlayer && opacity > 0
        opacity: root.hasPlayer ? 1 : 0

        property bool skipAnim: true
        Timer {
            id: cardInitTimer
            interval: 200
            running: true
            repeat: false
            onTriggered: playerCard.skipAnim = false
        }

        Behavior on x {
            enabled: Theme.animationsEnabled && !playerCard.skipAnim
            SpringAnimation { spring: 10.0; damping: 0.65; mass: 1.0; epsilon: 2.0 }
        }
        Behavior on currentBottom {
            enabled: Theme.animationsEnabled && !playerCard.skipAnim
            SpringAnimation { spring: 10.0; damping: 0.65; mass: 1.0; epsilon: 2.0 }
        }
        Behavior on width {
            enabled: Theme.animationsEnabled && !playerCard.skipAnim
            SpringAnimation { spring: 10.0; damping: 0.65; mass: 1.0; epsilon: 2.0 }
        }
        Behavior on height {
            enabled: Theme.animationsEnabled && !playerCard.skipAnim
            SpringAnimation { spring: 10.0; damping: 0.65; mass: 1.0; epsilon: 2.0 }
        }

        // ── CONTENEDOR ÚNICO MORFABLE CON EXPANSIÓN HACIA ARRIBA (playerCard) ──
        clip: true

        // ── 1. FONDO BLUR ÚNICO CONTINUO ──
        ClippingRectangle {
            anchors.fill: parent
            radius: root.mediaExpanded ? 20 : 16
            Behavior on radius {
                enabled: Theme.animationsEnabled && !playerCard.skipAnim
                SpringAnimation { spring: 10.0; damping: 0.65; mass: 1.0; epsilon: 1.0 }
            }
            color: "transparent"

            Image {
                source: root.wallpaperPath
                fillMode: Image.PreserveAspectCrop
                sourceSize: root.wallpaperRef ? root.wallpaperRef.sourceSize : undefined
                smooth: true
                visible: root.wallpaperRef !== null
                x: root.wallpaperRef ? (root.wallpaperRef.x - playerCard.x) : 0
                y: root.wallpaperRef ? (root.wallpaperRef.y - playerCard.y) : 0
                width:  root.wallpaperRef ? root.wallpaperRef.width : parent.width
                height: root.wallpaperRef ? root.wallpaperRef.height : parent.height
                layer.enabled: Theme.animationsEnabled && HyprlandConfig.blurEnabled
                layer.effect: MultiEffect {
                    blurEnabled: HyprlandConfig.blurEnabled && Theme.animationsEnabled
                    blur: 1.0
                    blurMax: HyprlandConfig.quickshellBlurMax
                }
            }
        }

        // ── 2. FONDO TRANSLÚCIDO ÚNICO ──
        Rectangle {
            anchors.fill: parent
            radius: root.mediaExpanded ? 20 : 16
            Behavior on radius {
                enabled: Theme.animationsEnabled && !playerCard.skipAnim
                SpringAnimation { spring: 10.0; damping: 0.65; mass: 1.0; epsilon: 1.0 }
            }
            color: Qt.hsva(Theme.surface.hsvHue,
                           Math.min(1, Theme.surface.hsvSaturation),
                           Theme.surface.hsvValue + 0.1,
                           0.5)
        }

        // ── 3. PORTADA MORFABLE (floatingCover) ──
        Item {
            id: floatingCover
            z: 7

            readonly property real cX: Math.round(14 * root.scaleFactor)
            readonly property real cY: (root.compactHeight - root.compactCoverSize) / 2
            readonly property real cS: root.compactCoverSize

            readonly property real eS: root.expandedCoverSize
            readonly property real eX: (root.expandedWidth - eS) / 2
            readonly property real eY: Math.round(28 * root.scaleFactor)

            x: root.mediaExpanded ? eX : cX
            y: root.mediaExpanded ? eY : cY
            width: root.mediaExpanded ? eS : cS
            height: root.mediaExpanded ? eS : cS
            opacity: 0

            NumberAnimation on opacity {
                id: coverFadeIn
                running: false
                from: 0; to: 1
                duration: 200
                easing.type: Easing.OutCubic
            }

            Timer {
                interval: 200
                running: true
                repeat: false
                onTriggered: coverFadeIn.start()
            }

            Behavior on x {
                enabled: Theme.animationsEnabled && !playerCard.skipAnim
                SpringAnimation { spring: 10.0; damping: 0.65; mass: 1.0; epsilon: 2.0 }
            }
            Behavior on y {
                enabled: Theme.animationsEnabled && !playerCard.skipAnim
                SpringAnimation { spring: 10.0; damping: 0.65; mass: 1.0; epsilon: 2.0 }
            }
            Behavior on width {
                enabled: Theme.animationsEnabled && !playerCard.skipAnim
                SpringAnimation { spring: 10.0; damping: 0.65; mass: 1.0; epsilon: 2.0 }
            }
            Behavior on height {
                enabled: Theme.animationsEnabled && !playerCard.skipAnim
                SpringAnimation { spring: 10.0; damping: 0.65; mass: 1.0; epsilon: 2.0 }
            }

            ClippingRectangle {
                anchors.fill: parent
                radius: root.mediaExpanded ? 16 : 10
                Behavior on radius {
                    enabled: Theme.animationsEnabled && !playerCard.skipAnim
                    SpringAnimation { spring: 10.0; damping: 0.65; mass: 1.0; epsilon: 1.0 }
                }
                color: Qt.hsva(Theme.surface.hsvHue, Theme.surface.hsvSaturation, Theme.surface.hsvValue, 0.5)

                Image {
                    anchors.fill: parent
                    source: root.player ? (root.player.trackArtUrl || "") : ""
                    fillMode: Image.PreserveAspectCrop
                    smooth: true
                    visible: source !== ""
                }

                Image {
                    anchors.centerIn: parent
                    visible: !root.player || !root.player.trackArtUrl
                    source: Theme.iconsPath + "music-note.svg"
                    sourceSize.width: width
                    sourceSize.height: height
                    width: parent.width * 0.4
                    height: parent.width * 0.4
                    opacity: 0.4
                    layer.enabled: true
                    layer.effect: MultiEffect { colorization: 1; colorizationColor: Theme.text }
                }
            }
        }

        // ── 4. BLOQUE MORFABLE DE TÍTULO Y ARTISTA (titleArtistBlock) ──
        Item {
            id: titleArtistBlock
            z: 7

            readonly property real cX: Math.round(14 * root.scaleFactor) + root.compactCoverSize + Math.round(14 * root.scaleFactor)
            readonly property real cY: (root.compactHeight - height) / 2
            readonly property real cW: Math.max(50, root.compactWidth - cX - 140 * root.scaleFactor - Math.round(24 * root.scaleFactor))

            readonly property real eX: Math.round(28 * root.scaleFactor)
            readonly property real eY: floatingCover.eY + floatingCover.eS + Math.round(16 * root.scaleFactor)
            readonly property real eW: root.expandedWidth - Math.round(56 * root.scaleFactor)

            x: root.mediaExpanded ? eX : cX
            y: root.mediaExpanded ? eY : cY
            width: root.mediaExpanded ? eW : cW
            height: titleCol.implicitHeight

            Behavior on x {
                enabled: Theme.animationsEnabled && !playerCard.skipAnim
                SpringAnimation { spring: 10.0; damping: 0.65; mass: 1.0; epsilon: 2.0 }
            }
            Behavior on y {
                enabled: Theme.animationsEnabled && !playerCard.skipAnim
                SpringAnimation { spring: 10.0; damping: 0.65; mass: 1.0; epsilon: 2.0 }
            }
            Behavior on width {
                enabled: Theme.animationsEnabled && !playerCard.skipAnim
                SpringAnimation { spring: 10.0; damping: 0.65; mass: 1.0; epsilon: 2.0 }
            }

            Column {
                id: titleCol
                anchors.fill: parent
                spacing: root.mediaExpanded ? 4 : 2

                // TÍTULO CON MARQUEE
                Item {
                    id: titleClip
                    width: parent.width
                    height: titleA.implicitHeight
                    clip: true
                    readonly property bool overflows: titleA.implicitWidth > titleClip.width
                    readonly property real gap: 48
                    readonly property real stride: titleA.implicitWidth + gap
                    property real offset: 0

                    SequentialAnimation on offset {
                        running: titleClip.overflows
                        loops: GamemodeService.gamemodeActive ? 0 : Animation.Infinite
                        PauseAnimation { duration: 1500 }
                        NumberAnimation {
                            from: 0; to: -titleClip.stride
                            duration: titleClip.stride * 12
                            easing.type: Easing.Linear
                        }
                    }

                    Text {
                        id: titleA
                        x: root.mediaExpanded && !titleClip.overflows
                            ? (titleClip.width - implicitWidth) / 2
                            : titleClip.offset
                        text: root.player ? (root.player.trackTitle || I18n.t("common.states.untitled")) : ""
                        color: Theme.text
                        font {
                            pixelSize: root.mediaExpanded ? Math.round(20 * root.scaleFactor) : Math.round(14 * root.scaleFactor)
                            bold: root.mediaExpanded
                            family: Theme.fontFamilyRounded
                        }
                    }
                    Text {
                        x: (root.mediaExpanded && !titleClip.overflows ? (titleClip.width - implicitWidth) / 2 : titleClip.offset) + titleClip.stride
                        visible: titleClip.overflows
                        text: titleA.text; color: titleA.color; font: titleA.font
                    }
                }

                // ARTISTA CON MARQUEE
                Item {
                    id: artistClip
                    width: parent.width
                    height: artistA.implicitHeight
                    clip: true
                    readonly property bool overflows: artistA.implicitWidth > artistClip.width
                    readonly property real gap: 48
                    readonly property real stride: artistA.implicitWidth + gap
                    property real offset: 0

                    SequentialAnimation on offset {
                        running: artistClip.overflows
                        loops: GamemodeService.gamemodeActive ? 0 : Animation.Infinite
                        PauseAnimation { duration: 1500 }
                        NumberAnimation {
                            from: 0; to: -artistClip.stride
                            duration: artistClip.stride * 8
                            easing.type: Easing.Linear
                        }
                    }

                    Text {
                        id: artistA
                        x: root.mediaExpanded && !artistClip.overflows
                            ? (artistClip.width - implicitWidth) / 2
                            : artistClip.offset
                        text: root.player ? (root.player.trackArtist || "") : ""
                        color: Theme.text
                        opacity: 0.6
                        font {
                            pixelSize: root.mediaExpanded ? Math.round(14 * root.scaleFactor) : Math.round(12 * root.scaleFactor)
                            family: Theme.fontFamilyRounded
                        }
                    }
                    Text {
                        x: (root.mediaExpanded && !artistClip.overflows ? (artistClip.width - implicitWidth) / 2 : artistClip.offset) + artistClip.stride
                        visible: artistClip.overflows
                        text: artistA.text; color: artistA.color; opacity: artistA.opacity; font: artistA.font
                    }
                }
            }
        }

        // ── 5. DETALLES EXTENDIDOS (Barra de Onda y Tiempos - Fade In/Out) ──
        Item {
            id: expandedProgressBlock
            z: 7
            x: Math.round(28 * root.scaleFactor)
            y: titleArtistBlock.eY + titleArtistBlock.height + Math.round(16 * root.scaleFactor)
            width: root.expandedWidth - Math.round(56 * root.scaleFactor)
            height: progressCol.implicitHeight

            opacity: root.mediaExpanded ? 1 : 0
            visible: opacity > 0
            enabled: root.mediaExpanded

            Behavior on opacity {
                enabled: Theme.animationsEnabled
                NumberAnimation {
                    duration: root.mediaExpanded ? 240 : 100
                    easing.type: root.mediaExpanded ? Easing.OutCubic : Easing.InCubic
                }
            }

            ColumnLayout {
                id: progressCol
                anchors.fill: parent
                spacing: 6

                Item {
                    id: progressBar
                    Layout.fillWidth: true
                    height: 20

                    property real progress: 0
                    property real livePosition: 0
                    property real dragProgress: 0
                    readonly property bool dragging: scrubDrag.active
                    readonly property real prog: dragging ? dragProgress : progress

                    function updateProgress() {
                        if (!root.player || !root.player.lengthSupported || root.player.length <= 0) {
                            progress = 0; livePosition = 0; return
                        }
                        livePosition = root.player.position
                        progress = Math.max(0, Math.min(1, livePosition / root.player.length))
                    }

                    Timer {
                        running: root.mediaExpanded && root.hasPlayer
                        interval: 500
                        repeat: true
                        onTriggered: progressBar.updateProgress()
                        onRunningChanged: if (running) Qt.callLater(progressBar.updateProgress)
                    }
                    onVisibleChanged: if (visible) updateProgress()
                    Component.onCompleted: updateProgress()

                    Rectangle {
                        x: progressBar.prog * parent.width
                        width: Math.max(0, parent.width - x)
                        height: 6
                        anchors.verticalCenter: parent.verticalCenter
                        radius: 3
                        color: Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.20)
                    }

                    WaveProgressBar {
                        width: Math.max(6, progressBar.prog * parent.width)
                        height: 14
                        anchors.verticalCenter: parent.verticalCenter
                        color: root.mediaAccent
                        playing: root.player && root.player.playbackState === MprisPlaybackState.Playing
                        dragging: scrubDrag.active
                        strokeWidth: 6
                        amplitudeMax: 2.5
                        Behavior on color { enabled: Theme.animationsEnabled; ColorAnimation { duration: 300 } }
                    }

                    Rectangle {
                        id: scrubberDot
                        width: 6
                        height: 20
                        radius: 3
                        anchors.verticalCenter: parent.verticalCenter
                        x: progressBar.prog * progressBar.width - 3
                        color: root.mediaAccent

                        scale: scrubDrag.active ? 1.25 : 1
                        Behavior on scale { enabled: Theme.animationsEnabled; NumberAnimation { duration: 100 } }

                        DragHandler {
                            id: scrubDrag
                            target: null
                            xAxis.enabled: true; yAxis.enabled: false
                            onActiveChanged: {
                                if (active) {
                                    progressBar.dragProgress = progressBar.progress
                                } else if (root.player) {
                                    root.player.position = progressBar.dragProgress * root.player.length
                                    progressBar.updateProgress()
                                }
                            }
                            onCentroidChanged: {
                                if (active) {
                                    var tx = centroid.position.x + scrubberDot.x + 3
                                    progressBar.dragProgress = Math.max(0, Math.min(1, tx / progressBar.width))
                                }
                            }
                        }
                        MouseArea {
                            anchors.fill: parent
                            acceptedButtons: Qt.NoButton
                            cursorShape: Qt.SizeHorCursor
                        }
                    }

                    MouseArea {
                        anchors.fill: parent
                        onClicked: (mouse) => {
                            if (root.player && root.player.lengthSupported) {
                                root.player.position = Math.max(0, Math.min(1, mouse.x / progressBar.width)) * root.player.length
                                progressBar.updateProgress()
                            }
                        }
                    }
                }

                RowLayout {
                    Layout.fillWidth: true
                    Text {
                        text: {
                            var s = Math.floor(progressBar.livePosition)
                            return Math.floor(s / 60) + ":" + (s % 60).toString().padStart(2, "0")
                        }
                        color: Theme.text; opacity: 0.55
                        font { pixelSize: 11; family: Theme.fontFamilyRounded }
                    }
                    Item { Layout.fillWidth: true }
                    Text {
                        text: {
                            if (!root.player || !root.player.lengthSupported) return ""
                            var s = Math.floor(root.player.length)
                            return Math.floor(s / 60) + ":" + (s % 60).toString().padStart(2, "0")
                        }
                        color: Theme.text; opacity: 0.55
                        font { pixelSize: 11; family: Theme.fontFamilyRounded }
                    }
                }
            }
        }

        // ── 6. BOTONERA MORFABLE DE REPRODUCCIÓN (mediaButtonsBlock) ──
        Item {
            id: mediaButtonsBlock
            z: 7

            readonly property real compactBtnsW: 3 * Math.round(40 * root.scaleFactor) + 2 * Math.round(6 * root.scaleFactor)
            readonly property real expandedBtnsW: 3 * Math.round(56 * root.scaleFactor)
                + (root.player && root.player.shuffleSupported ? Math.round(44 * root.scaleFactor) + Math.round(16 * root.scaleFactor) : 0)
                + (root.player && root.player.loopSupported ? Math.round(44 * root.scaleFactor) + Math.round(16 * root.scaleFactor) : 0)
                + 2 * Math.round(16 * root.scaleFactor)

            readonly property real cX: root.compactWidth - compactBtnsW - Math.round(14 * root.scaleFactor)
            readonly property real cH: Math.round(40 * root.scaleFactor)

            readonly property real eX: (root.expandedWidth - expandedBtnsW) / 2
            readonly property real eH: Math.round(56 * root.scaleFactor)

            x: root.mediaExpanded ? eX : cX
            y: playerCard.height - height - (root.mediaExpanded ? Math.round(24 * root.scaleFactor) : Math.round(25 * root.scaleFactor))
            width: root.mediaExpanded ? expandedBtnsW : compactBtnsW
            height: root.mediaExpanded ? eH : cH

            Behavior on x {
                enabled: Theme.animationsEnabled && !playerCard.skipAnim
                SpringAnimation { spring: 10.0; damping: 0.65; mass: 1.0; epsilon: 2.0 }
            }
            Behavior on width {
                enabled: Theme.animationsEnabled && !playerCard.skipAnim
                SpringAnimation { spring: 10.0; damping: 0.65; mass: 1.0; epsilon: 1.0 }
            }

            RowLayout {
                id: buttonsRow
                anchors.centerIn: parent
                spacing: root.mediaExpanded ? Math.round(16 * root.scaleFactor) : Math.round(6 * root.scaleFactor)

                // BOTÓN SHUFFLE (Solo expandido)
                Rectangle {
                    id: shuffleBtn
                    readonly property bool active: root.player && root.player.shuffle
                    visible: opacity > 0
                    opacity: (root.mediaExpanded && root.player && root.player.shuffleSupported) ? 1 : 0
                    Layout.preferredWidth: root.mediaExpanded ? Math.round(44 * root.scaleFactor) : 0
                    Layout.preferredHeight: Math.round(44 * root.scaleFactor)
                    radius: 10
                    Layout.alignment: Qt.AlignVCenter
                    color: active ? root.mediaAccent : Qt.rgba(root.mediaAccent.r, root.mediaAccent.g, root.mediaAccent.b, 0.14)
                    border.color: active ? root.mediaAccent : Qt.rgba(root.mediaAccent.r, root.mediaAccent.g, root.mediaAccent.b, 0.35)
                    border.width: 1.5

                    scale: shuffleMA.pressed ? 0.92 : (shuffleHov.hovered ? 1.06 : 1.0)

                    Behavior on Layout.preferredWidth {
                        enabled: Theme.animationsEnabled && !playerCard.skipAnim
                        SpringAnimation { spring: 10.0; damping: 0.65; mass: 1.0; epsilon: 1.0 }
                    }
                    Behavior on opacity {
                        enabled: Theme.animationsEnabled
                        NumberAnimation { duration: 180 }
                    }
                    Behavior on color {
                        enabled: Theme.animationsEnabled
                        ColorAnimation { duration: 200; easing.type: Easing.OutCubic }
                    }
                    Behavior on border.color {
                        enabled: Theme.animationsEnabled
                        ColorAnimation { duration: 200; easing.type: Easing.OutCubic }
                    }
                    Behavior on scale {
                        enabled: Theme.animationsEnabled
                        NumberAnimation { duration: 120; easing.type: Easing.OutCubic }
                    }

                    HoverHandler { id: shuffleHov }

                    readonly property color iconCol: active ? root.mediaIconText : root.mediaAccent
                    Behavior on iconCol { enabled: Theme.animationsEnabled; ColorAnimation { duration: 200 } }

                    Image {
                        anchors.centerIn: parent
                        source: Theme.iconsPath + "shuffle.svg"
                        sourceSize: Qt.size(20, 20)
                        width: 20; height: 20
                        layer.enabled: true
                        layer.effect: MultiEffect {
                            colorization: 1
                            colorizationColor: shuffleBtn.iconCol
                        }
                    }
                    MouseArea {
                        id: shuffleMA
                        anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                        onClicked: if (root.player && root.player.shuffleSupported) root.player.shuffle = !root.player.shuffle
                    }
                }

                // BOTÓN PREVIOUS (Morfable de 40px a 56px)
                Rectangle {
                    id: prevBtn
                    readonly property real bSize: root.mediaExpanded ? Math.round(56 * root.scaleFactor) : Math.round(40 * root.scaleFactor)
                    Layout.preferredWidth: bSize
                    Layout.preferredHeight: bSize
                    radius: 10
                    color: root.mediaExpanded ? root.mediaAccent : Theme.color2
                    Layout.alignment: Qt.AlignVCenter

                    scale: prevMA.pressed ? 0.92 : (prevHov.hovered ? 1.06 : 1.0)

                    Behavior on Layout.preferredWidth {
                        enabled: Theme.animationsEnabled && !playerCard.skipAnim
                        SpringAnimation { spring: 10.0; damping: 0.65; mass: 1.0; epsilon: 1.0 }
                    }
                    Behavior on Layout.preferredHeight {
                        enabled: Theme.animationsEnabled && !playerCard.skipAnim
                        SpringAnimation { spring: 10.0; damping: 0.65; mass: 1.0; epsilon: 1.0 }
                    }
                    Behavior on color {
                        enabled: Theme.animationsEnabled
                        ColorAnimation { duration: 200 }
                    }
                    Behavior on scale {
                        enabled: Theme.animationsEnabled
                        NumberAnimation { duration: 120; easing.type: Easing.OutCubic }
                    }

                    HoverHandler { id: prevHov }

                    Image {
                        anchors.centerIn: parent
                        source: Theme.iconsPath + "skip-back.svg"
                        sourceSize: Qt.size(root.mediaExpanded ? 24 : 18, root.mediaExpanded ? 24 : 18)
                        width: root.mediaExpanded ? 24 : 18
                        height: root.mediaExpanded ? 24 : 18
                        layer.enabled: true
                        layer.effect: MultiEffect {
                            colorization: 1
                            colorizationColor: root.mediaExpanded ? root.mediaIconText : root.compactIconText
                        }
                    }
                    MouseArea {
                        id: prevMA
                        anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                        onClicked: if (root.player && root.player.canGoPrevious) root.player.previous()
                    }
                }

                // BOTÓN PLAY / PAUSE (Morfable de 40px a 56px)
                Rectangle {
                    id: playBtn
                    readonly property bool isPlaying: root.player && root.player.playbackState === MprisPlaybackState.Playing
                    readonly property real bSize: root.mediaExpanded ? Math.round(56 * root.scaleFactor) : Math.round(40 * root.scaleFactor)
                    Layout.preferredWidth: bSize
                    Layout.preferredHeight: bSize
                    radius: 10
                    color: root.mediaExpanded ? root.mediaAccent : Theme.color2
                    Layout.alignment: Qt.AlignVCenter

                    scale: playMA.pressed ? 0.92 : (playHov.hovered ? 1.06 : 1.0)

                    Behavior on Layout.preferredWidth {
                        enabled: Theme.animationsEnabled && !playerCard.skipAnim
                        SpringAnimation { spring: 10.0; damping: 0.65; mass: 1.0; epsilon: 1.0 }
                    }
                    Behavior on Layout.preferredHeight {
                        enabled: Theme.animationsEnabled && !playerCard.skipAnim
                        SpringAnimation { spring: 10.0; damping: 0.65; mass: 1.0; epsilon: 1.0 }
                    }
                    Behavior on color {
                        enabled: Theme.animationsEnabled
                        ColorAnimation { duration: 200 }
                    }
                    Behavior on scale {
                        enabled: Theme.animationsEnabled
                        NumberAnimation { duration: 120; easing.type: Easing.OutCubic }
                    }

                    HoverHandler { id: playHov }

                    Image {
                        anchors.centerIn: parent
                        source: playBtn.isPlaying ? Theme.iconsPath + "pause.svg" : Theme.iconsPath + "play.svg"
                        sourceSize: Qt.size(root.mediaExpanded ? 24 : 18, root.mediaExpanded ? 24 : 18)
                        width: root.mediaExpanded ? 24 : 18
                        height: root.mediaExpanded ? 24 : 18
                        layer.enabled: true
                        layer.effect: MultiEffect {
                            colorization: 1
                            colorizationColor: root.mediaExpanded ? root.mediaIconText : root.compactIconText
                        }
                    }
                    MouseArea {
                        id: playMA
                        anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                        onClicked: if (root.player && root.player.canTogglePlaying) root.player.togglePlaying()
                    }
                }

                // BOTÓN NEXT (Morfable de 40px a 56px)
                Rectangle {
                    id: nextBtn
                    readonly property real bSize: root.mediaExpanded ? Math.round(56 * root.scaleFactor) : Math.round(40 * root.scaleFactor)
                    Layout.preferredWidth: bSize
                    Layout.preferredHeight: bSize
                    radius: 10
                    color: root.mediaExpanded ? root.mediaAccent : Theme.color2
                    Layout.alignment: Qt.AlignVCenter

                    scale: nextMA.pressed ? 0.92 : (nextHov.hovered ? 1.06 : 1.0)

                    Behavior on Layout.preferredWidth {
                        enabled: Theme.animationsEnabled && !playerCard.skipAnim
                        SpringAnimation { spring: 10.0; damping: 0.65; mass: 1.0; epsilon: 1.0 }
                    }
                    Behavior on Layout.preferredHeight {
                        enabled: Theme.animationsEnabled && !playerCard.skipAnim
                        SpringAnimation { spring: 10.0; damping: 0.65; mass: 1.0; epsilon: 1.0 }
                    }
                    Behavior on color {
                        enabled: Theme.animationsEnabled
                        ColorAnimation { duration: 200 }
                    }
                    Behavior on scale {
                        enabled: Theme.animationsEnabled
                        NumberAnimation { duration: 120; easing.type: Easing.OutCubic }
                    }

                    HoverHandler { id: nextHov }

                    Image {
                        anchors.centerIn: parent
                        source: Theme.iconsPath + "skip-forward.svg"
                        sourceSize: Qt.size(root.mediaExpanded ? 24 : 18, root.mediaExpanded ? 24 : 18)
                        width: root.mediaExpanded ? 24 : 18
                        height: root.mediaExpanded ? 24 : 18
                        layer.enabled: true
                        layer.effect: MultiEffect {
                            colorization: 1
                            colorizationColor: root.mediaExpanded ? root.mediaIconText : root.compactIconText
                        }
                    }
                    MouseArea {
                        id: nextMA
                        anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                        onClicked: if (root.player && root.player.canGoNext) root.player.next()
                    }
                }

                // BOTÓN REPEAT (Solo expandido)
                Rectangle {
                    id: repeatBtn
                    readonly property bool active: root.player && root.player.loopState !== MprisLoopState.None
                    readonly property bool isTrack: root.player && root.player.loopState === MprisLoopState.Track
                    visible: opacity > 0
                    opacity: (root.mediaExpanded && root.player && root.player.loopSupported) ? 1 : 0
                    Layout.preferredWidth: root.mediaExpanded ? Math.round(44 * root.scaleFactor) : 0
                    Layout.preferredHeight: Math.round(44 * root.scaleFactor)
                    radius: 10
                    Layout.alignment: Qt.AlignVCenter
                    color: active ? root.mediaAccent : Qt.rgba(root.mediaAccent.r, root.mediaAccent.g, root.mediaAccent.b, 0.14)
                    border.color: active ? root.mediaAccent : Qt.rgba(root.mediaAccent.r, root.mediaAccent.g, root.mediaAccent.b, 0.35)
                    border.width: 1.5

                    scale: repeatMA.pressed ? 0.92 : (repeatHov.hovered ? 1.06 : 1.0)

                    Behavior on Layout.preferredWidth {
                        enabled: Theme.animationsEnabled && !playerCard.skipAnim
                        SpringAnimation { spring: 10.0; damping: 0.65; mass: 1.0; epsilon: 1.0 }
                    }
                    Behavior on opacity {
                        enabled: Theme.animationsEnabled
                        NumberAnimation { duration: 180 }
                    }
                    Behavior on color {
                        enabled: Theme.animationsEnabled
                        ColorAnimation { duration: 200; easing.type: Easing.OutCubic }
                    }
                    Behavior on border.color {
                        enabled: Theme.animationsEnabled
                        ColorAnimation { duration: 200; easing.type: Easing.OutCubic }
                    }
                    Behavior on scale {
                        enabled: Theme.animationsEnabled
                        NumberAnimation { duration: 120; easing.type: Easing.OutCubic }
                    }

                    HoverHandler { id: repeatHov }

                    readonly property color iconCol: active ? root.mediaIconText : root.mediaAccent
                    Behavior on iconCol { enabled: Theme.animationsEnabled; ColorAnimation { duration: 200 } }

                    // Icono Repeat estándar (fade + scale cross-dissolve)
                    Image {
                        anchors.centerIn: parent
                        source: Theme.iconsPath + "repeat.svg"
                        sourceSize: Qt.size(20, 20)
                        width: 20; height: 20
                        opacity: !repeatBtn.isTrack ? 1 : 0
                        scale: !repeatBtn.isTrack ? 1.0 : 0.65
                        Behavior on opacity { enabled: Theme.animationsEnabled; NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
                        Behavior on scale { enabled: Theme.animationsEnabled; NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
                        layer.enabled: true
                        layer.effect: MultiEffect {
                            colorization: 1
                            colorizationColor: repeatBtn.iconCol
                        }
                    }

                    // Icono Repeat One (fade + scale cross-dissolve)
                    Image {
                        anchors.centerIn: parent
                        source: Theme.iconsPath + "repeat-one.svg"
                        sourceSize: Qt.size(20, 20)
                        width: 20; height: 20
                        opacity: repeatBtn.isTrack ? 1 : 0
                        scale: repeatBtn.isTrack ? 1.0 : 0.65
                        Behavior on opacity { enabled: Theme.animationsEnabled; NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
                        Behavior on scale { enabled: Theme.animationsEnabled; NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
                        layer.enabled: true
                        layer.effect: MultiEffect {
                            colorization: 1
                            colorizationColor: repeatBtn.iconCol
                        }
                    }

                    MouseArea {
                        id: repeatMA
                        anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            if (!root.player || !root.player.loopSupported) return
                            if (root.player.loopState === MprisLoopState.None) root.player.loopState = MprisLoopState.Playlist
                            else if (root.player.loopState === MprisLoopState.Playlist) root.player.loopState = MprisLoopState.Track
                            else root.player.loopState = MprisLoopState.None
                        }
                    }
                }
            }
        }

        // Tap para expandir cuando está en modo compacto
        TapHandler {
            enabled: !root.mediaExpanded
            onTapped: root.mediaExpanded = true
        }
    }
}
