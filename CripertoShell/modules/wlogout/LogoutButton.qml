import QtQuick
import Quickshell

QtObject {
	required property string command
	required property string text
	required property string icon
	property string actionId: ""
	property bool requiresConfirm: false
	property var  keybind:   null
	property bool isSpecial: false

	id: button

	function exec() {
		Quickshell.execDetached(["sh", "-c", button.command])
	}
}
