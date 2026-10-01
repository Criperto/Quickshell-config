import QtQuick
import Quickshell
import Quickshell.Wayland
import quickshell 1.0
import "."
// Remember use this command: hyprctl --instance 0 eval 'hl.clear_crashed_lockscreen()' , when you are testing this shell.qml without test or edit mode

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


	readonly property string editPreset: isEdit
		? (Quickshell.env("QS_LOCK_PRESET") || Quickshell.env("LOCK_PRESET") || "")
		: ""

	Component.onCompleted: {
		LockBenchmark.log("ShellRoot", "Launched - Mode: " + (root.isEdit ? ("Editor (" + (root.editPreset || "active") + ")") : (root.isTest ? "Test" : "Normal (WlSessionLock)")) + " - Screens available: " + (Quickshell.screens ? Quickshell.screens.length : 0))
	}

	LockContext {
		id: lockContext

		// Respaldo de seguridad en caso de que locked requiera re-aserción
		onReady: {
			LockBenchmark.log("LockContext", "onReady signal received - isTest: " + root.isTest + " - lock.locked: " + lock.locked)
			if (!root.isTest && !lock.locked) {
				lock.locked = true
			}
		}

		onUnlocked: {
			LockBenchmark.log("Unlock", "Session unlocked successfully (" + (root.isEdit ? "Editor" : (root.isTest ? "Test" : "Production")) + ") - Exiting process")
			if (!root.isTest) {
				lock.locked = false
			}
			Qt.quit()
		}
	}

	// ── ESTADO DEL LOCKSCREEN (SSOT para todas las pantallas) ──
	// En modo normal (bloqueo real): LockscreenState ultraligero cargado en 0ms.
	// En modo editor (QS_LOCK_EDIT=1): Loader carga EditorState perezosamente.
	LockscreenState {
		id: normalState
		activeScreen: lockContext.activeScreen
	}

	Loader {
		id: editorStateLoader
		active: root.isEdit
		source: root.isEdit ? Qt.resolvedUrl("editor/EditorState.qml") : ""
	}

	Binding {
		target: editorStateLoader.item
		property: "activeScreen"
		value: lockContext.activeScreen
		when: root.isEdit && editorStateLoader.status === Loader.Ready
	}

	Binding {
		target: editorStateLoader.item
		property: "initialPresetOverride"
		value: root.editPreset
		when: root.isEdit && root.editPreset !== "" && editorStateLoader.status === Loader.Ready
	}

	readonly property var sharedEditorState: (root.isEdit && editorStateLoader.item) ? editorStateLoader.item : normalState

	// ── MODO PRODUCCIÓN: WlSessionLock (Bloqueo real a nivel de compositor Wayland) ──
	WlSessionLock {
		id: lock
		locked: false

		// WlSessionLock instancia automáticamente una WlSessionLockSurface
		// por cada monitor conectado y asigna `screen` como propiedad read-only.
		WlSessionLockSurface {
			id: lockSurfaceWindow
			color: "transparent"

			Loader {
				anchors.fill: parent
				active: !root.isTest && lockSurfaceWindow.screen !== null
				sourceComponent: LockSurface {
					context: lockContext
					screen: lockSurfaceWindow.screen
					targetScreenName: (lockSurfaceWindow.screen && lockSurfaceWindow.screen.name) ? lockSurfaceWindow.screen.name : ""
					editorState: sharedEditorState
					isEditMode: false
					isTestMode: false
				}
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

			focusable: true
			exclusionMode: ExclusionMode.Ignore
			WlrLayershell.layer: WlrLayer.Overlay
			WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive
			WlrLayershell.namespace: "qs-lock-" + (root.isEdit ? "edit" : "test")
			anchors { top: true; bottom: true; left: true; right: true }
			color: "transparent"

			contentItem {
				focus: true
				Keys.forwardTo: [surface]
				Keys.onPressed: event => {
					if (surface && typeof surface.handleKeyEvent === "function") {
						surface.handleKeyEvent(event)
					}
				}
				Keys.onReleased: event => {
					if (surface && typeof surface.handleKeyReleaseEvent === "function") {
						surface.handleKeyReleaseEvent(event)
					}
				}
				Component.onCompleted: {
					surface.forceActiveFocus()
				}
			}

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

}
