import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland
import Quickshell.Services.Pam
import quickshell 1.0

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
	property bool unlockSuccess: false
	property bool _completedUnlock: false
	property bool testMode: false
	property bool capsLockActive: (typeof OsdManager !== "undefined") ? OsdManager.capsOn : false

	Connections {
		target: (typeof OsdManager !== "undefined") ? OsdManager : null
		function onCapsOnChanged() {
			if (typeof OsdManager !== "undefined") {
				root.capsLockActive = OsdManager.capsOn
			}
		}
	}

	property string wallpaperPath: ""
	property string screenshotPath: ""
	readonly property bool isSuspendLock: Quickshell.env("QS_SUSPEND_LOCK") === "1"
	property bool _shotDone: false
	readonly property string _xdgDir: Quickshell.env("XDG_RUNTIME_DIR") || "/dev/shm"
	readonly property string _homeDir: Quickshell.env("HOME") || ""

	function resolveInitialScreen() {
		if (Hyprland.focusedMonitor && Hyprland.focusedMonitor.name && Quickshell.screens) {
			var found = Quickshell.screens.find(s => s.name === Hyprland.focusedMonitor.name)
			if (found) return found
		}
		return (Quickshell.screens && Quickshell.screens.length > 0) ? Quickshell.screens[0] : null
	}

	// Pantalla actualmente con foco interactivo (por defecto el monitor enfocado o el primario)
	property var activeScreen: resolveInitialScreen()

	function setActiveScreen(s) {
		if (s) {
			root.activeScreen = s
		}
	}

	// Retorna la ruta a la captura de pantalla independiente para cada monitor
	function getScreenshotPath(screenName) {
		if (root.isSuspendLock || !root._shotDone) return ""
		var sName = screenName || (root.activeScreen ? root.activeScreen.name : "")
		if (sName !== "") {
			return "file://" + root._xdgDir + "/qs_lock_snap_" + sName + ".png"
		}
		return root.screenshotPath
	}

	// ── Llamada por LockSurface al terminar su animación de salida ──
	function completeUnlock() {
		if (_completedUnlock) return
		_completedUnlock = true
		root.unlocked()
	}

	function _resolveWallpaper() {
		var t = ""
		try { t = typeFile.text().trim() } catch(e) {}
		if (t === "video") {
			var f = root._xdgDir + "/qs_video_frame.png"
			var cur = ""
			try { cur = cacheFile.text().trim() } catch(e) {}
			return "file://" + (cur !== "" ? cur : f)
		}
		var p = ""
		try { p = cacheFile.text().trim() } catch(e) {}
		return p !== "" ? "file://" + p : ""
	}

	// Retorna la ruta al wallpaper independiente para cada monitor
	function getWallpaperPath(screenName) {
		var sName = screenName || (root.activeScreen ? root.activeScreen.name : "")
		var t = ""
		try { t = typeFile.text().trim() } catch(e) {}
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
			root.wallpaperPath = root._resolveWallpaper()
		}
	}

	property bool _readyEmitted: false
	function _emitReadyOnce(reason) {
		if (_readyEmitted) return
		_readyEmitted = true
		readyWatchdog.stop()
		LockBenchmark.log("LockContext", "ready() emitido: " + reason)
		console.log("[Lockscreen] [LockContext] ready() emitido: " + reason)
		root.ready()
	}

	Timer {
		id: readyWatchdog
		interval: 1200
		repeat: false
		onTriggered: root._emitReadyOnce("watchdog: grim no terminó a tiempo")
	}

	// Captura de pantalla pre-lock ultra-rápida en RAM (grim -l 0) por monitor en paralelo
	Process {
		id: screenshotProc
		running: false
		onExited: (exitCode, exitStatus) => {
			root.screenshotPath = "file://" + root._xdgDir + "/qs_lock_snap.png"
			root._shotDone = (exitCode === 0)
			LockBenchmark.log("LockContext", "Pre-lock screenshot completed by grim in RAM (exitCode: " + exitCode + ")")
			root._emitReadyOnce("grim exit " + exitCode)
		}
	}

	function startScreenshot() {
		if (isSuspendLock) {
			root._shotDone = true
			root._emitReadyOnce("suspend")
			return
		}
		readyWatchdog.start()
		var script = "RUNTIME_DIR=\"${XDG_RUNTIME_DIR:-/dev/shm}\"; "
		var screens = Quickshell.screens || []
		if (screens.length > 0) {
			for (var i = 0; i < screens.length; i++) {
				var name = screens[i].name
				script += "grim -l 0 -o \"" + name + "\" \"$RUNTIME_DIR/qs_lock_snap_" + name + ".png\" & "
			}
			script += "wait"
		} else {
			script += "grim -l 0 \"$RUNTIME_DIR/qs_lock_snap.png\""
		}
		screenshotProc.command = ["/bin/sh", "-c", script]
		screenshotProc.running = true
	}

	// Proceso de limpieza al salir del lockscreen
	Process {
		id: cleanupProc
		command: ["/bin/sh", "-c", "rm -f \"${XDG_RUNTIME_DIR:-/dev/shm}/qs_lock_snap\"*.png"]
		running: false
	}

	Component.onCompleted: {
		root.activeScreen = resolveInitialScreen()
		root.wallpaperPath = root._resolveWallpaper()
		LockBenchmark.log("LockContext", "Completed - ActiveScreen: " + (root.activeScreen ? root.activeScreen.name : "null") + " - Wallpaper: " + root.wallpaperPath)
		startScreenshot()
	}

	Component.onDestruction: {
		root.currentText = ""
		screenshotProc.running = false
		cleanupProc.running = true
	}

	// Clear failure/success states once the user starts typing.
	onCurrentTextChanged: {
		showFailure = false
		unlockSuccess = false
	}

	property string pendingPowerAction: ""
	readonly property bool hasPendingPowerAction: pendingPowerAction !== ""

	function requestPowerAction(action) {
		var requireAuth = (typeof LockscreenConfig !== "undefined" && LockscreenConfig.requirePowerAuth !== undefined)
			? LockscreenConfig.requirePowerAuth : true
		if (!requireAuth) {
			executePowerAction(action)
			return
		}
		if (pendingPowerAction === action) {
			pendingPowerAction = ""
			return
		}
		pendingPowerAction = action
	}

	function cancelPendingAction() {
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
			cmd = ["sh", "-c", "uwsm stop || loginctl terminate-session \"$XDG_SESSION_ID\""]
		}

		if (cmd.length > 0) {
			LockBenchmark.log("PowerAction", "Executing command: " + cmd.join(" "))
			Quickshell.execDetached(cmd)
		}
	}

	function tryUnlock() {
		if (currentText === "" || unlockInProgress) return
		root.showFailure = false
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
			} else {
				root.currentText = "";
				root.showFailure = true;
			}
			root.unlockInProgress = false;
		}
	}
}
