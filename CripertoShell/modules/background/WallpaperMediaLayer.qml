// WallpaperMediaLayer.qml — Capa unificada imagen/video para Background y LockSurface.
// • Imágenes: cero overhead de QtMultimedia (el Loader no se activa).
// • Videos: 1 MediaPlayer + 1 VideoOutput con audio totalmente desactivado (activeAudioTrack: -1),
//   poster cacheado debajo para arranque instantáneo y fallback sin frame negro,
//   descarga opcional en pausa (unloadWhenPaused) y handoff caliente (seekAndResume).

import QtQuick
import QtMultimedia as QtMM
import Quickshell
import Quickshell.Io
import CripertoShell 1.0

Item {
    id: root

    property string source: ""
    property string fallbackPath: ""
    property string screenName: ""
    property bool videoAllowed: true
    property bool paused: false
    property bool unloadWhenPaused: false
    property bool suppressUnload: false
    property real playbackRate: 1.0
    property real initialPositionMs: 0
    property bool isHandoverSource: false
    property bool asynchronous: true
    property int maxSourceWidth: 3840
    property int maxSourceHeight: 2160
    property size sourceSize: Qt.size(Math.max(1, maxSourceWidth), Math.max(1, maxSourceHeight))
    property bool isEditMode: false

    // Compatibilidad con bindings de parallax y LockscreenObjectsLayer
    property bool useVertical: false
    property real _imgW: implicitWidth > 0 ? implicitWidth : 1920
    property real _imgH: implicitHeight > 0 ? implicitHeight : 1080
    property real _minScale: 1.0
    property real _centerX: 0.0
    property real _centerY: 0.0

    readonly property bool isVideo: WallpaperConfig.isVideoFile(root.source)
    readonly property string _cleanSource: WallpaperConfig.cleanPath(root.source)
    readonly property string _posterUrl: root._cleanSource !== "" ? WallpaperConfig.getPosterUrl(root._cleanSource) : ""
    readonly property alias posterItem: posterImg

    // Ruta optimizada opcional generada por wallpaper-video-optimize.sh
    property string _optimizedPath: ""
    readonly property string _optMapPath: (root.isVideo && WallpaperConfig.videoOptimizeMode === "auto_hw" && root._cleanSource !== "")
        ? WallpaperConfig.getOptimizedMapPath(root._cleanSource)
        : ""
    readonly property string _effectiveVideoUrl: {
        if (!root.isVideo || root._cleanSource === "") return "";
        if (WallpaperConfig.videoOptimizeMode === "auto_hw" && root._optimizedPath !== "") {
            return "file://" + root._optimizedPath;
        }
        return "file://" + root._cleanSource;
    }

    property bool _unloaded: false
    property bool _destroyed: false
    property int _posterFallbackStage: 0
    property string _registeredScreen: ""
    property real _savedPositionMs: root.initialPositionMs
    property bool _videoError: false
    property int _loadSeq: 0

    readonly property bool _shouldLoadVideo: root.isVideo && root.videoAllowed && WallpaperConfig.videoEnabled && !root._unloaded && !root._videoError && root._effectiveVideoUrl !== ""
    readonly property bool videoFrameReady: videoLoader.item
        ? (videoLoader.item.frameReady && videoLoader.item.frameSource === root._effectiveVideoUrl && root._effectiveVideoUrl !== "")
        : false
    readonly property real currentPositionMs: videoLoader.item ? videoLoader.item.currentPosition : root._savedPositionMs

    // Estado compatible con QQuickImage.status (Ready apenas carga poster o primer frame)
    readonly property int status: {
        if (root.source === "") return Image.Null;
        if (root.isVideo && root.videoFrameReady) return Image.Ready;
        return posterImg.status;
    }

    readonly property real implicitWidth: {
        if (videoLoader.item && root.videoFrameReady && videoLoader.item.videoW > 0) return videoLoader.item.videoW;
        return posterImg.implicitWidth;
    }
    readonly property real implicitHeight: {
        if (videoLoader.item && root.videoFrameReady && videoLoader.item.videoH > 0) return videoLoader.item.videoH;
        return posterImg.implicitHeight;
    }

    signal firstFrameReady()

    function seekAndResume(targetPosMs) {
        unloadTimer.stop();
        var pos = Math.max(0, Math.round(Number(targetPosMs) || 0));
        root._savedPositionMs = pos;
        if (root._unloaded) {
            root._unloaded = false;
            return;
        }
        if (videoLoader.item && typeof videoLoader.item.seekAndPlay === "function") {
            videoLoader.item.seekAndPlay(pos);
        }
    }

    function _syncRegistration() {
        if (root._destroyed) return;
        var shouldRegister = root.isHandoverSource && root.screenName !== "" && root.isVideo && root.videoAllowed;
        if (root._registeredScreen !== "" && (root._registeredScreen !== root.screenName || !shouldRegister)) {
            WallpaperConfig.unregisterActiveVideoLayer(root._registeredScreen, root);
            root._registeredScreen = "";
        }
        if (shouldRegister) {
            WallpaperConfig.registerActiveVideoLayer(root.screenName, root);
            root._registeredScreen = root.screenName;
        }
    }

    function _saveSnapshot() {
        if (root.isHandoverSource && root.screenName !== "" && root.isVideo && root._cleanSource !== "") {
            var pos = videoLoader.item ? videoLoader.item.currentPosition : root._savedPositionMs;
            root._savedPositionMs = pos;
            WallpaperConfig.setMonitorVideoSnapshot(root.screenName, root._cleanSource, pos);
        }
    }

    onSourceChanged: {
        root._videoError = false;
        root._posterFallbackStage = 0;
        root._savedPositionMs = root.initialPositionMs;
        root._optimizedPath = "";
        root._loadSeq++;
        if (root._unloaded && root.isVideo && !root.paused) {
            root._unloaded = false;
        }
        if (root._optMapPath !== "") {
            optMapFile.reload();
        }
        root._syncRegistration();
    }

    on_OptMapPathChanged: {
        root._optimizedPath = "";
        if (root._optMapPath !== "") {
            optMapFile.reload();
        }
    }

    onIsHandoverSourceChanged: root._syncRegistration()
    onScreenNameChanged: root._syncRegistration()
    onVideoAllowedChanged: root._syncRegistration()

    onPausedChanged: {
        if (root.paused) {
            root._saveSnapshot();
            if (root.unloadWhenPaused && !root.suppressUnload && root.isVideo) {
                unloadTimer.restart();
            }
        } else {
            unloadTimer.stop();
            if (root._unloaded) {
                root._unloaded = false;
            }
        }
    }

    onUnloadWhenPausedChanged: {
        if (!root.unloadWhenPaused) {
            unloadTimer.stop();
            if (root._unloaded) root._unloaded = false;
        } else if (root.paused && !root.suppressUnload && root.isVideo) {
            unloadTimer.restart();
        }
    }

    onSuppressUnloadChanged: {
        if (root.suppressUnload) {
            unloadTimer.stop();
        } else if (root.paused && root.unloadWhenPaused && root.isVideo) {
            unloadTimer.restart();
        }
    }

    Connections {
        target: WallpaperConfig
        function onOptimizedVersionChanged() {
            if (root._optMapPath !== "") {
                optMapFile.reload();
            }
        }
        function onVideoOptimized(srcPath, optPath) {
            if (WallpaperConfig.cleanPath(srcPath) === root._cleanSource && WallpaperConfig.videoOptimizeMode === "auto_hw") {
                if (optPath && optPath !== root._cleanSource) {
                    root._optimizedPath = optPath;
                }
            }
        }
    }

    FileView {
        id: optMapFile
        path: root._optMapPath
        preload: root._optMapPath !== ""
        watchChanges: root._optMapPath !== ""
        printErrors: false
        onLoaded: {
            var p = "";
            try { p = (text() || "").trim(); } catch (e) {}
            if (p !== "" && p !== root._cleanSource) {
                root._optimizedPath = p;
            } else {
                root._optimizedPath = "";
            }
        }
        onLoadFailed: {
            root._optimizedPath = "";
        }
        onFileChanged: {
            if (root._optMapPath !== "") reload();
        }
    }

    Timer {
        id: unloadTimer
        interval: 2000
        repeat: false
        onTriggered: {
            if (root.paused && root.unloadWhenPaused && !root.suppressUnload && root.isVideo) {
                root._saveSnapshot();
                root._unloaded = true;
            }
        }
    }

    // Capa base: imagen directa, poster cacheado, backup en .local o wallpaper default (nunca pantalla negra)
    Image {
        id: posterImg
        anchors.fill: parent
        source: {
            if (root._posterFallbackStage === 0) return root._posterUrl;
            if (root._posterFallbackStage === 1 && root.fallbackPath !== "") return "file://" + root.fallbackPath;
            if (root._posterFallbackStage >= 2) return Qt.resolvedUrl("../../assets/default-wallpaper.jpg");
            return "";
        }
        fillMode: Image.PreserveAspectCrop
        asynchronous: root.asynchronous
        smooth: true
        cache: false
        mipmap: false
        sourceSize: root.sourceSize

        onStatusChanged: {
            if (status === Image.Error && root.source !== "") {
                if (root._posterFallbackStage === 0) {
                    if (root.isVideo && root._cleanSource !== "") {
                        WallpaperConfig.ensureVideoPoster(root._cleanSource);
                    }
                    if (root.fallbackPath !== "" && ("file://" + root.fallbackPath) !== root._posterUrl) {
                        root._posterFallbackStage = 1;
                    } else {
                        root._posterFallbackStage = 2;
                    }
                } else if (root._posterFallbackStage === 1) {
                    root._posterFallbackStage = 2;
                }
            }
        }
    }

    Connections {
        target: WallpaperConfig
        function onPosterCacheVersionChanged() {
            if (!root.isVideo) return;
            if (root._posterFallbackStage > 0) {
                root._posterFallbackStage = 0;
            } else {
                WallpaperConfig.retryPosterIfErrored(posterImg, root._cleanSource);
            }
        }
    }

    // Cargador bajo demanda de QtMultimedia (solo se instancia cuando hay un video activo)
    Loader {
        id: videoLoader
        active: root._shouldLoadVideo
        sourceComponent: videoComponent
        anchors.fill: parent
        z: 1

        onStatusChanged: {
            if (status === Loader.Ready && root.isHandoverSource) {
                root._syncRegistration();
            }
        }
    }

    Component {
        id: videoComponent

        Item {
            id: vidWrap
            anchors.fill: parent

            property bool frameReady: false
            property string frameSource: ""
            property bool _seekApplied: false
            readonly property real currentPosition: player.position
            readonly property real videoW: vo.sourceRect.width > 0 ? vo.sourceRect.width : 0
            readonly property real videoH: vo.sourceRect.height > 0 ? vo.sourceRect.height : 0

            function _markFrameReady() {
                if (root._effectiveVideoUrl === "" || player.source.toString() !== root._effectiveVideoUrl) return;
                if (!vidWrap.frameReady || vidWrap.frameSource !== root._effectiveVideoUrl) {
                    vidWrap.frameSource = root._effectiveVideoUrl;
                    vidWrap.frameReady = true;
                    root.firstFrameReady();
                }
            }

            function seekAndPlay(posMs) {
                if (root._destroyed) return;
                if (player.duration > 0 && Math.abs(player.position - posMs) > 120) {
                    player.position = Math.min(posMs, Math.max(0, player.duration - 100));
                }
                if (!root.paused && player.playbackState !== QtMM.MediaPlayer.PlayingState) {
                    player.play();
                }
            }

            function _applyPlaybackState() {
                if (root._destroyed) return;
                if (root.paused) {
                    if (player.playbackState === QtMM.MediaPlayer.PlayingState) {
                        root._savedPositionMs = player.position;
                        player.pause();
                    }
                } else {
                    if (player.playbackState !== QtMM.MediaPlayer.PlayingState) {
                        player.play();
                    }
                }
            }

            Connections {
                target: root
                function on_EffectiveVideoUrlChanged() {
                    seekReadyFallbackTimer.stop();
                    vidWrap.frameReady = false;
                    vidWrap.frameSource = "";
                    vidWrap._seekApplied = false;
                }
                function onPausedChanged() {
                    vidWrap._applyPlaybackState();
                }
                function onPlaybackRateChanged() {
                    if (player.playbackRate !== root.playbackRate) {
                        player.playbackRate = root.playbackRate;
                    }
                }
            }

            Timer {
                id: seekReadyFallbackTimer
                interval: 120
                repeat: false
                onTriggered: {
                    if (!root._destroyed && root._effectiveVideoUrl !== "" && player.source.toString() === root._effectiveVideoUrl && player.hasVideo) {
                        vidWrap._markFrameReady();
                    }
                }
            }

            QtMM.MediaPlayer {
                id: player
                source: root._effectiveVideoUrl
                loops: QtMM.MediaPlayer.Infinite
                // Audio completamente deshabilitado: evita decodificar pista de audio y resampler
                activeAudioTrack: -1
                playbackRate: root.playbackRate
                videoOutput: vo

                onMediaStatusChanged: {
                    if (root._effectiveVideoUrl === "" || player.source.toString() !== root._effectiveVideoUrl) return;
                    if (mediaStatus === QtMM.MediaPlayer.LoadedMedia || mediaStatus === QtMM.MediaPlayer.BufferedMedia) {
                        var didSeek = false;
                        if (!vidWrap._seekApplied && root._savedPositionMs > 50 && duration > 0) {
                            vidWrap._seekApplied = true;
                            player.position = Math.min(root._savedPositionMs, Math.max(0, duration - 100));
                            didSeek = true;
                        }
                        vidWrap._applyPlaybackState();
                        if (hasVideo) {
                            if (didSeek) {
                                seekReadyFallbackTimer.restart();
                            } else {
                                vidWrap._markFrameReady();
                            }
                        }
                    } else if (mediaStatus === QtMM.MediaPlayer.InvalidMedia) {
                        console.warn("[WallpaperMediaLayer] InvalidMedia:", root._effectiveVideoUrl);
                        root._videoError = true;
                    }
                }

                onPositionChanged: (pos) => {
                    if (root._effectiveVideoUrl === "" || player.source.toString() !== root._effectiveVideoUrl) return;
                    if (vidWrap._seekApplied && !vidWrap.frameReady && hasVideo && Math.abs(pos - Math.min(root._savedPositionMs, Math.max(0, duration - 100))) < 250) {
                        seekReadyFallbackTimer.stop();
                        vidWrap._markFrameReady();
                    }
                }

                onHasVideoChanged: {
                    if (root._effectiveVideoUrl === "" || player.source.toString() !== root._effectiveVideoUrl) return;
                    if (hasVideo && mediaStatus >= QtMM.MediaPlayer.LoadedMedia && (!root._savedPositionMs || vidWrap._seekApplied)) {
                        vidWrap._markFrameReady();
                    }
                }

                onErrorOccurred: (error, errorString) => {
                    console.warn("[WallpaperMediaLayer] MediaPlayer error:", error, errorString, root._effectiveVideoUrl);
                    if (root._optimizedPath !== "" && root._effectiveVideoUrl.indexOf(root._optimizedPath) !== -1) {
                        root._optimizedPath = "";
                        return;
                    }
                    root._videoError = true;
                }

                Component.onCompleted: {
                    vidWrap._applyPlaybackState();
                }
            }

            QtMM.VideoOutput {
                id: vo
                anchors.fill: parent
                fillMode: QtMM.VideoOutput.PreserveAspectCrop
                endOfStreamPolicy: QtMM.VideoOutput.KeepLastFrame
                opacity: (vidWrap.frameReady && vidWrap.frameSource === root._effectiveVideoUrl) ? 1.0 : 0.0

                Behavior on opacity {
                    enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                        && vidWrap.frameReady && vidWrap.frameSource === root._effectiveVideoUrl
                    NumberAnimation { duration: 160; easing.type: Easing.OutCubic }
                }
            }

            Component.onDestruction: {
                seekReadyFallbackTimer.stop();
                if (root.isHandoverSource && root.screenName !== "" && root.isVideo && root._cleanSource !== "") {
                    root._savedPositionMs = player.position;
                    WallpaperConfig.setMonitorVideoSnapshot(root.screenName, root._cleanSource, player.position);
                }
                player.stop();
                player.source = "";
            }
        }
    }

    Component.onCompleted: root._syncRegistration()

    Component.onDestruction: {
        root._destroyed = true;
        unloadTimer.stop();
        root._saveSnapshot();
        if (root._registeredScreen !== "") {
            WallpaperConfig.unregisterActiveVideoLayer(root._registeredScreen, root);
        }
        if (root.screenName !== "" && root.screenName !== root._registeredScreen) {
            WallpaperConfig.unregisterActiveVideoLayer(root.screenName, root);
        }
        root._registeredScreen = "";
    }
}
