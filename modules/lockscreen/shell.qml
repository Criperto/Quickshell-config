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
}
