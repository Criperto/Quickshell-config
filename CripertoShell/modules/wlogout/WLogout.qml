import QtQuick
import CripertoShell 1.0
import QtQuick.Effects
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Hyprland

Variants {
	id: root
	property bool _destroyed: false

	default property list<LogoutButton> buttons

	property list<LogoutButton> _defaultButtons: [
		LogoutButton {
			actionId:        "shutdown"
			requiresConfirm: true
			keybind:         Qt.Key_S
			command:         "systemctl poweroff"
			text:            I18n.t("lockscreen.power.shutdown")
			icon:            "shutdown"
		},

		LogoutButton {
			actionId:        "reboot"
			requiresConfirm: true
			keybind:         Qt.Key_R
			command:         "systemctl reboot"
			text:            I18n.t("lockscreen.power.reboot")
			icon:            "reboot"
		},

		LogoutButton {
			actionId:        "suspend"
			requiresConfirm: true
			keybind:         Qt.Key_U
			command:         "systemctl suspend"
			text:            I18n.t("lockscreen.power.suspend")
			icon:            "suspend"
		},

		LogoutButton {
			actionId:        "lock"
			requiresConfirm: false
			keybind:         Qt.Key_L
			command:         "loginctl lock-session"
			text:            I18n.t("wlogout.buttons.lock")
			icon:            "lock"
		},

		LogoutButton {
			actionId:        "logout"
			requiresConfirm: true
			keybind:         Qt.Key_E
			command:         "if command -v uwsm >/dev/null 2>&1 && uwsm check is-active >/dev/null 2>&1; then exec uwsm stop; else exec loginctl terminate-session \"${XDG_SESSION_ID:-}\"; fi"
			text:            I18n.t("lockscreen.power.logout")
			icon:            "logout"
		},

		LogoutButton {
			actionId:        "task_manager"
			requiresConfirm: false
			keybind:         Qt.Key_T
			command:         HyprlandConfig.taskManager
			text:            I18n.t("wlogout.buttons.task_manager")
			icon:            "settings"
			isSpecial:       true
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

	// Estado de confirmación diferida (30 s) para los botones destructivos/de sesión
	property var pendingButton: null
	property int remainingSeconds: 30
	property bool _skipAnimations: false
	readonly property bool hasPendingConfirm: root.pendingButton !== null

	function formatButtonLabel(btn): string {
		if (!btn) return "";
		var keyHint = (btn.keybind !== null && btn.keybind !== undefined)
			? (" [" + String.fromCharCode(btn.keybind).toUpperCase() + "]")
			: "";
		return btn.text + keyHint;
	}

	function findButtonByAction(actionId) {
		if (!actionId) return null;
		var list = root.effectiveButtons;
		if (!list) return null;
		for (var i = 0; i < list.length; i++) {
			if (list[i] && list[i].actionId === actionId) {
				return list[i];
			}
		}
		return null;
	}

	function armAction(actionId): bool {
		var btn = root.findButtonByAction(actionId);
		if (!btn) {
			root.cancelConfirmation();
			return false;
		}
		if (btn.requiresConfirm) {
			root.armConfirmation(btn);
		} else {
			root.cancelConfirmation();
		}
		return true;
	}

	function armConfirmation(btn) {
		if (!btn) return;
		root.pendingButton = btn;
		root.remainingSeconds = 30;
		root._confirmTimer.restart();
	}

	function cancelConfirmation() {
		root._confirmTimer.stop();
		if (root.pendingButton !== null) {
			root.pendingButton = null;
		}
		root.remainingSeconds = 30;
	}

	function _executeAndCloseImmediate(btn) {
		if (!btn) return;
		root._confirmTimer.stop();
		root._skipAnimations = true;
		root.closeImmediateRequested();
		btn.exec();
	}

	function activateButton(btn) {
		if (!btn) return;
		if (btn.requiresConfirm) {
			if (root.pendingButton === btn) {
				root._executeAndCloseImmediate(btn);
			} else {
				root.armConfirmation(btn);
			}
		} else {
			root._executeAndCloseImmediate(btn);
		}
	}

	readonly property Timer _confirmTimer: Timer {
		interval: 1000
		repeat: true
		running: root.open && root.hasPendingConfirm
		onTriggered: {
			if (!root.open || !root.pendingButton) {
				stop();
				return;
			}
			if (root.remainingSeconds > 1) {
				root.remainingSeconds -= 1;
			} else {
				var btn = root.pendingButton;
				if (btn) {
					root._executeAndCloseImmediate(btn);
				} else {
					root.cancelConfirmation();
				}
			}
		}
	}

	onOpenChanged: {
		if (!root.open) {
			root._confirmTimer.stop();
		}
	}

	onWindowVisibleChanged: {
		if (!root.windowVisible) {
			root.cancelConfirmation();
			root._skipAnimations = false;
		}
	}

	Component.onDestruction: {
		root._destroyed = true;
		root._confirmTimer.stop();
		root.pendingButton = null;
	}

	// Radio base de esquinas basado en HyprlandConfig.rounding (máximo 60px antes de escalar)
	readonly property real buttonRadius: Math.min(60, Math.max(0, (typeof HyprlandConfig !== "undefined") ? HyprlandConfig.rounding : 20))

	signal closeRequested()
	signal closeImmediateRequested()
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

	readonly property Connections _hyprConn: Connections {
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
		readonly property int subHintFontSize: Math.max(11, Math.round(Theme.fontSizeSmall * resScale * fitScale))
		readonly property int labelMaxWidth: cardSize + cardSpacing - Math.max(4, Math.round(6 * uiScale))
		readonly property int labelReserveHeight: Math.round(labelFontSize * 2.6)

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
				keyScope.forceActiveFocus();
				Qt.callLater(function() {
					if (root._destroyed) return;
					if (w.visible && w.isCurrentScreen && root.open) {
						keyScope.forceActiveFocus();
					}
				});
			} else if (!w.visible && w.activeFocusItem) {
				w.activeFocusItem.focus = false;
			}
		}

		function moveCardFocus(delta: int) {
			var count = cardsRepeater.count;
			if (count <= 0) return;
			var currentIdx = -1;
			for (var i = 0; i < count; i++) {
				var it = cardsRepeater.itemAt(i);
				if (it && it.activeFocus) {
					currentIdx = i;
					break;
				}
			}
			var nextIdx = (currentIdx === -1)
				? (delta >= 0 ? 0 : count - 1)
				: (currentIdx + delta + count) % count;
			var target = cardsRepeater.itemAt(nextIdx);
			if (target) target.forceActiveFocus();
		}

		onIsCurrentScreenChanged: syncFocus()
		onVisibleChanged: syncFocus()

		Connections {
			target: root
			function onOpenChanged() {
				w.syncFocus();
			}
			function onHasPendingConfirmChanged() {
				if (w.visible && w.isCurrentScreen && root.open) {
					keyScope.forceActiveFocus();
				}
			}
		}

		exclusionMode:               ExclusionMode.Ignore
		WlrLayershell.layer:         WlrLayer.Overlay
		WlrLayershell.keyboardFocus: (root.open && root.windowVisible && w.isCurrentScreen) ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
		WlrLayershell.namespace:     "wlogout"

		color: "transparent"

		anchors { top: true; left: true; bottom: true; right: true }

		FocusScope {
			id: keyScope
			anchors.fill: parent
			focus: true

			Keys.onPressed: event => {
				if (!root.open) {
					event.accepted = false;
					return;
				}

				if (event.key === Qt.Key_Escape) {
					event.accepted = true;
					if (root.hasPendingConfirm) {
						root.cancelConfirmation();
					} else {
						root.requestClose();
					}
					return;
				}

				var noCtrlAltMeta = (event.modifiers & (Qt.ControlModifier | Qt.AltModifier | Qt.MetaModifier)) === 0;

				if (root.hasPendingConfirm) {
					if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter || event.key === Qt.Key_Space) {
						event.accepted = true;
						root.activateButton(root.pendingButton);
						return;
					}
					if (noCtrlAltMeta && root.pendingButton && root.pendingButton.keybind !== null && event.key === root.pendingButton.keybind) {
						event.accepted = true;
						root.activateButton(root.pendingButton);
						return;
					}
					event.accepted = true;
					return;
				}

				if (event.key === Qt.Key_Left) {
					event.accepted = true;
					w.moveCardFocus(-1);
					return;
				}
				if (event.key === Qt.Key_Right) {
					event.accepted = true;
					w.moveCardFocus(1);
					return;
				}

				if (noCtrlAltMeta) {
					var list = root.effectiveButtons;
					for (var i = 0; i < list.length; i++) {
						var btn = list[i];
						if (btn && btn.keybind !== null && event.key === btn.keybind) {
							event.accepted = true;
							root.activateButton(btn);
							return;
						}
					}
				}
				event.accepted = false;
			}

		// Fondo oscurecido al 50% de negro con fade suave
		Rectangle {
			id: scrimRect
			anchors.fill: parent
			color: Qt.rgba(0, 0, 0, 0.5)
			opacity: root.open ? 1.0 : 0.0

			Behavior on opacity {
				enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive && !root._skipAnimations
				NumberAnimation { duration: 180; easing.type: Easing.OutQuad }
			}

			// Clic fuera del panel cancela confirmación pendiente (sin cerrar) o cierra si no hay confirmación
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
				onClicked: {
					if (root.hasPendingConfirm) {
						root.cancelConfirmation();
					} else {
						root.requestClose();
					}
				}
			}
		}

		// Contenedor central de los botones cuadrados flotantes
		Item {
			id: centerContainer
			anchors.centerIn: parent
			width: cardsRow.width
			height: cardsRow.height

			opacity: (w.isCurrentScreen && root.open) ? 1.0 : 0.0
			visible: opacity > 0.001
			enabled: w.isCurrentScreen && root.open

			Behavior on opacity {
				enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive && !root._skipAnimations
				NumberAnimation { duration: 180; easing.type: Easing.OutQuad }
			}

			Item {
				id: cardsRow
				width: root.normalButtons.length * w.cardSize + Math.max(0, root.normalButtons.length - 1) * w.cardSpacing
				height: w.cardSize + w.labelGap + w.labelReserveHeight
				anchors.centerIn: parent

				Repeater {
					id: cardsRepeater
					model: root.normalButtons

					delegate: Item {
						id: buttonItem
						readonly property var btnData: modelData
						readonly property bool isPending: root.pendingButton !== null && root.pendingButton === btnData
						readonly property bool isHiddenByPending: root.hasPendingConfirm && !isPending
						readonly property real restX: index * (w.cardSize + w.cardSpacing)
						readonly property real centerX: Math.round((cardsRow.width - width) / 2)

						property bool _animateX: false
						Connections {
							target: root
							function onOpenChanged() {
								if (root.open) {
									Qt.callLater(function() {
										if (root._destroyed) return;
										if (root.open) buttonItem._animateX = true;
									});
								} else {
									buttonItem._animateX = false;
								}
							}
						}

						x: isPending ? centerX : restX
						y: 0
						z: isPending ? 10 : 0
						width: w.cardSize
						height: cardBox.height + w.labelGap + labelContainer.height

						opacity: isHiddenByPending ? 0.0 : 1.0
						enabled: root.open && !isHiddenByPending
						activeFocusOnTab: root.open && w.isCurrentScreen && !isHiddenByPending

						Behavior on x {
							enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive && buttonItem._animateX && !root._skipAnimations
							SpringAnimation {
								spring: 10.0
								damping: 0.65
								mass: 1.0
								epsilon: 0.25
							}
						}

						Behavior on opacity {
							enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive && !root._skipAnimations
							NumberAnimation { duration: 200; easing.type: Easing.OutQuad }
						}

						readonly property bool isHovered: root.open && !isHiddenByPending && btnHover.containsMouse
						readonly property bool isPressed: root.open && !isHiddenByPending && btnHover.pressed

						Keys.onPressed: event => {
							if (!root.open || isHiddenByPending) {
								event.accepted = false;
								return;
							}
							if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter || event.key === Qt.Key_Space) {
								if (btnData) {
									root.activateButton(btnData);
								}
								event.accepted = true;
								return;
							}
							event.accepted = false;
						}

						Rectangle {
							id: cardBox
							width: w.cardSize
							height: w.cardSize
							anchors.top: parent.top
							anchors.horizontalCenter: parent.horizontalCenter
							radius: w.scaledRadius
							color: buttonItem.isHovered ? Theme.accent : Theme.surfaceCard
							border.width: buttonItem.isPending
								? (buttonItem.isHovered ? 2 : 0)
								: (buttonItem.activeFocus ? 2 : 0)
							border.color: buttonItem.isPending
								? (buttonItem.isHovered ? Theme.textOn(Theme.accent) : "transparent")
								: (buttonItem.activeFocus
									? (buttonItem.isHovered ? Theme.textOn(Theme.accent) : Theme.borderFocus)
									: "transparent")

							Behavior on color {
								enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive && !root._skipAnimations
								ColorAnimation { duration: 180; easing.type: Easing.OutCubic }
							}

							scale: buttonItem.isPending
								? (buttonItem.isPressed ? 1.22 : (buttonItem.isHovered ? 1.32 : 1.28))
								: (buttonItem.isPressed ? 0.95 : (buttonItem.isHovered ? 1.08 : 1.0))

							Behavior on scale {
								enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive && buttonItem._animateX && !root._skipAnimations
								SpringAnimation {
									spring: 10.0
									damping: 0.65
									mass: 1.0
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
									colorizationColor: buttonItem.isHovered
										? Theme.textOn(Theme.accent)
										: (buttonItem.isPending ? Theme.accent : Theme.foreground)
									Behavior on colorizationColor {
										enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive && !root._skipAnimations
										ColorAnimation { duration: 180; easing.type: Easing.OutCubic }
									}
								}
							}
						}

						Item {
							id: labelContainer
							anchors.top: cardBox.bottom
							anchors.topMargin: w.labelGap + (buttonItem.isPending ? Math.round(w.cardSize * 0.22) : 0)
							anchors.horizontalCenter: cardBox.horizontalCenter
							width: buttonItem.isPending
								? Math.min(Math.round(w.screenW * 0.86), Math.max(w.labelMaxWidth, Math.max(pendingRow.implicitWidth, subHintText.implicitWidth)))
								: w.labelMaxWidth
							height: buttonItem.isPending ? pendingCol.implicitHeight : normalLabelText.implicitHeight

							Behavior on anchors.topMargin {
								enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive && buttonItem._animateX && !root._skipAnimations
								SpringAnimation {
									spring: 10.0
									damping: 0.65
									mass: 1.0
									epsilon: 0.25
								}
							}

							Text {
								id: normalLabelText
								anchors.horizontalCenter: parent.horizontalCenter
								width: w.labelMaxWidth
								horizontalAlignment: Text.AlignHCenter
								wrapMode: Text.WordWrap
								visible: !buttonItem.isPending
								opacity: buttonItem.isPending ? 0.0 : 1.0

								text: root.formatButtonLabel(btnData)
								color: buttonItem.isHovered ? Theme.accent : Theme.foreground
								font.family: Theme.fontFamily
								font.pixelSize: w.labelFontSize
								font.weight: Font.Medium

								Behavior on color {
									enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive && !root._skipAnimations
									ColorAnimation { duration: 180; easing.type: Easing.OutCubic }
								}
							}

							Column {
								id: pendingCol
								anchors.horizontalCenter: parent.horizontalCenter
								spacing: Math.round(6 * w.uiScale)
								visible: buttonItem.isPending
								opacity: buttonItem.isPending ? 1.0 : 0.0

								Behavior on opacity {
									enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive && !root._skipAnimations
									NumberAnimation { duration: 180; easing.type: Easing.OutQuad }
								}

								Row {
									id: pendingRow
									anchors.horizontalCenter: parent.horizontalCenter
									spacing: Math.round(8 * w.uiScale)

									Text {
										text: root.formatButtonLabel(btnData)
										color: buttonItem.isHovered ? Theme.accent : Theme.foreground
										font.family: Theme.fontFamily
										font.pixelSize: w.labelFontSize
										font.weight: Font.DemiBold
									}

									Text {
										text: "· " + I18n.t("wlogout.confirm_countdown", "se ejecutará en %1 s").replace("%1", root.remainingSeconds)
										color: Theme.accent
										font.family: Theme.fontFamily
										font.pixelSize: w.labelFontSize
										font.weight: Font.Medium
									}
								}

								Text {
									id: subHintText
									anchors.horizontalCenter: parent.horizontalCenter
									width: Math.min(implicitWidth, Math.round(w.screenW * 0.86))
									horizontalAlignment: Text.AlignHCenter
									wrapMode: Text.WordWrap
									text: I18n.t("wlogout.confirm_subhint", "Clic de nuevo para ejecutar ahora · Esc o clic afuera para cancelar")
									color: Theme.muted
									font.family: Theme.fontFamily
									font.pixelSize: w.subHintFontSize
								}
							}
						}

						MouseArea {
							id: btnHover
							anchors.top: cardBox.top
							anchors.topMargin: buttonItem.isPending ? -Math.round(w.cardSize * 0.14) : 0
							anchors.bottom: labelContainer.bottom
							anchors.horizontalCenter: cardBox.horizontalCenter
							width: buttonItem.isPending ? Math.round(w.cardSize * 1.28) : Math.max(w.cardSize, normalLabelText.contentWidth)
							enabled: root.open && !buttonItem.isHiddenByPending
							hoverEnabled: true
							cursorShape: Qt.PointingHandCursor
							onClicked: {
								if (btnData) {
									root.activateButton(btnData);
								}
							}
						}
					}
				}
			}
		}

		// Botón inferior independiente: Administrador de tareas
		Item {
			id: taskManagerContainer
			anchors.horizontalCenter: parent.horizontalCenter
			anchors.bottom: parent.bottom
			anchors.bottomMargin: w.bottomEdgeGap
			activeFocusOnTab: root.open && w.isCurrentScreen && taskBtn !== null && !root.hasPendingConfirm

			readonly property var taskBtn: root.specialButton
			readonly property bool isHovered: root.open && !root.hasPendingConfirm && taskHover.containsMouse
			readonly property bool isPressed: root.open && !root.hasPendingConfirm && taskHover.pressed

			Keys.onPressed: event => {
				if (!root.open || !taskBtn || root.hasPendingConfirm) {
					event.accepted = false;
					return;
				}
				if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter || event.key === Qt.Key_Space) {
					root.activateButton(taskBtn);
					event.accepted = true;
					return;
				}
				event.accepted = false;
			}

			visible: taskBtn !== null && opacity > 0.001
			opacity: (w.isCurrentScreen && root.open && taskBtn !== null && !root.hasPendingConfirm) ? 1.0 : 0.0
			enabled: w.isCurrentScreen && root.open && taskBtn !== null && !root.hasPendingConfirm

			Behavior on opacity {
				enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive && !root._skipAnimations
				NumberAnimation { duration: 200; easing.type: Easing.OutQuad }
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
					enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive && !root._skipAnimations
					ColorAnimation { duration: 180; easing.type: Easing.OutCubic }
				}

				scale: taskManagerContainer.isPressed ? 0.95 : (taskManagerContainer.isHovered ? 1.05 : 1.0)
				Behavior on scale {
					enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive && !root._skipAnimations
					SpringAnimation {
						spring: 10.0
						damping: 0.65
						mass: 1.0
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
								enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive && !root._skipAnimations
								ColorAnimation { duration: 180; easing.type: Easing.OutCubic }
							}
						}
					}

					Text {
						anchors.verticalCenter: parent.verticalCenter
						width: Math.min(implicitWidth, Math.max(80, Math.round(w.screenW * 0.92) - w.taskPadX * 2 - w.taskIconSize - w.taskSpacing))
						elide: Text.ElideRight
						text: root.formatButtonLabel(taskManagerContainer.taskBtn)
						color: taskManagerContainer.isHovered ? Theme.textOn(Theme.accent) : Theme.foreground
						font.family: Theme.fontFamily
						font.pixelSize: w.taskFontSize
						font.weight: Font.Medium

						Behavior on color {
							enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive && !root._skipAnimations
							ColorAnimation { duration: 180; easing.type: Easing.OutCubic }
						}
					}
				}

				MouseArea {
					id: taskHover
					anchors.fill: parent
					enabled: root.open && !root.hasPendingConfirm
					hoverEnabled: true
					cursorShape: Qt.PointingHandCursor
					onClicked: {
						if (taskManagerContainer.taskBtn) {
							root.activateButton(taskManagerContainer.taskBtn);
						}
					}
				}
			}
		}
		}
	}
}
