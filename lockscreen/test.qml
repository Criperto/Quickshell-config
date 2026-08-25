import QtQuick
import Quickshell

ShellRoot {
	id: testRoot

	LockContext {
		id: lockContext
		onUnlocked: {
			console.log("[Lockscreen Test] Unlocked successfully!")
			Qt.quit()
		}
	}

	Variants {
		model: Quickshell.screens

		FloatingWindow {
			id: testWindow
			required property ShellScreen modelData
			screen: modelData
			title: "Quickshell Lockscreen Test - " + (modelData ? modelData.name : "Screen")

			fullscreen: true
			color: "transparent"

			LockSurface {
				anchors.fill: parent
				context: lockContext
				screen: testWindow.screen
			}

			contentItem {
				focus: true
				Keys.onPressed: (event) => {
					if (event.key === Qt.Key_Escape) {
						Qt.quit()
					}
				}
			}
		}
	}

	Connections {
		target: Quickshell
		function onLastWindowClosed() {
			Qt.quit()
		}
	}
}
