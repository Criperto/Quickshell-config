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

	property string wallpaperPath: ""
	property string screenshotPath: ""   // ruta a la captura pre-lock (en XDG_RUNTIME_DIR/)
	readonly property string _xdgDir: Quickshell.env("XDG_RUNTIME_DIR") || "/dev/shm"

	// Pantalla actualmente con foco interactivo (por defecto el monitor enfocado o el primario)
	property var activeScreen: null

	function resolveInitialScreen() {
		if (Hyprland.focusedMonitor && Hyprland.focusedMonitor.name && Quickshell.screens) {
			var found = Quickshell.screens.find(s => s.name === Hyprland.focusedMonitor.name)
			if (found) return found
		}
		return (Quickshell.screens && Quickshell.screens.length > 0) ? Quickshell.screens[0] : null
	}

	function setActiveScreen(s) {
		if (s) {
			root.activeScreen = s
		}
	}

	// Detectamos la variable de entorno para saber si es por suspensión
	readonly property bool isSuspendLock: Quickshell.env("QS_SUSPEND_LOCK") === "1"

	// ── Sincronización: esperamos a que terminen tanto awwwQuery como screenshot ──
	property bool _awwwDone: false
	property bool _shotDone: false
	function _checkReady() {
		if (_awwwDone && _shotDone) root.ready()
	}

	// ── Llamada por LockSurface al terminar su animación de salida ──
	function completeUnlock() {
		root.unlocked()
	}

	Process {
		id: awwwQuery
		command: ["/bin/sh", "-c",
			"T=$(cat $HOME/.cache/qs-wallpaper/type 2>/dev/null); " +
			"if [ \"$T\" = \"video\" ] && [ -f \"${XDG_RUNTIME_DIR:-/dev/shm}/qs_video_frame.png\" ]; then " +
			"echo \"${XDG_RUNTIME_DIR:-/dev/shm}/qs_video_frame.png\"; " +
			"else cat $HOME/.cache/qs-wallpaper/current 2>/dev/null; fi"]
		running: true
		stdout: SplitParser {
			onRead: line => {
				var p = line.trim()
				if (p !== "") root.wallpaperPath = "file://" + p
			}
		}
		onRunningChanged: {
			if (!running) { root._awwwDone = true; root._checkReady() }
		}
	}

	// Captura de pantalla pre-lock guardada en RAM.
	Process {
		id: screenshotProc
		command: ["grim", root._xdgDir + "/qs_lock_snap.png"]
		running: false
		onExited: (exitCode, exitStatus) => {
			if (exitCode === 0) {
				root.screenshotPath = "file://" + root._xdgDir + "/qs_lock_snap.png"
			} else {
				root.screenshotPath = ""
			}
			root._shotDone = true
			root._checkReady()
		}
	}

	Component.onCompleted: {
		root.activeScreen = resolveInitialScreen()
		if (isSuspendLock) {
			_shotDone = true
			_checkReady()
		} else {
			screenshotProc.running = true
		}
	}

	Component.onDestruction: {
		awwwQuery.running = false
		screenshotProc.running = false
	}

	// Clear the failure text once the user starts typing.
	onCurrentTextChanged: showFailure = false;

	function tryUnlock() {
		if (currentText === "") return;
		root.unlockInProgress = true;
		pam.start();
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
				root.unlockReady()
			} else {
				root.currentText = "";
				root.showFailure = true;
			}
			root.unlockInProgress = false;
		}
	}
}
