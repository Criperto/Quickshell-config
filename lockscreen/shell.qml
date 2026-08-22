import Quickshell
import Quickshell.Wayland

ShellRoot {
	settings.watchFiles: false
	LockContext {
		id: lockContext

		// Bloquea la sesión recién cuando el wallpaper ya fue resuelto
		onReady:    lock.locked = true

		onUnlocked: {
			lock.locked = false
			Qt.quit()
		}
	}

	WlSessionLock {
		id: lock

		// Empieza desbloqueado — se bloquea cuando LockContext emite ready
		// (es decir cuando swww query terminó y wallpaperPath está listo).
		// Así el primer frame que ve el usuario ya tiene el fondo correcto.
		locked: false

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
