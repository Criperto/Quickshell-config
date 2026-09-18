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

	property string wallpaperPath: ""
	property string screenshotPath: ""   // ruta a la captura pre-lock de respaldo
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

	// Detectamos la variable de entorno para saber si es por suspensión
	readonly property bool isSuspendLock: Quickshell.env("QS_SUSPEND_LOCK") === "1"
	// Por defecto deshabilitado para inicio instantáneo (<350ms) idéntico a modo test
	readonly property bool enableSnapshotTransition: Quickshell.env("QS_LOCK_TRANSITION") === "1"

	// ── Sincronización ultra-rápida ──
	property bool _wallpaperDone: true
	property bool _shotDone: !enableSnapshotTransition
	function _checkReady() {
		if (_wallpaperDone && _shotDone) root.ready()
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
			try {
				var pMon = Quickshell.readFile(root._homeDir + "/.cache/qs-wallpaper/current_" + sName)
				if (pMon && pMon.trim() !== "") return "file://" + pMon.trim()
			} catch(e) {}
			var wpMon = WallpaperConfig.getWallpaperForMonitor(sName)
			if (wpMon && wpMon !== "") return "file://" + wpMon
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
			root._wallpaperDone = true
			root._checkReady()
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

	// Captura de pantalla pre-lock ultra-rápida en RAM (grim -l 0) por monitor en paralelo (solo si QS_LOCK_TRANSITION=1)
	Process {
		id: screenshotProc
		running: false
		onExited: (exitCode, exitStatus) => {
			root.screenshotPath = "file://" + root._xdgDir + "/qs_lock_snap.png"
			root._shotDone = true
			root._checkReady()
		}
	}

	function startScreenshot() {
		if (isSuspendLock || !enableSnapshotTransition) {
			root._shotDone = true
			root._checkReady()
			return
		}
		var screens = Quickshell.screens || []
		if (screens.length === 1 && screens[0] && screens[0].name) {
			var scName = screens[0].name
			screenshotProc.command = ["grim", "-l", "0", "-o", scName, root._xdgDir + "/qs_lock_snap_" + scName + ".png"]
		} else if (screens.length > 1) {
			var script = "RUNTIME_DIR=\"${XDG_RUNTIME_DIR:-/dev/shm}\"; "
			for (var i = 0; i < screens.length; i++) {
				var name = screens[i].name
				script += "grim -l 0 -o \"" + name + "\" \"$RUNTIME_DIR/qs_lock_snap_" + name + ".png\" & "
			}
			script += "wait"
			screenshotProc.command = ["/bin/sh", "-c", script]
		} else {
			screenshotProc.command = ["grim", "-l", "0", root._xdgDir + "/qs_lock_snap.png"]
		}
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
		root._wallpaperDone = true
		startScreenshot()
	}

	Component.onDestruction: {
		screenshotProc.running = false
		cleanupProc.running = true
	}

	// Clear failure/success states once the user starts typing.
	onCurrentTextChanged: {
		showFailure = false
		unlockSuccess = false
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
