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

	Component.onCompleted: {
		root.activeScreen = resolveInitialScreen()
		root.wallpaperPath = root._resolveWallpaper()
		LockBenchmark.log("LockContext", "Completed - ActiveScreen: " + (root.activeScreen ? root.activeScreen.name : "null") + " - Wallpaper: " + root.wallpaperPath)
		root.ready()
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
