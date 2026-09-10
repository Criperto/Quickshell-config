import QtQuick
import Quickshell
import Quickshell.Wayland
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

	// ── Estado de la Pantalla de Carga Overlay ──
	property bool splashActive: root.isTest
	property bool splashDone: false

	Timer {
		id: splashTimer
		interval: 350
		running: root.isTest
		repeat: false
		onTriggered: root.splashDone = true
	}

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

	// ── MODO TEST / EDITOR: Capa Wayland Layer-Shell Overlay (Una por monitor) ──
	// Al usar PanelWindow con WlrLayer.Overlay, Wayland asigna cada superficie
	// directamente al monitor nativo especificado, cubriendo el 100% de la pantalla
	// con foco exclusivo y sin requerir reposicionamiento manual de ventanas XDG.
	Variants {
		model: root.isTest ? Quickshell.screens : []

		PanelWindow {
			id: testWindow
			required property ShellScreen modelData
			screen: modelData

			exclusionMode: ExclusionMode.Ignore
			WlrLayershell.layer: WlrLayer.Overlay
			WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive
			WlrLayershell.namespace: "qs-lock-v2-" + (root.isEdit ? "edit" : "test")
			anchors { top: true; bottom: true; left: true; right: true }
			color: "transparent"

			LockSurface {
				id: surface
				anchors.fill: parent
				context: lockContext
				screen: testWindow.screen
				targetScreenName: testWindow.modelData ? testWindow.modelData.name : ""
				editorState: sharedEditorState
				isEditMode: root.isEdit
				isTestMode: root.isTest
				windowRef: testWindow
				focus: true
			}
		}
	}

	// ── PANTALLA DE CARGA OVERLAY (Cubre brevemente con Theme.color0 y oculta el mouse) ──
	Variants {
		model: (root.isTest && root.splashActive) ? Quickshell.screens : []

		TestLoadingOverlay {
			required property ShellScreen modelData
			screenTarget: modelData
			isEdit: root.isEdit
			isDone: root.splashDone
			onDismissed: root.splashActive = false
		}
	}
}
