// VideoWallpaperService.qml — Estado y procesos en tiempo de ejecución para wallpapers de video.
// Las preferencias persistentes viven exclusivamente en WallpaperConfig (SSOT).

pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import CripertoShell 1.0

Singleton {
    id: root

    // Extensiones y rutas de caché / scripts (audio siempre muteado por diseño)
    readonly property var supportedVideoExtensions: ["mp4", "webm", "mkv", "mov", "m4v", "avi"]
    readonly property var supportedMediaExtensions: ["jpg", "jpeg", "png", "webp", "bmp", "gif", "mp4", "webm", "mkv", "mov", "m4v", "avi"]
    readonly property string _qsCacheRoot: (Quickshell.env("XDG_CACHE_HOME") || (Quickshell.env("HOME") + "/.cache")) + "/qs-wallpaper"
    readonly property string videoPosterCacheDir: _qsCacheRoot + "/video_posters"
    readonly property string videoOptimizedMapDir: _qsCacheRoot + "/video_optimized_map"
    readonly property string _shellDir: Quickshell.shellDir
        ? Quickshell.shellDir.toString().replace(/^file:\/\//, "")
        : ((Quickshell.env("XDG_CONFIG_HOME") || (Quickshell.env("HOME") + "/.config")) + "/quickshell/CripertoShell")
    readonly property string _videoThumbScript: _shellDir + "/scripts/runtime/wallpaper-video-thumb.sh"
    readonly property string _videoOptimizeScript: _shellDir + "/scripts/runtime/wallpaper-video-optimize.sh"
    readonly property string _wallpaperScriptPath: _shellDir + "/scripts/runtime/wallpaper.sh"

    property bool _destroyed: false
    property bool videoManualPaused: false
    property int posterCacheVersion: 0
    property int optimizedVersion: 0
    property bool videoOptimizing: false
    property string videoOptimizingPath: ""
    property string videoOptimizeError: ""
    property var videoMetaByPath: ({})
    property int videoMetaVersion: 0
    property var _thumbQueue: []
    property var _thumbInFlight: ({})
    property var _thumbFailed: ({})
    property var _activeVideoPlayers: ({})
    property var _monitorVideoSnapshots: ({})
    property var _lockVideoReadyScreens: ({})

    signal videoOptimized(string path, string optimizedPath)
    signal lockVideoReadyChanged(string screenName, bool ready)
    signal unlockVideoResumeRequested(string screenName, string path, real positionMs)

    function toggleVideoPause() {
        root.videoManualPaused = !root.videoManualPaused;
    }

    function cleanPath(filePath) {
        if (!filePath) return "";
        var s = String(filePath).trim();
        while (s.indexOf("file://") === 0) {
            s = s.substring(7);
        }
        return s;
    }

    function getFileExtension(filePath) {
        var clean = root.cleanPath(filePath);
        if (clean === "") return "";
        var slashIdx = clean.lastIndexOf("/");
        var name = slashIdx >= 0 ? clean.substring(slashIdx + 1) : clean;
        var dotIdx = name.lastIndexOf(".");
        if (dotIdx <= 0 || dotIdx === name.length - 1) return "";
        return name.substring(dotIdx + 1).toUpperCase();
    }

    function isVideoFile(filePath) {
        var ext = root.getFileExtension(filePath).toLowerCase();
        if (ext === "") return false;
        return root.supportedVideoExtensions.indexOf(ext) !== -1;
    }

    function getPosterPath(filePath) {
        var clean = root.cleanPath(filePath);
        if (clean === "") return "";
        if (!root.isVideoFile(clean)) return clean;
        return root.videoPosterCacheDir + "/" + Qt.md5(clean) + ".jpg";
    }

    function getPosterUrl(filePath) {
        var _v = root.posterCacheVersion;
        var p = root.getPosterPath(filePath);
        return p !== "" ? ("file://" + p) : "";
    }

    function retryPosterIfErrored(imgItem, rawPath) {
        if (!imgItem || !rawPath || !root.isVideoFile(rawPath) || imgItem.status !== Image.Error) return;
        var u = root.getPosterUrl(rawPath);
        if (u === "") return;
        var cur = imgItem.source ? imgItem.source.toString() : "";
        if (cur !== "" && cur !== u) return;
        imgItem.source = "";
        imgItem.source = u;
    }

    function getOptimizedMapPath(filePath) {
        var clean = root.cleanPath(filePath);
        if (clean === "" || !root.isVideoFile(clean)) return "";
        return root.videoOptimizedMapDir + "/" + Qt.md5(clean);
    }

    function ensureVideoPoster(filePath) {
        if (root._destroyed) return;
        var clean = root.cleanPath(filePath);
        if (clean === "" || !root.isVideoFile(clean)) return;
        if (root._thumbInFlight[clean] || root._thumbFailed[clean]) return;
        root._thumbInFlight[clean] = true;
        var q = root._thumbQueue.slice();
        q.push({ path: clean, force: false, refreshPalette: false });
        root._thumbQueue = q;
        root._pumpThumbQueue();
    }

    function regenerateVideoPoster(filePath, refreshPalette) {
        if (root._destroyed) return;
        var clean = root.cleanPath(filePath);
        if (clean === "" || !root.isVideoFile(clean)) return;
        delete root._thumbFailed[clean];
        root._thumbInFlight[clean] = true;
        var q = root._thumbQueue.slice();
        q.unshift({ path: clean, force: true, refreshPalette: !!refreshPalette });
        root._thumbQueue = q;
        root._pumpThumbQueue();
    }

    function _pumpThumbQueue() {
        if (root._destroyed || videoThumbProc.running || root._thumbQueue.length === 0) return;
        var q = root._thumbQueue.slice();
        var item = q.shift();
        root._thumbQueue = q;
        if (!item || !item.path) {
            root._pumpThumbQueue();
            return;
        }
        var args = ["nice", "-n", "19", root._videoThumbScript, item.path, "--pct", String(WallpaperConfig.videoPosterPercent)];
        if (item.force) args.push("--force");
        videoThumbProc.targetPath = item.path;
        videoThumbProc.refreshPaletteAfter = !!item.refreshPalette;
        videoThumbProc.command = args;
        videoThumbProc.running = true;
    }

    function probeVideoMeta(filePath) {
        if (root._destroyed) return;
        var clean = root.cleanPath(filePath);
        if (clean === "" || !root.isVideoFile(clean)) return;
        videoMetaProc.targetPath = clean;
        videoMetaProc.command = [root._videoThumbScript, clean, "--pct", String(WallpaperConfig.videoPosterPercent), "--print-meta"];
        videoMetaProc.running = false;
        videoMetaProc.running = true;
    }

    function optimizeVideoNow(filePath) {
        if (root._destroyed) return;
        var clean = root.cleanPath(filePath);
        if (clean === "" || !root.isVideoFile(clean)) return;
        root.videoOptimizing = true;
        root.videoOptimizingPath = clean;
        root.videoOptimizeError = "";
        videoOptimizeProc.targetPath = clean;
        videoOptimizeProc.outBuf = "";
        videoOptimizeProc.errBuf = "";
        videoOptimizeProc.command = [
            "nice", "-n", "19", root._videoOptimizeScript,
            clean,
            "--max-height", String(WallpaperConfig.videoMaxHeight || "0"),
            "--max-fps", String(WallpaperConfig.videoMaxFps || "0"),
            "--force"
        ];
        videoOptimizeProc.running = false;
        videoOptimizeProc.running = true;
    }

    function registerActiveVideoLayer(screenName, layerObj) {
        if (!screenName || !layerObj) return;
        root._activeVideoPlayers[screenName] = layerObj;
    }

    function unregisterActiveVideoLayer(screenName, layerObj) {
        if (!screenName) return;
        if (!layerObj || root._activeVideoPlayers[screenName] === layerObj) {
            delete root._activeVideoPlayers[screenName];
        }
    }

    function getLiveVideoPosition(screenName, expectedPath) {
        if (!screenName) return 0;
        var cleanExpected = root.cleanPath(expectedPath);
        var layer = root._activeVideoPlayers[screenName];
        if (layer && layer.isVideo && (cleanExpected === "" || root.cleanPath(layer.source) === cleanExpected)) {
            var livePos = Number(layer.currentPositionMs);
            if (!isNaN(livePos) && livePos >= 0) return Math.round(livePos);
        }
        var snap = root._monitorVideoSnapshots[screenName];
        if (snap && (cleanExpected === "" || snap.path === cleanExpected)) {
            return Math.max(0, Math.round(Number(snap.positionMs) || 0));
        }
        return 0;
    }

    function setLockVideoReady(screenName, ready) {
        if (!screenName) return;
        var nextReady = !!ready;
        var prevReady = !!root._lockVideoReadyScreens[screenName];
        if (prevReady === nextReady) return;
        var copy = Object.assign({}, root._lockVideoReadyScreens);
        if (nextReady) copy[screenName] = true;
        else delete copy[screenName];
        root._lockVideoReadyScreens = copy;
        root.lockVideoReadyChanged(screenName, nextReady);
    }

    function isLockVideoReady(screenName) {
        if (!screenName) return false;
        return !!root._lockVideoReadyScreens[screenName];
    }

    function prepareUnlockVideo(screenName, path, posMs) {
        if (!screenName) return;
        if (path && posMs !== undefined) {
            root.setMonitorVideoSnapshot(screenName, path, posMs);
        }
        root.setLockVideoReady(screenName, false);
        root.unlockVideoResumeRequested(screenName, root.cleanPath(path), Math.max(0, Math.round(Number(posMs) || 0)));
    }

    function setMonitorVideoSnapshot(screenName, path, posMs) {
        if (!screenName) return;
        var clean = root.cleanPath(path);
        root._monitorVideoSnapshots[screenName] = {
            path: clean,
            positionMs: Math.max(0, Math.round(Number(posMs) || 0)),
            timestampMs: Date.now()
        };
    }

    function getMonitorVideoSnapshot(screenName) {
        if (!screenName) return null;
        return root._monitorVideoSnapshots[screenName] || null;
    }

    Process {
        id: videoThumbProc
        property string targetPath: ""
        property bool refreshPaletteAfter: false
        command: ["/bin/sh", "-c", "true"]
        running: false
        onExited: exitCode => {
            if (root._destroyed) return;
            var p = videoThumbProc.targetPath;
            var doPal = videoThumbProc.refreshPaletteAfter;
            if (p !== "") delete root._thumbInFlight[p];
            if (exitCode === 0) {
                root.posterCacheVersion++;
                if (doPal && p !== "") {
                    Quickshell.execDetached(["env", "FORCE_WALLPAPER_COLOR=true", "FORCE_REGEN_POSTER=false", root._wallpaperScriptPath, "--theme-only", p]);
                }
            } else if (p !== "") {
                root._thumbFailed[p] = true;
            }
            root._pumpThumbQueue();
        }
    }

    Process {
        id: videoMetaProc
        property string targetPath: ""
        property string outBuf: ""
        command: ["/bin/sh", "-c", "true"]
        running: false
        onStarted: outBuf = ""
        stdout: SplitParser {
            onRead: line => {
                if (line && line.trim() !== "") videoMetaProc.outBuf = line.trim();
            }
        }
        onExited: exitCode => {
            if (root._destroyed) return;
            var p = videoMetaProc.targetPath;
            if (exitCode === 0 && p !== "" && videoMetaProc.outBuf !== "") {
                try {
                    var parsed = JSON.parse(videoMetaProc.outBuf);
                    var next = Object.assign({}, root.videoMetaByPath);
                    next[p] = parsed;
                    root.videoMetaByPath = next;
                    root.videoMetaVersion++;
                } catch (e) {}
            }
            videoMetaProc.outBuf = "";
        }
    }

    Process {
        id: videoOptimizeProc
        property string targetPath: ""
        property string outBuf: ""
        property string errBuf: ""
        command: ["/bin/sh", "-c", "true"]
        running: false
        onStarted: {
            outBuf = "";
            errBuf = "";
        }
        stdout: SplitParser {
            onRead: line => {
                if (line && line.trim() !== "") videoOptimizeProc.outBuf = line.trim();
            }
        }
        stderr: SplitParser {
            onRead: line => {
                if (line && line.trim() !== "") videoOptimizeProc.errBuf = line.trim();
            }
        }
        onExited: exitCode => {
            if (root._destroyed) return;
            var srcPath = videoOptimizeProc.targetPath;
            var optPath = videoOptimizeProc.outBuf;
            var errLine = videoOptimizeProc.errBuf;
            root.videoOptimizing = false;
            root.videoOptimizingPath = "";
            videoOptimizeProc.outBuf = "";
            videoOptimizeProc.errBuf = "";
            if (exitCode === 0) {
                root.videoOptimizeError = "";
                if (srcPath !== "" && optPath !== "") {
                    root.optimizedVersion++;
                    root.videoOptimized(srcPath, optPath);
                }
            } else {
                var fallback = I18n.t("config.wallpaper.video_optimize_failed", "No se pudo optimizar el video (código %1)").replace("%1", String(exitCode));
                root.videoOptimizeError = errLine !== "" ? errLine : fallback;
            }
        }
    }

    Component.onDestruction: {
        _destroyed = true;
        _activeVideoPlayers = ({});
        if (videoThumbProc.running) videoThumbProc.running = false;
        if (videoMetaProc.running) videoMetaProc.running = false;
        if (videoOptimizeProc.running) videoOptimizeProc.running = false;
    }
}
