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

	property list<LogoutButton> _defaultButtons: [
		LogoutButton {
			command: "systemctl poweroff"
			keybind: Qt.Key_S
			text:    I18n.t("lockscreen.power.shutdown")
			icon:    "shutdown"
		},

		LogoutButton {
			command: "systemctl reboot"
			keybind: Qt.Key_R
			text:    I18n.t("lockscreen.power.reboot")
			icon:    "reboot"
		},

		LogoutButton {
			command: "systemctl suspend"
			keybind: Qt.Key_U
			text:    I18n.t("lockscreen.power.suspend")
			icon:    "suspend"
		},

		LogoutButton {
			command: "loginctl lock-session"
			keybind: Qt.Key_L
			text:    I18n.t("wlogout.buttons.lock")
			icon:    "lock"
		},

		LogoutButton {
			command: "uwsm stop; loginctl terminate-session $XDG_SESSION_ID"
			keybind: Qt.Key_E
			text:    I18n.t("lockscreen.power.logout")
			icon:    "logout"
		},

		LogoutButton {
			command:   HyprlandConfig.taskManager
			keybind:   Qt.Key_T
			text:      I18n.t("wlogout.buttons.task_manager")
			icon:      "settings"
			isSpecial: true
		}
	]

	readonly property var effectiveButtons: (root.buttons && root.buttons.length > 0) ? root.buttons : root._defaultButtons

	readonly property var normalButtons: {
		var arr = [];
		var list = root.effectiveButtons;
		if (list) {
			for (var i = 0; i < list.length; i++) {
				if (list[i] && !list[i].isSpecial) {
					arr.push(list[i]);
				}
			}
		}
		return arr;
	}

	readonly property var specialButton: {
		var list = root.effectiveButtons;
		if (list) {
			for (var i = 0; i < list.length; i++) {
				if (list[i] && list[i].isSpecial) {
					return list[i];
				}
			}
		}
		return null;
	}

	// Radio base de esquinas basado en HyprlandConfig.rounding (máximo 60px antes de escalar)
	readonly property real buttonRadius: Math.min(60, Math.max(0, (typeof HyprlandConfig !== "undefined") ? HyprlandConfig.rounding : 20))

	signal closeRequested()
	property bool open: false
	property bool windowVisible: open

	// Resolución dinámica de la pantalla con foco activo
	function resolveFocusedScreenName(): string {
		var scrs = Quickshell.screens;
		if (!scrs || scrs.length === 0) return "";
		if (typeof HyprlandEvents !== "undefined") {
			var focused = HyprlandEvents.resolveFocusedScreen();
			if (focused && focused.name) return focused.name;
		}
		if (typeof Hyprland !== "undefined" && Hyprland.focusedMonitor && Hyprland.focusedMonitor.name) {
			var fName = Hyprland.focusedMonitor.name;
			for (var i = 0; i < scrs.length; i++) {
				if (scrs[i] && scrs[i].name === fName) return fName;
			}
		}
		return (scrs[0] && scrs[0].name) ? scrs[0].name : "";
	}

	function refreshActiveScreen() {
		var name = root.resolveFocusedScreenName();
		if (name && root.activeScreenName !== name) {
			root.activeScreenName = name;
		}
	}

	property string activeScreenName: resolveFocusedScreenName()

	Connections {
		target: (typeof HyprlandEvents !== "undefined") ? HyprlandEvents : null
		enabled: root.open
		function onFocusedMonChanged() {
			root.refreshActiveScreen();
		}
	}

	function requestClose() {
		if (!root.open) return;
		root.closeRequested();
	}

	model: Quickshell.screens
	PanelWindow {
		id: w
		visible: root.windowVisible
		property var modelData
		screen: modelData

		readonly property bool isCurrentScreen: (modelData && modelData.name === root.activeScreenName)

		// Métricas responsivas por monitor (resolución lógica + FontConfig.fontSizeScale + ajuste horizontal)
		readonly property real screenW: (w.width > 0) ? w.width : ((modelData && modelData.width > 0) ? modelData.width : 1920)
		readonly property real screenH: (w.height > 0) ? w.height : ((modelData && modelData.height > 0) ? modelData.height : 1080)
		readonly property real dpr: (w.Screen && w.Screen.devicePixelRatio > 0) ? w.Screen.devicePixelRatio : 1.0

		readonly property real resScale: Math.max(0.75, Math.min(2.20, screenH / 1080.0))
		readonly property real desiredScale: resScale * Theme.fontSizeScale

		readonly property int normalCount: Math.max(1, root.normalButtons.length)
		readonly property real rawCardSize: 128 * desiredScale
		readonly property real rawCardSpacing: 22 * desiredScale
		readonly property real rawRowWidth: normalCount * rawCardSize + Math.max(0, normalCount - 1) * rawCardSpacing
		readonly property real maxRowWidth: Math.max(240, screenW * 0.90)
		readonly property real fitScale: (rawRowWidth > maxRowWidth) ? (maxRowWidth / rawRowWidth) : 1.0

		readonly property real uiScale: desiredScale * fitScale
		readonly property int cardSize: Math.max(56, Math.round(128 * uiScale))
		readonly property int iconSize: Math.max(22, Math.round(52 * uiScale))
		readonly property int cardSpacing: Math.max(8, Math.round(22 * uiScale))
		readonly property int labelGap: Math.max(6, Math.round(12 * uiScale))
		readonly property int labelFontSize: Math.max(12, Math.round(Theme.fontSizeTitleLarge * resScale * fitScale))
		readonly property int labelMaxWidth: cardSize + cardSpacing - Math.max(4, Math.round(6 * uiScale))

		readonly property int taskFontSize: Math.max(11, Math.round(Theme.fontSizeTitle * resScale * fitScale))
		readonly property int taskIconSize: Math.max(14, Math.round(20 * uiScale))
		readonly property int taskSpacing: Math.max(6, Math.round(10 * uiScale))
		readonly property int taskPadX: Math.max(14, Math.round(20 * uiScale))
		readonly property int taskPadY: Math.max(8, Math.round(11 * uiScale))
		readonly property int taskMinHeight: Math.max(32, Math.round(44 * uiScale))
		readonly property int bottomEdgeGap: Math.max(Math.round(12 * resScale), (typeof HyprlandConfig !== "undefined") ? Math.round(HyprlandConfig.gapsOut * Math.max(1.0, resScale)) : 12)
		readonly property real scaledRadius: Math.min(cardSize / 2, Math.max(0, Math.round(root.buttonRadius * uiScale)))

		function syncFocus() {
			if (w.visible && w.isCurrentScreen && root.open) {
				contentItem.forceActiveFocus();
			}
		}

		onIsCurrentScreenChanged: syncFocus()
		onVisibleChanged: syncFocus()

		Connections {
			target: root
			function onOpenChanged() {
				w.syncFocus();
			}
		}

		exclusionMode:               ExclusionMode.Ignore
		WlrLayershell.layer:         WlrLayer.Overlay
		WlrLayershell.keyboardFocus: root.open ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
		WlrLayershell.namespace:     "wlogout"

		color: "transparent"

		anchors { top: true; left: true; bottom: true; right: true }

		contentItem {
			focus: true
			Keys.onPressed: event => {
				if (!root.open) {
					event.accepted = false;
					return;
				}

				if (event.key === Qt.Key_Escape) {
					event.accepted = true;
					root.requestClose();
				} else if ((event.modifiers & (Qt.ControlModifier | Qt.AltModifier | Qt.MetaModifier)) === 0) {
					var list = root.effectiveButtons;
					for (let i = 0; i < list.length; i++) {
						const btn = list[i];
						if (btn && btn.keybind !== null && event.key === btn.keybind) {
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
			opacity: root.open ? 1.0 : 0.0

			Behavior on opacity {
				enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
				NumberAnimation { duration: 180; easing.type: Easing.OutQuad }
			}

			// Clic fuera del panel cierra + hover detecta cambio de pantalla del puntero
			MouseArea {
				id: backgroundArea
				anchors.fill: parent
				hoverEnabled: true
				enabled: root.open
				onEntered: {
					if (modelData && modelData.name && root.activeScreenName !== modelData.name) {
						root.activeScreenName = modelData.name;
					}
				}
				onClicked: root.requestClose()
			}
		}

		// Contenedor central de los botones cuadrados flotantes
		Item {
			id: centerContainer
			anchors.centerIn: parent
			width: cardsRow.implicitWidth
			height: cardsRow.implicitHeight

			opacity: (w.isCurrentScreen && root.open) ? 1.0 : 0.0
			visible: opacity > 0.001
			enabled: w.isCurrentScreen && root.open

			Behavior on opacity {
				enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
				NumberAnimation { duration: 180; easing.type: Easing.OutQuad }
			}

			Row {
				id: cardsRow
				spacing: w.cardSpacing
				anchors.centerIn: parent

				Repeater {
					model: root.normalButtons

					delegate: Item {
						id: buttonItem
						width: w.cardSize
						height: cardBox.height + w.labelGap + labelText.implicitHeight
						activeFocusOnTab: root.open && w.isCurrentScreen

						readonly property bool isHovered: root.open && btnHover.containsMouse
						readonly property bool isPressed: root.open && btnHover.pressed
						readonly property var btnData: modelData

						Keys.onPressed: event => {
							if (!root.open) return;
							if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter || event.key === Qt.Key_Space) {
								if (btnData) {
									btnData.exec();
									root.requestClose();
								}
								event.accepted = true;
							}
						}

						Rectangle {
							id: cardBox
							width: w.cardSize
							height: w.cardSize
							anchors.top: parent.top
							anchors.horizontalCenter: parent.horizontalCenter
							radius: w.scaledRadius
							color: buttonItem.isHovered ? Theme.accent : Theme.surfaceCard
							border.width: buttonItem.activeFocus ? 2 : 0
							border.color: buttonItem.activeFocus
								? (buttonItem.isHovered ? Theme.textOn(Theme.accent) : Theme.borderFocus)
								: "transparent"

							Behavior on color {
								enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
								ColorAnimation { duration: 180; easing.type: Easing.OutCubic }
							}

							scale: buttonItem.isPressed ? 0.95 : (buttonItem.isHovered ? 1.08 : 1.0)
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
								width: w.iconSize
								height: w.iconSize
								anchors.centerIn: parent

								Image {
									id: btnIcon
									anchors.fill: parent
									source: btnData ? (Theme.iconsPath + btnData.icon + ".svg") : ""
									sourceSize: Qt.size(Math.max(1, Math.round(width * 1.15 * w.dpr)), Math.max(1, Math.round(height * 1.15 * w.dpr)))
									smooth: true
									mipmap: true
									visible: false
								}

								MultiEffect {
									source: btnIcon
									anchors.fill: btnIcon
									colorization: 1.0
									colorizationColor: buttonItem.isHovered ? Theme.textOn(Theme.accent) : Theme.foreground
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
							anchors.topMargin: w.labelGap
							anchors.horizontalCenter: cardBox.horizontalCenter
							width: w.labelMaxWidth
							horizontalAlignment: Text.AlignHCenter
							wrapMode: Text.WordWrap

							text: btnData ? (btnData.text + (btnData.keybind !== null ? " [" + String.fromCharCode(btnData.keybind).toUpperCase() + "]" : "")) : ""
							color: buttonItem.isHovered ? Theme.accent : Theme.foreground
							font.family: Theme.fontFamily
							font.pixelSize: w.labelFontSize
							font.weight: Font.Medium

							Behavior on color {
								enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
								ColorAnimation { duration: 180; easing.type: Easing.OutCubic }
							}
						}

						MouseArea {
							id: btnHover
							anchors.top: parent.top
							anchors.bottom: parent.bottom
							anchors.horizontalCenter: parent.horizontalCenter
							width: Math.max(parent.width, labelText.contentWidth)
							enabled: root.open
							hoverEnabled: true
							cursorShape: Qt.PointingHandCursor
							onClicked: {
								if (btnData) {
									btnData.exec();
									root.requestClose();
								}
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
			anchors.bottomMargin: w.bottomEdgeGap
			activeFocusOnTab: root.open && w.isCurrentScreen && taskBtn !== null

			readonly property var taskBtn: root.specialButton
			readonly property bool isHovered: root.open && taskHover.containsMouse
			readonly property bool isPressed: root.open && taskHover.pressed

			Keys.onPressed: event => {
				if (!root.open || !taskBtn) return;
				if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter || event.key === Qt.Key_Space) {
					taskBtn.exec();
					root.requestClose();
					event.accepted = true;
				}
			}

			visible: taskBtn !== null && opacity > 0.001
			opacity: (w.isCurrentScreen && root.open && taskBtn !== null) ? 1.0 : 0.0
			enabled: w.isCurrentScreen && root.open && taskBtn !== null

			Behavior on opacity {
				enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
				NumberAnimation { duration: 180; easing.type: Easing.OutQuad }
			}

			width: Math.min(Math.round(w.screenW * 0.92), taskRow.implicitWidth + w.taskPadX * 2)
			height: Math.max(w.taskMinHeight, taskRow.implicitHeight + w.taskPadY * 2)

			Rectangle {
				id: taskPill
				anchors.fill: parent
				radius: Math.min(height / 2, w.scaledRadius)
				color: taskManagerContainer.isHovered ? Theme.accent : Theme.surfaceCard
				border.width: taskManagerContainer.activeFocus ? 2 : 0
				border.color: taskManagerContainer.activeFocus
					? (taskManagerContainer.isHovered ? Theme.textOn(Theme.accent) : Theme.borderFocus)
					: "transparent"

				Behavior on color {
					enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
					ColorAnimation { duration: 180; easing.type: Easing.OutCubic }
				}

				scale: taskManagerContainer.isPressed ? 0.95 : (taskManagerContainer.isHovered ? 1.05 : 1.0)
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
					spacing: w.taskSpacing

					Item {
						width: w.taskIconSize
						height: w.taskIconSize
						anchors.verticalCenter: parent.verticalCenter

						Image {
							id: taskIcon
							anchors.fill: parent
							source: Theme.iconsPath + (taskManagerContainer.taskBtn ? taskManagerContainer.taskBtn.icon : "settings") + ".svg"
							sourceSize: Qt.size(Math.max(1, Math.round(width * 1.15 * w.dpr)), Math.max(1, Math.round(height * 1.15 * w.dpr)))
							smooth: true
							mipmap: true
							visible: false
						}

						MultiEffect {
							source: taskIcon
							anchors.fill: taskIcon
							colorization: 1.0
							colorizationColor: taskManagerContainer.isHovered ? Theme.textOn(Theme.accent) : Theme.foreground
							Behavior on colorizationColor {
								enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
								ColorAnimation { duration: 180; easing.type: Easing.OutCubic }
							}
						}
					}

					Text {
						anchors.verticalCenter: parent.verticalCenter
						width: Math.min(implicitWidth, Math.max(80, Math.round(w.screenW * 0.92) - w.taskPadX * 2 - w.taskIconSize - w.taskSpacing))
						elide: Text.ElideRight
						text: (taskManagerContainer.taskBtn ? taskManagerContainer.taskBtn.text : "") + (taskManagerContainer.taskBtn && taskManagerContainer.taskBtn.keybind !== null ? " [" + String.fromCharCode(taskManagerContainer.taskBtn.keybind).toUpperCase() + "]" : "")
						color: taskManagerContainer.isHovered ? Theme.textOn(Theme.accent) : Theme.foreground
						font.family: Theme.fontFamily
						font.pixelSize: w.taskFontSize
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
					enabled: root.open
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
