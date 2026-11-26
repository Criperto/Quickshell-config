// AppIcon.qml — ícono de app con fallback robusto.
// Fix: Cache habilitado + sin timestamps + timeout inteligente.

import QtQuick
import Quickshell.Widgets
import CripertoShell 1.0
Item {
    id: root

    property string appClass: ""
    property color fallbackBg: Qt.rgba(0, 0, 0, 0.55)
    property color fallbackFg: Theme.text
    property real renderScale: 1.0

    property var _srcs: []
    property int _tryIdx: 0
    property bool _allFailed: false
    property bool _loading: false
    property bool _needsLoad: false

    onAppClassChanged: {
        if (visible) tryLoad()
        else _needsLoad = true
    }
    onVisibleChanged: {
        if (visible && (_needsLoad || (!_loading && !_allFailed && _srcs.length === 0))) {
            tryLoad()
        }
    }
    Component.onCompleted: {
        if (visible) tryLoad()
        else _needsLoad = true
    }

    function reloadIcon() {
        _allFailed = false
        if (visible) tryLoad()
        else _needsLoad = true
    }

    Connections {
        target: AppService
        function onAppsReady() {
            if (root.visible) root.tryLoad()
            else root._needsLoad = true
        }
    }

    function tryLoad() {
        _needsLoad = false
        _allFailed = false
        _loading = false
        _tryIdx = -1
        
        var candidates = AppService.iconCandidates(appClass)
        
        // Fallbacks genéricos del tema (solo si no se encontró una ruta de archivo previa)
        if (candidates.length === 0) {
            var genericFallbacks = [
                "application-x-executable",
                "application-x-generic", 
                "application-default-icon",
                "system-run",
                "exec"
            ]
            for (var f = 0; f < genericFallbacks.length; f++) {
                var gName = genericFallbacks[f]
                if (typeof IconResolver !== "undefined" && IconResolver.ready && IconResolver.hasIcon(gName)) {
                    candidates.push("image://icon/" + gName)
                }
            }
        }
        
        _srcs = candidates
        _advance()
    }

    function _advance() {
        loaderTimer.stop()
        
        var next = _tryIdx + 1
        if (next < _srcs.length) {
            _tryIdx = next
            _loading = true
            
            // FIX: Sin timestamps, permitir cache del provider
            img.source = _srcs[next]
            
            // Timeout forzado de 200ms (un poco más para overview)
            loaderTimer.start()
        } else {
            _allFailed = true
            _loading = false
        }
    }

    ClippingRectangle {
        id: clipRect
        anchors.centerIn: parent
        width: Math.round(root.width * root.renderScale)
        height: Math.round(root.height * root.renderScale)
        scale: 1.0 / root.renderScale
        transformOrigin: Item.Center
        radius: GeneralConfig.iconRadius * Math.min(width, height) / 200
        color: "transparent"
        visible: !root._allFailed

        Image {
            id: img
            anchors.fill: parent
            sourceSize: root.renderScale > 1.0 ? Qt.size(256, 256) : Qt.size(64, 64)
            fillMode: Image.PreserveAspectFit
            smooth: true
            mipmap: root.renderScale > 1.0
            asynchronous: true
            cache: true  // FIX: Cache ACTIVADO para compartir entre instancias
            visible: true

            onStatusChanged: {
                if (!_loading) return
                if (status === Image.Loading) return
                
                loaderTimer.stop()
                _loading = false
                
                var blank = (status === Image.Ready && (paintedWidth <= 1 || paintedHeight <= 1))
                
                if (status === Image.Error || status === Image.Null || blank) {
                    // Pequeño delay para evitar spam en overview
                    advanceTimer.restart()
                }
            }
        }
    }

    // Delay entre intentos para evitar saturar en overview
    Timer {
        id: advanceTimer
        interval: 30  // 30ms entre candidatos
        running: false
        repeat: false
        onTriggered: {
            root._advance()
        }
    }

    // Timeout forzado para evitar "limbo" del theme provider
    Timer {
        id: loaderTimer
        interval: 200  // 200ms timeout
        running: false
        repeat: false
        onTriggered: {
            if (_loading) {
                _loading = false
                root._advance()
            }
        }
    }

    // Fallback visual
    Rectangle {
        visible: root._allFailed
        anchors.centerIn: parent
        width: Math.round(root.width * root.renderScale)
        height: Math.round(root.height * root.renderScale)
        scale: 1.0 / root.renderScale
        transformOrigin: Item.Center
        radius: GeneralConfig.iconRadius * Math.min(width, height) / 200
        color: root.fallbackBg
        border.color: Qt.lighter(root.fallbackBg, 1.2)
        border.width: 1
        
        Text {
            anchors.centerIn: parent
            text: root.appClass ? root.appClass.charAt(0).toUpperCase() : "?"
            color: root.fallbackFg
            font {
                pixelSize: Math.min(parent.width, parent.height) * 0.5
                bold: true
                family: Theme.fontFamily
            }
        }
    }
}