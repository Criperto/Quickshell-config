pragma Singleton
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Hyprland
import Quickshell.Services.Pipewire
import Quickshell.Bluetooth
import QtQuick
import CripertoShell 1.0

Singleton {
    id: root

    // "volume" | "brightness" | "capslock" | "kblayout" | "bluetooth" | "usb" | ""
    property string active: ""

    // Estado de Volumen
    property real volume: 0.0
    property bool muted: false
    property real __lastVolume: -1
    property bool __lastMuted: false

    // Estado de Brillo
    property bool hasPhysicalBacklight: false
    property real brightness: hasPhysicalBacklight ? 0.5 : 1.0
    property real maxBrightness: 255

    // Estado de CapsLock
    property bool capsOn: false
    property bool capsInitialized: false

    // Estado de Keyboard Layout
    property string currentLayout: ""
    property bool layoutInitialized: false

    // Estado de Bluetooth
    readonly property BluetoothAdapter btAdapter: Bluetooth.defaultAdapter
    property BluetoothDevice btActiveDevice: null
    property string btDeviceName: ""
    property string btDeviceIcon: Theme.iconsPath + "bluetooth.svg"
    property bool btConnected: false
    property int btBatteryPct: -1
    property string btStatusText: ""
    property double _btShownAtMs: 0
    property bool _btBatteryExtended: false
    readonly property string btText: btDeviceName !== "" ? (btDeviceName + " · " + btStatusText) : ""

    function readBtBatteryPct(dev) {
        if (!dev) return -1
        var batt = dev.battery
        var hasBatt = (dev.batteryAvailable && batt > 0) || (batt !== undefined && !isNaN(batt) && batt > 0)
        if (!hasBatt) return -1
        var pct = (batt <= 1.0 && batt > 0) ? Math.round(batt * 100) : Math.round(batt)
        return Math.max(1, Math.min(100, pct))
    }

    function buildBtStatusText(isConnected, battPct) {
        if (!isConnected) {
            return I18n.t("osd.bluetooth.disconnected", "Desconectado")
        }
        var baseText = I18n.t("osd.bluetooth.connected", "Conectado")
        return battPct > 0 ? (baseText + " · " + battPct + "%") : baseText
    }

    function btBaseDurationMs() {
        var baseDuration = AudioConfig.osdDuration
        // En el OSD nuevo (barra), un toquesito más (3500ms) para lectura cómoda
        return isBarVisibleOnFocusedScreen
            ? Math.max(baseDuration + 1500, 3500)
            : Math.max(baseDuration + 800, 2800)
    }

    function refreshBtBattery() {
        if (root.active !== "bluetooth" || !root.btConnected || !root.btActiveDevice) return
        var pct = readBtBatteryPct(root.btActiveDevice)
        if (pct <= 0) return

        if (root.btBatteryPct !== pct) {
            root.btBatteryPct = pct
        }
        var nextText = buildBtStatusText(true, pct)
        if (root.btStatusText !== nextText) {
            root.btStatusText = nextText
        }
        if (!root._btBatteryExtended) {
            root._btBatteryExtended = true
            var elapsed = Math.max(0, Date.now() - root._btShownAtMs)
            var targetTotal = btBaseDurationMs() + 200
            hideTimer.interval = Math.max(200, Math.round(targetTotal - elapsed))
            hideTimer.restart()
        }
    }

    function triggerBluetoothOsd(dev, isConnected) {
        if (!dev) return
        if (!BluetoothState.enabled && (!btAdapter || !btAdapter.enabled)) return
        var battPct = isConnected ? readBtBatteryPct(dev) : -1
        var nextName = dev.name || dev.alias || dev.address || "Bluetooth"
        var nextIcon = Theme.getBtDeviceIcon(dev)
        var nextStatus = buildBtStatusText(isConnected, battPct)

        btActiveDevice = isConnected ? dev : null
        if (btDeviceName !== nextName) btDeviceName = nextName
        if (btDeviceIcon !== nextIcon) btDeviceIcon = nextIcon
        if (btConnected !== isConnected) btConnected = isConnected
        if (btBatteryPct !== battPct) btBatteryPct = battPct
        if (btStatusText !== nextStatus) btStatusText = nextStatus
        show("bluetooth")
    }

    // Estado de USB
    property string usbDeviceKey: ""
    property string usbDeviceName: ""
    property string usbDeviceIcon: Theme.iconsPath + "cable.svg"
    property bool usbConnected: false
    property string usbStatusText: ""
    readonly property string usbText: usbDeviceName !== "" ? (usbDeviceName + " · " + usbStatusText) : ""

    function triggerUsbOsd(deviceName, iconPath, isConnected, deviceKey) {
        var nextName = (deviceName && deviceName !== "") ? deviceName : I18n.t("osd.usb.generic_device", "Dispositivo USB")
        var nextIcon = (iconPath && iconPath !== "") ? iconPath : (Theme.iconsPath + "cable.svg")
        var nextStatus = isConnected ? I18n.t("osd.usb.connected", "Conectado")
                                     : I18n.t("osd.usb.disconnected", "Desconectado")

        usbDeviceKey = deviceKey || ""
        if (usbDeviceName !== nextName) usbDeviceName = nextName
        if (usbDeviceIcon !== nextIcon) usbDeviceIcon = nextIcon
        if (usbConnected !== isConnected) usbConnected = isConnected
        if (usbStatusText !== nextStatus) usbStatusText = nextStatus
        show("usb")
    }

    function refineUsbOsd(deviceKey, deviceName, iconPath) {
        if (root.active !== "usb" || !root.usbConnected) return
        if (!deviceKey || root.usbDeviceKey !== deviceKey) return
        if (deviceName && deviceName !== "" && root.usbDeviceName !== deviceName) {
            root.usbDeviceName = deviceName
        }
        if (iconPath && iconPath !== "" && root.usbDeviceIcon !== iconPath) {
            root.usbDeviceIcon = iconPath
        }
    }

    property int _fsTick: 0
    Connections {
        target: HyprlandEvents
        function onFullscreenChanged() { root._fsTick++ }
    }

    // Detección de visibilidad de la barra (OSD Nuevo vs Viejo)
    readonly property bool isBarVisibleOnFocusedScreen: {
        try {
            var _mv = (typeof HyprlandEvents !== "undefined" && HyprlandEvents) ? (HyprlandEvents.monitorsVersion || 0) : 0
            var _wv = (typeof HyprlandEvents !== "undefined" && HyprlandEvents) ? (HyprlandEvents.workspacesVersion || 0) : 0
            var _t = _mv + _wv + (root._fsTick || 0)
            var scrs = Quickshell.screens
            if (!scrs || scrs.length === 0) return true
            var scr = scrs[0]
            var focusedMon = (typeof Hyprland !== "undefined" && Hyprland) ? Hyprland.focusedMonitor : null
            if (focusedMon && focusedMon.name) {
                for (var i = 0; i < scrs.length; i++) {
                    if (scrs[i] && scrs[i].name === focusedMon.name) {
                        scr = scrs[i]
                        break
                    }
                }
            }
            var name = (scr && scr.name) ? String(scr.name) : ""
            var mon = (scr && typeof HyprlandEvents !== "undefined" && HyprlandEvents)
                ? HyprlandEvents.getMonitor(scr)
                : focusedMon
            var focusedWs = (typeof Hyprland !== "undefined" && Hyprland) ? Hyprland.focusedWorkspace : null
            var isFs = Boolean((mon && mon.activeWorkspace && mon.activeWorkspace.hasFullscreen)
                || (focusedWs && focusedWs.hasFullscreen))
            if (isFs) return false
            if (!name) return true
            if (typeof BarStyleConfig !== "undefined" && BarStyleConfig) {
                var visMap = BarStyleConfig.barVisibleByScreen
                if (visMap && Object.prototype.hasOwnProperty.call(visMap, name)) {
                    var vis = visMap[name]
                    if (vis === true || vis === false) return vis
                }
                return BarStyleConfig.autoHide === true ? false : true
            }
            return true
        } catch (e) {
            return true
        }
    }

    onActiveChanged: {
        if (active !== "bluetooth") {
            btActiveDevice = null
            btBatteryPct = -1
            _btBatteryExtended = false
        }
        if (active !== "usb") {
            usbDeviceKey = ""
        }
    }

    // Timer de ocultación
    Timer {
        id: hideTimer
        interval: AudioConfig.osdDuration
        onTriggered: root.active = ""
    }

    function show(name, customDuration) {
        if (name === "volume" && !AudioConfig.osdEnabled) return
        if (active !== name) active = name

        var baseDuration = AudioConfig.osdDuration
        if (customDuration !== undefined && customDuration > 0) {
            hideTimer.interval = customDuration
        } else if (name === "bluetooth") {
            _btShownAtMs = Date.now()
            var btBase = btBaseDurationMs()
            var hasBatt = btConnected && btBatteryPct > 0
            _btBatteryExtended = hasBatt
            hideTimer.interval = hasBatt ? (btBase + 200) : btBase
        } else if (name === "usb") {
            hideTimer.interval = btBaseDurationMs()
        } else if (isBarVisibleOnFocusedScreen && (name === "capslock" || name === "kblayout")) {
            hideTimer.interval = Math.max(baseDuration + 600, 2600)
        } else {
            hideTimer.interval = baseDuration
        }
        hideTimer.restart()
    }

    // Helpers de iconos y traducción
    function volumeIconSource() {
        if (root.muted || root.volume <= 0.0) return Theme.iconsPath + "audio-volume-muted.svg"
        if (root.volume <= 0.33)              return Theme.iconsPath + "audio-volume-low.svg"
        if (root.volume <= 0.66)              return Theme.iconsPath + "audio-volume-medium.svg"
        return Theme.iconsPath + "audio-volume-high.svg"
    }

    function brightnessIconSource() {
        if (root.brightness <= 0.33) return Theme.iconsPath + "brightness-empty.svg"
        if (root.brightness <= 0.66) return Theme.iconsPath + "brightness-medium.svg"
        return Theme.iconsPath + "brightness-full.svg"
    }

    function translateLayout(raw) {
        var keyMap = {
            "Spanish":      "osd.kblayout.spanish",
            "English (US)": "osd.kblayout.english_us",
            "English (UK)": "osd.kblayout.english_uk",
            "French":       "osd.kblayout.french",
            "German":       "osd.kblayout.german",
            "Italian":      "osd.kblayout.italian",
            "Portuguese":   "osd.kblayout.portuguese",
            "Russian":      "osd.kblayout.russian",
            "Japanese":     "osd.kblayout.japanese",
            "Chinese":      "osd.kblayout.chinese",
            "Korean":       "osd.kblayout.korean",
            "Arabic":       "osd.kblayout.arabic"
        }
        var k = keyMap[raw]
        return k ? I18n.t(k, raw) : raw
    }

    // Pipewire Audio Sink Tracker
    PwObjectTracker {
        objects: [ Pipewire.defaultAudioSink ]
    }

    readonly property var currentSink: Pipewire.defaultAudioSink

    onCurrentSinkChanged: {
        if (currentSink && currentSink.ready && currentSink.audio) {
            root.volume = currentSink.audio.volume
            root.muted = currentSink.audio.muted
            root.__lastVolume = root.volume
            root.__lastMuted = root.muted
        }
    }

    Connections {
        target: Pipewire.defaultAudioSink

        function onReadyChanged() {
            var sink = Pipewire.defaultAudioSink
            if (sink && sink.ready && sink.audio) {
                root.volume = sink.audio.volume
                root.muted = sink.audio.muted
                root.__lastVolume = root.volume
                root.__lastMuted = root.muted
            }
        }
    }

    Connections {
        target: Pipewire.defaultAudioSink ? Pipewire.defaultAudioSink.audio : null

        function onVolumeChanged() {
            var sink = Pipewire.defaultAudioSink
            if (sink && sink.ready && sink.audio) {
                var vol = sink.audio.volume
                if (vol !== root.__lastVolume) {
                    root.volume = vol
                    root.__lastVolume = vol
                    root.show("volume")
                }
            }
        }

        function onMutedChanged() {
            var sink = Pipewire.defaultAudioSink
            if (sink && sink.ready && sink.audio) {
                var m = sink.audio.muted
                if (m !== root.__lastMuted) {
                    root.muted = m
                    root.__lastMuted = m
                    root.show("volume")
                }
            }
        }
    }

    // Brightness Sysfs & Gamma Tracker
    Process {
        id: brightnessPathFinder
        command: ["sh", "-c",
            "best=\"\"; fallback=\"\"; " +
            "for f in /sys/class/backlight/*/brightness; do " +
            "  [ -r \"$f\" ] || continue; " +
            "  case \"$f\" in " +
            "    */intel_backlight/*|*/amdgpu_bl*/*|*/nvidia_*/*) best=\"$f\"; break ;; " +
            "    *) [ -z \"$fallback\" ] && fallback=\"$f\" ;; " +
            "  esac; " +
            "done; " +
            "out=\"${best:-$fallback}\"; " +
            "[ -n \"$out\" ] && printf '%s\\n' \"$out\""]
        running: true
        stdout: SplitParser {
            onRead: data => {
                var path = data.trim()
                if (path === "") return
                root.hasPhysicalBacklight = true
                brightnessFile._loadedOnce = false
                brightnessFile.path = path
                maxFile.path = path.replace("/brightness", "/max_brightness")
                maxFile.reload()
            }
        }
    }

    FileView {
        id: maxFile
        path: ""
        onLoaded: {
            var val = parseInt(text().trim())
            if (!isNaN(val) && val > 0) root.maxBrightness = val
            var cur = parseInt(brightnessFile.text().trim())
            if (!isNaN(cur))
                root.brightness = Math.max(0.05, cur / root.maxBrightness)
        }
    }

    FileView {
        id: brightnessFile
        property bool _loadedOnce: false
        path: ""
        watchChanges: true
        onFileChanged: reload()
        onLoaded: {
            var val = parseInt(text().trim())
            if (isNaN(val)) return
            root.brightness = Math.max(0.05, val / root.maxBrightness)
            if (!_loadedOnce) {
                _loadedOnce = true
                return
            }
            root.show("brightness")
        }
    }

    Timer {
        id: startupTimer
        property bool ready: false
        interval: 1500
        running: true
        onTriggered: ready = true
    }

    function syncSoftwareBrightness(gammaPercent) {
        if (root.hasPhysicalBacklight) return
        var num = Number(gammaPercent)
        if (!isFinite(num)) return
        root.brightness = Math.max(0.05, num / 100)
    }

    function showSoftwareBrightness(gammaPercent) {
        if (root.hasPhysicalBacklight) return
        syncSoftwareBrightness(gammaPercent)
        if (startupTimer.ready) {
            root.show("brightness")
        }
    }

    // CapsLock Sysfs One-Shot Probe (sin polling continuo; disparado al arranque + IPC bindrn)
    Process {
        id: capsReadProc
        command: ["bash", "-c",
            "found=0; val=0; " +
            "for d in /sys/class/leds/*capslock*/brightness /sys/class/leds/*CapsLock*/brightness; do " +
            "  [ -r \"$d\" ] || continue; " +
            "  read -r cur < \"$d\" 2>/dev/null || continue; " +
            "  found=1; " +
            "  [ \"$cur\" = \"1\" ] && val=1 && break; " +
            "done; " +
            "[ \"$found\" -eq 1 ] && echo \"$val\" || true"]
        running: false
        stdout: SplitParser {
            onRead: data => {
                var val = data.trim()
                if (val === "0" || val === "1") {
                    var capsOn = (val === "1")
                    if (!root.capsInitialized) {
                        root.capsOn = capsOn
                        root.capsInitialized = true
                        return
                    }
                    if (root.capsOn !== capsOn) {
                        root.capsOn = capsOn
                        root.show("capslock")
                    }
                }
            }
        }
    }

    Timer {
        id: capsProbeTimer
        interval: 30
        repeat: false
        onTriggered: {
            if (capsReadProc.running) capsReadProc.running = false
            capsReadProc.running = true
        }
    }

    function checkCapsLock() {
        capsProbeTimer.restart()
    }

    IpcHandler {
        target: "osd"
        function checkCapsLock() {
            root.checkCapsLock()
        }
    }

    // Keyboard Layout Tracker
    Process {
        id: initLayout
        command: ["hyprctl", "devices", "-j"]
        running: true
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    var data = JSON.parse(text)
                    var kbs = (data && Array.isArray(data.keyboards)) ? data.keyboards : []
                    var layout = ""
                    for (var i = 0; i < kbs.length; i++) {
                        if (kbs[i] && kbs[i].main === true && kbs[i].active_keymap) {
                            layout = String(kbs[i].active_keymap).trim()
                            break
                        }
                    }
                    if (!layout && kbs.length > 0 && kbs[0] && kbs[0].active_keymap) {
                        layout = String(kbs[0].active_keymap).trim()
                    }
                    if (layout !== "" && layout !== "null") {
                        root.currentLayout = layout
                        root.layoutInitialized = true
                    }
                } catch (e) {}
            }
        }
    }

    Connections {
        target: HyprlandEvents
        ignoreUnknownSignals: true

        function onActivelayout(keyboard, layout) {
            if (layout !== "" && layout !== root.currentLayout) {
                root.currentLayout = layout
                root.show("kblayout")
            }
        }
    }

    Connections {
        target: (root.active === "bluetooth" && root.btConnected) ? root.btActiveDevice : null
        ignoreUnknownSignals: true

        function onBatteryChanged()          { root.refreshBtBattery() }
        function onBatteryAvailableChanged() { root.refreshBtBattery() }
    }

    // Monitor Reactivo de Dispositivos Bluetooth
    Timer {
        id: btStartupTimer
        interval: 350
        running: true
    }

    Item {
        visible: false

        Repeater {
            model: root.btAdapter ? root.btAdapter.devices : null

            delegate: Item {
                id: devItem
                required property BluetoothDevice modelData
                readonly property BluetoothDevice _dev: modelData
                property bool _lastConnected: false
                property bool _initialized: false

                function checkState() {
                    if (!_dev || !_initialized || btStartupTimer.running) return
                    var cur = _dev.connected
                    if (cur !== devItem._lastConnected) {
                        devItem._lastConnected = cur
                        root.triggerBluetoothOsd(_dev, cur)
                    }
                }

                Component.onCompleted: {
                    if (_dev) {
                        _lastConnected = _dev.connected
                        _initialized = true
                        if (!btStartupTimer.running && _dev.connected) {
                            root.triggerBluetoothOsd(_dev, true)
                        }
                    }
                }

                Connections {
                    target: _dev
                    function onConnectedChanged() { devItem.checkState() }
                    function onStateChanged()     { devItem.checkState() }
                }
            }
        }
    }

    Component.onCompleted: {
        capsReadProc.running = true
    }

    Component.onDestruction: {
        hideTimer.stop()
        startupTimer.stop()
        capsProbeTimer.stop()
        btStartupTimer.stop()
        if (capsReadProc.running)         capsReadProc.running         = false
        if (brightnessPathFinder.running) brightnessPathFinder.running = false
        if (initLayout.running)           initLayout.running           = false
    }
}
