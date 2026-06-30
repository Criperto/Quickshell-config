import QtQuick
import Quickshell

ShellRoot {
	LockContext {
		id: lockContext
		onUnlocked: Qt.quit();
	}

	FloatingWindow {
		id: testWindow
		fullscreen: true
		color:      "transparent"

		LockSurface {
			anchors.fill: parent
			context: lockContext
			screen: testWindow.screen
		}
	}

	// exit the example if the window closes
	Connections {
		target: Quickshell

		function onLastWindowClosed() {
			Qt.quit();
		}
	}
}
