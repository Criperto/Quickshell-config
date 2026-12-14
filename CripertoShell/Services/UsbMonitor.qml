import Quickshell
import Quickshell.Io
import QtQuick
import CripertoShell 1.0

Scope {
    id: monitor

    // Caché en memoria de dispositivos físicos conocidos (clave: DEVPATH)
    property var _knownDevices: ({})
    property var _kernelShown: ({})
    property var _recentEvents: ({})
    property var _pendingProbes: []
    property var _activeProbeItem: null
    property string _probeBuffer: ""
    property string _initRawBuffer: ""
    property string _liveRawBuffer: ""
    property bool _sleeping: false

    // Script POSIX reutilizable para leer subsistemas enlazados por el kernel ($1 = /sys$DEVPATH)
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

    // Inspección rápida completa de sysfs para eventos KERNEL (antes de que udevd termine mtp-probe/hwdb)
    readonly property string _sysfsInspectSnippet:
        "if [ -d \"$1\" ]; then " +
        "  prod=$(cat \"$1/product\" 2>/dev/null || true); " +
        "  manuf=$(cat \"$1/manufacturer\" 2>/dev/null || true); " +
        "  dc=$(cat \"$1/bDeviceClass\" 2>/dev/null || true); " +
        "  ds=$(cat \"$1/bDeviceSubClass\" 2>/dev/null || true); " +
        "  dp=$(cat \"$1/bDeviceProtocol\" 2>/dev/null || true); " +
        "  ifaces=''; " +
        "  for iface in \"$1\"/*:*; do " +
        "    [ -d \"$iface\" ] || continue; " +
        "    ic=$(cat \"$iface/bInterfaceClass\" 2>/dev/null || true); " +
        "    isc=$(cat \"$iface/bInterfaceSubClass\" 2>/dev/null || true); " +
        "    ip=$(cat \"$iface/bInterfaceProtocol\" 2>/dev/null || true); " +
        "    if [ -n \"$ic\" ] && [ -n \"$isc\" ] && [ -n \"$ip\" ]; then " +
        "      ifaces=\"${ifaces}:${ic}${isc}${ip}\"; " +
        "    fi; " +
        "  done; " +
        "  [ -n \"$ifaces\" ] && ifaces=\"${ifaces}:\"; " +
        monitor._sysfsCapsSnippet + "; " +
        "  printf 'QS_SYS_PRODUCT=%s\\n' \"$prod\"; " +
        "  printf 'QS_SYS_MANUF=%s\\n' \"$manuf\"; " +
        "  if [ -n \"$dc\" ] && [ -n \"$ds\" ] && [ -n \"$dp\" ]; then " +
        "    printf 'QS_SYS_TYPE=%d/%d/%d\\n' \"$((0x$dc))\" \"$((0x$ds))\" \"$((0x$dp))\"; " +
        "  fi; " +
        "  printf 'QS_SYS_INTERFACES=%s\\n' \"$ifaces\"; " +
        "  printf 'QS_USB_CAPS=%s\\n' \"$caps\"; " +
        "fi"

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
        interval: 120
        repeat: false
        onTriggered: monitor.processNextPendingProbe()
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
        if ((props.PRODUCT || "").toLowerCase().indexOf("1d6b/") === 0) return true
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

        var sysProd = (props.QS_SYS_PRODUCT || "").trim()
        if (sysProd !== "") return sysProd

        var vendorEnc = decodeUdevHex(props.ID_VENDOR_ENC)
        if (vendorEnc !== "") return vendorEnc

        var vendorDb = (props.ID_VENDOR_FROM_DATABASE || "").trim()
        if (vendorDb !== "") return vendorDb

        var sysManuf = (props.QS_SYS_MANUF || "").trim()
        if (sysManuf !== "") return sysManuf

        return I18n.t("osd.usb.generic_device", "Dispositivo USB")
    }

    function extractDeviceInfo(props) {
        var ifaces = (props.ID_USB_INTERFACES && props.ID_USB_INTERFACES !== "")
            ? props.ID_USB_INTERFACES
            : (props.QS_SYS_INTERFACES || "")
        var devType = (props.TYPE && props.TYPE !== "")
            ? props.TYPE
            : (props.QS_SYS_TYPE || "")

        return {
            name: formatDeviceName(props),
            icon: Theme.getUsbDeviceIcon({
                interfaces: ifaces,
                type: devType,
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
        var keys = Object.keys(monitor._recentEvents)
        if (keys.length > 50) {
            for (var i = 0; i < keys.length; i++) {
                var k = keys[i]
                if ((now - monitor._recentEvents[k].ts) >= 5000) {
                    delete monitor._recentEvents[k]
                }
            }
        }

        var last = monitor._recentEvents[devpath]
        if (last && last.action === action && (now - last.ts) < 800) {
            return true
        }
        monitor._recentEvents[devpath] = { action: action, ts: now }
        return false
    }

    function cancelPendingProbes(devpath) {
        if (monitor._pendingProbes && monitor._pendingProbes.length > 0) {
            monitor._pendingProbes = monitor._pendingProbes.filter(function(item) {
                return item && item.devpath !== devpath
            })
        }
        if (monitor._activeProbeItem && monitor._activeProbeItem.devpath === devpath) {
            monitor._activeProbeItem.cancelled = true
        }
    }

    function enqueueProbe(devpath, props, mode, delayMs) {
        // Si llega un initial nuevo para el mismo devpath, cancelar previos
        if (mode === "initial") {
            cancelPendingProbes(devpath)
        }
        var arr = monitor._pendingProbes.slice()
        arr.push({
            devpath: devpath,
            props: props,
            mode: mode,
            readyAt: Date.now() + (delayMs || 0),
            cancelled: false
        })
        arr.sort(function(a, b) { return a.readyAt - b.readyAt })
        monitor._pendingProbes = arr
        processNextPendingProbe()
    }

    function processNextPendingProbe() {
        if (probeProc.running) return
        if (!monitor._pendingProbes || monitor._pendingProbes.length === 0) return

        var now = Date.now()
        var head = monitor._pendingProbes[0]
        if (head.readyAt > now) {
            probeTimer.interval = Math.max(10, head.readyAt - now)
            probeTimer.restart()
            return
        }

        monitor._pendingProbes = monitor._pendingProbes.slice(1)
        monitor._activeProbeItem = head
        monitor._probeBuffer = ""
        probeProc.command = ["sh", "-c", monitor._sysfsInspectSnippet, "usb-probe", "/sys" + head.devpath]
        probeProc.running = true
    }

    function mergeProps(baseProps, extraProps) {
        var merged = {}
        var k
        if (baseProps) {
            for (k in baseProps) merged[k] = baseProps[k]
        }
        if (extraProps) {
            for (k in extraProps) {
                if (extraProps[k] !== "" || merged[k] === undefined) {
                    merged[k] = extraProps[k]
                }
            }
        }
        return merged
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
        var source = props._source || "UDEV"

        if (action === "add") {
            if (source === "KERNEL") {
                var suppressed = shouldSuppressEvent(devpath, "add")
                monitor._knownDevices[devpath] = extractDeviceInfo(props)
                if (suppressed) {
                    enqueueProbe(devpath, props, "cache_only", 120)
                } else {
                    monitor._kernelShown[devpath] = true
                    enqueueProbe(devpath, props, "initial", 0)
                }
                return
            }

            // source === "UDEV"
            if (monitor._kernelShown[devpath]) {
                // Ya se mostró inmediatamente en KERNEL; solo refinar con metadatos completos de udev/sysfs
                enqueueProbe(devpath, props, "refine", 0)
            } else {
                var udevSuppressed = shouldSuppressEvent(devpath, "add")
                monitor._knownDevices[devpath] = extractDeviceInfo(props)
                enqueueProbe(devpath, props, udevSuppressed ? "cache_only" : "initial", 0)
            }
            return
        }

        // action === "remove"
        cancelPendingProbes(devpath)
        delete monitor._kernelShown[devpath]

        var cached = monitor._knownDevices[devpath]
        var hasPropsName = Boolean(props.ID_MODEL_ENC || props.ID_MODEL_FROM_DATABASE || props.ID_MODEL)
        var remInfo = hasPropsName ? extractDeviceInfo(props) : (cached || extractDeviceInfo(props))
        if (cached && cached.icon) {
            remInfo = { name: remInfo.name, icon: cached.icon }
        }
        delete monitor._knownDevices[devpath]

        if (!shouldSuppressEvent(devpath, "remove")) {
            OsdManager.triggerUsbOsd(remInfo.name, remInfo.icon, false, devpath)
        }
    }

    function parseBlockText(blockText) {
        if (!blockText) return null
        var lines = blockText.split(/\r?\n/)
        var props = {}
        var count = 0
        for (var i = 0; i < lines.length; i++) {
            var line = lines[i]
            if (i === 0) {
                var hdr = line.trim()
                if (hdr.indexOf("KERNEL") === 0) props._source = "KERNEL"
                else if (hdr.indexOf("UDEV") === 0) props._source = "UDEV"
            }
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

    // Sonda ultra rápida de sysfs (inmediata en KERNEL add y refinamiento a +120ms / UDEV add)
    Process {
        id: probeProc
        running: false

        stdout: SplitParser {
            splitMarker: ""
            onRead: chunk => { monitor._probeBuffer += chunk }
        }

        onRunningChanged: {
            if (!running) {
                var item = monitor._activeProbeItem
                var raw = monitor._probeBuffer
                monitor._activeProbeItem = null
                monitor._probeBuffer = ""

                if (item && !item.cancelled && monitor._knownDevices[item.devpath]) {
                    var sysProps = monitor.parseBlockText(raw)
                    var merged = monitor.mergeProps(item.props, sysProps)
                    var info = monitor.extractDeviceInfo(merged)
                    monitor._knownDevices[item.devpath] = info

                    if (item.mode === "initial") {
                        OsdManager.triggerUsbOsd(info.name, info.icon, true, item.devpath)
                        // Refinamiento único a +120ms por si el kernel termina de enlazar drivers (video4linux/net/hid)
                        monitor.enqueueProbe(item.devpath, merged, "refine", 120)
                    } else if (item.mode === "refine") {
                        OsdManager.refineUsbOsd(item.devpath, info.name, info.icon)
                    }
                }

                if (monitor._pendingProbes.length > 0) {
                    monitor.processNextPendingProbe()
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

    // Monitor reactivo en tiempo real: KERNEL (instantáneo) + UDEV (refinamiento completo)
    Process {
        id: udevUsbMonitor
        command: ["stdbuf", "-oL", "udevadm", "monitor", "--kernel", "--udev", "--property", "--subsystem-match=usb/usb_device"]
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
