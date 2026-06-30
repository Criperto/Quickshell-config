import QtQuick
import quickshell 1.0
import QtQuick.Effects
import Quickshell
import Quickshell.Io
import Quickshell.Wayland

Variants {
	id: root

	// Colores del panel (copiados del original que funciona)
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

	model: Quickshell.screens
	PanelWindow {
		id: w
		visible: root.showWindow
		property var modelData
		screen: modelData

		exclusionMode:               ExclusionMode.Ignore
		WlrLayershell.layer:         WlrLayer.Overlay
		WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive
		WlrLayershell.namespace:     "wlogout"

		color: "transparent"

		anchors { top: true; left: true; bottom: true; right: true }

		contentItem {
			focus: true
			Keys.onPressed: event => {
				if (event.key === Qt.Key_Escape) {
					root.closeRequested()
				} else {
					for (let i = 0; i < root.buttons.length; i++) {
						const btn = root.buttons[i]
						if (btn.keybind !== null && event.key === btn.keybind) {
							btn.exec()
							root.closeRequested()
						}
					}
				}
			}
		}

		// Fondo semitransparente
		Rectangle {
			anchors.fill: parent
			color: root.backgroundColor

			// Click fuera del panel cierra
			MouseArea {
				anchors.fill: parent
				onClicked:    root.closeRequested()

				// Panel central con la lista (solo pantalla primaria)
				Rectangle {
					visible:          w.screen === Quickshell.screens[0]
					anchors.centerIn: parent
					width:  380
					height: menuCol.implicitHeight + 48
					radius: 14
					color:  root.panelColor

					// Evitar que clicks en el panel cierren el overlay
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
									    enabled: !GamemodeService.gamemodeActive
									     NumberAnimation { duration: 120; easing.type: Easing.OutQuad } }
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
											    enabled: !GamemodeService.gamemodeActive
											     ColorAnimation { duration: 120 } }
										}
									}

									Text {
										anchors.verticalCenter: parent.verticalCenter
										text:           modelData.text
										color:          rowHover.containsMouse ? Theme.accent : Theme.foreground
										font.family:    Theme.fontFamily
										font.pointSize: 13
										font.weight:    Font.Medium
										Behavior on color {
										    enabled: !GamemodeService.gamemodeActive
										     ColorAnimation { duration: 120 } }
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
									font.pointSize: 10
									opacity:        0.55
								}

								MouseArea {
									id:           rowHover
									anchors.fill: parent
									hoverEnabled: true
									cursorShape:  Qt.PointingHandCursor
									onClicked:    {
										modelData.exec()
										root.closeRequested()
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
