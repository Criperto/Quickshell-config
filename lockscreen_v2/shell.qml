import QtQuick
import Quickshell
import Quickshell.Wayland
import Quickshell.Hyprland
import quickshell 1.0
import "editor"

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

	// ── ESTADO ÚNICO DEL EDITOR (SSOT para todas las pantallas) ──
	EditorState {
		id: sharedEditorState
		activeScreen: lockContext.activeScreen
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
				targetScreenName: lockSurfaceWindow.screen ? lockSurfaceWindow.screen.name : ""
				editorState: sharedEditorState
				isEditMode: false
				isTestMode: false
			}
		}
	}

	// ── MODO TEST / EDITOR: Ventana flotante fullscreen con salida por Escape y F11 ──
	Variants {
		model: root.isTest ? Quickshell.screens : []

		FloatingWindow {
			id: testWindow
			required property ShellScreen modelData
			screen: modelData
			title: "qs-lock-v2-" + (root.isEdit ? "edit" : "test") + "-" + (modelData ? modelData.name : "default")

			fullscreen: false
			color: "transparent"

			implicitWidth: Math.min(1600, Math.round((modelData ? modelData.width : 1920) * 0.85))
			implicitHeight: Math.min(900, Math.round((modelData ? modelData.height : 1080) * 0.85))
			minimumSize: Qt.size(800, 480)

			LockSurface {
				anchors.fill: parent
				context: lockContext
				screen: testWindow.screen
				targetScreenName: testWindow.modelData ? testWindow.modelData.name : ""
				editorState: sharedEditorState
				isEditMode: root.isEdit
				isTestMode: root.isTest
				windowRef: testWindow
			}
		}
	}

	// Vigilante de colocación automática de ventanas por monitor en Hyprland
	Timer {
		id: monitorPlacementTimer
		interval: 100
		repeat: true
		running: root.isTest
		property int _ticks: 0
		property var _fullscreenedAddrs: ({})

		onTriggered: {
			_ticks++
			if (_ticks > 35) { running = false; return }
			var tls = (Hyprland.toplevels && Hyprland.toplevels.values) ? Hyprland.toplevels.values : []
			var prefix = "qs-lock-v2-" + (root.isEdit ? "edit" : "test") + "-"
			var allOnTarget = true
			var matchedCount = 0

			for (var i = 0; i < tls.length; i++) {
				var tl = tls[i]
				if (!tl.title || tl.title.indexOf(prefix) !== 0) continue
				matchedCount++
				var targetMonName = tl.title.substring(prefix.length)
				var targetMon = HyprlandEvents.getMonitor(targetMonName)
				if (targetMon && targetMon.activeWorkspace) {
					var targetWsId = targetMon.activeWorkspace.id
					if (!tl.workspace || tl.workspace.id !== targetWsId) {
						allOnTarget = false
						var moveAddr = tl.address || ""
						if (moveAddr && !moveAddr.startsWith("0x")) moveAddr = "0x" + moveAddr
						Hyprland.dispatch('hl.dsp.window.move({ workspace = ' + targetWsId + ', silent = true, window = "address:' + moveAddr + '" })')
					}
				}
			}

			// Una vez que cada ventana está en el workspace de su monitor respectivo, pasarlas a fullscreen
			if (allOnTarget && matchedCount >= (Quickshell.screens ? Quickshell.screens.length : 1)) {
				for (var j = 0; j < tls.length; j++) {
					var tlj = tls[j]
					if (!tlj.title || tlj.title.indexOf(prefix) !== 0) continue
					var fsAddr = tlj.address || ""
					if (fsAddr && !fsAddr.startsWith("0x")) fsAddr = "0x" + fsAddr
					if (!_fullscreenedAddrs[fsAddr]) {
						_fullscreenedAddrs[fsAddr] = true
						Hyprland.dispatch('hl.dsp.window.fullscreen({ action = "set", mode = "fullscreen", window = "address:' + fsAddr + '" })')
					}
				}
				if (_ticks > 3) {
					running = false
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
