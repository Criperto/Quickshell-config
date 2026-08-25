import Quickshell
import Quickshell.Wayland

ShellRoot {
	settings.watchFiles: false

	LockContext {
		id: lockContext

		// Bloquea la sesión recién cuando el wallpaper ya fue resuelto
		onReady: lock.locked = true

		onUnlocked: {
			lock.locked = false
			Qt.quit()
		}
	}

	WlSessionLock {
		id: lock
		locked: false

		Variants {
			model: Quickshell.screens

			WlSessionLockSurface {
				id: lockSurfaceWindow
				required property ShellScreen modelData
				screen: modelData
				color: "transparent"

				LockSurface {
					anchors.fill: parent
					context: lockContext
					screen: lockSurfaceWindow.screen
				}
			}
		}
	}
}
