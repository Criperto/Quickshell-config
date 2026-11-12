import QtQuick
import CripertoShell 1.0
import QtQuick.Effects
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Hyprland

Variants {
	id: root

	default property list<LogoutButton> buttons

	readonly property var normalButtons: {
		var arr = [];
		if (root.buttons) {
			for (var i = 0; i < root.buttons.length; i++) {
				if (root.buttons[i] && !root.buttons[i].isSpecial) {
					arr.push(root.buttons[i]);
				}
			}
		}
		return arr;
	}

	readonly property var specialButton: {
		if (root.buttons) {
			for (var i = 0; i < root.buttons.length; i++) {
				if (root.buttons[i] && root.buttons[i].isSpecial) {
					return root.buttons[i];
				}
			}
		}
		return null;
	}

	// Radio de esquinas dinámico basado en HyprlandConfig.rounding (máximo 60px)
	readonly property real buttonRadius: Math.min(60, Math.max(0, (typeof HyprlandConfig !== "undefined") ? HyprlandConfig.rounding : 20))

	signal closeRequested()
	property bool showWindow: false
	property bool closing: false

	// Resolución dinámica de la pantalla con foco activo
	function resolveFocusedScreenName(): string {
		var scrs = Quickshell.screens;
		if (!scrs || scrs.length === 0) return "";
		if (typeof Hyprland !== "undefined" && Hyprland.focusedMonitor && Hyprland.focusedMonitor.name) {
			var fName = Hyprland.focusedMonitor.name;
			for (var i = 0; i < scrs.length; i++) {
				if (scrs[i] && scrs[i].name === fName) return fName;
			}
		}
		return (scrs[0] && scrs[0].name) ? scrs[0].name : "";
	}

	property string activeScreenName: resolveFocusedScreenName()

	Connections {
		target: (typeof Hyprland !== "undefined") ? Hyprland : null
		function onFocusedMonitorChanged() {
			var name = root.resolveFocusedScreenName();
			if (name && root.activeScreenName !== name) {
				root.activeScreenName = name;
			}
		}
	}

	function requestClose() {
		if (root.closing) return;
		root.closing = true;
		root.showWindow = false;
		root.closeRequested();
	}

	model: Quickshell.screens
	PanelWindow {
		id: w
		visible: root.showWindow && !root.closing
		property var modelData
		screen: modelData

		readonly property bool isCurrentScreen: (modelData && modelData.name === root.activeScreenName)

		onIsCurrentScreenChanged: {
			if (isCurrentScreen && !root.closing && root.showWindow) {
				contentItem.forceActiveFocus();
			}
		}

		onVisibleChanged: {
			if (visible && isCurrentScreen) {
				contentItem.forceActiveFocus();
			}
		}

		exclusionMode:               ExclusionMode.Ignore
		WlrLayershell.layer:         WlrLayer.Overlay
		WlrLayershell.keyboardFocus: (root.showWindow && !root.closing) ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
		WlrLayershell.namespace:     "wlogout"

		color: "transparent"

		anchors { top: true; left: true; bottom: true; right: true }

		contentItem {
			focus: true
			Keys.onPressed: event => {
				if (root.closing || !root.showWindow) {
					event.accepted = false;
					return;
				}

				if (event.key === Qt.Key_Escape) {
					event.accepted = true;
					root.requestClose();
				} else {
					for (let i = 0; i < root.buttons.length; i++) {
						const btn = root.buttons[i];
						if (btn.keybind !== null && event.key === btn.keybind) {
							event.accepted = true;
							btn.exec();
							root.requestClose();
							return;
						}
					}
				}
			}
		}

		// Fondo oscurecido al 50% de negro con fade suave
		Rectangle {
			id: scrimRect
			anchors.fill: parent
			color: Qt.rgba(0, 0, 0, 0.5)
			opacity: (root.showWindow && !root.closing) ? 1.0 : 0.0

			Behavior on opacity {
				enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
				NumberAnimation { duration: 180; easing.type: Easing.OutQuad }
			}

			// Clic fuera del panel cierra + hover detecta cambio de pantalla del puntero
			MouseArea {
				id: backgroundArea
				anchors.fill: parent
				hoverEnabled: true
				enabled: root.showWindow && !root.closing
				onEntered: {
					if (modelData && modelData.name && root.activeScreenName !== modelData.name) {
						root.activeScreenName = modelData.name;
					}
				}
				onClicked: root.requestClose()
			}
		}

		// Contenedor central de los 5 botones cuadrados flotantes
		Item {
			id: centerContainer
			anchors.centerIn: parent
			width: cardsRow.implicitWidth
			height: cardsRow.implicitHeight

			opacity: (w.isCurrentScreen && root.showWindow && !root.closing) ? 1.0 : 0.0
			visible: opacity > 0.001
			enabled: w.isCurrentScreen && root.showWindow && !root.closing

			Behavior on opacity {
				enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
				NumberAnimation { duration: 180; easing.type: Easing.OutQuad }
			}

			Row {
				id: cardsRow
				spacing: 20
				anchors.centerIn: parent

				Repeater {
					model: root.normalButtons

					delegate: Item {
						id: buttonItem
						width: 128
						height: cardBox.height + 12 + labelText.implicitHeight

						readonly property bool isHovered: btnHover.containsMouse
						readonly property var btnData: modelData

						Rectangle {
							id: cardBox
							width: 128
							height: 128
							anchors.top: parent.top
							anchors.horizontalCenter: parent.horizontalCenter
							radius: root.buttonRadius
							color: buttonItem.isHovered ? Theme.accent : Theme.color0

							Behavior on color {
								enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
								ColorAnimation { duration: 180; easing.type: Easing.OutCubic }
							}

							scale: buttonItem.isHovered ? 1.08 : 1.0
							Behavior on scale {
								enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
								SpringAnimation {
									spring: 8.5
									damping: 0.90
									mass: 0.50
									epsilon: 0.005
								}
							}

							Item {
								width: 52
								height: 52
								anchors.centerIn: parent

								Image {
									id: btnIcon
									anchors.fill: parent
									source: Theme.iconsPath + btnData.icon + ".svg"
									sourceSize: Qt.size(52, 52)
									smooth: true
									visible: false
								}

								MultiEffect {
									source: btnIcon
									anchors.fill: btnIcon
									colorization: 1.0
									colorizationColor: buttonItem.isHovered ? Theme.color0 : Theme.foreground
									Behavior on colorizationColor {
										enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
										ColorAnimation { duration: 180; easing.type: Easing.OutCubic }
									}
								}
							}
						}

						Text {
							id: labelText
							anchors.top: cardBox.bottom
							anchors.topMargin: 12
							anchors.horizontalCenter: cardBox.horizontalCenter

							text: btnData.text + (btnData.keybind !== null ? " [" + String.fromCharCode(btnData.keybind).toUpperCase() + "]" : "")
							color: buttonItem.isHovered ? Theme.accent : Theme.foreground
							font.family: Theme.fontFamily
							font.pointSize: Theme.fontSizeBody
							font.weight: Font.Medium

							Behavior on color {
								enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
								ColorAnimation { duration: 180; easing.type: Easing.OutCubic }
							}
						}

						MouseArea {
							id: btnHover
							anchors.fill: parent
							hoverEnabled: true
							cursorShape: Qt.PointingHandCursor
							onClicked: {
								btnData.exec();
								root.requestClose();
							}
						}
					}
				}
			}
		}

		// Botón inferior independiente: Administrador de tareas [T]
		Item {
			id: taskManagerContainer
			anchors.horizontalCenter: parent.horizontalCenter
			anchors.bottom: parent.bottom
			anchors.bottomMargin: Math.max(0, (typeof HyprlandConfig !== "undefined") ? HyprlandConfig.gapsOut : 10)

			readonly property var taskBtn: root.specialButton

			visible: taskBtn !== null && opacity > 0.001
			opacity: (w.isCurrentScreen && root.showWindow && !root.closing && taskBtn !== null) ? 1.0 : 0.0
			enabled: w.isCurrentScreen && root.showWindow && !root.closing && taskBtn !== null

			Behavior on opacity {
				enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
				NumberAnimation { duration: 180; easing.type: Easing.OutQuad }
			}

			// Ancho dinámico basado en la longitud de la traducción, sin animación de width
			width: taskRow.implicitWidth + 36
			height: 42

			Rectangle {
				id: taskPill
				anchors.fill: parent
				radius: Math.min(height / 2, root.buttonRadius)
				color: taskHover.containsMouse ? Theme.accent : Theme.color0

				Behavior on color {
					enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
					ColorAnimation { duration: 180; easing.type: Easing.OutCubic }
				}

				scale: taskHover.containsMouse ? 1.05 : 1.0
				Behavior on scale {
					enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
					SpringAnimation {
						spring: 8.5
						damping: 0.90
						mass: 0.50
						epsilon: 0.005
					}
				}

				Row {
					id: taskRow
					anchors.centerIn: parent
					spacing: 10

					Item {
						width: 20
						height: 20
						anchors.verticalCenter: parent.verticalCenter

						Image {
							id: taskIcon
							anchors.fill: parent
							source: Theme.iconsPath + (taskManagerContainer.taskBtn ? taskManagerContainer.taskBtn.icon : "settings") + ".svg"
							sourceSize: Qt.size(20, 20)
							smooth: true
							visible: false
						}

						MultiEffect {
							source: taskIcon
							anchors.fill: taskIcon
							colorization: 1.0
							colorizationColor: taskHover.containsMouse ? Theme.color0 : Theme.foreground
							Behavior on colorizationColor {
								enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
								ColorAnimation { duration: 180; easing.type: Easing.OutCubic }
							}
						}
					}

					Text {
						anchors.verticalCenter: parent.verticalCenter
						text: (taskManagerContainer.taskBtn ? taskManagerContainer.taskBtn.text : "") + (taskManagerContainer.taskBtn && taskManagerContainer.taskBtn.keybind !== null ? " [" + String.fromCharCode(taskManagerContainer.taskBtn.keybind).toUpperCase() + "]" : "")
						color: taskHover.containsMouse ? Theme.color0 : Theme.foreground
						font.family: Theme.fontFamily
						font.pointSize: Theme.fontSizeBody
						font.weight: Font.Medium

						Behavior on color {
							enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
							ColorAnimation { duration: 180; easing.type: Easing.OutCubic }
						}
					}
				}

				MouseArea {
					id: taskHover
					anchors.fill: parent
					hoverEnabled: true
					cursorShape: Qt.PointingHandCursor
					onClicked: {
						if (taskManagerContainer.taskBtn) {
							taskManagerContainer.taskBtn.exec();
							root.requestClose();
						}
					}
				}
			}
		}
	}
}
