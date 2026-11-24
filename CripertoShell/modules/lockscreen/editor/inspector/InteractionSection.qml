import QtQuick
import QtQuick.Layouts
import QtQuick.Effects
import CripertoShell 1.0
import "../controls"
import "../.."

ColumnLayout {
    id: root
    required property var stateRef

    Layout.fillWidth: true
    spacing: 12
    visible: !!(root.stateRef && root.stateRef.selectedObject && root.stateRef.selectedObject.type !== "wallpaper_mask")

    readonly property var currentHitbox: (root.stateRef && root.stateRef.hitbox) ? root.stateRef.hitbox : ({})
    readonly property var currentActions: (root.stateRef && root.stateRef.actions) ? root.stateRef.actions : ({})

    SectionDivider { label: "Área de Interacción (Hitbox)" }

    SquishySwitch {
        label: "Habilitar Hitbox"
        checked: root.currentHitbox.enabled !== false
        onToggled: val => {
            if (root.stateRef) root.stateRef.setHitboxProperty("enabled", val)
        }
    }

    ColumnLayout {
        Layout.fillWidth: true
        spacing: 10
        visible: root.currentHitbox.enabled !== false

        // Selector de Modo (auto / rect / ellipse)
        ColumnLayout {
            Layout.fillWidth: true
            spacing: 4

            Text {
                text: "Modo de Geometría"
                color: Theme.muted
                font { family: Theme.fontFamily; pixelSize: 10; bold: true }
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: 6

                component ModeChip: Rectangle {
                    id: mc
                    property string modeId: "auto"
                    property string label: "Auto"
                    readonly property bool isCur: (root.currentHitbox.mode || "auto") === modeId

                    Layout.fillWidth: true
                    Layout.preferredWidth: 0
                    height: 26
                    radius: 6
                    color: isCur ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.25) : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.06)
                    border.color: isCur ? Theme.accent : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.12)
                    border.width: 1

                    Text {
                        anchors.centerIn: parent
                        width: parent.width - 6
                        horizontalAlignment: Text.AlignHCenter
                        elide: Text.ElideRight
                        text: mc.label
                        color: mc.isCur ? Theme.accent : Theme.text
                        font { family: Theme.fontFamily; pixelSize: 9; bold: mc.isCur }
                    }

                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            if (root.stateRef) root.stateRef.setHitboxProperty("mode", mc.modeId)
                        }
                    }
                }

                ModeChip { modeId: "auto"; label: "Auto" }
                ModeChip { modeId: "rect"; label: "Rectángulo" }
                ModeChip { modeId: "ellipse"; label: "Elipse" }
            }
        }

        // Slider de Padding
        KitchenSinkSlider {
            label: "Margen Extra (Padding)"
            value: root.currentHitbox.padding !== undefined ? root.currentHitbox.padding : 0
            from: -50; to: 100; stepSize: 1; suffix: " px"
            onValueModified: val => {
                if (root.stateRef) root.stateRef.setHitboxProperty("padding", val)
            }
        }

        // Selector de Cursor (pointer / default)
        ColumnLayout {
            Layout.fillWidth: true
            spacing: 4

            Text {
                text: "Cursor al Pasar el Mouse"
                color: Theme.muted
                font { family: Theme.fontFamily; pixelSize: 10; bold: true }
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: 6

                component CursorChip: Rectangle {
                    id: cc
                    property string cursorId: "default"
                    property string label: "Normal"
                    readonly property bool isCur: (root.currentHitbox.cursor || "default") === cursorId

                    Layout.fillWidth: true
                    Layout.preferredWidth: 0
                    height: 26
                    radius: 6
                    color: isCur ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.25) : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.06)
                    border.color: isCur ? Theme.accent : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.12)
                    border.width: 1

                    Text {
                        anchors.centerIn: parent
                        width: parent.width - 6
                        horizontalAlignment: Text.AlignHCenter
                        elide: Text.ElideRight
                        text: cc.label
                        color: cc.isCur ? Theme.accent : Theme.text
                        font { family: Theme.fontFamily; pixelSize: 9; bold: cc.isCur }
                    }

                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            if (root.stateRef) root.stateRef.setHitboxProperty("cursor", cc.cursorId)
                        }
                    }
                }

                CursorChip { cursorId: "default"; label: "Normal" }
                CursorChip { cursorId: "pointer"; label: "Puntero" }
            }
        }

        // Switch de Consume (Propagación)
        SquishySwitch {
            label: "Consumir Clic (Bloquear capas inferiores)"
            checked: root.currentHitbox.consume !== false
            onToggled: val => {
                if (root.stateRef) root.stateRef.setHitboxProperty("consume", val)
            }
        }

        // Condición para activar Hitbox (enabledWhen)
        ColumnLayout {
            Layout.fillWidth: true
            spacing: 4

            Text {
                text: "Condición de Activación (enabledWhen)"
                color: Theme.muted
                font { family: Theme.fontFamily; pixelSize: 10; bold: true }
            }

            Rule9TextInput {
                text: root.currentHitbox.enabledWhen ?? ""
                placeholder: "ej: hasMedia && isPlaying"
                showClearBtn: true
                onTextModified: newText => {
                    if (root.stateRef) root.stateRef.setHitboxProperty("enabledWhen", newText)
                }
            }
        }
    }

    SectionDivider { label: "Acciones por Evento (Actions)" }

    Text {
        text: "Comandos separados por ';' (ej: flip(expanded); delay(5000, set(expanded, 0)))"
        color: Theme.muted
        font { family: Theme.fontFamily; pixelSize: 10 }
        wrapMode: Text.WordWrap
        Layout.fillWidth: true
    }

    ColumnLayout {
        id: actionsCol
        Layout.fillWidth: true
        spacing: 8

        component EventActionRow: ColumnLayout {
            id: ear
            property string eventName: "onTap"
            property string eventLabel: "Al hacer Clic / Tap (onTap)"
            property string placeholderStr: "ej: flip(expanded)"

            Layout.fillWidth: true
            spacing: 2

            Text {
                text: ear.eventLabel
                color: Theme.text
                font { family: Theme.fontFamily; pixelSize: 10; bold: true }
            }

            Rule9TextInput {
                text: (root.currentActions && root.currentActions[ear.eventName]) ? String(root.currentActions[ear.eventName]) : ""
                placeholder: ear.placeholderStr
                showClearBtn: true
                onTextModified: newText => {
                    if (root.stateRef) root.stateRef.setAction(ear.eventName, newText)
                }
            }
        }

        property bool showExtraEvents: false
        readonly property bool hasConfiguredExtraEvents: {
            if (!root.currentActions) return false
            var evs = ["onDoubleTap", "onLongPress", "onPress", "onRelease", "onHoverEnter", "onHoverExit"]
            for (var i = 0; i < evs.length; i++) {
                if (root.currentActions[evs[i]]) return true
            }
            return false
        }

        EventActionRow { eventName: "onTap"; eventLabel: "Al hacer Clic / Tap (onTap)"; placeholderStr: "ej: flip(expanded)" }
        EventActionRow { eventName: "onTapOutside"; eventLabel: "Al hacer Clic Fuera (onTapOutside)"; placeholderStr: "ej: set(expanded, 0)" }

        Rectangle {
            Layout.fillWidth: true
            height: 24
            radius: 5
            color: extraHov.hovered ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.15) : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.05)
            border.color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.10)
            border.width: 1

            HoverHandler { id: extraHov }
            RowLayout {
                anchors.centerIn: parent
                spacing: 6
                Image {
                    width: 11; height: 11
                    source: Theme.iconsPath + "chevron-down.svg"
                    sourceSize: Qt.size(11, 11)
                    rotation: (actionsCol.showExtraEvents || actionsCol.hasConfiguredExtraEvents) ? 180 : 0
                    layer.enabled: root.visible && !GamemodeService.gamemodeActive
                    layer.effect: MultiEffect { colorization: 1.0; colorizationColor: Theme.accent }
                }
                Text {
                    text: (actionsCol.showExtraEvents || actionsCol.hasConfiguredExtraEvents) ? "Ocultar eventos secundarios" : "Más eventos (Doble clic, hover, mantener…)"
                    color: Theme.accent
                    font { family: Theme.fontFamily; pixelSize: 9; bold: true }
                }
            }
            MouseArea {
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                onClicked: actionsCol.showExtraEvents = !actionsCol.showExtraEvents
            }
        }

        ColumnLayout {
            Layout.fillWidth: true
            spacing: 8
            visible: actionsCol.showExtraEvents || actionsCol.hasConfiguredExtraEvents

            EventActionRow { eventName: "onDoubleTap"; eventLabel: "Al hacer Doble Clic (onDoubleTap)"; placeholderStr: "ej: set(expanded, 1)" }
            EventActionRow { eventName: "onLongPress"; eventLabel: "Al mantener presionado (onLongPress)"; placeholderStr: "ej: reset()" }
            EventActionRow { eventName: "onPress"; eventLabel: "Al presionar (onPress)"; placeholderStr: "ej: set(active, 1)" }
            EventActionRow { eventName: "onRelease"; eventLabel: "Al soltar (onRelease)"; placeholderStr: "ej: set(active, 0)" }
            EventActionRow { eventName: "onHoverEnter"; eventLabel: "Al entrar cursor (onHoverEnter)"; placeholderStr: "ej: cancel()" }
            EventActionRow { eventName: "onHoverExit"; eventLabel: "Al salir cursor (onHoverExit)"; placeholderStr: "ej: delay(5000, set(expanded, 0))" }
        }
    }
}
