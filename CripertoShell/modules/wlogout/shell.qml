import QtQuick
import CripertoShell 1.0
import Quickshell
import Quickshell.Io
import "."

// Fallback standalone para cuando CripertoShell no está corriendo.
// En sesión normal se usa WLogoutApplet embebido en shell.qml vía IPC `wlogout`.
ShellRoot {
	id: root
	settings.watchFiles: false

	readonly property string widgetName: "wlogout"
	readonly property string windowTitle: "qs-" + widgetName
	readonly property string initialAction: Quickshell.env("QS_WLOGOUT_ACTION") || ""
	property bool _open: false
	property bool _keepVisible: false

	readonly property string lockFile: {
		var runtimeDir = Quickshell.env("XDG_RUNTIME_DIR");
		if (runtimeDir) return runtimeDir + "/qs-" + widgetName + ".lock";
		var user = Quickshell.env("USER") || "user";
		return "/dev/shm/qs-" + widgetName + "-" + user + ".lock";
	}

	function closeAndQuit() {
		if (!root._open) return;
		root._open = false;
		closeQuitTimer.interval = (Theme.animationsEnabled && !GamemodeService.gamemodeActive) ? 220 : 16;
		closeQuitTimer.restart();
	}

	function closeImmediateAndQuit() {
		closeQuitTimer.stop();
		root._keepVisible = false;
		root._open = false;
		Quickshell.execDetached(["rm", "-f", root.lockFile]);
		Qt.quit();
	}

	Timer {
		id: closeQuitTimer
		interval: 220
		repeat: false
		onTriggered: {
			root._keepVisible = false;
			Quickshell.execDetached(["rm", "-f", root.lockFile]);
			Qt.quit();
		}
	}

	Process {
		id: lockCheck
		command: ["/bin/sh", "-c",
			"L='" + root.lockFile + "'; " +
			"if [ -f \"$L\" ] && PID=$(cat \"$L\" 2>/dev/null) && [ -n \"$PID\" ] " +
			"&& kill -0 \"$PID\" 2>/dev/null && grep -q 'wlogout' \"/proc/$PID/cmdline\" 2>/dev/null; then " +
			"  kill -TERM \"$PID\" 2>/dev/null; " +
			"  echo exists; " +
			"else " +
			"  echo \"$PPID\" > \"$L\"; echo new; " +
			"fi"]
		running: true
		stdout: SplitParser {
			onRead: line => {
				var t = line.trim();
				if (t === "exists") {
					Qt.quit();
				} else if (t === "new") {
					root._keepVisible = true;
					wlogout.refreshActiveScreen();
					if (root.initialAction !== "") {
						wlogout.armAction(root.initialAction);
					}
					Qt.callLater(function() {
						root._open = true;
					});
				}
			}
		}
	}

	Component.onDestruction: {
		lockCheck.running = false;
		closeQuitTimer.stop();
		Quickshell.execDetached(["rm", "-f", root.lockFile]);
	}

	WLogout {
		id: wlogout
		open: root._open
		windowVisible: root._keepVisible
		onCloseRequested: root.closeAndQuit()
		onCloseImmediateRequested: root.closeImmediateAndQuit()
	}
}
