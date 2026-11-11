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
	property string screenshotPath: ""
	readonly property bool isSuspendLock: Quickshell.env("QS_SUSPEND_LOCK") === "1"
	property bool _shotDone: false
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
		if (isSuspendLock || root.testMode) {
			root._shotDone = true
			root._emitReadyOnce(isSuspendLock ? "suspend" : "testMode")
			return
		}
		readyWatchdog.start()
		var names = []
		var screens = Quickshell.screens || []
		for (var i = 0; i < screens.length; i++) names.push(screens[i].name)

		var script =
			'umask 077; d="${XDG_RUNTIME_DIR:-/dev/shm}"; rm -f "$d"/qs_lock_snap*.png; ' +
			'if [ "$#" -eq 0 ]; then grim -l 0 "$d/qs_lock_snap.png"; exit; fi; ' +
			'for o in "$@"; do grim -l 0 -o "$o" "$d/qs_lock_snap_$o.png" & done; wait'
		screenshotProc.command = ["/bin/sh", "-c", script, "qs-lock-snap"].concat(names)
		screenshotProc.running = true
	}

	function cleanupSnapshots() {
		Quickshell.execDetached(["/bin/sh", "-c", 'rm -f "${XDG_RUNTIME_DIR:-/dev/shm}"/qs_lock_snap*.png'])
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
		cleanupSnapshots()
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
				root.pamError = (result === PamResult.Error);
				if (root.pamError) {
					console.warn("[LockContext] Error crítico en PAM (PamResult.Error). Verifique la configuración en pam/password.conf.");
				}
				root.failed();
			}
			root.unlockInProgress = false;
		}
	}
}
