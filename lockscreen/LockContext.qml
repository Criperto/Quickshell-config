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
	property string screenshotPath: ""   // ruta a la captura pre-lock de respaldo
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

	// Retorna la ruta a la captura de pantalla independiente para cada monitor
	function getScreenshotPath(screenName) {
		if (root.isSuspendLock) return ""
		var sName = screenName || (root.activeScreen ? root.activeScreen.name : "")
		if (sName !== "") {
			return "file://" + root._xdgDir + "/qs_lock_snap_" + sName + ".png"
		}
		return root.screenshotPath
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

	// Captura de pantalla pre-lock por cada monitor en paralelo
	Process {
		id: screenshotProc
		command: ["/bin/sh", "-c",
			"RUNTIME_DIR=\"${XDG_RUNTIME_DIR:-/dev/shm}\"; " +
			"MONITORS=$(hyprctl monitors -j 2>/dev/null | jq -r '.[].name' 2>/dev/null); " +
			"if [ -n \"$MONITORS\" ]; then " +
			"    for mon in $MONITORS; do " +
			"        grim -o \"$mon\" \"$RUNTIME_DIR/qs_lock_snap_${mon}.png\" & " +
			"    done; " +
			"    wait; " +
			"else " +
			"    grim \"$RUNTIME_DIR/qs_lock_snap.png\"; " +
			"fi"]
		running: false
		onExited: (exitCode, exitStatus) => {
			root.screenshotPath = "file://" + root._xdgDir + "/qs_lock_snap.png"
			root._shotDone = true
			root._checkReady()
		}
	}

	// Proceso de limpieza al salir del lockscreen
	Process {
		id: cleanupProc
		command: ["/bin/sh", "-c", "rm -f \"${XDG_RUNTIME_DIR:-/dev/shm}/qs_lock_snap\"*.png"]
		running: false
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
		cleanupProc.running = true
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
