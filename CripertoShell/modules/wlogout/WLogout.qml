import QtQuick
import CripertoShell 1.0
import QtQuick.Effects
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Hyprland

Variants {
	id: root

	// Colores del panel
	property color backgroundColor: Qt.hsva(
		Theme.color0.hsvHue,
		Math.min(1.0, Theme.color0.hsvSaturation + 0.0),
		Math.min(1.0, Theme.color0.hsvValue + 0.1),
		0.82
	)

	property color panelColor: Qt.hsva(
		Theme.color0.hsvHue,
		Math.min(1.0, Theme.color0.hsvSaturation + 0.0),
		Math.min(1.0, Theme.color0.hsvValue + 0.05),
		0.75
	)

	default property list<LogoutButton> buttons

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

		// Fondo semitransparente con transición fade en todas las pantallas
		Rectangle {
			id: scrimRect
			anchors.fill: parent
			color: root.backgroundColor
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

				// Panel central con la lista (aparece dinámicamente en la pantalla enfocada con fade)
				Rectangle {
					id: menuPanel
					anchors.centerIn: parent
					width:  380
					height: menuCol.implicitHeight + 48
					radius: 14
					color:  root.panelColor

					opacity: (w.isCurrentScreen && root.showWindow && !root.closing) ? 1.0 : 0.0
					visible: opacity > 0.001
					enabled: w.isCurrentScreen && root.showWindow && !root.closing

					Behavior on opacity {
						enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
						NumberAnimation { duration: 180; easing.type: Easing.OutQuad }
					}

					// Evitar que clics en el panel cierren el overlay
					MouseArea {
						anchors.fill:            parent
						propagateComposedEvents: false
						onClicked:               (mouse) => mouse.accepted = true
					}

					Column {
						id: menuCol
						anchors {
							top:         parent.top
							left:        parent.left
							right:       parent.right
							topMargin:   24
							leftMargin:  32
							rightMargin: 32
						}
						spacing: 0

						Repeater {
							model: root.buttons

							delegate: Item {
								id:     rowItem
								width:  menuCol.width
								height: modelData.isSpecial ? 60 : 52

								// Separador entre ítems normales
								Rectangle {
									visible:       index > 0 && !modelData.isSpecial
									anchors.top:   parent.top
									anchors.left:  parent.left
									anchors.right: parent.right
									height: 1
									color:  Qt.rgba(Theme.foreground.r, Theme.foreground.g, Theme.foreground.b, 0.06)
								}

								// Separador encima del ítem especial
								Rectangle {
									visible:       modelData.isSpecial
									anchors.top:   parent.top
									anchors.left:  parent.left
									anchors.right: parent.right
									height: 1
									color:  Qt.rgba(Theme.foreground.r, Theme.foreground.g, Theme.foreground.b, 0.18)
								}

								// Hover background
								Rectangle {
									anchors {
										fill:         parent
										leftMargin:   -12; rightMargin: -12
										topMargin:    modelData.isSpecial ? 10 : 2
										bottomMargin: 2
									}
									radius:  8
									color:   Theme.foreground
									opacity: rowHover.containsMouse ? 0.07 : 0.0
									Behavior on opacity {
										enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
										NumberAnimation { duration: 120; easing.type: Easing.OutQuad }
									}
								}

								// Icono + label
								Row {
									anchors.left:           parent.left
									anchors.verticalCenter: parent.verticalCenter
									anchors.topMargin:      modelData.isSpecial ? 8 : 0
									spacing: 14

									Item {
										width:  24; height: 24
										anchors.verticalCenter: parent.verticalCenter

										Image {
											id:         rowIcon
											anchors.fill: parent
											source:     Theme.iconsPath + modelData.icon + ".svg"
											sourceSize: Qt.size(24, 24)
											smooth:     true
											visible:    false
										}
										MultiEffect {
											source:            rowIcon
											anchors.fill:      rowIcon
											colorization:      1.0
											colorizationColor: rowHover.containsMouse ? Theme.accent : Theme.foreground
											Behavior on colorizationColor {
												enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
												ColorAnimation { duration: 120 }
											}
										}
									}

									Text {
										anchors.verticalCenter: parent.verticalCenter
										text:           modelData.text
										color:          rowHover.containsMouse ? Theme.accent : Theme.foreground
										font.family:    Theme.fontFamily
										font.pointSize: Theme.fontSizeSubheading
										font.weight:    Font.Medium
										Behavior on color {
											enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
											ColorAnimation { duration: 120 }
										}
									}
								}

								// Hint de tecla
								Text {
									visible:                modelData.keybind !== null
									anchors.right:          parent.right
									anchors.verticalCenter: parent.verticalCenter
									text:           modelData.keybind !== null
										? "[" + String.fromCharCode(modelData.keybind).toUpperCase() + "]"
										: ""
									color:          Theme.muted
									font.family:    Theme.fontFamily
									font.pointSize: Theme.fontSizeSmall
									opacity:        0.55
								}

								MouseArea {
									id:           rowHover
									anchors.fill: parent
									hoverEnabled: true
									cursorShape:  Qt.PointingHandCursor
									onClicked:    {
										modelData.exec();
										root.requestClose();
									}
								}
							}
						}
					}
				}
			}
		}
	}
}
