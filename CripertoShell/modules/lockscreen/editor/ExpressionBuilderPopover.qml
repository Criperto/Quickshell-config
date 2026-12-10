import QtQuick
import QtQuick.Layouts
import QtQuick.Effects
import CripertoShell 1.0
import ".."
import "../widgets"
import "./controls"
import "../LockFunctions.js" as LockFunctions

Item {
    id: studioRoot

    required property var stateRef
    property Item anchorPanel: null
    property real screenWidth: 1920
    property real screenHeight: 1080

    readonly property bool isOpen: !!(stateRef && stateRef.fxBuilderOpen && stateRef.hudVisible)
    readonly property string propKey: stateRef ? (stateRef.fxBuilderPropertyKey || "") : ""
    readonly property string propLabel: stateRef ? (stateRef.fxBuilderLabel || propKey) : propKey
    readonly property string propKind: stateRef ? (stateRef.fxBuilderKind || "number") : "number"
    readonly property string targetObjId: stateRef ? (stateRef.selectedObjectId || "") : ""
    readonly property string scopeId: {
        if (!stateRef || !stateRef.selectedObject) return "@"
        return stateRef.selectedObject.groupId ? String(stateRef.selectedObject.groupId) : "@"
    }

    property string draftExpr: ""
    property int activeStudioTab: 0 // 0: Recetas, 1: Variables, 2: Funciones, 3: Física
    property string searchFilter: ""

    readonly property var validation: LockExpressionEngine.validateExpression(draftExpr, propKind)
    readonly property bool isDraftValid: draftExpr.trim() === "" || validation.valid

    readonly property string currentMotionType: {
        if (!stateRef || propKey === "" || typeof stateRef.getPropertyMotion !== "function") return "instant"
        var m = stateRef.getPropertyMotion(propKey)
        if (!m || typeof m !== "object") return "instant"
        return m.type || "spring"
    }
    readonly property var currentMotionObj: (stateRef && propKey !== "" && typeof stateRef.getPropertyMotion === "function") ? stateRef.getPropertyMotion(propKey) : null
    readonly property real curSpringK: (currentMotionObj && currentMotionObj.spring !== undefined) ? Number(currentMotionObj.spring) : 10.0
    readonly property real curSpringDamping: (currentMotionObj && currentMotionObj.damping !== undefined) ? Number(currentMotionObj.damping) : 0.65
    readonly property real curSpringMass: (currentMotionObj && currentMotionObj.mass !== undefined) ? Number(currentMotionObj.mass) : 1.0

    visible: isOpen
    z: 9600
    anchors.fill: parent

    function syncFromState() {
        if (!stateRef || propKey === "" || typeof stateRef.getPropertyExpression !== "function") {
            draftExpr = ""
            return
        }
        draftExpr = stateRef.getPropertyExpression(propKey) || ""
        searchFilter = ""
    }

    onIsOpenChanged: {
        if (isOpen) {
            syncFromState()
        }
    }
    Component.onCompleted: {
        if (isOpen) {
            syncFromState()
        }
    }
    onPropKeyChanged: {
        if (isOpen) {
            syncFromState()
        }
    }
    onTargetObjIdChanged: {
        if (isOpen) {
            syncFromState()
        }
    }

    function insertSnippet(snippet) {
        var s = String(snippet || "")
        if (s === "") return
        var cur = studioRoot.draftExpr.trim()
        if (studioRoot.propKind === "color") {
            studioRoot.draftExpr = s
        } else if (cur === "") {
            studioRoot.draftExpr = s
        } else if (s.startsWith("+") || s.startsWith("-") || s.startsWith("*")) {
            studioRoot.draftExpr = cur + " " + s
        } else if (s.indexOf("(") !== -1 && (s.startsWith("sin") || s.startsWith("cos") || s.startsWith("when") || s.startsWith("morph") || s.startsWith("once") || s.startsWith("pulse"))) {
            studioRoot.draftExpr = s
        } else {
            studioRoot.draftExpr = cur + " + " + s
        }
    }

    function insertVariable(varName) {
        var cur = studioRoot.draftExpr
        if (cur.trim() === "") {
            studioRoot.draftExpr = varName
        } else if (cur.endsWith("(") || cur.endsWith(",") || cur.endsWith(" ") || cur.endsWith("?") || cur.endsWith(":")) {
            studioRoot.draftExpr = cur + varName
        } else {
            studioRoot.draftExpr = cur + " + " + varName
        }
    }

    function applyDraft() {
        if (!studioRoot.stateRef || studioRoot.propKey === "") return
        if (!studioRoot.isDraftValid) return
        var clean = studioRoot.draftExpr.trim()
        studioRoot.stateRef.setPropertyExpression(studioRoot.propKey, clean)
        if (clean !== "" && studioRoot.stateRef.notify) {
            studioRoot.stateRef.notify(I18n.t("lockscreen.editor.fx_applied", "Expression applied to ") + studioRoot.propLabel, "info")
        }
        studioRoot.stateRef.closeFxBuilder()
    }

    // Drivers de vista previa en tiempo real
    LockPropertyDriverImpl {
        id: numPreviewDriver
        propName: studioRoot.propKey
        baseValue: 0
        expression: (studioRoot.isOpen && studioRoot.propKind === "number" && studioRoot.isDraftValid) ? studioRoot.draftExpr : ""
        scopeId: studioRoot.scopeId
        objId: studioRoot.targetObjId + "__fx_preview"
        motionConfig: studioRoot.currentMotionObj
    }

    LockColorPropertyDriver {
        id: colPreviewDriver
        propName: studioRoot.propKey
        baseColor: Theme.accent
        expression: (studioRoot.isOpen && studioRoot.propKind === "color" && studioRoot.isDraftValid) ? studioRoot.draftExpr : ""
        scopeId: studioRoot.scopeId
        objId: studioRoot.targetObjId + "__fx_preview"
    }

    readonly property var studioVariables: {
        if (!studioRoot.isOpen) return []
        var _t = (typeof LockExpressionEngine !== "undefined") ? LockExpressionEngine.contextRevision : 0
        var list = [
            { name: "isPlaying",      val: String(LockEnv.isAudioPlaying),       desc: I18n.t("lockscreen.expr.vars.isPlaying", "Media currently playing (0/1)") },
            { name: "hasMedia",       val: String(LockEnv.hasMedia),             desc: I18n.t("lockscreen.expr.vars.hasMedia", "Active MPRIS player present") },
            { name: "hasCover",       val: String(LockEnv.hasCover),             desc: I18n.t("lockscreen.expr.vars.hasCover", "Track has cover art") },
            { name: "mediaProgress",  val: LockEnv.mediaProgress.toFixed(2),     desc: I18n.t("lockscreen.expr.vars.mediaProgress", "Track progress (0.0 - 1.0)") },
            { name: "mediaPosition",  val: Math.round(LockEnv.mediaPosition) + "s", desc: I18n.t("lockscreen.expr.vars.mediaPosition", "Elapsed audio seconds") },
            { name: "mediaLength",    val: Math.round(LockEnv.mediaLength) + "s", desc: I18n.t("lockscreen.expr.vars.mediaDuration", "Total audio duration") },
            { name: "battery",        val: Math.round(LockEnv.batteryPercentage) + "%", desc: I18n.t("lockscreen.expr.vars.battery", "Battery level (0 - 100)") },
            { name: "isCharging",     val: String(LockEnv.isCharging),           desc: I18n.t("lockscreen.expr.vars.isCharging", "Charger connected") },
            { name: "volume",         val: Math.round(LockEnv.masterVolume * 100) + "%", desc: I18n.t("lockscreen.expr.vars.volume", "Master volume (0.0 - 1.0)") },
            { name: "isHovered",      val: "0/1",                                desc: I18n.t("lockscreen.expr.vars.isHovered", "Cursor over element") },
            { name: "isPressed",      val: "0/1",                                desc: I18n.t("lockscreen.expr.vars.isPressed", "Button pressed in hitbox") },
            { name: "isCapsLock",     val: String(LockEnv.capsLockActive),       desc: I18n.t("lockscreen.expr.vars.capsLockActive", "Caps Lock active") },
            { name: "isWrongPassword",val: String(LockEnv.isWrongPassword),      desc: I18n.t("lockscreen.expr.vars.isWrongPassword", "Authentication error active") },
            { name: "fingerprintAvailable", val: String(LockEnv.fingerprintAvailable), desc: I18n.t("lockscreen.expr.vars.fingerprintAvailable", "Fingerprint reader available (0/1)") },
            { name: "fingerprintScanning",  val: String(LockEnv.fingerprintScanning),  desc: I18n.t("lockscreen.expr.vars.fingerprintScanning", "Fingerprint scan in progress (0/1)") },
            { name: "fingerprintState",     val: LockEnv.fingerprintState,             desc: I18n.t("lockscreen.expr.vars.fingerprintState", "Fingerprint state (idle|scanning|match|no_match|error)") },
            { name: "pamMessage",           val: LockEnv.pamMessage || "-",            desc: I18n.t("lockscreen.expr.vars.pamMessage", "Latest PAM/faillock informational message") },
            { name: "lockoutSeconds",       val: String(LockEnv.lockoutSeconds) + "s", desc: I18n.t("lockscreen.expr.vars.lockoutSeconds", "Remaining account lockout seconds") },
            { name: "keyboardLayout",       val: LockEnv.keyboardLayoutShort || "-",   desc: I18n.t("lockscreen.expr.vars.keyboardLayout", "Short active XKB keyboard layout (e.g. US, ES)") },
            { name: "time",           val: "s",                                  desc: I18n.t("lockscreen.expr.vars.time", "Continuous animated time") },
            { name: "hour",           val: String(LockEnv.hour),                 desc: I18n.t("lockscreen.expr.vars.hour", "Current hour (0 - 23)") },
            { name: "minute",         val: String(LockEnv.minute),               desc: I18n.t("lockscreen.expr.vars.minute", "Current minute (0 - 59)") },
            { name: "second",         val: String(LockEnv.second),               desc: I18n.t("lockscreen.expr.vars.second", "Current second (0 - 59)") },
            { name: "isMuted",        val: String(LockEnv.isMuted),              desc: I18n.t("lockscreen.expr.vars.isMuted", "Master audio muted (0/1)") },
            { name: "isRecording",    val: String(LockEnv.isRecording),          desc: I18n.t("lockscreen.expr.vars.isRecording", "Screen recording active (0/1)") },
            { name: "isMicActive",    val: String(LockEnv.isMicActive),          desc: I18n.t("lockscreen.expr.vars.isMicActive", "Microphone in use (0/1)") },
            { name: "notifCount",     val: String(LockEnv.notifCount),           desc: I18n.t("lockscreen.expr.vars.notifCount", "Unread notifications") },
            { name: "canDismissNotif",val: "0/1",                                desc: I18n.t("lockscreen.expr.vars.canDismissNotif", "True inside notification card when X button dismiss is enabled") },
            { name: "hasNotifImage",  val: "0/1",                                desc: I18n.t("lockscreen.expr.vars.hasNotifImage", "Notification has attached image (0/1)") },
            { name: "hasNotifAppIcon",val: "0/1",                                desc: I18n.t("lockscreen.expr.vars.hasNotifAppIcon", "Notification has app icon (0/1)") },
            { name: "notifUrgency",   val: "0..2",                               desc: I18n.t("lockscreen.expr.vars.notifUrgency", "Notification urgency level (0=low, 1=normal, 2=critical)") },
            { name: "notifIndex",     val: "0..N",                               desc: I18n.t("lockscreen.expr.vars.notifIndex", "Zero-based index of card inside notif_list") },
            { name: "isDnd",          val: String(LockEnv.isDnd),                desc: I18n.t("lockscreen.expr.vars.isDnd", "Do Not Disturb active (0/1)") },
            { name: "isNight",        val: String(LockEnv.isNight),              desc: I18n.t("lockscreen.expr.vars.isNight", "Night / moon phase (0/1)") },
            { name: "dayProgress",    val: LockEnv.dayProgress.toFixed(2),       desc: I18n.t("lockscreen.expr.vars.dayProgress", "Day progress (0.0 - 1.0)") },
            { name: "weatherTemp",    val: Math.round(LockEnv.weatherTemp) + "°", desc: I18n.t("lockscreen.expr.vars.weatherTemp", "Current weather temperature") },
            { name: "passwordLength", val: String(LockEnv.passwordLength),       desc: I18n.t("lockscreen.expr.vars.passwordLength", "Current password length") },
            { name: "isTypingPassword", val: String(LockEnv.isTypingPassword),   desc: I18n.t("lockscreen.expr.vars.isTypingPassword", "Typing password (0/1)") },
            { name: "authState",      val: LockEnv.authState,                    desc: I18n.t("lockscreen.expr.vars.authState", "Auth state (idle|typing|checking|fail)") },
            { name: "cpuUsage",       val: Math.round(LockEnv.cpuUsage) + "%",   desc: I18n.t("lockscreen.expr.vars.cpuUsage", "Live CPU usage (0 - 100)") },
            { name: "ramUsage",       val: Math.round(LockEnv.ramUsage) + "%",   desc: I18n.t("lockscreen.expr.vars.ramUsage", "Live RAM usage (0 - 100)") },
            { name: "cpuTemp",        val: Math.round(LockEnv.cpuTemp) + "°C",   desc: I18n.t("lockscreen.expr.vars.cpuTemp", "CPU sensor temperature (°C)") },
            { name: "gpuTemp",        val: Math.round(LockEnv.gpuTemp) + "°C",   desc: I18n.t("lockscreen.expr.vars.gpuTemp", "GPU sensor temperature (°C)") },
            { name: "netDownKbps",    val: Math.round(LockEnv.netDownKbps) + " KB/s", desc: I18n.t("lockscreen.expr.vars.netDownKbps", "Network download rate (KB/s)") },
            { name: "netUpKbps",      val: Math.round(LockEnv.netUpKbps) + " KB/s",   desc: I18n.t("lockscreen.expr.vars.netUpKbps", "Network upload rate (KB/s)") },
            { name: "isWifiConnected",val: String(LockEnv.isWifiConnected),      desc: I18n.t("lockscreen.expr.vars.isWifiConnected", "Wi-Fi or Ethernet connected (0/1)") },
            { name: "wifiSignal",     val: String(LockEnv.wifiSignal) + "%",     desc: I18n.t("lockscreen.expr.vars.wifiSignal", "Wi-Fi signal percentage (0 - 100)") },
            { name: "wifiSsid",       val: LockEnv.wifiSsid || "-",              desc: I18n.t("lockscreen.expr.vars.wifiSsid", "Active network name (SSID)") },
            { name: "isVpnActive",    val: String(LockEnv.isVpnActive),          desc: I18n.t("lockscreen.expr.vars.isVpnActive", "Active VPN / WireGuard tunnel (0/1)") },
            { name: "audioPeak",      val: LockEnv.audioPeak.toFixed(2),         desc: I18n.t("lockscreen.expr.vars.audioPeak", "Live audio output peak level (0.0 - 1.0)") },
            { name: "surfaceW",       val: Math.round(LockEnv.screenW) + "px",   desc: I18n.t("lockscreen.expr.vars.surfaceW", "Current monitor surface width (px)") },
            { name: "surfaceH",       val: Math.round(LockEnv.screenH) + "px",   desc: I18n.t("lockscreen.expr.vars.surfaceH", "Current monitor surface height (px)") },
            { name: "aspectRatio",    val: LockEnv.screenH > 0 ? (LockEnv.screenW / LockEnv.screenH).toFixed(2) : "1.78", desc: I18n.t("lockscreen.expr.vars.aspectRatio", "Surface width/height aspect ratio") },
            { name: "isPortrait",     val: LockEnv.screenH > LockEnv.screenW ? "1" : "0", desc: I18n.t("lockscreen.expr.vars.isPortrait", "Screen is vertical/portrait (0/1)") },
            { name: "isFocusedScreen",val: "0/1",                                desc: I18n.t("lockscreen.expr.vars.isFocusedScreen", "True on monitor with active focus (0/1)") },
            { name: "pi",             val: "3.1416",                             desc: I18n.t("lockscreen.expr.vars.pi", "Pi constant") }
        ]
        // Variables locales de grupo / state
        if (studioRoot.stateRef && studioRoot.stateRef.selectedObject && studioRoot.stateRef.selectedObject.groupId) {
            var gObj = studioRoot.stateRef.getObjectById(studioRoot.stateRef.selectedObject.groupId)
            if (gObj && gObj.state) {
                var keys = Object.keys(gObj.state)
                for (var i = 0; i < keys.length; i++) {
                    var k = keys[i]
                    list.unshift({
                        name: k,
                        val: String(LockStateStore.get(k, studioRoot.scopeId)),
                        desc: I18n.t("lockscreen.expr.var_local_state", "Local group state")
                    })
                }
            }
        }
        return list
    }

    readonly property var studioRecipes: studioRoot.propKind === "color"
        ? [
            { title: I18n.t("lockscreen.expr.recipes.color_active_t", "Active vs Idle"), expr: "isPlaying ? accent : muted", desc: I18n.t("lockscreen.expr.recipes.color_active_d", "Accent color while playing music") },
            { title: I18n.t("lockscreen.expr.recipes.color_hover_t", "Smooth Hover Morph"), expr: "morph(isHovered, text, accent, 180)", desc: I18n.t("lockscreen.expr.recipes.color_hover_d", "Interpolates color on hover") },
            { title: I18n.t("lockscreen.expr.recipes.color_low_bat_t", "Low Battery Alert"), expr: "battery < 20 ? #ef4444 : accent", desc: I18n.t("lockscreen.expr.recipes.color_low_bat_d", "Red below 20%") },
            { title: I18n.t("lockscreen.expr.recipes.color_bat_grad_t", "Gradual Battery"), expr: "mix(#ef4444, accent, clamp(battery / 100, 0, 1))", desc: I18n.t("lockscreen.expr.recipes.color_bat_grad_d", "Continuous mix by charge level") },
            { title: I18n.t("lockscreen.expr.recipes.color_cover_accent_t", "Cover Accent"), expr: "isPlaying ? mediaAccent : alpha(text, 0.55)", desc: I18n.t("lockscreen.expr.recipes.color_cover_accent_d", "Dominant color of active album") },
            { title: I18n.t("lockscreen.expr.recipes.color_pulse_t", "Soft Accent Pulse"), expr: "pulse(2200, accent, color3)", desc: I18n.t("lockscreen.expr.recipes.color_pulse_d", "Harmonic 2.2s pulse") },
            { title: I18n.t("lockscreen.expr.recipes.color_rec_t", "Recording Alert"), expr: "isRecording ? #ef4444 : alpha(muted, 0.35)", desc: I18n.t("lockscreen.expr.recipes.color_rec_d", "Reactive capture indicator") },
            { title: I18n.t("lockscreen.expr.recipes.color_pwd_err_t", "Password Error"), expr: "when(isWrongPassword, #ff5555, accent, 150)", desc: I18n.t("lockscreen.expr.recipes.color_pwd_err_d", "Instant flash on failure") }
        ]
        : [
            { title: I18n.t("lockscreen.expr.recipes.num_osc_t", "Harmonic Oscillation"), expr: "sin(time * 2) * 12", desc: I18n.t("lockscreen.expr.recipes.num_osc_d", "Continuous sinusoidal float") },
            { title: I18n.t("lockscreen.expr.recipes.num_breathe_t", "Breathing on Playback"), expr: "isPlaying ? (1.0 + sin(time * 3) * 0.05) : 1.0", desc: I18n.t("lockscreen.expr.recipes.num_breathe_d", "Subtle pulse only with audio") },
            { title: I18n.t("lockscreen.expr.recipes.num_media_bar_t", "Audio Progress Bar"), expr: "mediaProgress * 304", desc: I18n.t("lockscreen.expr.recipes.num_media_bar_d", "Dynamic width per track") },
            { title: I18n.t("lockscreen.expr.recipes.num_cpu_bar_t", "Smoothed CPU Bar"), expr: "remapClamp(cpuUsage, 0, 100, 8, 220)", desc: I18n.t("lockscreen.expr.recipes.num_cpu_bar_d", "Continuous width by CPU usage") },
            { title: I18n.t("lockscreen.expr.recipes.num_tri_t", "Slow Triangle Wave"), expr: "triangle(time, 4.0, 0.45, 1.0)", desc: I18n.t("lockscreen.expr.recipes.num_tri_d", "Periodic linear brightness or opacity") },
            { title: I18n.t("lockscreen.expr.recipes.num_hover_scale_t", "Smooth Hover Scale"), expr: "morph(isHovered, 1.0, 1.08, 160, OutBack)", desc: I18n.t("lockscreen.expr.recipes.num_hover_scale_d", "Smooth zoom on hover") },
            { title: I18n.t("lockscreen.expr.recipes.num_intro_t", "One-Shot Intro"), expr: "once(0.4, 1.0, 260, 0, OutBack)", desc: I18n.t("lockscreen.expr.recipes.num_intro_d", "Animation when lockscreen appears") },
            { title: I18n.t("lockscreen.expr.recipes.num_clock_sec_t", "Second Hand"), expr: "second * 6", desc: I18n.t("lockscreen.expr.recipes.num_clock_sec_d", "True analog clock angle") },
            { title: I18n.t("lockscreen.expr.recipes.num_audio_cond_t", "Audio Conditional"), expr: "when(isPlaying, 1.0, 0.35, 200)", desc: I18n.t("lockscreen.expr.recipes.num_audio_cond_d", "Reactive opacity or factor") },
            { title: I18n.t("lockscreen.expr.recipes.num_audio_band_t", "Spectrum Equalizer Bar"), expr: "audioBand(0, 12, 140)", desc: I18n.t("lockscreen.expr.recipes.num_audio_band_d", "Reactive height by audio frequency band") },
            { title: I18n.t("lockscreen.expr.recipes.num_audio_bass_t", "Bass Peak Bounce"), expr: "lerp(1.0, 1.32, audioPeak)", desc: I18n.t("lockscreen.expr.recipes.num_audio_bass_d", "Reactive scale pulsing with output audio peak") },
            { title: I18n.t("lockscreen.expr.recipes.num_portrait_w_t", "Portrait Responsive Width"), expr: "when(isPortrait, surfaceW * 0.85, 380)", desc: I18n.t("lockscreen.expr.recipes.num_portrait_w_d", "Adapts element width per screen orientation") }
        ]

    readonly property var catalogFunctions: {
        var raw = LockFunctions.getCatalogList()
        var q = studioRoot.searchFilter.trim().toLowerCase()
        if (q === "") return raw
        return raw.filter(function(f) {
            return f.name.toLowerCase().indexOf(q) !== -1
                || (f.desc || "").toLowerCase().indexOf(q) !== -1
                || (f.category || "").toLowerCase().indexOf(q) !== -1
        })
    }

    // Backdrop ligero para cerrar si se pulsa fuera del Studio
    MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        onClicked: if (studioRoot.stateRef) studioRoot.stateRef.closeFxBuilder()
    }

    Rectangle {
        id: studioCard
        width: Math.min(370, Math.max(290, studioRoot.screenWidth - 40))
        height: Math.min(540, Math.max(340, studioRoot.screenHeight - 120))
        x: studioRoot.anchorPanel
            ? Math.max(16, studioRoot.anchorPanel.x - width - 12)
            : Math.max(16, studioRoot.screenWidth - width - 340)
        y: studioRoot.anchorPanel
            ? Math.max(12, Math.min(studioRoot.screenHeight - height - 74, studioRoot.anchorPanel.y + 40))
            : 80
        radius: 14
        color: Qt.hsva(Theme.surface.hsvHue, Theme.surface.hsvSaturation, Math.min(1, Theme.surface.hsvValue + 0.05), 0.98)
        border.color: Theme.accent
        border.width: 1

        layer.enabled: studioRoot.visible && !GamemodeService.gamemodeActive
        layer.effect: MultiEffect {
            shadowEnabled: !GamemodeService.gamemodeActive
            shadowColor: "#a0000000"
            shadowBlur: 0.75
            shadowVerticalOffset: 8
        }

        MouseArea {
            anchors.fill: parent
            acceptedButtons: Qt.LeftButton | Qt.RightButton
            onClicked: mouse => mouse.accepted = true
        }

        ColumnLayout {
            anchors { fill: parent; margins: 12 }
            spacing: 8

            // Header
            RowLayout {
                Layout.fillWidth: true
                spacing: 8

                Rectangle {
                    height: 20
                    implicitWidth: fxTag.implicitWidth + 10
                    radius: 5
                    color: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.22)
                    border.color: Theme.accent
                    border.width: 1
                    Text {
                        id: fxTag
                        anchors.centerIn: parent
                        text: "fx"
                        color: Theme.accent
                        font { family: Theme.fontFamily; pixelSize: 10; bold: true }
                    }
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 0
                    Text {
                        text: I18n.t("lockscreen.expr.studio_prefix", "Studio [fx] · ") + studioRoot.propLabel
                        color: Theme.text
                        font { family: Theme.fontFamily; pixelSize: 12; bold: true }
                        elide: Text.ElideRight
                        Layout.fillWidth: true
                    }
                    Text {
                        text: I18n.t("lockscreen.expr.prop_label", "Property: ") + studioRoot.propKey + " (" + (studioRoot.propKind === "color" ? I18n.t("lockscreen.expr.mode_color", "Color") : I18n.t("lockscreen.expr.mode_numeric", "Numeric")) + ")"
                        color: Theme.muted
                        font { family: Theme.fontFamily; pixelSize: 9 }
                        elide: Text.ElideRight
                        Layout.fillWidth: true
                    }
                }

                // Vista previa en vivo
                Rectangle {
                    visible: studioRoot.draftExpr.trim() !== "" && studioRoot.isDraftValid
                    height: 22
                    implicitWidth: studioRoot.propKind === "color" ? 56 : (liveValTxt.implicitWidth + 14)
                    radius: 6
                    color: Qt.hsva(Theme.surface.hsvHue, Theme.surface.hsvSaturation, Theme.surface.hsvValue - 0.05, 0.90)
                    border.color: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.45)
                    border.width: 1

                    Row {
                        anchors.centerIn: parent
                        spacing: 4
                        Rectangle {
                            visible: studioRoot.propKind === "color"
                            width: 12; height: 12; radius: 3
                            anchors.verticalCenter: parent.verticalCenter
                            color: colPreviewDriver.value
                            border.color: Qt.rgba(1, 1, 1, 0.25)
                            border.width: 1
                        }
                        Text {
                            id: liveValTxt
                            anchors.verticalCenter: parent.verticalCenter
                            text: studioRoot.propKind === "color"
                                ? String(colPreviewDriver.value)
                                : ("= " + (Math.round(numPreviewDriver.value * 100) / 100))
                            color: Theme.accent
                            font { family: Theme.fontFamily; pixelSize: 9; bold: true }
                        }
                    }
                }

                Rectangle {
                    width: 22; height: 22; radius: 6
                    color: studioCloseHov.hovered ? Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.14) : "transparent"
                    HoverHandler { id: studioCloseHov }
                    Image {
                        anchors.centerIn: parent
                        width: 11; height: 11
                        source: Theme.iconsPath + "close.svg"
                        sourceSize: Qt.size(11, 11)
                        layer.enabled: studioRoot.visible
                        layer.effect: MultiEffect { colorization: 1.0; colorizationColor: Theme.muted }
                    }
                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: if (studioRoot.stateRef) studioRoot.stateRef.closeFxBuilder()
                    }
                }
            }

            // Caja de edición directa + validación AST
            Rectangle {
                Layout.fillWidth: true
                height: 36
                radius: 8
                color: Qt.hsva(Theme.surface.hsvHue, Theme.surface.hsvSaturation, Math.max(0, Theme.surface.hsvValue - 0.05), 0.95)
                border.color: !studioRoot.isDraftValid
                    ? Theme.danger
                    : (exprField.activeFocus ? Theme.accent : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.16))
                border.width: (!studioRoot.isDraftValid || exprField.activeFocus) ? 1.5 : 1

                TextInput {
                    id: exprField
                    anchors { fill: parent; leftMargin: 10; rightMargin: 10 }
                    verticalAlignment: TextInput.AlignVCenter
                    color: Theme.text
                    font { family: Theme.fontFamily; pixelSize: 11; bold: true }
                    selectByMouse: true
                    clip: true
                    CustomTextCursor {}

                    Component.onCompleted: text = studioRoot.draftExpr
                    Connections {
                        target: studioRoot
                        function onDraftExprChanged() {
                            if (exprField.text !== studioRoot.draftExpr) {
                                exprField.text = studioRoot.draftExpr
                            }
                        }
                    }

                    onTextEdited: {
                        if (studioRoot.draftExpr !== text) studioRoot.draftExpr = text
                    }
                    onAccepted: studioRoot.applyDraft()
                    Keys.onEscapePressed: if (studioRoot.stateRef) studioRoot.stateRef.closeFxBuilder()

                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: studioRoot.propKind === "color" ? I18n.t("lockscreen.expr.ph_color", "Ex: isPlaying ? accent : muted") : I18n.t("lockscreen.expr.ph_numeric", "Ex: sin(time * 2) * 10")
                        color: Theme.muted
                        opacity: 0.55
                        font: exprField.font
                        visible: exprField.text === "" && !exprField.activeFocus
                    }
                }
            }

            // Error AST inline si es inválido
            Rectangle {
                visible: !studioRoot.isDraftValid && studioRoot.draftExpr.trim() !== ""
                Layout.fillWidth: true
                implicitHeight: errTxt.implicitHeight + 8
                radius: 6
                color: Qt.hsva(Theme.danger.hsvHue, Theme.danger.hsvSaturation, Theme.danger.hsvValue, 0.14)
                border.color: Theme.danger
                border.width: 1

                Text {
                    id: errTxt
                    anchors { fill: parent; margins: 6 }
                    text: studioRoot.validation.error || I18n.t("lockscreen.expr.invalid_expr", "Invalid expression")
                    color: Theme.danger
                    font { family: Theme.fontFamily; pixelSize: 9; bold: true }
                    wrapMode: Text.WordWrap
                }
            }

            // Selector interno del Studio
            RowLayout {
                Layout.fillWidth: true
                spacing: 4

                Repeater {
                    model: [
                        { id: 0, label: I18n.t("lockscreen.expr.tab_recipes", "Recipes") },
                        { id: 1, label: I18n.t("lockscreen.expr.tab_variables", "Variables") },
                        { id: 2, label: I18n.t("lockscreen.expr.tab_functions", "Functions") },
                        { id: 3, label: I18n.t("lockscreen.expr.tab_physics", "Physics") }
                    ]
                    delegate: Rectangle {
                        required property var modelData
                        readonly property bool isCur: studioRoot.activeStudioTab === modelData.id
                        Layout.fillWidth: true
                        height: 25
                        radius: 6
                        color: isCur
                            ? Theme.accent
                            : (stTabHov.hovered ? Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.10) : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.04))
                        border.color: isCur ? Theme.accent : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.08)
                        border.width: 1
                        HoverHandler { id: stTabHov }

                        Text {
                            anchors.centerIn: parent
                            text: modelData.label
                            color: isCur ? Theme.surface : Theme.text
                            font { family: Theme.fontFamily; pixelSize: 10; bold: isCur }
                        }

                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                studioRoot.activeStudioTab = modelData.id
                                studioRoot.searchFilter = ""
                            }
                        }
                    }
                }
            }

            // Buscador para Variables y Funciones
            Rule9TextInput {
                visible: studioRoot.activeStudioTab === 1 || studioRoot.activeStudioTab === 2
                text: studioRoot.searchFilter
                placeholder: studioRoot.activeStudioTab === 1 ? I18n.t("lockscreen.expr.filter_vars", "Filter variables…") : I18n.t("lockscreen.expr.filter_funcs", "Filter functions…")
                showClearBtn: true
                onTextModified: t => studioRoot.searchFilter = t
            }

            // Contenido deslizable del Studio
            Item {
                Layout.fillWidth: true
                Layout.fillHeight: true

                Flickable {
                    id: studioFlick
                    anchors.fill: parent
                    contentWidth: width - studioVbar.reservedSpace
                    contentHeight: studioBodyCol.implicitHeight
                    clip: true
                    boundsBehavior: Flickable.StopAtBounds

                    CustomScrollBar {
                        id: studioVbar
                        flickable: studioFlick
                    }

                    ColumnLayout {
                        id: studioBodyCol
                        width: studioFlick.contentWidth
                        spacing: 6

                        // TAB 0: RECETAS (1 CLIC)
                        Repeater {
                            model: studioRoot.activeStudioTab === 0 ? studioRoot.studioRecipes : []
                            delegate: Rectangle {
                                required property var modelData
                                Layout.fillWidth: true
                                implicitHeight: recCol.implicitHeight + 12
                                radius: 8
                                color: recHov.hovered
                                    ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.14)
                                    : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.04)
                                border.color: recHov.hovered
                                    ? Theme.accent
                                    : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.09)
                                border.width: 1
                                HoverHandler { id: recHov }

                                ColumnLayout {
                                    id: recCol
                                    anchors { top: parent.top; left: parent.left; right: parent.right; margins: 8 }
                                    spacing: 2

                                    RowLayout {
                                        Layout.fillWidth: true
                                        Text {
                                            text: modelData.title
                                            color: Theme.text
                                            font { family: Theme.fontFamily; pixelSize: 10; bold: true }
                                            Layout.fillWidth: true
                                        }
                                        Text {
                                            text: I18n.t("lockscreen.expr.use_btn", "Use")
                                            color: Theme.accent
                                            font { family: Theme.fontFamily; pixelSize: 9; bold: true }
                                            visible: recHov.hovered
                                        }
                                    }
                                    Text {
                                        text: modelData.expr
                                        color: Theme.accent
                                        font { family: Theme.fontFamily; pixelSize: 10 }
                                        elide: Text.ElideRight
                                        Layout.fillWidth: true
                                    }
                                    Text {
                                        text: modelData.desc
                                        color: Theme.muted
                                        font { family: Theme.fontFamily; pixelSize: 9 }
                                        Layout.fillWidth: true
                                        wrapMode: Text.WordWrap
                                    }
                                }

                                MouseArea {
                                    anchors.fill: parent
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: studioRoot.insertSnippet(modelData.expr)
                                }
                            }
                        }

                        // TAB 1: VARIABLES CON VALOR EN VIVO
                        Repeater {
                            model: {
                                if (studioRoot.activeStudioTab !== 1) return []
                                var q = studioRoot.searchFilter.trim().toLowerCase()
                                if (q === "") return studioRoot.studioVariables
                                return studioRoot.studioVariables.filter(function(v) {
                                    return v.name.toLowerCase().indexOf(q) !== -1 || v.desc.toLowerCase().indexOf(q) !== -1
                                })
                            }
                            delegate: Rectangle {
                                required property var modelData
                                Layout.fillWidth: true
                                implicitHeight: varRow.implicitHeight + 10
                                radius: 7
                                color: varHov.hovered
                                    ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.14)
                                    : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.04)
                                border.color: varHov.hovered
                                    ? Theme.accent
                                    : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.08)
                                border.width: 1
                                HoverHandler { id: varHov }

                                RowLayout {
                                    id: varRow
                                    anchors { fill: parent; margins: 7 }
                                    spacing: 6

                                    ColumnLayout {
                                        Layout.fillWidth: true
                                        spacing: 1
                                        Text {
                                            text: modelData.name
                                            color: Theme.accent
                                            font { family: Theme.fontFamily; pixelSize: 10; bold: true }
                                        }
                                        Text {
                                            text: modelData.desc
                                            color: Theme.muted
                                            font { family: Theme.fontFamily; pixelSize: 9 }
                                            elide: Text.ElideRight
                                            Layout.fillWidth: true
                                        }
                                    }

                                    Rectangle {
                                        height: 18
                                        implicitWidth: liveChipTxt.implicitWidth + 10
                                        radius: 4
                                        color: Qt.hsva(Theme.surface.hsvHue, Theme.surface.hsvSaturation, Theme.surface.hsvValue - 0.06, 0.85)
                                        border.color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.14)
                                        border.width: 1
                                        Text {
                                            id: liveChipTxt
                                            anchors.centerIn: parent
                                            text: modelData.val
                                            color: Theme.text
                                            font { family: Theme.fontFamily; pixelSize: 9; bold: true }
                                        }
                                    }
                                }

                                MouseArea {
                                    anchors.fill: parent
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: studioRoot.insertVariable(modelData.name)
                                }
                            }
                        }

                        // TAB 2: CATALOGO DINAMICO DE FUNCIONES
                        Repeater {
                            model: studioRoot.activeStudioTab === 2 ? studioRoot.catalogFunctions : []
                            delegate: Rectangle {
                                required property var modelData
                                Layout.fillWidth: true
                                implicitHeight: fnCol.implicitHeight + 12
                                radius: 8
                                color: fnHov.hovered
                                    ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.14)
                                    : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.04)
                                border.color: fnHov.hovered
                                    ? Theme.accent
                                    : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.08)
                                border.width: 1
                                HoverHandler { id: fnHov }

                                ColumnLayout {
                                    id: fnCol
                                    anchors { top: parent.top; left: parent.left; right: parent.right; margins: 8 }
                                    spacing: 2

                                    RowLayout {
                                        Layout.fillWidth: true
                                        Text {
                                            text: modelData.signature || modelData.name
                                            color: Theme.accent
                                            font { family: Theme.fontFamily; pixelSize: 10; bold: true }
                                            Layout.fillWidth: true
                                            elide: Text.ElideRight
                                        }
                                        Text {
                                            text: modelData.category || ""
                                            color: Theme.muted
                                            font { family: Theme.fontFamily; pixelSize: 8 }
                                        }
                                    }

                                    Text {
                                        readonly property string fnDesc: modelData.name ? I18n.t("lockscreen.expr.funcs." + modelData.name.toLowerCase(), modelData.desc || "") : (modelData.desc || "")
                                        visible: fnDesc !== ""
                                        text: fnDesc
                                        color: Theme.muted
                                        font { family: Theme.fontFamily; pixelSize: 9 }
                                        wrapMode: Text.WordWrap
                                        Layout.fillWidth: true
                                    }
                                }

                                MouseArea {
                                    anchors.fill: parent
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: studioRoot.insertSnippet(modelData.snippet || (modelData.name + "()"))
                                }
                            }
                        }

                        // TAB 3: FISICA / SPRING INLINE
                        ColumnLayout {
                            visible: studioRoot.activeStudioTab === 3
                            Layout.fillWidth: true
                            spacing: 8

                            Text {
                                text: I18n.t("lockscreen.expr.physics_help", "Smooths jumps when the formula changes value (such as conditionals, music, or hover).")
                                color: Theme.muted
                                font { family: Theme.fontFamily; pixelSize: 9 }
                                wrapMode: Text.WordWrap
                                Layout.fillWidth: true
                            }

                            Flow {
                                Layout.fillWidth: true
                                spacing: 6

                                readonly property var motionPresets: [
                                    { label: I18n.t("lockscreen.expr.spring_direct", "Direct (No Spring)"), mode: "instant", k: 0, d: 0, m: 1 },
                                    { label: I18n.t("lockscreen.expr.spring_soft", "Soft Spring"), mode: "spring", k: 7.5, d: 0.92, m: 0.5 },
                                    { label: I18n.t("lockscreen.expr.spring_reactive", "Reactive Spring"), mode: "spring", k: 12.0, d: 0.85, m: 0.8 },
                                    { label: I18n.t("lockscreen.expr.spring_bouncy", "Bouncy Spring"), mode: "spring", k: 16.0, d: 0.50, m: 1.0 }
                                ]

                                Repeater {
                                    model: parent.motionPresets
                                    delegate: Rectangle {
                                        required property var modelData
                                        readonly property bool isSel: modelData.mode === "instant"
                                            ? studioRoot.currentMotionType === "instant"
                                            : (studioRoot.currentMotionType === "spring"
                                               && Math.abs(studioRoot.curSpringK - modelData.k) < 0.2
                                               && Math.abs(studioRoot.curSpringDamping - modelData.d) < 0.03)
                                        height: 24
                                        implicitWidth: mpTxt.implicitWidth + 14
                                        radius: 6
                                        color: isSel ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.24) : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.05)
                                        border.color: isSel ? Theme.accent : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.12)
                                        border.width: 1
                                        Text {
                                            id: mpTxt
                                            anchors.centerIn: parent
                                            text: modelData.label
                                            color: isSel ? Theme.accent : Theme.text
                                            font { family: Theme.fontFamily; pixelSize: 9; bold: isSel }
                                        }
                                        MouseArea {
                                            anchors.fill: parent
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: {
                                                if (!studioRoot.stateRef || studioRoot.propKey === "") return
                                                if (modelData.mode === "instant") {
                                                    studioRoot.stateRef.setPropertyMotion(studioRoot.propKey, null)
                                                } else {
                                                    studioRoot.stateRef.setPropertyMotion(studioRoot.propKey, {
                                                        type: "spring",
                                                        spring: modelData.k,
                                                        damping: modelData.d,
                                                        mass: modelData.m,
                                                        epsilon: LockExpressionEngine.getDefaultEpsilon(studioRoot.propKey)
                                                    })
                                                }
                                            }
                                        }
                                    }
                                }
                            }

                            ColumnLayout {
                                visible: studioRoot.currentMotionType === "spring"
                                Layout.fillWidth: true
                                spacing: 6

                                KitchenSinkSlider {
                                    label: I18n.t("lockscreen.expr.stiffness", "Stiffness")
                                    value: studioRoot.curSpringK
                                    from: 2.0; to: 30.0; stepSize: 0.5; decimals: 1
                                    onValueModified: val => {
                                        if (studioRoot.stateRef && studioRoot.propKey !== "") {
                                            studioRoot.stateRef.setPropertyMotion(studioRoot.propKey, {
                                                type: "spring",
                                                spring: val,
                                                damping: studioRoot.curSpringDamping,
                                                mass: studioRoot.curSpringMass,
                                                epsilon: LockExpressionEngine.getDefaultEpsilon(studioRoot.propKey)
                                            })
                                        }
                                    }
                                }
                                KitchenSinkSlider {
                                    label: I18n.t("lockscreen.expr.damping", "Damping")
                                    value: studioRoot.curSpringDamping
                                    from: 0.2; to: 1.5; stepSize: 0.02; decimals: 2
                                    onValueModified: val => {
                                        if (studioRoot.stateRef && studioRoot.propKey !== "") {
                                            studioRoot.stateRef.setPropertyMotion(studioRoot.propKey, {
                                                type: "spring",
                                                spring: studioRoot.curSpringK,
                                                damping: val,
                                                mass: studioRoot.curSpringMass,
                                                epsilon: LockExpressionEngine.getDefaultEpsilon(studioRoot.propKey)
                                            })
                                        }
                                    }
                                }
                                KitchenSinkSlider {
                                    label: I18n.t("lockscreen.expr.mass", "Mass (Inertia)")
                                    value: studioRoot.curSpringMass
                                    from: 0.2; to: 2.5; stepSize: 0.05; decimals: 2
                                    onValueModified: val => {
                                        if (studioRoot.stateRef && studioRoot.propKey !== "") {
                                            studioRoot.stateRef.setPropertyMotion(studioRoot.propKey, {
                                                type: "spring",
                                                spring: studioRoot.curSpringK,
                                                damping: studioRoot.curSpringDamping,
                                                mass: val,
                                                epsilon: LockExpressionEngine.getDefaultEpsilon(studioRoot.propKey)
                                            })
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }

            // Barra inferior de acciones
            RowLayout {
                Layout.fillWidth: true
                spacing: 8

                Rectangle {
                    height: 30
                    implicitWidth: clrBtnTxt.implicitWidth + 18
                    radius: 7
                    color: clrHov.hovered ? Qt.hsva(Theme.danger.hsvHue, Theme.danger.hsvSaturation, Theme.danger.hsvValue, 0.22) : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.06)
                    border.color: clrHov.hovered ? Theme.danger : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.12)
                    border.width: 1
                    HoverHandler { id: clrHov }
                    Text {
                        id: clrBtnTxt
                        anchors.centerIn: parent
                        text: I18n.t("lockscreen.editor.clear_expression", "Limpiar [fx]")
                        color: clrHov.hovered ? Theme.danger : Theme.muted
                        font { family: Theme.fontFamily; pixelSize: 10; bold: true }
                    }
                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            studioRoot.draftExpr = ""
                            if (studioRoot.stateRef && studioRoot.propKey !== "") {
                                studioRoot.stateRef.setPropertyExpression(studioRoot.propKey, "")
                                studioRoot.stateRef.setPropertyMotion(studioRoot.propKey, null)
                                studioRoot.stateRef.closeFxBuilder()
                            }
                        }
                    }
                }

                Item { Layout.fillWidth: true }

                Rectangle {
                    height: 30
                    implicitWidth: applyTxt.implicitWidth + 24
                    radius: 7
                    enabled: studioRoot.isDraftValid
                    opacity: studioRoot.isDraftValid ? 1.0 : 0.45
                    color: applyHov.hovered ? Qt.lighter(Theme.accent, 1.08) : Theme.accent
                    HoverHandler { id: applyHov; enabled: studioRoot.isDraftValid }

                    Text {
                        id: applyTxt
                        anchors.centerIn: parent
                        text: I18n.t("lockscreen.editor.apply", "Aplicar")
                        color: Theme.surface
                        font { family: Theme.fontFamily; pixelSize: 10; bold: true }
                    }
                    MouseArea {
                        anchors.fill: parent
                        enabled: studioRoot.isDraftValid
                        cursorShape: studioRoot.isDraftValid ? Qt.PointingHandCursor : Qt.ForbiddenCursor
                        onClicked: studioRoot.applyDraft()
                    }
                }
            }
        }
    }
}
