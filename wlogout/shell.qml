import QtQuick
import quickshell 1.0
import Quickshell
import "."

ShellRoot {

	WLogout {

		LogoutButton {
			command: "uwsm stop"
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
			command:   "kitty --title btm btm"
			keybind:   Qt.Key_T
			text:      I18n.t("wlogout.buttons.task_manager")
			icon:      "settings"
			isSpecial: true
		}
	}
}
