import QtQuick
import Quickshell
import Quickshell.Wayland
import Quickshell.Hyprland
import CripertoShell 1.0

Item {
    id: root

    // Entradas públicas
    property bool enabled: true
    property bool active: false
    property var targetScreen: null
    property real pillX: 0
    property real pillY: 0
    property real pillWidth: 560
    property real pillHeight: 56
    property real bgOpacity: 0.75
    property color cardColor: Theme.surface
    property string triggerKey: ""

    // Umbrales WCAG de contraste con histéresis para evitar parpadeos
    // (< 2.60: texto 14px empieza a perder legibilidad para el ojo humano; >= 2.95: vuelve a modo normal)
    property real activateContrastRatio: 2.60
    property real deactivateContrastRatio: 2.95
    property int pollIntervalMs: 2000 // 0.5 FPS periódico mientras está abierto
    property int reactiveThrottleMs: 450

    // Salidas reactivas
    property bool isBrightBackdrop: false
    property real lastContrastRatio: 21.0

    readonly property bool monitoringEnabled: enabled && active && bgOpacity < 0.70 && !GamemodeService.gamemodeActive

    width: 32
    height: 32
    opacity: 0.01
    visible: monitoringEnabled
    z: -100

    readonly property string _runtimeDir: Quickshell.env("XDG_RUNTIME_DIR") || ("/tmp/qs-runtime-" + (Quickshell.env("USER") || "user"))
    readonly property string _instanceId: Date.now().toString(36) + "-" + Math.floor(Math.random() * 1000000)

    Component.onCompleted: {
        if (!Quickshell.env("XDG_RUNTIME_DIR")) {
            Quickshell.execDetached(["mkdir", "-p", "-m", "0700", root._runtimeDir])
        }
    }
    property double _lastSampleMs: 0
    property bool _captureBusy: false
    property int _fileSeq: 0
    property var _pendingOverlap: null
    property int _syncRetries: 0
    property bool _destroyed: false
    property bool _quantizingWallpaper: false
    property string _quantizingWallPath: ""
    property string _cachedWallPath: ""
    property var _cachedWallColors: null
    property string _lastWallChecked: ""
    property var _lastColors: null

    function _findUnderlayToplevel() {
        if (!targetScreen) return { status: "not_ready" }
        var mons = (Hyprland.monitors && Hyprland.monitors.values) ? Hyprland.monitors.values : []
        if (mons.length === 0) return { status: "not_ready" }
        var tls = (Hyprland.toplevels && Hyprland.toplevels.values) ? Hyprland.toplevels.values : []
        var wsId = HyprlandEvents.getActiveWorkspaceId(targetScreen, -1)
        if (wsId < 0) return { status: "not_ready" }
        if (tls.length === 0) return { status: "none" }

        var cx1 = targetScreen.x + pillX
        var cy1 = targetScreen.y + pillY
        var cx2 = cx1 + Math.max(1, pillWidth)
        var cy2 = cy1 + Math.max(1, pillHeight)

        var best = null
        var bestScore = -1
        var anyMissingIpc = false

        for (var i = 0; i < tls.length; i++) {
            var tl = tls[i]
            if (!tl || !tl.wayland) continue
            var ipc = tl.lastIpcObject
            if (!ipc) {
                anyMissingIpc = true
                continue
            }
            if (!ipc.workspace || ipc.workspace.id !== wsId) continue
            if (ipc.mapped === false || ipc.hidden === true) continue
            var at = ipc.at
            var sz = ipc.size
            if (!at || !sz || at.length < 2 || sz.length < 2) continue
            if (sz[0] <= 0 || sz[1] <= 0) continue

            var wx1 = at[0]
            var wy1 = at[1]
            var wx2 = wx1 + sz[0]
            var wy2 = wy1 + sz[1]

            var ix1 = Math.max(cx1, wx1)
            var iy1 = Math.max(cy1, wy1)
            var ix2 = Math.min(cx2, wx2)
            var iy2 = Math.min(cy2, wy2)
            if (ix2 <= ix1 || iy2 <= iy1) continue

            var area = (ix2 - ix1) * (iy2 - iy1)
            var isFs = (ipc.fullscreen && ipc.fullscreen > 0) ? 1 : 0
            var isFl = ipc.floating ? 1 : 0
            var focusId = (typeof ipc.focusHistoryID === "number") ? ipc.focusHistoryID : 999
            var score = isFs * 1e12 + isFl * 1e9 + area - focusId * 100
            if (score > bestScore) {
                bestScore = score
                best = {
                    status: "match",
                    tl: tl,
                    u0: Math.max(0, Math.min(1, (ix1 - wx1) / sz[0])),
                    v0: Math.max(0, Math.min(1, (iy1 - wy1) / sz[1])),
                    u1: Math.max(0, Math.min(1, (ix2 - wx1) / sz[0])),
                    v1: Math.max(0, Math.min(1, (iy2 - wy1) / sz[1]))
                }
            }
        }
        if (best) return best
        if (anyMissingIpc) return { status: "not_ready" }
        return { status: "none" }
    }

    function _evaluateColors(colors) {
        if (!colors || colors.length === 0 || !monitoringEnabled) return
        _lastColors = colors
        var aCard = Math.max(0.0, Math.min(1.0, bgOpacity))
        var aHlNormal = 0.18
        var minCr = 21.0
        var sumCr = 0.0

        for (var i = 0; i < colors.length; i++) {
            var c = colors[i]
            // Estima el color real de la tarjeta sobre el fondo + highlight translúcido normal (0.18)
            var cardR = cardColor.r * aCard + c.r * (1.0 - aCard)
            var cardG = cardColor.g * aCard + c.g * (1.0 - aCard)
            var cardB = cardColor.b * aCard + c.b * (1.0 - aCard)
            var hlBg = Qt.rgba(
                Theme.accent.r * aHlNormal + cardR * (1.0 - aHlNormal),
                Theme.accent.g * aHlNormal + cardG * (1.0 - aHlNormal),
                Theme.accent.b * aHlNormal + cardB * (1.0 - aHlNormal),
                1.0
            )
            var cr = Theme.contrastRatio(Theme.accent, hlBg)
            if (cr < minCr) minCr = cr
            sumCr += cr
        }

        var avgCr = sumCr / colors.length
        var effCr = avgCr * 0.65 + minCr * 0.35
        lastContrastRatio = effCr

        var nextBright = isBrightBackdrop
            ? (effCr < deactivateContrastRatio)
            : (effCr < activateContrastRatio)
        if (nextBright !== isBrightBackdrop) {
            isBrightBackdrop = nextBright
        }
    }

    function _resetCaptureState() {
        _captureBusy = false
        _pendingOverlap = null
        _quantizingWallpaper = false
        _quantizingWallPath = ""
        capture.captureSource = null
    }

    function _runSampleNow() {
        if (_destroyed || !monitoringEnabled) {
            _resetCaptureState()
            isBrightBackdrop = false
            return
        }
        if (_captureBusy) return

        _lastSampleMs = Date.now()
        if (pollTimer.running) pollTimer.restart()

        var match = _findUnderlayToplevel()
        if (!match || match.status === "not_ready") {
            if (_syncRetries < 8) {
                _syncRetries++
                Hyprland.refreshMonitors()
                Hyprland.refreshWorkspaces()
                Hyprland.refreshToplevels()
                syncRetryTimer.restart()
                return
            }
        }
        if (!match || match.status !== "match") {
            _syncRetries = 0
            var wallPath = (Theme.pywal && Theme.pywal.wallpaper) ? String(Theme.pywal.wallpaper) : ""
            if (wallPath !== "") {
                if (wallPath === _cachedWallPath && _cachedWallColors && _cachedWallColors.length > 0) {
                    _evaluateColors(_cachedWallColors)
                    return
                }
                if (_lastWallChecked !== wallPath) {
                    _lastWallChecked = wallPath
                    _quantizingWallpaper = true
                    _quantizingWallPath = wallPath
                    quant.source = ""
                    quant.imageRect = Qt.rect(0, 0, 0, 0)
                    quant.source = "file://" + wallPath
                } else {
                    _evaluateColors([Theme.background])
                }
            } else {
                _evaluateColors([Theme.background])
            }
            return
        }

        _syncRetries = 0
        _quantizingWallpaper = false
        _quantizingWallPath = ""
        _pendingOverlap = match
        _captureBusy = true
        captureTimeout.restart()
        capture.captureSource = null
        Qt.callLater(function() {
            if (typeof root === "undefined" || !root || root._destroyed) return
            if (root.monitoringEnabled && match.tl && match.tl.wayland && typeof capture !== "undefined" && capture) {
                capture.captureSource = match.tl.wayland
            } else {
                if (typeof captureTimeout !== "undefined" && captureTimeout) captureTimeout.stop()
                root._resetCaptureState()
            }
        })
    }

    function requestSample(immediate) {
        if (_destroyed || !monitoringEnabled) {
            throttleTimer.stop()
            reactiveDebounceTimer.stop()
            syncRetryTimer.stop()
            captureTimeout.stop()
            _resetCaptureState()
            isBrightBackdrop = false
            return
        }
        var now = Date.now()
        var elapsed = now - _lastSampleMs
        if (immediate || _lastSampleMs === 0 || elapsed >= reactiveThrottleMs) {
            throttleTimer.stop()
            _runSampleNow()
        } else if (!throttleTimer.running) {
            throttleTimer.interval = Math.max(50, reactiveThrottleMs - elapsed)
            throttleTimer.start()
        }
    }

    function _scheduleReactive(delayMs) {
        if (_destroyed || !monitoringEnabled) return
        reactiveDebounceTimer.interval = Math.max(20, delayMs)
        reactiveDebounceTimer.restart()
    }

    onMonitoringEnabledChanged: {
        if (monitoringEnabled) {
            _lastSampleMs = 0
            _syncRetries = 0
            Qt.callLater(function() {
                if (typeof root === "undefined" || !root || root._destroyed) return
                root.requestSample(true)
            })
        } else {
            throttleTimer.stop()
            reactiveDebounceTimer.stop()
            syncRetryTimer.stop()
            captureTimeout.stop()
            _resetCaptureState()
            isBrightBackdrop = false
        }
    }

    onTriggerKeyChanged: {
        if (monitoringEnabled) requestSample(false)
    }

    onTargetScreenChanged: {
        if (monitoringEnabled) _scheduleReactive(120)
    }

    onBgOpacityChanged: {
        if (monitoringEnabled && _lastColors) _evaluateColors(_lastColors)
    }

    Connections {
        target: Theme
        enabled: root.monitoringEnabled
        function onAccentChanged() {
            if (root._lastColors) root._evaluateColors(root._lastColors)
        }
    }

    Connections {
        target: HyprlandEvents
        enabled: root.monitoringEnabled
        function onWorkspaceChanged() { root._scheduleReactive(140) }
        function onFocusedMonChanged() { root._scheduleReactive(140) }
        function onWindowChanged() { root._scheduleReactive(140) }
        function onFullscreenChanged() { root._scheduleReactive(140) }
    }

    Connections {
        target: Hyprland.toplevels
        enabled: root.monitoringEnabled
        function onValuesChanged() {
            if (root._syncRetries > 0) {
                syncRetryTimer.stop()
                root._runSampleNow()
            } else {
                root._scheduleReactive(140)
            }
        }
    }

    // Muestreo periódico de bajo costo a 0.5 FPS mientras el lanzador está abierto
    Timer {
        id: pollTimer
        interval: root.pollIntervalMs
        repeat: true
        running: root.monitoringEnabled
        onTriggered: {
            if (!root._captureBusy) root._runSampleNow()
        }
    }

    Timer {
        id: reactiveDebounceTimer
        repeat: false
        onTriggered: root.requestSample(true)
    }

    Timer {
        id: throttleTimer
        repeat: false
        onTriggered: root._runSampleNow()
    }

    Timer {
        id: syncRetryTimer
        interval: 80
        repeat: false
        onTriggered: root._runSampleNow()
    }

    Timer {
        id: captureTimeout
        interval: 800
        repeat: false
        onTriggered: root._resetCaptureState()
    }

    ColorQuantizer {
        id: quant
        depth: 2
        rescaleSize: 16
        onColorsChanged: {
            if (root._destroyed || !root.monitoringEnabled) return
            if (root._quantizingWallpaper && colors && colors.length > 0) {
                root._cachedWallPath = root._quantizingWallPath
                root._cachedWallColors = colors.slice()
                root._quantizingWallpaper = false
            }
            root._evaluateColors(colors)
        }
    }

    ScreencopyView {
        id: capture
        anchors.fill: parent
        live: false
        paintCursor: false
        constraintSize: Qt.size(32, 32)
        captureSource: null

        onHasContentChanged: {
            if (!hasContent || root._destroyed || !root.monitoringEnabled) return
            Qt.callLater(function() {
                if (typeof root === "undefined" || !root || root._destroyed || !root.monitoringEnabled) {
                    if (typeof root !== "undefined" && root) root._resetCaptureState()
                    return
                }
                if (typeof capture === "undefined" || !capture) return
                capture.grabToImage(function(res) {
                    if (typeof root === "undefined" || !root || root._destroyed) return
                    captureTimeout.stop()
                    root._captureBusy = false
                    var ov = root._pendingOverlap
                    root._pendingOverlap = null
                    capture.captureSource = null
                    if (!res || !root.monitoringEnabled) return
                    root._fileSeq = (root._fileSeq + 1) % 2
                    var p = root._runtimeDir + "/qs-backdrop-" + root._instanceId + "-" + root._fileSeq + ".png"
                    if (res.saveToFile(p)) {
                        quant.source = ""
                        if (ov) {
                            var rx = Math.max(0, Math.min(28, Math.floor(ov.u0 * 32)))
                            var ry = Math.max(0, Math.min(28, Math.floor(ov.v0 * 32)))
                            var rw = Math.max(4, Math.min(32 - rx, Math.ceil((ov.u1 - ov.u0) * 32)))
                            var rh = Math.max(4, Math.min(32 - ry, Math.ceil((ov.v1 - ov.v0) * 32)))
                            quant.imageRect = Qt.rect(rx, ry, rw, rh)
                        } else {
                            quant.imageRect = Qt.rect(0, 0, 0, 0)
                        }
                        quant.source = "file://" + p
                    }
                }, Qt.size(32, 32))
            })
        }
    }

    Component.onDestruction: {
        _destroyed = true
        pollTimer.stop()
        reactiveDebounceTimer.stop()
        throttleTimer.stop()
        syncRetryTimer.stop()
        captureTimeout.stop()
        capture.captureSource = null
        Quickshell.execDetached(["rm", "-f",
            root._runtimeDir + "/qs-backdrop-" + _instanceId + "-0.png",
            root._runtimeDir + "/qs-backdrop-" + _instanceId + "-1.png"])
    }
}
