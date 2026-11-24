import Quickshell
import Quickshell.Io
import QtQuick
import CripertoShell 1.0

Scope {
    id: monitor

    // Caché en memoria de dispositivos físicos conocidos (clave: DEVPATH)
    // Necesario porque en eventos "remove" de udev el sysfs ya desapareció
    // y algunas propiedades (nombre, interfaces, subsistemas) pueden omitirse.
    property var _knownDevices: ({})
    property var _recentEvents: ({})
    property var _pendingAdds: []
    property var _activeProbeItem: null
    property string _probeCaps: ""
    property string _initRawBuffer: ""
    property string _liveRawBuffer: ""
    property bool _sleeping: false

    // Script POSIX reutilizable para inspeccionar subsistemas reales en sysfs ($1 = dir del dispositivo USB)
    readonly property string _sysfsCapsSnippet:
        "caps=''; " +
        "for iface in \"$1\"/*:*; do " +
        "  [ -d \"$iface\" ] || continue; " +
        "  [ -d \"$iface/video4linux\" ] && caps=\"${caps}video,\"; " +
        "  [ -d \"$iface/bluetooth\" ] && caps=\"${caps}bluetooth,\"; " +
        "  if [ -d \"$iface/net\" ]; then " +
        "    caps=\"${caps}net,\"; " +
        "    for nif in \"$iface\"/net/*; do " +
        "      if [ -d \"$nif/wireless\" ] || [ -e \"$nif/phy80211\" ]; then caps=\"${caps}wifi,\"; fi; " +
        "    done; " +
        "  fi; " +
        "  if [ -d \"$iface/sound\" ]; then " +
        "    has_p=0; has_c=0; " +
        "    for card in \"$iface\"/sound/card*; do " +
        "      for pcm in \"$card\"/pcm*p; do [ -e \"$pcm\" ] && has_p=1; done; " +
        "      for pcm in \"$card\"/pcm*c; do [ -e \"$pcm\" ] && has_c=1; done; " +
        "    done; " +
        "    if [ $has_c -eq 1 ] && [ $has_p -eq 0 ]; then caps=\"${caps}mic,\"; else caps=\"${caps}audio,\"; fi; " +
        "  fi; " +
        "  for lp in \"$iface\"/usbmisc/lp*; do [ -e \"$lp\" ] && caps=\"${caps}printer,\"; done; " +
        "  for js in \"$iface\"/input/input*/js*; do [ -e \"$js\" ] && caps=\"${caps}joystick,\"; done; " +
        "done"

    Timer {
        id: startupTimer
        interval: 450
        running: true
    }

    Timer {
        id: wakeSuppressTimer
        interval: 2500
        repeat: false
    }

    Timer {
        id: probeTimer
        interval: 150
        repeat: false
        onTriggered: monitor.processNextPendingAdd()
    }

    Connections {
        target: PrivacyState
        ignoreUnknownSignals: true

        function onPrepareForSleep(sleeping) {
            monitor._sleeping = sleeping
            if (!sleeping) {
                wakeSuppressTimer.restart()
            }
        }
    }

    function decodeUdevHex(str) {
        if (!str) return ""
        try {
            var pct = String(str).replace(/%/g, "%25").replace(/\\x([0-9a-fA-F]{2})/g, "%$1")
            return decodeURIComponent(pct).trim()
        } catch (e) {
            return String(str).replace(/\\x([0-9a-fA-F]{2})/g, function(_, h) {
                return String.fromCharCode(parseInt(h, 16))
            }).trim()
        }
    }

    function isRootHub(props) {
        if (!props) return true
        var devpath = props.DEVPATH || ""
        if (props.ID_VENDOR_ID === "1d6b") return true
        if (/\/usb[0-9]+$/.test(devpath)) return true
        return false
    }

    function formatDeviceName(props) {
        if (!props) return I18n.t("osd.usb.generic_device", "Dispositivo USB")

        var modelEnc = decodeUdevHex(props.ID_MODEL_ENC)
        if (modelEnc !== "") return modelEnc

        var modelDb = (props.ID_MODEL_FROM_DATABASE || "").trim()
        if (modelDb !== "") return modelDb

        var modelRaw = (props.ID_MODEL || "").replace(/_/g, " ").trim()
        if (modelRaw !== "") return modelRaw

        var vendorEnc = decodeUdevHex(props.ID_VENDOR_ENC)
        if (vendorEnc !== "") return vendorEnc

        var vendorDb = (props.ID_VENDOR_FROM_DATABASE || "").trim()
        if (vendorDb !== "") return vendorDb

        return I18n.t("osd.usb.generic_device", "Dispositivo USB")
    }

    function extractDeviceInfo(props) {
        return {
            name: formatDeviceName(props),
            icon: Theme.getUsbDeviceIcon({
                interfaces: props.ID_USB_INTERFACES || "",
                type: props.TYPE || "",
                caps: props.QS_USB_CAPS || "",
                isVideo: Boolean(props.ID_V4L_CAPABILITIES && props.ID_V4L_CAPABILITIES !== ""),
                isJoystick: props.ID_INPUT_JOYSTICK === "1",
                isMtp: props.ID_MTP_DEVICE === "1"
            })
        }
    }

    function shouldSuppressEvent(devpath, action) {
        if (startupTimer.running) return true
        if (monitor._sleeping || wakeSuppressTimer.running) return true

        var now = Date.now()
        var last = monitor._recentEvents[devpath]
        if (last && last.action === action && (now - last.ts) < 400) {
            return true
        }
        monitor._recentEvents[devpath] = { action: action, ts: now }
        return false
    }

    function cancelPendingAdd(devpath) {
        if (!monitor._pendingAdds || monitor._pendingAdds.length === 0) return
        monitor._pendingAdds = monitor._pendingAdds.filter(function(item) {
            return item && item.devpath !== devpath
        })
        if (monitor._activeProbeItem && monitor._activeProbeItem.devpath === devpath) {
            monitor._activeProbeItem.cancelled = true
        }
    }

    function enqueueAddProbe(devpath, props) {
        cancelPendingAdd(devpath)
        var arr = monitor._pendingAdds.slice()
        arr.push({ devpath: devpath, props: props, readyAt: Date.now() + 150, cancelled: false })
        monitor._pendingAdds = arr
        if (!probeProc.running && !probeTimer.running) {
            probeTimer.interval = 150
            probeTimer.restart()
        }
    }

    function processNextPendingAdd() {
        if (probeProc.running) return
        if (!monitor._pendingAdds || monitor._pendingAdds.length === 0) return

        var now = Date.now()
        var head = monitor._pendingAdds[0]
        if (head.readyAt > now) {
            probeTimer.interval = Math.max(10, head.readyAt - now)
            probeTimer.restart()
            return
        }

        monitor._pendingAdds = monitor._pendingAdds.slice(1)
        monitor._activeProbeItem = head
        monitor._probeCaps = ""
        probeProc.command = ["sh", "-c", monitor._sysfsCapsSnippet + "; echo \"$caps\"", "usb-probe", "/sys" + head.devpath]
        probeProc.running = true
    }

    function handleInitBlock(props) {
        if (!props || !props.DEVPATH) return
        if (props.DEVTYPE && props.DEVTYPE !== "usb_device") return
        if (isRootHub(props)) return
        monitor._knownDevices[props.DEVPATH] = extractDeviceInfo(props)
    }

    function handleLiveBlock(props) {
        if (!props || !props.DEVPATH) return
        var action = props.ACTION || ""
        if (action !== "add" && action !== "remove") return
        if (props.DEVTYPE && props.DEVTYPE !== "usb_device") return
        if (isRootHub(props)) return

        var devpath = props.DEVPATH

        if (action === "add") {
            var baseInfo = extractDeviceInfo(props)
            monitor._knownDevices[devpath] = baseInfo
            if (!shouldSuppressEvent(devpath, action)) {
                enqueueAddProbe(devpath, props)
            }
            return
        }

        // action === "remove"
        cancelPendingAdd(devpath)
        var cached = monitor._knownDevices[devpath]
        var hasPropsName = Boolean(props.ID_MODEL_ENC || props.ID_MODEL_FROM_DATABASE || props.ID_MODEL)
        var remInfo = hasPropsName ? extractDeviceInfo(props) : (cached || extractDeviceInfo(props))
        if (cached && cached.icon) {
            remInfo = { name: remInfo.name, icon: cached.icon }
        }
        delete monitor._knownDevices[devpath]

        if (!shouldSuppressEvent(devpath, action)) {
            OsdManager.triggerUsbOsd(remInfo.name, remInfo.icon, false)
        }
    }

    function parseBlockText(blockText) {
        if (!blockText) return null
        var lines = blockText.split(/\r?\n/)
        var props = {}
        var count = 0
        for (var i = 0; i < lines.length; i++) {
            var line = lines[i]
            var eq = line.indexOf("=")
            if (eq > 0) {
                var key = line.slice(0, eq).trim()
                var val = line.slice(eq + 1)
                props[key] = val
                count++
            }
        }
        return count > 0 ? props : null
    }

    function feedChunk(bufferProp, chunk, callback) {
        if (!chunk) return
        monitor[bufferProp] += chunk
        var buf = monitor[bufferProp]

        var idx = buf.indexOf("\n\n")
        while (idx !== -1) {
            var blockText = buf.slice(0, idx)
            buf = buf.slice(idx + 2).replace(/^\n+/, "")
            var props = parseBlockText(blockText)
            if (props) callback(props)
            idx = buf.indexOf("\n\n")
        }
        monitor[bufferProp] = buf
    }

    function flushBuffer(bufferProp, callback) {
        var rem = monitor[bufferProp]
        monitor[bufferProp] = ""
        if (rem && rem.trim() !== "") {
            var props = parseBlockText(rem)
            if (props) callback(props)
        }
    }

    // Sonda sysfs post-asentamiento (~150ms) para leer subsistemas reales enlazados por el kernel (video4linux, net, sound, etc.)
    Process {
        id: probeProc
        running: false

        stdout: SplitParser {
            splitMarker: ""
            onRead: chunk => { monitor._probeCaps += chunk }
        }

        onRunningChanged: {
            if (!running) {
                var item = monitor._activeProbeItem
                var caps = monitor._probeCaps.trim()
                monitor._activeProbeItem = null
                monitor._probeCaps = ""

                if (item && !item.cancelled && monitor._knownDevices[item.devpath]) {
                    item.props.QS_USB_CAPS = caps
                    var finalInfo = monitor.extractDeviceInfo(item.props)
                    monitor._knownDevices[item.devpath] = finalInfo
                    OsdManager.triggerUsbOsd(finalInfo.name, finalInfo.icon, true)
                }

                if (monitor._pendingAdds.length > 0) {
                    monitor.processNextPendingAdd()
                }
            }
        }
    }

    // Snapshot inicial de dispositivos USB físicos ya conectados
    Process {
        id: initScanProc
        command: ["sh", "-c", "probe_caps() { " + monitor._sysfsCapsSnippet + "; }; for d in /sys/bus/usb/devices/[0-9]*-[0-9]*; do if [ -e \"$d/devnum\" ]; then udevadm info -q property -p \"$d\"; probe_caps \"$d\"; echo \"QS_USB_CAPS=$caps\"; echo \"\"; fi; done"]
        running: true

        stdout: SplitParser {
            splitMarker: ""
            onRead: chunk => monitor.feedChunk("_initRawBuffer", chunk, monitor.handleInitBlock)
        }

        onRunningChanged: {
            if (!running) {
                monitor.flushBuffer("_initRawBuffer", monitor.handleInitBlock)
            }
        }
    }

    // Monitor bloqueante en tiempo real de dispositivos USB físicos (sin usb_interface)
    Process {
        id: udevUsbMonitor
        command: ["stdbuf", "-oL", "udevadm", "monitor", "--udev", "--property", "--subsystem-match=usb/usb_device"]
        running: true

        stdout: SplitParser {
            splitMarker: ""
            onRead: chunk => monitor.feedChunk("_liveRawBuffer", chunk, monitor.handleLiveBlock)
        }
    }

    Component.onDestruction: {
        startupTimer.stop()
        wakeSuppressTimer.stop()
        probeTimer.stop()
        if (probeProc.running)      probeProc.running      = false
        if (initScanProc.running)   initScanProc.running   = false
        if (udevUsbMonitor.running) udevUsbMonitor.running = false
    }
}
