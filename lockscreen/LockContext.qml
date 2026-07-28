import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.Pam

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
	// Si grim no está disponible o falla, _shotDone se pone true igual y
	// screenshotPath queda vacío — LockSurface omite la animación de snapshot.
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
		if (isSuspendLock) {
			// Es suspensión: no necesitamos captura, marcamos como listo
			_shotDone = true
			_checkReady()
		} else {
			// Bloqueo normal: iniciamos grim
			screenshotProc.running = true
		}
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

		// Its best to have a custom pam config for quickshell, as the system one
		// might not be what your interface expects, and break in some way.
		// This particular example only supports passwords.
		configDirectory: "pam"
		config: "password.conf"

		// pam_unix will ask for a response for the password prompt
		onPamMessage: {
			if (this.responseRequired) {
				this.respond(root.currentText);
			}
		}

		// pam_unix won't send any important messages so all we need is the completion status.
		onCompleted: result => {
			if (result == PamResult.Success) {
				root.unlockReady()   // la superficie anima → luego llama completeUnlock()
			} else {
				root.currentText = "";
				root.showFailure = true;
			}

			root.unlockInProgress = false;
		}
	}
}
