import QtQuick
import QtQuick.Layouts
import QtQuick.Effects
import Quickshell
import CripertoShell 1.0
import "../controls"

ColumnLayout {
    id: root

    required property var stateRef

    Layout.fillWidth: true
    spacing: 12

    onVisibleChanged: {
        if (!visible && root.stateRef && root.stateRef.passwordTestingActive) {
            root.stateRef.passwordTestingActive = false
        }
    }
    Component.onDestruction: {
        if (root.stateRef && root.stateRef.passwordTestingActive) {
            root.stateRef.passwordTestingActive = false
        }
    }

    // ESCANEO DINÁMICO DE ESTADOS LOCALES (LockStateStore)
    readonly property var localStatesList: {
        var _tick = LockStateStore.values
        var list = []
        var seen = {}

        // 1. Escanear valores actualmente en LockStateStore
        for (var k in LockStateStore.values) {
            var pipe = k.indexOf("|")
            if (pipe === -1) continue
            var sId = k.slice(0, pipe)
            var varName = k.slice(pipe + 1)
            if (LockStateStore.reservedBuiltins && LockStateStore.reservedBuiltins[varName]) continue

            var sName = I18n.t("lockscreen.editor.sim.global_scope", "Global")
            if (sId !== "@" && root.stateRef && root.stateRef.objects) {
                for (var oi = 0; oi < root.stateRef.objects.length; oi++) {
                    var obj = root.stateRef.objects[oi]
                    if (obj.id === sId) {
                        sName = obj.name || obj.alias || sId
                        break
                    }
                }
            }

            var cur = LockStateStore.values[k]
            var def = LockStateStore.declaredDefaults[k] !== undefined ? LockStateStore.declaredDefaults[k] : 0
            seen[k] = true
            list.push({
                fullKey: k,
                scopeId: sId,
                scopeName: sName,
                key: varName,
                curVal: cur,
                defaultVal: def,
                isBool: (cur === 0 || cur === 1) && (def === 0 || def === 1)
            })
        }

        // 2. Escanear objetos del preset en busca de grupos con 'state' declarado
        if (root.stateRef && root.stateRef.objects) {
            for (var i = 0; i < root.stateRef.objects.length; i++) {
                var o = root.stateRef.objects[i]
                if (o.state && typeof o.state === "object") {
                    var scId = o.id || "@"
                    var scName = o.name || o.alias || scId
                    for (var stKey in o.state) {
                        var fk = scId + "|" + stKey
                        if (!seen[fk] && (!LockStateStore.reservedBuiltins || !LockStateStore.reservedBuiltins[stKey])) {
                            seen[fk] = true
                            var stDef = o.state[stKey]
                            var stCur = LockStateStore.get(stKey, scId)
                            list.push({
                                fullKey: fk,
                                scopeId: scId,
                                scopeName: scName,
                                key: stKey,
                                curVal: stCur,
                                defaultVal: stDef,
                                isBool: (stCur === 0 || stCur === 1) && (stDef === 0 || stDef === 1)
                            })
                        }
                    }
                }

                // Escanear acciones y expresiones buscando referencias flip(x), set(x, y)
                var textsToScan = []
                if (o.actions) {
                    for (var aKey in o.actions) {
                        if (typeof o.actions[aKey] === "string") textsToScan.push(o.actions[aKey])
                    }
                }
                if (o.expressions) {
                    for (var eKey in o.expressions) {
                        if (typeof o.expressions[eKey] === "string") textsToScan.push(o.expressions[eKey])
                    }
                }

                var regex = /(?:flip|set|toggle_state|state)\s*\(\s*['"]?([a-zA-Z0-9_]+)['"]?/g
                for (var tIdx = 0; tIdx < textsToScan.length; tIdx++) {
                    var match
                    while ((match = regex.exec(textsToScan[tIdx])) !== null) {
                        var foundVar = match[1]
                        if (LockStateStore.reservedBuiltins && LockStateStore.reservedBuiltins[foundVar]) continue
                        var scTargetId = o.groupId || o.id || "@"
                        var fkScan = scTargetId + "|" + foundVar
                        if (!seen[fkScan]) {
                            seen[fkScan] = true
                            var cVal = LockStateStore.get(foundVar, scTargetId)
                            list.push({
                                fullKey: fkScan,
                                scopeId: scTargetId,
                                scopeName: o.name || o.alias || scTargetId,
                                key: foundVar,
                                curVal: cVal,
                                defaultVal: 0,
                                isBool: (cVal === 0 || cVal === 1)
                            })
                        }
                    }
                }
            }
        }

        return list
    }

    // ESCANEO CACHEADO DE VARIABLES DEL SISTEMA EN UN SOLO PASE O(N)
    readonly property var usedVarsMap: {
        var _mr = root.stateRef ? root.stateRef.metaRevision : 0
        var objs = (root.stateRef && root.stateRef.objects) ? root.stateRef.objects : []
        var map = {}
        var mediaKeys = ["hasMedia", "hasCover", "isPlaying", "mediaProgress", "mediaPosition", "mediaLength", "canNext", "canPrev", "isShuffle", "isLoop"]
        var hasAnyMediaWidget = false
        var corpus = ""
        for (var i = 0; i < objs.length; i++) {
            var obj = objs[i]
            if (!obj) continue
            if (!hasAnyMediaWidget && (obj.type === "media_title" || obj.type === "media_artist" || obj.type === "media_cover" || obj.type === "media_art" || obj.type === "media_button" || (obj.type && obj.type.indexOf("media_") === 0))) {
                hasAnyMediaWidget = true
            }
            if (obj.condition) corpus += " " + String(obj.condition)
            if (obj.visibleCondition) corpus += " " + String(obj.visibleCondition)
            if (obj.expressions) {
                for (var k in obj.expressions) corpus += " " + String(obj.expressions[k])
            }
            if (obj.actions) {
                for (var ak in obj.actions) corpus += " " + String(obj.actions[ak])
            }
        }
        if (hasAnyMediaWidget) {
            for (var m = 0; m < mediaKeys.length; m++) map[mediaKeys[m]] = true
        }
        if (corpus !== "") {
            var defs = systemVarsDefinitions
            for (var d = 0; d < defs.length; d++) {
                var key = defs[d].key
                if (!map[key] && corpus.indexOf(key) !== -1) map[key] = true
            }
        }
        return map
    }

    function isVarUsedInPreset(varName) {
        return Boolean(usedVarsMap[varName])
    }

    readonly property var systemVarsDefinitions: [
        {
            key: "hasMedia",
            label: I18n.t("lockscreen.editor.sim.v_hasMedia", "Media Active (hasMedia)"),
            type: "bool"
        },
        {
            key: "hasCover",
            label: I18n.t("lockscreen.editor.sim.v_hasCover", "Cover Available (hasCover)"),
            type: "bool"
        },
        {
            key: "isPlaying",
            label: I18n.t("lockscreen.editor.sim.v_isPlaying", "Playing Music (isPlaying)"),
            type: "bool"
        },
        {
            key: "mediaProgress",
            label: I18n.t("lockscreen.editor.sim.v_mediaProgress", "Media Progress (mediaProgress)"),
            type: "slider",
            from: 0.0,
            to: 1.0,
            stepSize: 0.01,
            decimals: 2,
            suffix: ""
        },
        {
            key: "isShuffle",
            label: I18n.t("lockscreen.editor.sim.v_isShuffle", "Shuffle Mode (isShuffle)"),
            type: "bool"
        },
        {
            key: "isLoop",
            label: I18n.t("lockscreen.editor.sim.v_isLoop", "Repeat Mode (isLoop)"),
            type: "loop"
        },
        {
            key: "canNext",
            label: I18n.t("lockscreen.editor.sim.v_canNext", "Can Skip Next (canNext)"),
            type: "bool"
        },
        {
            key: "canPrev",
            label: I18n.t("lockscreen.editor.sim.v_canPrev", "Can Skip Previous (canPrev)"),
            type: "bool"
        },
        {
            key: "battery",
            label: I18n.t("lockscreen.editor.sim.v_battery", "Battery Level (battery)"),
            type: "slider",
            from: 0,
            to: 100,
            stepSize: 1,
            decimals: 0,
            suffix: "%"
        },
        {
            key: "isCharging",
            label: I18n.t("lockscreen.editor.sim.v_isCharging", "Battery Charging (isCharging)"),
            type: "bool"
        },
        {
            key: "volume",
            label: I18n.t("lockscreen.editor.sim.v_volume", "Master Volume (volume)"),
            type: "slider",
            from: 0.0,
            to: 1.0,
            stepSize: 0.05,
            decimals: 2,
            suffix: ""
        },
        {
            key: "isCapsLock",
            label: I18n.t("lockscreen.editor.sim.v_capsLock", "Caps Lock Active (capsLockActive)"),
            type: "bool"
        },
        {
            key: "isWrongPassword",
            label: I18n.t("lockscreen.editor.sim.v_wrongPwd", "Password Error (isWrongPassword)"),
            type: "bool"
        },
        {
            key: "fingerprintAvailable",
            label: I18n.t("lockscreen.editor.sim.v_fpAvail", "Fingerprint Reader (fingerprintAvailable)"),
            type: "bool"
        },
        {
            key: "fingerprintScanning",
            label: I18n.t("lockscreen.editor.sim.v_fpScanning", "Fingerprint Scanning (fingerprintScanning)"),
            type: "bool"
        },
        {
            key: "fingerprintState",
            label: I18n.t("lockscreen.editor.sim.v_fpState", "Fingerprint State (fingerprintState)"),
            type: "fpState"
        },
        {
            key: "pamMessage",
            label: I18n.t("lockscreen.editor.sim.v_pamMsg", "PAM Message (pamMessage)"),
            type: "text"
        },
        {
            key: "lockoutSeconds",
            label: I18n.t("lockscreen.editor.sim.v_lockout", "Lockout Countdown (lockoutSeconds)"),
            type: "slider",
            from: 0,
            to: 300,
            stepSize: 1,
            decimals: 0,
            suffix: " s"
        },
        {
            key: "keyboardLayout",
            label: I18n.t("lockscreen.editor.sim.v_kbLayout", "Keyboard Layout (keyboardLayout)"),
            type: "kbLayout"
        },
        {
            key: "hour",
            label: I18n.t("lockscreen.editor.sim.v_hour", "Clock Hour (hour)"),
            type: "slider",
            from: 0,
            to: 23,
            stepSize: 1,
            decimals: 0,
            suffix: " h"
        },
        {
            key: "minute",
            label: I18n.t("lockscreen.editor.sim.v_minute", "Clock Minute (minute)"),
            type: "slider",
            from: 0,
            to: 59,
            stepSize: 1,
            decimals: 0,
            suffix: " m"
        },
        {
            key: "second",
            label: I18n.t("lockscreen.editor.sim.v_second", "Clock Second (second)"),
            type: "slider",
            from: 0,
            to: 59,
            stepSize: 1,
            decimals: 0,
            suffix: " s"
        },
        {
            key: "isMuted",
            label: I18n.t("lockscreen.editor.sim.v_isMuted", "Audio Muted (isMuted)"),
            type: "bool"
        },
        {
            key: "isRecording",
            label: I18n.t("lockscreen.editor.sim.v_isRec", "Recording Active (isRecording)"),
            type: "bool"
        },
        {
            key: "isMicActive",
            label: I18n.t("lockscreen.editor.sim.v_isMic", "Microphone Active (isMicActive)"),
            type: "bool"
        },
        {
            key: "notifCount",
            label: I18n.t("lockscreen.editor.sim.v_notifs", "Notifications (notifCount)"),
            type: "slider",
            from: 0,
            to: 20,
            stepSize: 1,
            decimals: 0,
            suffix: ""
        },
        {
            key: "isDnd",
            label: I18n.t("lockscreen.editor.sim.v_isDnd", "Do Not Disturb (isDnd)"),
            type: "bool"
        },
        {
            key: "isNight",
            label: I18n.t("lockscreen.editor.sim.v_isNight", "Night Mode (isNight)"),
            type: "bool"
        },
        {
            key: "dayProgress",
            label: I18n.t("lockscreen.editor.sim.v_dayProg", "Day Progress (dayProgress)"),
            type: "slider",
            from: 0.0,
            to: 1.0,
            stepSize: 0.01,
            decimals: 2,
            suffix: ""
        },
        {
            key: "weatherTemp",
            label: I18n.t("lockscreen.editor.sim.v_weatherTemp", "Weather Temp (weatherTemp)"),
            type: "slider",
            from: -20,
            to: 45,
            stepSize: 1,
            decimals: 0,
            suffix: "°"
        },
        {
            key: "passwordLength",
            label: I18n.t("lockscreen.editor.sim.v_pwdLen", "Password Length (passwordLength)"),
            type: "slider",
            from: 0,
            to: 24,
            stepSize: 1,
            decimals: 0,
            suffix: ""
        },
        {
            key: "isTypingPassword",
            label: I18n.t("lockscreen.editor.sim.v_isTyping", "Typing Password (isTypingPassword)"),
            type: "bool"
        },
        {
            key: "authState",
            label: I18n.t("lockscreen.editor.sim.v_authState", "Auth State (authState)"),
            type: "auth"
        },
        {
            key: "cpuUsage",
            label: I18n.t("lockscreen.editor.sim.v_cpu", "CPU Usage (cpuUsage)"),
            type: "slider",
            from: 0,
            to: 100,
            stepSize: 1,
            decimals: 0,
            suffix: "%"
        },
        {
            key: "ramUsage",
            label: I18n.t("lockscreen.editor.sim.v_ram", "RAM Usage (ramUsage)"),
            type: "slider",
            from: 0,
            to: 100,
            stepSize: 1,
            decimals: 0,
            suffix: "%"
        },
        {
            key: "audioPeak",
            label: I18n.t("lockscreen.editor.sim.v_audioPeak", "Audio Peak (audioPeak)"),
            type: "slider",
            from: 0.0,
            to: 1.0,
            stepSize: 0.05,
            decimals: 2,
            suffix: ""
        },
        {
            key: "cpuTemp",
            label: I18n.t("lockscreen.editor.sim.v_cpuTemp", "CPU Temp (cpuTemp)"),
            type: "slider",
            from: 25,
            to: 105,
            stepSize: 1,
            decimals: 0,
            suffix: "°C"
        },
        {
            key: "gpuTemp",
            label: I18n.t("lockscreen.editor.sim.v_gpuTemp", "GPU Temp (gpuTemp)"),
            type: "slider",
            from: 25,
            to: 105,
            stepSize: 1,
            decimals: 0,
            suffix: "°C"
        },
        {
            key: "netDownKbps",
            label: I18n.t("lockscreen.editor.sim.v_netDown", "Net Download (netDownKbps)"),
            type: "slider",
            from: 0,
            to: 50000,
            stepSize: 250,
            decimals: 0,
            suffix: " KB/s"
        },
        {
            key: "netUpKbps",
            label: I18n.t("lockscreen.editor.sim.v_netUp", "Net Upload (netUpKbps)"),
            type: "slider",
            from: 0,
            to: 25000,
            stepSize: 250,
            decimals: 0,
            suffix: " KB/s"
        },
        {
            key: "isWifiConnected",
            label: I18n.t("lockscreen.editor.sim.v_wifiConn", "Network Connected (isWifiConnected)"),
            type: "bool"
        },
        {
            key: "wifiSignal",
            label: I18n.t("lockscreen.editor.sim.v_wifiSig", "Wi-Fi Signal (wifiSignal)"),
            type: "slider",
            from: 0,
            to: 100,
            stepSize: 5,
            decimals: 0,
            suffix: "%"
        },
        {
            key: "isVpnActive",
            label: I18n.t("lockscreen.editor.sim.v_vpnActive", "VPN Active (isVpnActive)"),
            type: "bool"
        }
    ]

    // 1. banner de modo preview interactivo [f8]
    SectionDivider { label: I18n.t("lockscreen.editor.sim.test_mode_sec", "Test Mode") }

    Rectangle {
        Layout.fillWidth: true
        radius: 8
        color: root.stateRef.passwordTestingActive ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.18) : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.05)
        border.color: root.stateRef.passwordTestingActive ? Theme.accent : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.12)
        border.width: 1
        implicitHeight: previewCardCol.implicitHeight + 16

        ColumnLayout {
            id: previewCardCol
            anchors.fill: parent
            anchors.margins: 10
            spacing: 8

            RowLayout {
                Layout.fillWidth: true
                spacing: 8

                Rectangle {
                    width: 28; height: 28; radius: 6
                    color: root.stateRef.passwordTestingActive ? Theme.accent : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.10)
                    Image {
                        anchors.centerIn: parent
                        width: 14; height: 14
                        source: Theme.iconsPath + "play.svg"
                        sourceSize: Qt.size(14, 14)
                        layer.enabled: root.visible
                        layer.effect: MultiEffect {
                            colorization: 1.0
                            colorizationColor: root.stateRef.passwordTestingActive ? Theme.surface : Theme.accent
                        }
                    }
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 1

                    Text {
                        text: I18n.t("lockscreen.editor.sim.preview_interactive", "Interactive Preview Mode [F8]")
                        color: root.stateRef.passwordTestingActive ? Theme.accent : Theme.text
                        font { family: Theme.fontFamily; pixelSize: 11; bold: true }
                        Layout.fillWidth: true
                        elide: Text.ElideRight
                    }

                    Text {
                        text: root.stateRef.passwordTestingActive ? I18n.t("lockscreen.editor.sim.preview_active_desc", "Active: live clicks and animations") : I18n.t("lockscreen.editor.sim.preview_idle_desc", "Allows testing clicks, mini/expanded and password")
                        color: Theme.muted
                        font { family: Theme.fontFamily; pixelSize: 9 }
                        Layout.fillWidth: true
                        elide: Text.ElideRight
                    }
                }

                SquishySwitch {
                    checked: root.stateRef.passwordTestingActive
                    onToggled: val => {
                        root.stateRef.passwordTestingActive = val
                    }
                }
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: 8

                Text {
                    text: I18n.t("lockscreen.editor.sim.audio_pulse_sim", "Simulate Live Audio Wave (audioPeak / audioBand)")
                    color: LockEnv.audioSimPulse ? Theme.accent : Theme.muted
                    font { family: Theme.fontFamily; pixelSize: 10; bold: LockEnv.audioSimPulse }
                    Layout.fillWidth: true
                    elide: Text.ElideRight
                }

                SquishySwitch {
                    checked: LockEnv.audioSimPulse
                    onToggled: val => {
                        LockEnv.audioSimPulse = val
                    }
                }
            }
        }
    }

    // 2. ESTADOS LOCALES (LockStateStore)
    SectionDivider { label: I18n.t("lockscreen.editor.sim.local_states_sec", "Local States (LockStateStore)") }

    Text {
        visible: root.localStatesList.length === 0
        text: I18n.t("lockscreen.editor.sim.no_local_states", "No local state variables detected in this preset. Create them by defining 'state' in groups or with flip/set_state actions.")
        color: Theme.muted
        font { family: Theme.fontFamily; pixelSize: 10 }
        wrapMode: Text.WordWrap
        Layout.fillWidth: true
    }

    Repeater {
        model: root.localStatesList

        delegate: Rectangle {
            id: localStateItem
            Layout.fillWidth: true
            radius: 8
            color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.05)
            border.color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.10)
            border.width: 1
            implicitHeight: stItemCol.implicitHeight + 16

            ColumnLayout {
                id: stItemCol
                anchors.fill: parent
                anchors.margins: 8
                spacing: 6

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 6

                    Rectangle {
                        height: 16; radius: 4
                        implicitWidth: scopeBadgeTxt.implicitWidth + 8
                        color: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.15)
                        Text {
                            id: scopeBadgeTxt
                            anchors.centerIn: parent
                            text: modelData.scopeName
                            color: Theme.accent
                            font { family: Theme.fontFamily; pixelSize: 9; bold: true }
                        }
                    }

                    Text {
                        text: modelData.key
                        color: Theme.text
                        font { family: Theme.fontFamily; pixelSize: 11; bold: true }
                        Layout.fillWidth: true
                        elide: Text.ElideRight
                    }

                    Rectangle {
                        height: 20; radius: 4
                        implicitWidth: curValTxt.implicitWidth + 12
                        color: Qt.hsva(Theme.surface.hsvHue, Theme.surface.hsvSaturation, Theme.surface.hsvValue, 0.8)
                        border.color: Theme.accent
                        border.width: 1
                        Text {
                            id: curValTxt
                            anchors.centerIn: parent
                            text: String(modelData.curVal)
                            color: Theme.accent
                            font { family: Theme.fontFamily; pixelSize: 11; bold: true }
                        }
                    }
                }

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 6

                    // Botón Alternar 0 ↔ 1
                    Rectangle {
                        Layout.fillWidth: true
                        height: 26
                        radius: 5
                        color: btnHov.hovered ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.25) : Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.12)
                        border.color: Theme.accent
                        border.width: 1

                        HoverHandler { id: btnHov }
                        RowLayout {
                            anchors.centerIn: parent
                            spacing: 4
                            Image {
                                width: 11; height: 11
                                source: Theme.iconsPath + "refresh.svg"
                                sourceSize: Qt.size(11, 11)
                                layer.enabled: root.visible
                                layer.effect: MultiEffect { colorization: 1.0; colorizationColor: Theme.accent }
                            }
                            Text {
                                text: modelData.curVal === 0 ? I18n.t("lockscreen.editor.sim.enable_1", "Enable (1)") : I18n.t("lockscreen.editor.sim.disable_0", "Disable (0)")
                                color: Theme.accent
                                font { family: Theme.fontFamily; pixelSize: 10; bold: true }
                            }
                        }
                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                var nxt = modelData.curVal === 0 ? 1 : 0
                                LockStateStore.set(modelData.key, nxt, modelData.scopeId)
                            }
                        }
                    }

                    // Botón Step -
                    Rectangle {
                        width: 26; height: 26; radius: 5
                        color: decHov.hovered ? Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.15) : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.06)
                        border.color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.12)
                        border.width: 1
                        HoverHandler { id: decHov }
                        Text { anchors.centerIn: parent; text: "-"; color: Theme.text; font { pixelSize: 13; bold: true } }
                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                LockStateStore.inc(modelData.key, -1, undefined, undefined, false, modelData.scopeId)
                            }
                        }
                    }

                    // Botón Step +
                    Rectangle {
                        width: 26; height: 26; radius: 5
                        color: incHov.hovered ? Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.15) : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.06)
                        border.color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.12)
                        border.width: 1
                        HoverHandler { id: incHov }
                        Text { anchors.centerIn: parent; text: "+"; color: Theme.text; font { pixelSize: 13; bold: true } }
                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                LockStateStore.inc(modelData.key, 1, undefined, undefined, false, modelData.scopeId)
                            }
                        }
                    }

                    // Botón Reset
                    Rectangle {
                        width: 26; height: 26; radius: 5
                        color: rstHov.hovered ? Qt.hsva(Theme.warning.hsvHue, Theme.warning.hsvSaturation, Theme.warning.hsvValue, 0.20) : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.06)
                        border.color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.12)
                        border.width: 1
                        HoverHandler { id: rstHov }
                        Image {
                            anchors.centerIn: parent
                            width: 11; height: 11
                            source: Theme.iconsPath + "undo.svg"
                            sourceSize: Qt.size(11, 11)
                            layer.enabled: root.visible
                            layer.effect: MultiEffect { colorization: 1.0; colorizationColor: rstHov.hovered ? Theme.warning : Theme.muted }
                        }
                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                LockStateStore.set(modelData.key, modelData.defaultVal, modelData.scopeId)
                            }
                        }
                    }
                }
            }
        }
    }

    // 3. VARIABLES DEL SISTEMA (LockEnv & Simulación)
    SectionDivider { label: I18n.t("lockscreen.editor.sim.sys_vars_sec", "System Variables (LockEnv)") }

    Repeater {
        model: root.systemVarsDefinitions

        delegate: Rectangle {
            id: sysVarCard
            required property var modelData
            required property int index

            readonly property bool isUsed: root.isVarUsedInPreset(modelData.key)
            readonly property bool isOverridden: LockEnv.hasSimOverride(modelData.key)
            readonly property var currentVal: {
                var _ = LockEnv.simOverrides
                if (modelData.key === "hasMedia") return LockEnv.hasMedia
                if (modelData.key === "hasCover") return LockEnv.hasCover
                if (modelData.key === "isPlaying") return LockEnv.isAudioPlaying
                if (modelData.key === "mediaProgress") return LockEnv.mediaProgress
                if (modelData.key === "isShuffle") return LockEnv.isShuffle === 1
                if (modelData.key === "isLoop") return LockEnv.isLoop
                if (modelData.key === "canNext") return LockEnv.canNext
                if (modelData.key === "canPrev") return LockEnv.canPrev
                if (modelData.key === "battery") return LockEnv.batteryPercentage
                if (modelData.key === "isCharging") return LockEnv.isCharging
                if (modelData.key === "volume") return LockEnv.masterVolume
                if (modelData.key === "isCapsLock") return LockEnv.capsLockActive
                if (modelData.key === "isWrongPassword") return LockEnv.isWrongPassword
                if (modelData.key === "fingerprintAvailable") return LockEnv.fingerprintAvailable
                if (modelData.key === "fingerprintScanning") return LockEnv.fingerprintScanning
                if (modelData.key === "fingerprintState") return LockEnv.fingerprintState
                if (modelData.key === "pamMessage") return LockEnv.pamMessage
                if (modelData.key === "lockoutSeconds") return LockEnv.lockoutSeconds
                if (modelData.key === "keyboardLayout") return LockEnv.keyboardLayoutFull || LockEnv.keyboardLayoutShort
                if (modelData.key === "hour") return LockEnv.hour
                if (modelData.key === "minute") return LockEnv.minute
                if (modelData.key === "second") return LockEnv.second
                if (modelData.key === "isMuted") return LockEnv.isMuted
                if (modelData.key === "isRecording") return LockEnv.isRecording
                if (modelData.key === "isMicActive") return LockEnv.isMicActive
                if (modelData.key === "notifCount") return LockEnv.notifCount
                if (modelData.key === "isDnd") return LockEnv.isDnd
                if (modelData.key === "isNight") return LockEnv.isNight
                if (modelData.key === "dayProgress") return LockEnv.dayProgress
                if (modelData.key === "weatherTemp") return LockEnv.weatherTemp
                if (modelData.key === "passwordLength") return LockEnv.passwordLength
                if (modelData.key === "isTypingPassword") return LockEnv.isTypingPassword
                if (modelData.key === "authState") return LockEnv.authState
                if (modelData.key === "cpuUsage") return LockEnv.cpuUsage
                if (modelData.key === "ramUsage") return LockEnv.ramUsage
                if (modelData.key === "audioPeak") return LockEnv.audioPeak
                if (modelData.key === "cpuTemp") return LockEnv.cpuTemp
                if (modelData.key === "gpuTemp") return LockEnv.gpuTemp
                if (modelData.key === "netDownKbps") return LockEnv.netDownKbps
                if (modelData.key === "netUpKbps") return LockEnv.netUpKbps
                if (modelData.key === "isWifiConnected") return LockEnv.isWifiConnected
                if (modelData.key === "wifiSignal") return LockEnv.wifiSignal
                if (modelData.key === "isVpnActive") return LockEnv.isVpnActive
                return false
            }

            Layout.fillWidth: true
            radius: 8
            color: isOverridden ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.08) : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.04)
            border.color: isOverridden ? Theme.accent : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.08)
            border.width: 1
            implicitHeight: sysCardCol.implicitHeight + 14

            ColumnLayout {
                id: sysCardCol
                anchors.fill: parent
                anchors.margins: 8
                spacing: 6

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 6

                    // Dot indicador de override activo
                    Rectangle {
                        width: 6; height: 6; radius: 3
                        color: sysVarCard.isOverridden ? Theme.accent : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.20)
                    }

                    Text {
                        text: modelData.label
                        color: Theme.text
                        font { family: Theme.fontFamily; pixelSize: 10; bold: true }
                        Layout.fillWidth: true
                        elide: Text.ElideRight
                    }

                    // Badge "En uso"
                    Rectangle {
                        visible: sysVarCard.isUsed
                        height: 15; radius: 4
                        implicitWidth: usedTxt.implicitWidth + 8
                        color: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.20)
                        Text {
                            id: usedTxt
                            anchors.centerIn: parent
                            text: I18n.t("lockscreen.editor.sim.in_use", "In use")
                            color: Theme.accent
                            font { family: Theme.fontFamily; pixelSize: 8; bold: true }
                        }
                    }

                    // Botón Revertir Override (↺)
                    Rectangle {
                        visible: sysVarCard.isOverridden
                        width: 18; height: 18; radius: 4
                        color: rstOverrideHov.hovered ? Qt.hsva(Theme.warning.hsvHue, Theme.warning.hsvSaturation, Theme.warning.hsvValue, 0.25) : "transparent"
                        HoverHandler { id: rstOverrideHov }
                        Image {
                            anchors.centerIn: parent
                            width: 10; height: 10
                            source: Theme.iconsPath + "refresh.svg"
                            sourceSize: Qt.size(10, 10)
                            layer.enabled: root.visible
                            layer.effect: MultiEffect { colorization: 1.0; colorizationColor: Theme.warning }
                        }
                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: LockEnv.clearSimOverride(modelData.key)
                        }
                    }
                }

                // Control según tipo: Boolean
                RowLayout {
                    visible: modelData.type === "bool"
                    Layout.fillWidth: true
                    spacing: 6

                    Text {
                        text: Boolean(sysVarCard.currentVal) ? I18n.t("lockscreen.editor.sim.state_true", "State: 1 (True)") : I18n.t("lockscreen.editor.sim.state_false", "State: 0 (False)")
                        color: Boolean(sysVarCard.currentVal) ? Theme.accent : Theme.muted
                        font { family: Theme.fontFamily; pixelSize: 10 }
                        Layout.fillWidth: true
                    }

                    SquishySwitch {
                        checked: Boolean(sysVarCard.currentVal)
                        onToggled: val => {
                            LockEnv.setSimOverride(modelData.key, val)
                        }
                    }
                }

                // Control según tipo: Loop Selector
                RowLayout {
                    visible: modelData.type === "loop"
                    Layout.fillWidth: true
                    spacing: 4

                    component LoopChip: Rectangle {
                        id: lc
                        required property int loopVal
                        required property string label
                        readonly property bool isCur: Number(sysVarCard.currentVal) === loopVal
                        Layout.fillWidth: true
                        height: 24
                        radius: 4
                        color: isCur ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.25) : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.06)
                        border.color: isCur ? Theme.accent : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.12)
                        border.width: 1

                        Text {
                            anchors.centerIn: parent
                            text: lc.label
                            color: lc.isCur ? Theme.accent : Theme.text
                            font { family: Theme.fontFamily; pixelSize: 9; bold: lc.isCur }
                        }
                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: LockEnv.setSimOverride(modelData.key, lc.loopVal)
                        }
                    }

                    LoopChip { loopVal: 0; label: I18n.t("lockscreen.editor.sim.loop_0", "No Loop (0)") }
                    LoopChip { loopVal: 1; label: I18n.t("lockscreen.editor.sim.loop_1", "Track (1)") }
                    LoopChip { loopVal: 2; label: I18n.t("lockscreen.editor.sim.loop_2", "Playlist (2)") }
                }

                // Control según tipo: Auth State Selector
                RowLayout {
                    visible: modelData.type === "auth"
                    Layout.fillWidth: true
                    spacing: 4

                    Repeater {
                        model: ["idle", "typing", "checking", "fail"]
                        delegate: Rectangle {
                            id: ac
                            required property string modelData
                            readonly property bool isCur: String(sysVarCard.currentVal) === modelData
                            Layout.fillWidth: true
                            height: 24
                            radius: 4
                            color: isCur ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.25) : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.06)
                            border.color: isCur ? Theme.accent : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.12)
                            border.width: 1

                            Text {
                                anchors.centerIn: parent
                                text: ac.modelData
                                color: ac.isCur ? Theme.accent : Theme.text
                                font { family: Theme.fontFamily; pixelSize: 9; bold: ac.isCur }
                            }
                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: LockEnv.setSimOverride("authState", ac.modelData)
                            }
                        }
                    }
                }

                // Control según tipo: Fingerprint State
                Flow {
                    visible: modelData.type === "fpState"
                    Layout.fillWidth: true
                    spacing: 4

                    Repeater {
                        model: ["idle", "scanning", "match", "no_match", "error"]
                        delegate: Rectangle {
                            id: fps
                            required property string modelData
                            readonly property bool isCur: String(sysVarCard.currentVal) === modelData
                            implicitWidth: fpsTxt.implicitWidth + 12
                            height: 24
                            radius: 4
                            color: isCur ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.25) : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.06)
                            border.color: isCur ? Theme.accent : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.12)
                            border.width: 1

                            Text {
                                id: fpsTxt
                                anchors.centerIn: parent
                                text: fps.modelData
                                color: fps.isCur ? Theme.accent : Theme.text
                                font { family: Theme.fontFamily; pixelSize: 9; bold: fps.isCur }
                            }
                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: LockEnv.setSimOverride("fingerprintState", fps.modelData)
                            }
                        }
                    }
                }

                // Control según tipo: Text Input (PAM message, etc.)
                Rule9TextInput {
                    visible: modelData.type === "text"
                    Layout.fillWidth: true
                    text: String(sysVarCard.currentVal || "")
                    placeholder: I18n.t("lockscreen.editor.sim.text_ph", "Simulated message…")
                    showClearBtn: true
                    onTextModified: newText => {
                        LockEnv.setSimOverride(modelData.key, newText)
                    }
                }

                // Control según tipo: Keyboard Layout Quick Picker
                Flow {
                    visible: modelData.type === "kbLayout"
                    Layout.fillWidth: true
                    spacing: 4

                    Repeater {
                        model: ["English (US)", "Spanish (Latin American)", "Spanish (Spain)", "French", "German"]
                        delegate: Rectangle {
                            id: kbl
                            required property string modelData
                            readonly property bool isCur: String(sysVarCard.currentVal) === modelData
                            implicitWidth: kblTxt.implicitWidth + 12
                            height: 24
                            radius: 4
                            color: isCur ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.25) : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.06)
                            border.color: isCur ? Theme.accent : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.12)
                            border.width: 1

                            Text {
                                id: kblTxt
                                anchors.centerIn: parent
                                text: kbl.modelData
                                color: kbl.isCur ? Theme.accent : Theme.text
                                font { family: Theme.fontFamily; pixelSize: 9; bold: kbl.isCur }
                            }
                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: LockEnv.setSimOverride("keyboardLayout", kbl.modelData)
                            }
                        }
                    }
                }

                // Control según tipo: Slider
                KitchenSinkSlider {
                    visible: modelData.type === "slider"
                    label: ""
                    value: typeof sysVarCard.currentVal === "number" ? sysVarCard.currentVal : 0
                    from: modelData.from !== undefined ? modelData.from : 0
                    to: modelData.to !== undefined ? modelData.to : 100
                    stepSize: modelData.stepSize !== undefined ? modelData.stepSize : 1
                    decimals: modelData.decimals !== undefined ? modelData.decimals : 0
                    suffix: modelData.suffix !== undefined ? modelData.suffix : ""
                    onValueModified: val => {
                        LockEnv.setSimOverride(modelData.key, val)
                    }
                }
            }
        }
    }

    // 4. botón global: restablecer todas las simulaciones
    Rectangle {
        Layout.fillWidth: true
        height: 32
        radius: 8
        color: rstAllHov.hovered ? Qt.hsva(Theme.warning.hsvHue, Theme.warning.hsvSaturation, Theme.warning.hsvValue, 0.22) : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.06)
        border.color: Qt.hsva(Theme.warning.hsvHue, Theme.warning.hsvSaturation, Theme.warning.hsvValue, 0.35)
        border.width: 1

        HoverHandler { id: rstAllHov }
        RowLayout {
            anchors.centerIn: parent
            spacing: 6
            Image {
                width: 13; height: 13
                source: Theme.iconsPath + "refresh.svg"
                sourceSize: Qt.size(13, 13)
                layer.enabled: root.visible
                layer.effect: MultiEffect { colorization: 1.0; colorizationColor: Theme.warning }
            }
            Text {
                text: I18n.t("lockscreen.editor.sim.reset_all", "Reset All Simulations")
                color: Theme.warning
                font { family: Theme.fontFamily; pixelSize: 11; bold: true }
            }
        }
        MouseArea {
            anchors.fill: parent
            cursorShape: Qt.PointingHandCursor
            onClicked: {
                LockEnv.clearAllSimOverrides()
                LockStateStore.reset()
            }
        }
    }
}
