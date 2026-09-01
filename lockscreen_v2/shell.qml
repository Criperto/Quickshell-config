import QtQuick
import Quickshell
import Quickshell.Wayland

ShellRoot {
	id: root
	settings.watchFiles: false

	readonly property bool isEdit: Quickshell.env("QS_LOCK_EDIT") === "1"
		|| Quickshell.env("LOCK_EDIT") === "1"
		|| Quickshell.env("EDIT") === "1"
		|| Quickshell.env("QS_EDIT") === "1"

	readonly property bool isTest: isEdit
		|| Quickshell.env("QS_LOCK_TEST") === "1"
		|| Quickshell.env("LOCK_TEST") === "1"
		|| Quickshell.env("TEST") === "1"

	LockContext {
		id: lockContext

		// Bloquea la sesión recién cuando el wallpaper ya fue resuelto (solo en modo producción)
		onReady: {
			if (!root.isTest) {
				lock.locked = true
			}
		}

		onUnlocked: {
			if (root.isTest) {
				console.log("[Lockscreen V2 " + (root.isEdit ? "Editor" : "Test") + "] Unlocked successfully!")
			} else {
				lock.locked = false
			}
			Qt.quit()
		}
	}

	// ── MODO PRODUCCIÓN: WlSessionLock (Bloqueo real a nivel de compositor Wayland) ──
	WlSessionLock {
		id: lock
		locked: false

		// WlSessionLock instancia automáticamente una WlSessionLockSurface
		// por cada monitor conectado y asigna `screen` como propiedad read-only.
		WlSessionLockSurface {
			id: lockSurfaceWindow
			color: "transparent"

			LockSurface {
				anchors.fill: parent
				context: lockContext
				screen: lockSurfaceWindow.screen
			}
		}
	}

	// ── MODO TEST / EDITOR: Ventana flotante fullscreen con salida por Escape ──
	Variants {
		model: root.isTest ? Quickshell.screens : []

		FloatingWindow {
			id: testWindow
			required property ShellScreen modelData
			screen: modelData
			title: "Quickshell Lockscreen V2 " + (root.isEdit ? "Editor" : "Test") + " - " + (modelData ? modelData.name : "Screen")

			fullscreen: true
			color: "transparent"

			LockSurface {
				anchors.fill: parent
				context: lockContext
				screen: testWindow.screen
				isEditMode: root.isEdit
				isTestMode: root.isTest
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
			if (root.isTest) {
				Qt.quit()
			}
		}
	}
}
