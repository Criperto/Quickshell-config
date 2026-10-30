import QtQuick
import quickshell 1.0
import Quickshell
import Quickshell.Io
import "."

ShellRoot {
	id: root
	settings.watchFiles: false

	readonly property string widgetName: "wlogout"
	readonly property string windowTitle: "qs-" + widgetName

	readonly property string lockFile: {
		var runtimeDir = Quickshell.env("XDG_RUNTIME_DIR");
		if (runtimeDir) return runtimeDir + "/qs-" + widgetName + ".lock";
		var user = Quickshell.env("USER") || "user";
		return "/dev/shm/qs-" + widgetName + "-" + user + ".lock";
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
					wlogout.showWindow = true;
				}
			}
		}
	}

	Process {
		id: lockRemove
		command: ["rm", "-f", root.lockFile]
		running: false
		onRunningChanged: if (!running) Qt.quit()
	}

	Component.onDestruction: {
		Quickshell.execDetached(["rm", "-f", root.lockFile]);
	}

	WLogout {
		id: wlogout
		showWindow: false
		onCloseRequested: lockRemove.running = true

		LogoutButton {
			command: "uwsm stop; loginctl terminate-session $XDG_SESSION_ID"
			keybind: Qt.Key_E
			text:    I18n.t("lockscreen.power.logout")
			icon:    "logout"
		}

		LogoutButton {
			command: "loginctl lock-session"
			keybind: Qt.Key_L
			text:    I18n.t("wlogout.buttons.lock")
			icon:    "lock"
		}

		LogoutButton {
			command: "systemctl suspend"
			keybind: Qt.Key_U
			text:    I18n.t("lockscreen.power.suspend")
			icon:    "suspend"
		}

		// LogoutButton {
		// 	command: "systemctl hibernate"
		// 	keybind: Qt.Key_H
		// 	text:    "Hibernar"
		// 	icon:    "hibernate"
		// }

		LogoutButton {
			command: "systemctl reboot"
			keybind: Qt.Key_R
			text:    I18n.t("lockscreen.power.reboot")
			icon:    "reboot"
		}

		LogoutButton {
			command: "systemctl poweroff"
			keybind: Qt.Key_S
			text:    I18n.t("lockscreen.power.shutdown")
			icon:    "shutdown"
		}

		LogoutButton {
			command:   HyprlandConfig.taskManager
			keybind:   Qt.Key_T
			text:      I18n.t("wlogout.buttons.task_manager")
			icon:      "settings"
			isSpecial: true
		}
	}
}
