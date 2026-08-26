// ─────────────────────────────────────────────────────────────────────────────
// LockMediaPlayer.qml — Reproductor MPRIS (modo compacto + modo expandido fluido)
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

    // ── 1. WIDGET COMPACTO (En reposo) ──
    Item {
        id: compactBox
        x: (parent.width - width) / 2
        y: (parent.height - Math.round(370 * root.scaleFactor)) / 2 + Math.round(370 * root.scaleFactor) + Math.round(100 * root.scaleFactor)
        width: root.compactWidth
        height: root.compactHeight
        visible: root.hasPlayer && opacity > 0
        opacity: (root.hasPlayer && !root.mediaExpanded) ? 1 : 0

        Behavior on opacity {
            enabled: Theme.animationsEnabled
            NumberAnimation { duration: 400; easing.type: Easing.OutCubic }
        }

        // Fondo blur
        ClippingRectangle {
            anchors.fill: parent
            radius: 16
            color: "transparent"
            Image {
                source: root.wallpaperPath
                fillMode: Image.PreserveAspectCrop
                sourceSize: root.wallpaperRef ? root.wallpaperRef.sourceSize : undefined
                smooth: true
                visible: root.wallpaperRef !== null
                x: root.wallpaperRef ? (root.wallpaperRef.x - compactBox.x) : 0
                y: root.wallpaperRef ? (root.wallpaperRef.y - compactBox.y) : 0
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

        Rectangle {
            anchors.fill: parent
            radius: 16
            color: Qt.hsva(Theme.surface.hsvHue,
                           Math.min(1, Theme.surface.hsvSaturation),
                           Theme.surface.hsvValue + 0.1,
                           0.5)
        }

        RowLayout {
            anchors {
                fill: parent
                leftMargin: Math.round(14 * root.scaleFactor)
                rightMargin: Math.round(14 * root.scaleFactor)
                topMargin: Math.round(10 * root.scaleFactor)
                bottomMargin: Math.round(10 * root.scaleFactor)
            }
            spacing: Math.round(14 * root.scaleFactor)
            z: 2

            // Espacio reservado para la portada flotante compacta
            Item {
                id: compactCoverPlaceholder
                Layout.preferredWidth: root.compactCoverSize
                Layout.preferredHeight: root.compactCoverSize
                Layout.alignment: Qt.AlignVCenter
            }

            // Título y artista con marquee
            ColumnLayout {
                Layout.fillWidth: true
                Layout.minimumWidth: 50
                Layout.alignment: Qt.AlignVCenter
                spacing: 2

                Item {
                    id: titleClip
                    Layout.fillWidth: true
                    height: titleA.implicitHeight
                    clip: true
                    readonly property bool overflows: titleA.implicitWidth > titleClip.width
                    readonly property real gap: 48
                    readonly property real stride: titleA.implicitWidth + gap
                    property real offset: 0

                    SequentialAnimation on offset {
                        running: titleClip.overflows && !root.mediaExpanded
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
                        x: titleClip.offset
                        text: root.player ? (root.player.trackTitle || I18n.t("common.states.untitled")) : ""
                        color: Theme.text
                        font {
                            pixelSize: Math.round(14 * root.scaleFactor)
                            family: Theme.fontFamilyRounded
                        }
                    }
                    Text {
                        x: titleClip.offset + titleClip.stride
                        visible: titleClip.overflows
                        text: titleA.text; color: titleA.color; font: titleA.font
                    }
                }

                Item {
                    id: artistClip
                    Layout.fillWidth: true
                    height: artistA.implicitHeight
                    clip: true
                    readonly property bool overflows: artistA.implicitWidth > artistClip.width
                    readonly property real gap: 48
                    readonly property real stride: artistA.implicitWidth + gap
                    property real offset: 0

                    SequentialAnimation on offset {
                        running: artistClip.overflows && !root.mediaExpanded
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
                        x: artistClip.offset
                        text: root.player ? (root.player.trackArtist || "") : ""
                        color: Theme.text
                        opacity: 0.6
                        font {
                            pixelSize: Math.round(12 * root.scaleFactor)
                            family: Theme.fontFamilyRounded
                        }
                    }
                    Text {
                        x: artistClip.offset + artistClip.stride
                        visible: artistClip.overflows
                        text: artistA.text; color: artistA.color; opacity: artistA.opacity; font: artistA.font
                    }
                }
            }

            // Controles compactos
            RowLayout {
                Layout.alignment: Qt.AlignVCenter
                spacing: Math.round(6 * root.scaleFactor)

                Rectangle {
                    width: Math.round(40 * root.scaleFactor)
                    height: Math.round(40 * root.scaleFactor)
                    radius: 10
                    color: Theme.color2
                    Layout.alignment: Qt.AlignVCenter
                    Image {
                        anchors.centerIn: parent
                        source: Theme.iconsPath + "skip-back.svg"
                        sourceSize: Qt.size(18, 18)
                        width: 18; height: 18
                        layer.enabled: true
                        layer.effect: MultiEffect { colorization: 1; colorizationColor: root.compactIconText }
                    }
                    MouseArea {
                        anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                        onClicked: if (root.player && root.player.canGoPrevious) root.player.previous()
                    }
                }

                Rectangle {
                    id: compactPlayBtn
                    readonly property bool isPlaying: root.player && root.player.playbackState === MprisPlaybackState.Playing
                    width: Math.round(40 * root.scaleFactor)
                    height: Math.round(40 * root.scaleFactor)
                    radius: 10
                    color: Theme.color2
                    Layout.alignment: Qt.AlignVCenter
                    Image {
                        anchors.centerIn: parent
                        source: compactPlayBtn.isPlaying ? Theme.iconsPath + "pause.svg" : Theme.iconsPath + "play.svg"
                        sourceSize: Qt.size(18, 18)
                        width: 18; height: 18
                        layer.enabled: true
                        layer.effect: MultiEffect { colorization: 1; colorizationColor: root.compactIconText }
                    }
                    MouseArea {
                        anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                        onClicked: if (root.player && root.player.canTogglePlaying) root.player.togglePlaying()
                    }
                }

                Rectangle {
                    width: Math.round(40 * root.scaleFactor)
                    height: Math.round(40 * root.scaleFactor)
                    radius: 10
                    color: Theme.color2
                    Layout.alignment: Qt.AlignVCenter
                    Image {
                        anchors.centerIn: parent
                        source: Theme.iconsPath + "skip-forward.svg"
                        sourceSize: Qt.size(18, 18)
                        width: 18; height: 18
                        layer.enabled: true
                        layer.effect: MultiEffect { colorization: 1; colorizationColor: root.compactIconText }
                    }
                    MouseArea {
                        anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                        onClicked: if (root.player && root.player.canGoNext) root.player.next()
                    }
                }
            }
        }

        TapHandler {
            enabled: !root.mediaExpanded
            onTapped: root.mediaExpanded = true
        }
    }

    // ── 2. ZONAS DE CIERRE (Dismiss tap areas) ──
    MouseArea {
        anchors.fill: parent
        z: 5
        visible: root.mediaExpanded
        enabled: root.mediaExpanded
        onClicked: root.mediaExpanded = false
    }

    // ── 3. PANEL EXPANDIDO ──
    Item {
        id: expandedPanel
        z: 6

        readonly property real expandedX: (parent.width - width) / 2
        readonly property real expandedY: (parent.height - height) / 2 - Math.round(30 * root.scaleFactor)

        x: expandedX
        y: expandedY
        width: root.expandedWidth
        height: root.expandedHeight
        visible: opacity > 0
        opacity: root.mediaExpanded ? 1 : 0

        Behavior on opacity {
            enabled: Theme.animationsEnabled
            NumberAnimation { duration: 300; easing.type: Easing.OutCubic }
        }

        // Fondo blur a tamaño completo del panel expandido
        ClippingRectangle {
            anchors.fill: parent
            radius: 20
            color: "transparent"
            Image {
                source: root.wallpaperPath
                fillMode: Image.PreserveAspectCrop
                sourceSize: root.wallpaperRef ? root.wallpaperRef.sourceSize : undefined
                smooth: true
                visible: root.wallpaperRef !== null
                x: root.wallpaperRef ? (root.wallpaperRef.x - expandedPanel.x) : 0
                y: root.wallpaperRef ? (root.wallpaperRef.y - expandedPanel.y) : 0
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

        Rectangle {
            anchors.fill: parent
            radius: 20
            color: Qt.hsva(Theme.surface.hsvHue,
                           Math.min(1, Theme.surface.hsvSaturation),
                           Theme.surface.hsvValue + 0.1,
                           0.5)
        }

        TapHandler { /* Consume clicks dentro del panel */ }

        ColumnLayout {
            anchors {
                top: parent.top
                bottom: parent.bottom
                left: parent.left
                right: parent.right
                topMargin: Math.round(28 * root.scaleFactor)
                bottomMargin: Math.round(100 * root.scaleFactor)
                leftMargin: Math.round(28 * root.scaleFactor)
                rightMargin: Math.round(28 * root.scaleFactor)
            }
            spacing: 4
            opacity: root.mediaExpanded ? 1 : 0
            Behavior on opacity {
                enabled: Theme.animationsEnabled
                NumberAnimation { duration: 180 }
            }

            // Espacio reservado para la portada flotante
            Item {
                id: coverPlaceholder
                Layout.alignment: Qt.AlignHCenter
                Layout.preferredWidth: root.expandedCoverSize
                Layout.preferredHeight: root.expandedCoverSize
                Layout.bottomMargin: Math.round(12 * root.scaleFactor)
            }

            // Título con marquee
            Item {
                id: expandedTitleClip
                Layout.fillWidth: true
                height: expandedTitleA.implicitHeight
                clip: true
                readonly property bool overflows: expandedTitleA.implicitWidth > expandedTitleClip.width
                readonly property real gap: 64
                readonly property real stride: expandedTitleA.implicitWidth + gap
                property real offset: 0

                SequentialAnimation on offset {
                    running: expandedTitleClip.overflows && root.mediaExpanded
                    loops: GamemodeService.gamemodeActive ? 0 : Animation.Infinite
                    PauseAnimation { duration: 1500 }
                    NumberAnimation {
                        from: 0; to: -expandedTitleClip.stride
                        duration: expandedTitleClip.stride * 10
                        easing.type: Easing.Linear
                    }
                }

                Text {
                    id: expandedTitleA
                    x: expandedTitleClip.overflows ? expandedTitleClip.offset : (expandedTitleClip.width - implicitWidth) / 2
                    text: root.player ? (root.player.trackTitle || I18n.t("common.states.untitled")) : ""
                    color: Theme.text
                    font {
                        pixelSize: Math.round(20 * root.scaleFactor)
                        bold: true
                        family: Theme.fontFamilyRounded
                    }
                    onTextChanged: expandedTitleClip.offset = 0
                }
                Text {
                    x: expandedTitleClip.overflows ? expandedTitleClip.offset : (expandedTitleClip.width - implicitWidth) / 2 + expandedTitleClip.stride
                    visible: expandedTitleClip.overflows
                    text: expandedTitleA.text; color: expandedTitleA.color; font: expandedTitleA.font
                }
            }

            // Artista
            Text {
                Layout.fillWidth: true
                text: root.player ? (root.player.trackArtist || "") : ""
                color: Theme.text
                opacity: 0.6
                font {
                    pixelSize: Math.round(14 * root.scaleFactor)
                    family: Theme.fontFamilyRounded
                }
                horizontalAlignment: Text.AlignHCenter
                elide: Text.ElideRight
            }

            // ── Barra de progreso + Tiempos ──
            ColumnLayout {
                Layout.fillWidth: true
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

        // ── Controles Expandidos Anclados al Bottom ──
        RowLayout {
            anchors {
                bottom: parent.bottom
                bottomMargin: Math.round(24 * root.scaleFactor)
                horizontalCenter: parent.horizontalCenter
            }
            spacing: Math.round(16 * root.scaleFactor)
            z: 2

            // Shuffle
            Rectangle {
                readonly property bool active: root.player && root.player.shuffle
                visible: root.player && root.player.shuffleSupported
                width: Math.round(44 * root.scaleFactor)
                height: Math.round(44 * root.scaleFactor)
                radius: 10
                Layout.alignment: Qt.AlignVCenter
                color: active ? root.mediaAccent : Qt.rgba(root.mediaAccent.r, root.mediaAccent.g, root.mediaAccent.b, 0.14)
                border.color: active ? root.mediaAccent : Qt.rgba(root.mediaAccent.r, root.mediaAccent.g, root.mediaAccent.b, 0.35)
                border.width: 1.5

                Image {
                    anchors.centerIn: parent
                    source: Theme.iconsPath + "shuffle.svg"
                    sourceSize: Qt.size(20, 20)
                    width: 20; height: 20
                    layer.enabled: true
                    layer.effect: MultiEffect {
                        colorization: 1
                        colorizationColor: parent.active ? root.mediaIconText : root.mediaAccent
                    }
                }
                MouseArea {
                    anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                    onClicked: if (root.player && root.player.shuffleSupported) root.player.shuffle = !root.player.shuffle
                }
            }

            // Previous
            Rectangle {
                width: Math.round(56 * root.scaleFactor)
                height: Math.round(56 * root.scaleFactor)
                radius: 10
                color: root.mediaAccent
                Image {
                    anchors.centerIn: parent
                    source: Theme.iconsPath + "skip-back.svg"
                    sourceSize: Qt.size(24, 24)
                    width: 24; height: 24
                    layer.enabled: true
                    layer.effect: MultiEffect { colorization: 1; colorizationColor: root.mediaIconText }
                }
                MouseArea {
                    anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                    onClicked: if (root.player && root.player.canGoPrevious) root.player.previous()
                }
            }

            // Play / Pause
            Rectangle {
                id: expPlayBtn
                readonly property bool isPlaying: root.player && root.player.playbackState === MprisPlaybackState.Playing
                width: Math.round(56 * root.scaleFactor)
                height: Math.round(56 * root.scaleFactor)
                radius: 10
                color: root.mediaAccent
                Image {
                    anchors.centerIn: parent
                    source: expPlayBtn.isPlaying ? Theme.iconsPath + "pause.svg" : Theme.iconsPath + "play.svg"
                    sourceSize: Qt.size(24, 24)
                    width: 24; height: 24
                    layer.enabled: true
                    layer.effect: MultiEffect { colorization: 1; colorizationColor: root.mediaIconText }
                }
                MouseArea {
                    anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                    onClicked: if (root.player && root.player.canTogglePlaying) root.player.togglePlaying()
                }
            }

            // Next
            Rectangle {
                width: Math.round(56 * root.scaleFactor)
                height: Math.round(56 * root.scaleFactor)
                radius: 10
                color: root.mediaAccent
                Image {
                    anchors.centerIn: parent
                    source: Theme.iconsPath + "skip-forward.svg"
                    sourceSize: Qt.size(24, 24)
                    width: 24; height: 24
                    layer.enabled: true
                    layer.effect: MultiEffect { colorization: 1; colorizationColor: root.mediaIconText }
                }
                MouseArea {
                    anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                    onClicked: if (root.player && root.player.canGoNext) root.player.next()
                }
            }

            // Repeat
            Rectangle {
                readonly property bool active: root.player && root.player.loopState !== MprisLoopState.None
                readonly property bool isTrack: root.player && root.player.loopState === MprisLoopState.Track
                visible: root.player && root.player.loopSupported
                width: Math.round(44 * root.scaleFactor)
                height: Math.round(44 * root.scaleFactor)
                radius: 10
                Layout.alignment: Qt.AlignVCenter
                color: active ? root.mediaAccent : Qt.rgba(root.mediaAccent.r, root.mediaAccent.g, root.mediaAccent.b, 0.14)
                border.color: active ? root.mediaAccent : Qt.rgba(root.mediaAccent.r, root.mediaAccent.g, root.mediaAccent.b, 0.35)
                border.width: 1.5

                Image {
                    anchors.centerIn: parent
                    source: parent.isTrack ? Theme.iconsPath + "repeat-one.svg" : Theme.iconsPath + "repeat.svg"
                    sourceSize: Qt.size(20, 20)
                    width: 20; height: 20
                    layer.enabled: true
                    layer.effect: MultiEffect {
                        colorization: 1
                        colorizationColor: parent.active ? root.mediaIconText : root.mediaAccent
                    }
                }
                MouseArea {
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

    // ── 4. PORTADA FLOTANTE ANIMADA (Interpola entre compacto y expandido) ──
    Item {
        id: floatingCover
        z: 7
        visible: root.hasPlayer

        readonly property real cX: compactBox.x + Math.round(14 * root.scaleFactor)
        readonly property real cY: compactBox.y + (compactBox.height - cS) / 2
        readonly property real cS: root.compactCoverSize

        readonly property real eS: root.expandedCoverSize
        readonly property real eX: expandedPanel.x + (expandedPanel.width - eS) / 2
        readonly property real eY: expandedPanel.y + Math.round(28 * root.scaleFactor)

        x: root.mediaExpanded ? eX : cX
        y: root.mediaExpanded ? eY : cY
        width: root.mediaExpanded ? eS : cS
        height: root.mediaExpanded ? eS : cS
        opacity: 0

        property bool skipAnim: true

        Timer {
            id: coverInitTimer
            interval: 200
            running: true
            repeat: false
            onTriggered: {
                floatingCover.skipAnim = false
                coverFadeIn.start()
            }
        }

        NumberAnimation on opacity {
            id: coverFadeIn
            running: false
            from: 0; to: 1
            duration: 200
            easing.type: Easing.OutCubic
        }

        Behavior on x {
            enabled: Theme.animationsEnabled && !floatingCover.skipAnim
            SpringAnimation { spring: 10.0; damping: 0.65; mass: 1.0; epsilon: 2.0 }
        }
        Behavior on y {
            enabled: Theme.animationsEnabled && !floatingCover.skipAnim
            SpringAnimation { spring: 10.0; damping: 0.65; mass: 1.0; epsilon: 2.0 }
        }
        Behavior on width {
            enabled: Theme.animationsEnabled && !floatingCover.skipAnim
            SpringAnimation { spring: 10.0; damping: 0.65; mass: 1.0; epsilon: 2.0 }
        }
        Behavior on height {
            enabled: Theme.animationsEnabled && !floatingCover.skipAnim
            SpringAnimation { spring: 10.0; damping: 0.65; mass: 1.0; epsilon: 2.0 }
        }

        ClippingRectangle {
            anchors.fill: parent
            radius: root.mediaExpanded ? 16 : 10
            Behavior on radius {
                enabled: Theme.animationsEnabled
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
}
