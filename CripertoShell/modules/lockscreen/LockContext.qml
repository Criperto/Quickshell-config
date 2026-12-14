import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland
import Quickshell.Services.Pam
import CripertoShell 1.0

Scope {
	id: root
	signal unlocked()
	signal failed()
	signal ready()        // emitida cuando todo está listo y se puede bloquear
	signal unlockReady()  // emitida cuando PAM ok; la superficie anima y llama completeUnlock()

	property string currentText: ""
	property bool unlockInProgress: false
	property bool showFailure: false
	readonly property alias unlockFailed: root.showFailure
	property bool pamError: false
	property bool unlockSuccess: false
	property bool _completedUnlock: false
	property bool testMode: false
	property bool active: true
	property bool capsLockActive: (typeof OsdManager !== "undefined") ? OsdManager.capsOn : false
	property bool isDimmed: false

	// Biometría / Huella dactilar (fprintd) y mensajes PAM / faillock
	property bool _fpHardwareAvailable: false
	property int _fpEnrolledCount: 0
	property string _fpDevicePath: ""
	property bool _fpAutoStartedThisLock: false
	property int _fpAutoRetries: 0
	readonly property int _fpMaxAutoRetries: 3
	readonly property bool fingerprintEnabled: (typeof LockscreenConfig === "undefined" || LockscreenConfig.enableFingerprint !== false)
	readonly property bool fingerprintAvailable: !root.testMode && root._fpHardwareAvailable && root._fpEnrolledCount > 0 && root.fingerprintEnabled
	property bool fingerprintScanning: false
	property string fingerprintState: "idle" // "idle" | "scanning" | "match" | "no_match" | "error" | "unavailable"
	property string pamInfoMessage: ""
	property bool pamInfoIsError: false
	property int lockoutSecondsRemaining: 0

	property string wallpaperPath: ""
	readonly property string _xdgDir: Quickshell.env("XDG_RUNTIME_DIR") || "/dev/shm"
	readonly property string _homeDir: Quickshell.env("HOME") || ""

	function resolveInitialScreen() {
		if (typeof Hyprland !== "undefined" && Hyprland.focusedMonitor && Hyprland.focusedMonitor.name && Quickshell.screens) {
			var found = Quickshell.screens.find(s => s.name === Hyprland.focusedMonitor.name)
			if (found) return found
		}
		return (Quickshell.screens && Quickshell.screens.length > 0) ? Quickshell.screens[0] : null
	}

	// Pantalla actualmente con foco interactivo (por defecto el monitor enfocado o el primario)
	property var activeScreen: resolveInitialScreen()

	Connections {
		target: Quickshell
		function onScreensChanged() {
			if (!root.activeScreen || !Quickshell.screens || !Quickshell.screens.includes(root.activeScreen)) {
				root.activeScreen = root.resolveInitialScreen()
			}
		}
	}

	function setActiveScreen(s) {
		if (s) {
			root.activeScreen = s
		}
	}

	// Llamada por LockSurface al terminar su animación de salida
	function completeUnlock() {
		if (_completedUnlock) return
		_completedUnlock = true
		root.unlocked()
	}

	property string wallpaperType: ""
	property string cachedWallpaper: ""

	function _resolveWallpaper() {
		var t = root.wallpaperType
		if (t === "video") {
			var f = root._xdgDir + "/qs_video_frame.png"
			var cur = root.cachedWallpaper
			return "file://" + (cur !== "" ? cur : f)
		}
		var p = root.cachedWallpaper
		return p !== "" ? "file://" + p : ""
	}

	// Retorna la ruta al wallpaper independiente para cada monitor
	function getWallpaperPath(screenName) {
		var sName = screenName || (root.activeScreen ? root.activeScreen.name : "")
		var t = root.wallpaperType
		if (t === "video") {
			var monFrame = root._xdgDir + "/qs_video_frame_" + sName + ".png"
			var f = root._xdgDir + "/qs_video_frame.png"
			return "file://" + (sName !== "" ? monFrame : f)
		}
		if (sName !== "") {
			if (typeof WallpaperConfig !== "undefined") {
				var wpMon = WallpaperConfig.getWallpaperForMonitor(sName)
				if (wpMon && wpMon !== "") return "file://" + wpMon
			}
		}
		return root.wallpaperPath
	}

	// Lectura nativa directa sin subshells (0ms con preload: true)
	FileView {
		id: cacheFile
		path: root._homeDir + "/.cache/qs-wallpaper/current"
		preload: true
		watchChanges: false
		printErrors: false
		onLoaded: {
			try {
				root.cachedWallpaper = (text() || "").trim()
			} catch(e) {
				console.warn("[LockContext] Error reading cached wallpaper:", e)
			}
			root.wallpaperPath = root._resolveWallpaper()
		}
	}

	FileView {
		id: typeFile
		path: root._homeDir + "/.cache/qs-wallpaper/type"
		preload: true
		watchChanges: false
		printErrors: false
		onLoaded: {
			try {
				root.wallpaperType = (text() || "").trim()
			} catch(e) {
				console.warn("[LockContext] Error reading wallpaper type:", e)
			}
			root.wallpaperPath = root._resolveWallpaper()
		}
	}

	property bool _readyEmitted: false
	function _emitReadyOnce(reason) {
		if (_readyEmitted) return
		_readyEmitted = true
		LockBenchmark.log("LockContext", "ready() emitido: " + reason)
		root.ready()
	}

	function resetForNewLock() {
		unlockFallbackTimer.stop()
		unlockSafetyTimer.stop()
		pendingPowerTimeoutTimer.stop()
		fpRetryTimer.stop()
		lockoutTimer.stop()
		if (pam.active) pam.abort()
		if (fprintPam.active) fprintPam.abort()
		root.currentText = ""
		root.unlockInProgress = false
		root.showFailure = false
		root.pamError = false
		root.unlockSuccess = false
		root._completedUnlock = false
		root.pendingPowerAction = ""
		root.isDimmed = false
		root.fingerprintScanning = false
		root._fpAutoRetries = 0
		root._fpAutoStartedThisLock = false
		root.fingerprintState = root.fingerprintAvailable ? "idle" : "unavailable"
		root.pamInfoMessage = ""
		root.pamInfoIsError = false
		root.lockoutSecondsRemaining = 0
		root._readyEmitted = false
		root.activeScreen = root.resolveInitialScreen()
		cacheFile.reload()
		typeFile.reload()
		if (typeof LockStateStore !== "undefined") LockStateStore.reset()
		if (typeof LockActions !== "undefined") LockActions.cancelAll()
		if (typeof LockBenchmark !== "undefined") LockBenchmark.reset()
		if (typeof LockClock !== "undefined") LockClock.reset()
		if (root.active && !root.testMode) root.probeFingerprint()
		root._emitReadyOnce("embedded")
	}

	onActiveChanged: {
		if (!root.active) {
			unlockFallbackTimer.stop()
			unlockSafetyTimer.stop()
			pendingPowerTimeoutTimer.stop()
			fpRetryTimer.stop()
			lockoutTimer.stop()
			if (fpDeviceProc.running) fpDeviceProc.running = false
			if (fpListProc.running) fpListProc.running = false
			if (pam.active) pam.abort()
			if (fprintPam.active) fprintPam.abort()
			if (typeof LockActions !== "undefined") LockActions.cancelAll()
			root.fingerprintScanning = false
			root.currentText = ""
		}
	}

	Component.onCompleted: {
		root.activeScreen = resolveInitialScreen()
		root.wallpaperPath = root._resolveWallpaper()
		LockBenchmark.log("LockContext", "Completed - ActiveScreen: " + (root.activeScreen ? root.activeScreen.name : "null") + " - Wallpaper: " + root.wallpaperPath)
		if (root.active && !root.testMode) root.probeFingerprint()
		root._emitReadyOnce(root.testMode ? "testMode" : "immediate")
	}

	Component.onDestruction: {
		unlockFallbackTimer.stop()
		unlockSafetyTimer.stop()
		pendingPowerTimeoutTimer.stop()
		fpRetryTimer.stop()
		lockoutTimer.stop()
		if (fpDeviceProc.running) fpDeviceProc.running = false
		if (fpListProc.running) fpListProc.running = false
		if (pam.active) pam.abort()
		if (fprintPam.active) fprintPam.abort()
		root.currentText = ""
	}

	// Clear failure/success states once the user starts typing, and reset pending action inactivity timer.
	onCurrentTextChanged: {
		showFailure = false
		unlockSuccess = false
		if (root.pendingPowerAction !== "" && !root.unlockInProgress) {
			pendingPowerTimeoutTimer.restart()
		}
	}

	property string pendingPowerAction: ""
	readonly property bool hasPendingPowerAction: pendingPowerAction !== ""
	property int powerAuthTimeoutMs: 30000

	Timer {
		id: pendingPowerTimeoutTimer
		interval: root.powerAuthTimeoutMs
		repeat: false
		onTriggered: {
			if (!root.unlockInProgress && root.pendingPowerAction !== "") {
				LockBenchmark.log("PowerAction", "Pending power action timed out after " + root.powerAuthTimeoutMs + "ms: " + root.pendingPowerAction)
				root.cancelPendingAction()
			}
		}
	}

	onPendingPowerActionChanged: {
		if (pendingPowerAction !== "" && !unlockInProgress) {
			pendingPowerTimeoutTimer.restart()
		} else {
			pendingPowerTimeoutTimer.stop()
		}
	}

	function requestPowerAction(action) {
		var requireAuth = (typeof LockscreenConfig !== "undefined" && LockscreenConfig.requirePowerAuth !== undefined)
			? LockscreenConfig.requirePowerAuth : true
		if (!requireAuth) {
			executePowerAction(action)
			return
		}
		if (pendingPowerAction === action) {
			cancelPendingAction()
			return
		}
		pendingPowerAction = action
		pendingPowerTimeoutTimer.restart()
	}

	function cancelPendingAction() {
		pendingPowerTimeoutTimer.stop()
		pendingPowerAction = ""
	}

	function executePowerAction(action) {
		if (root.testMode) {
			console.log("[Lockscreen Test] Executing simulated power action: " + action)
			return
		}
		var cmd = []
		if (action === "shutdown") {
			cmd = ["systemctl", "poweroff"]
		} else if (action === "reboot") {
			cmd = ["systemctl", "reboot"]
		} else if (action === "suspend") {
			cmd = ["systemctl", "suspend"]
		} else if (action === "logout") {
			cmd = ["sh", "-c", "if command -v uwsm >/dev/null 2>&1 && uwsm check is-active >/dev/null 2>&1; then exec uwsm stop; else exec loginctl terminate-session \"${XDG_SESSION_ID:-}\"; fi"]
		}

		if (cmd.length > 0) {
			LockBenchmark.log("PowerAction", "Executing command: " + cmd.join(" "))
			Quickshell.execDetached(cmd)
		}
	}

	function tryUnlock() {
		if (currentText === "" || unlockInProgress) return
		pendingPowerTimeoutTimer.stop()
		root.showFailure = false
		root.pamError = false
		root.unlockSuccess = false
		root.unlockInProgress = true
		if (!pam.start()) {
			root.unlockInProgress = false
			root.pamError = true
			root.showFailure = true
			root.currentText = ""
			return
		}
		unlockSafetyTimer.restart()
	}

	Timer {
		id: unlockSafetyTimer
		interval: 15000
		repeat: false
		onTriggered: {
			if (root.unlockInProgress) {
				console.warn("[LockContext] PAM unlock timed out after 15s")
				if (pam.active) pam.abort()
				root.unlockInProgress = false
				root.pamError = true
				root.showFailure = true
				root.currentText = ""
				root.failed()
			}
		}
	}

	Timer {
		id: unlockFallbackTimer
		interval: 350
		repeat: false
		onTriggered: {
			if (root.unlockSuccess && !root._completedUnlock) {
				root.completeUnlock()
			}
		}
	}

	function _parseLockoutSeconds(msg) {
		if (!msg) return 0
		var secM = msg.match(/(\d+)\s*(?:seconds?|segundos?|segs?\b)/i)
		if (secM) return Math.max(0, parseInt(secM[1], 10) || 0)
		var minM = msg.match(/(\d+)\s*(?:minutes?|minutos?|mins?\b)/i)
		if (minM) return Math.max(0, (parseInt(minM[1], 10) || 0) * 60)
		return 0
	}

	function _handlePamMessage(msg, isError, fromFingerprint) {
		var clean = String(msg || "").trim()
		if (clean === "") return
		root.pamInfoMessage = clean
		root.pamInfoIsError = Boolean(isError)
		var lockSecs = root._parseLockoutSeconds(clean)
		if (lockSecs > 0) {
			root.lockoutSecondsRemaining = lockSecs
			lockoutTimer.restart()
		}
		if (fromFingerprint && !isError && clean.toLowerCase().indexOf("finger") !== -1) {
			root.fingerprintState = "scanning"
		}
	}

	function probeFingerprint() {
		if (!root.active || root.testMode || !root.fingerprintEnabled) {
			root._fpHardwareAvailable = false
			root._fpEnrolledCount = 0
			root.fingerprintState = "unavailable"
			return
		}
		if (fpDeviceProc.running) fpDeviceProc.running = false
		if (fpListProc.running) fpListProc.running = false
		fpDeviceProc.running = true
	}

	function _maybeAutoStartFingerprint() {
		if (!root.active || root.testMode || root._fpAutoStartedThisLock || root.unlockSuccess || root._completedUnlock) return
		if (!root.fingerprintAvailable || root.fingerprintScanning || fprintPam.active) return
		root._fpAutoStartedThisLock = true
		root.triggerFingerprintScan()
	}

	function triggerFingerprintScan() {
		if (!root.active || root.testMode || !root.fingerprintAvailable || root.unlockSuccess || root._completedUnlock) return
		if (root.fingerprintScanning || fprintPam.active) return
		fpRetryTimer.stop()
		root.fingerprintScanning = true
		root.fingerprintState = "scanning"
		if (!fprintPam.start()) {
			root.fingerprintScanning = false
			root.fingerprintState = "error"
		}
	}

	onFingerprintEnabledChanged: {
		if (!root.fingerprintEnabled) {
			fpRetryTimer.stop()
			if (fprintPam.active) fprintPam.abort()
			root.fingerprintScanning = false
			root.fingerprintState = "unavailable"
		} else {
			root.probeFingerprint()
		}
	}

	Timer {
		id: lockoutTimer
		interval: 1000
		repeat: true
		onTriggered: {
			if (root.lockoutSecondsRemaining > 1) {
				root.lockoutSecondsRemaining--
			} else {
				root.lockoutSecondsRemaining = 0
				stop()
			}
		}
	}

	Timer {
		id: fpRetryTimer
		interval: 800
		repeat: false
		onTriggered: {
			if (!root.testMode && !root.unlockSuccess && !root._completedUnlock && root.fingerprintAvailable && !root.unlockInProgress) {
				root.triggerFingerprintScan()
			}
		}
	}

	Process {
		id: fpDeviceProc
		command: [
			"gdbus", "call", "--system",
			"--dest", "net.reactivated.Fprint",
			"--object-path", "/net/reactivated/Fprint/Manager",
			"--method", "net.reactivated.Fprint.Manager.GetDefaultDevice"
		]
		running: false
		stdout: StdioCollector {
			id: fpDeviceCollector
		}
		onExited: (code, status) => {
			if (code !== 0) {
				root._fpDevicePath = ""
				root._fpHardwareAvailable = false
				root._fpEnrolledCount = 0
				root.fingerprintState = "unavailable"
				return
			}
			var out = String(fpDeviceCollector.text || "")
			var m = out.match(/(\/net\/reactivated\/Fprint\/[^\s'",)]+)/)
			if (!m) {
				root._fpDevicePath = ""
				root._fpHardwareAvailable = false
				root._fpEnrolledCount = 0
				root.fingerprintState = "unavailable"
				return
			}
			root._fpDevicePath = m[1]
			var userName = Quickshell.env("USER") || ""
			fpListProc.command = [
				"gdbus", "call", "--system",
				"--dest", "net.reactivated.Fprint",
				"--object-path", root._fpDevicePath,
				"--method", "net.reactivated.Fprint.Device.ListEnrolledFingers",
				userName
			]
			fpListProc.running = false
			fpListProc.running = true
		}
	}

	Process {
		id: fpListProc
		running: false
		stdout: StdioCollector {
			id: fpListCollector
		}
		onExited: (code, status) => {
			if (code !== 0) {
				root._fpHardwareAvailable = false
				root._fpEnrolledCount = 0
				root.fingerprintState = "unavailable"
				return
			}
			var out = String(fpListCollector.text || "")
			var matches = out.match(/'[^']+'/g)
			var count = matches ? matches.length : 0
			root._fpEnrolledCount = count
			root._fpHardwareAvailable = (count > 0)
			if (root.fingerprintAvailable) {
				root.fingerprintState = "idle"
				root._maybeAutoStartFingerprint()
			} else {
				root.fingerprintState = "unavailable"
			}
		}
	}

	function _completeAuthSuccess(fromFingerprint) {
		pendingPowerTimeoutTimer.stop()
		fpRetryTimer.stop()
		lockoutTimer.stop()
		if (typeof LockActions !== "undefined") LockActions.cancelAll()
		if (!fromFingerprint && fprintPam.active) {
			fprintPam.abort()
		}
		if (fromFingerprint && pam.active) {
			pam.abort()
		}
		root.fingerprintScanning = false
		root.lockoutSecondsRemaining = 0
		root.pamInfoMessage = ""
		root.pamInfoIsError = false
		if (root.pendingPowerAction !== "") {
			var act = root.pendingPowerAction
			root.pendingPowerAction = ""
			if (act === "suspend")
				root._fpAutoStartedThisLock = false
			root.currentText = ""
			root.executePowerAction(act)
			root.unlockInProgress = false
			return
		}
		root.currentText = ""
		root.unlockSuccess = true
		root.unlockReady()
		unlockFallbackTimer.start()
		root.unlockInProgress = false
	}

	PamContext {
		id: pam
		configDirectory: "pam"
		config: "password.conf"

		onPamMessage: {
			if (this.responseRequired) {
				this.respond(root.currentText);
			} else {
				root._handlePamMessage(this.message, this.messageIsError, false);
			}
		}

		onError: error => {
			unlockSafetyTimer.stop();
			root.unlockInProgress = false;
			root.pamError = true;
			root.showFailure = true;
			root.currentText = "";
			console.warn("[LockContext] Error PAM contraseña:", PamError.toString(error));
			root.failed();
		}

		onCompleted: result => {
			unlockSafetyTimer.stop();
			if (result == PamResult.Success) {
				root._completeAuthSuccess(false);
			} else {
				root.currentText = "";
				root.showFailure = true;
				root.pamError = (result === PamResult.Error);
				if (root.pamError) {
					console.warn("[LockContext] Error crítico en PAM (PamResult.Error). Verifique la configuración en pam/password.conf.");
				}
				root.unlockInProgress = false;
				if (root.pendingPowerAction !== "") {
					pendingPowerTimeoutTimer.restart()
				}
				root.failed();
			}
		}
	}

	PamContext {
		id: fprintPam
		configDirectory: "pam"
		config: "fprintd.conf"

		onPamMessage: {
			if (!this.responseRequired) {
				root._handlePamMessage(this.message, this.messageIsError, true);
			}
		}

		onError: error => {
			root.fingerprintScanning = false;
			root.fingerprintState = "error";
			console.warn("[LockContext] fprintd PAM error (fallback contraseña):", PamError.toString(error));
		}

		onCompleted: result => {
			root.fingerprintScanning = false;
			if (root.unlockSuccess || root._completedUnlock) return;
			if (result == PamResult.Success) {
				root.fingerprintState = "match";
				root._completeAuthSuccess(true);
			} else if (result == PamResult.Error) {
				root.fingerprintState = "error";
			} else {
				root.fingerprintState = "no_match";
				if (result !== PamResult.MaxTries && root._fpAutoRetries < root._fpMaxAutoRetries && root.fingerprintAvailable && !root.unlockInProgress) {
					root._fpAutoRetries++;
					fpRetryTimer.restart();
				}
			}
		}
	}
}
