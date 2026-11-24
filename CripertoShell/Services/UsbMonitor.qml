import Quickshell
import Quickshell.Io
import QtQuick
import CripertoShell 1.0

Scope {
    id: monitor

    // Caché en memoria de dispositivos físicos conocidos (clave: DEVPATH)
    // Necesario porque en eventos "remove" de udev el sysfs ya desapareció
    // y algunas propiedades (nombre, interfaces) pueden omitirse.
    property var _knownDevices: ({})
    property var _recentEvents: ({})
    property string _initRawBuffer: ""
    property string _liveRawBuffer: ""
    property bool _sleeping: false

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
            var info = extractDeviceInfo(props)
            monitor._knownDevices[devpath] = info
            if (!shouldSuppressEvent(devpath, action)) {
                OsdManager.triggerUsbOsd(info.name, info.icon, true)
            }
            return
        }

        // action === "remove"
        var cached = monitor._knownDevices[devpath]
        var hasPropsName = Boolean(props.ID_MODEL_ENC || props.ID_MODEL_FROM_DATABASE || props.ID_MODEL)
        var remInfo = hasPropsName ? extractDeviceInfo(props) : (cached || extractDeviceInfo(props))
        if (cached && (!props.ID_USB_INTERFACES && !props.TYPE)) {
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

    // Snapshot inicial de dispositivos USB físicos ya conectados
    Process {
        id: initScanProc
        command: ["sh", "-c", "for d in /sys/bus/usb/devices/[0-9]*-[0-9]*; do if [ -e \"$d/devnum\" ]; then udevadm info -q property -p \"$d\"; echo \"\"; fi; done"]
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
        if (initScanProc.running)   initScanProc.running   = false
        if (udevUsbMonitor.running) udevUsbMonitor.running = false
    }
}
