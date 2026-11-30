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
	property bool capsLockActive: (typeof OsdManager !== "undefined") ? OsdManager.capsOn : false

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
		pendingPowerTimeoutTimer.stop()
		root.currentText = ""
		root.unlockInProgress = false
		root.showFailure = false
		root.pamError = false
		root.unlockSuccess = false
		root._completedUnlock = false
		root.pendingPowerAction = ""
		root._readyEmitted = false
		root.activeScreen = root.resolveInitialScreen()
		cacheFile.reload()
		typeFile.reload()
		if (typeof LockStateStore !== "undefined") LockStateStore.reset()
		if (typeof LockBenchmark !== "undefined") LockBenchmark.reset()
		if (typeof LockClock !== "undefined") LockClock.reset()
		root._emitReadyOnce("embedded")
	}

	Component.onCompleted: {
		root.activeScreen = resolveInitialScreen()
		root.wallpaperPath = root._resolveWallpaper()
		LockBenchmark.log("LockContext", "Completed - ActiveScreen: " + (root.activeScreen ? root.activeScreen.name : "null") + " - Wallpaper: " + root.wallpaperPath)
		root._emitReadyOnce(root.testMode ? "testMode" : "immediate")
	}

	Component.onDestruction: {
		pendingPowerTimeoutTimer.stop()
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
		pam.start()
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

	PamContext {
		id: pam
		configDirectory: "pam"
		config: "password.conf"

		onPamMessage: {
			if (this.responseRequired) {
				this.respond(root.currentText);
			}
		}

		onCompleted: result => {
			if (result == PamResult.Success) {
				pendingPowerTimeoutTimer.stop()
				if (root.pendingPowerAction !== "") {
					var act = root.pendingPowerAction
					root.pendingPowerAction = ""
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
}
