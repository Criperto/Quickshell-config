import QtQuick
import QtQuick.Layouts
import QtQuick.Effects
import CripertoShell 1.0

ColumnLayout {
    id: root
    property string label: I18n.t("lockscreen.editor.app.color_expr", "Color / Expression")
    property string propertyKey: "textColor"
    property var stateRef: null
    property color currentColor: Theme.text
    property string currentHex: "#ffffff"

    readonly property string currentExpression: (stateRef && propertyKey !== "" && typeof stateRef.getPropertyExpression === "function") ? (stateRef.getPropertyExpression(propertyKey) || "") : ""
    readonly property bool hasExpression: currentExpression !== ""
    property string inputError: ""

    Layout.fillWidth: true
    spacing: 4

    function commitInput(txt) {
        var raw = txt.trim()
        if (raw === "") {
            if (hasExpression && stateRef && typeof stateRef.setPropertyExpression === "function") {
                stateRef.setPropertyExpression(propertyKey, "")
            }
            root.inputError = ""
            return true
        }

        var check = LockExpressionEngine.validateExpression(raw, "color")
        if (!check.valid) {
            root.inputError = check.error || I18n.t("lockscreen.expr.invalid_color_or_expr", "Invalid color or expression")
            return false
        }
        root.inputError = ""

        if (check.isExpression || LockExpressionEngine.isExpression(raw)) {
            if (stateRef && typeof stateRef.setPropertyExpression === "function") {
                stateRef.setPropertyExpression(propertyKey, raw)
            }
            return true
        }

        // Es un color Hex o nombre semántico
        if (hasExpression && stateRef && typeof stateRef.setPropertyExpression === "function") {
            stateRef.setPropertyExpression(propertyKey, "")
        }

        var isHex = raw.startsWith("#") || /^[0-9a-fA-F]{3,8}$/.test(raw)
        if (isHex) {
            var fullHex = raw.startsWith("#") ? raw : "#" + raw
            if (!stateRef) return true
            if (propertyKey === "strokeColor") {
                stateRef.isCustomStrokeColor = true
                if (typeof stateRef.setCustomStrokeFromHex === "function") {
                    stateRef.setCustomStrokeFromHex(fullHex)
                } else {
                    stateRef.customStrokeHex = fullHex
                }
            } else if (propertyKey === "shadowColor") {
                stateRef.isCustomShadowColor = true
                if (typeof stateRef.setCustomShadowFromHex === "function") {
                    stateRef.setCustomShadowFromHex(fullHex)
                } else {
                    stateRef.customShadowHex = fullHex
                }
            } else if (propertyKey === "textColor" || propertyKey === "fillColor") {
                stateRef.isCustomColor = true
                if (typeof stateRef.setCustomFromHex === "function") {
                    stateRef.setCustomFromHex(fullHex)
                } else {
                    stateRef.customHex = fullHex
                }
            }
            return true
        }

        // Clave semántica (accent, text, color1...15, surface, background, etc.)
        if (!stateRef) return true
        if (propertyKey === "strokeColor") {
            stateRef.isCustomStrokeColor = false
            stateRef.strokeColorChoice = raw
        } else if (propertyKey === "shadowColor") {
            stateRef.isCustomShadowColor = false
            stateRef.shadowColorChoice = raw
        } else if (propertyKey === "textColor" || propertyKey === "fillColor") {
            stateRef.isCustomColor = false
            stateRef.textColorChoice = raw
        }
        return true
    }

    // Fila Superior: Etiqueta + Swatch + [fx] Badge + Botón Borrar Expresión
    RowLayout {
        Layout.fillWidth: true
        spacing: 6

        Text {
            text: root.label
            color: Theme.muted
            font { family: Theme.fontFamily; pixelSize: 11; bold: true }
            Layout.fillWidth: true
        }

        // Badge [fx] clickable para abrir Studio [fx]
        Rectangle {
            id: fxBadge
            visible: root.propertyKey !== "" && root.stateRef !== null
            implicitWidth: fxBadgeText.implicitWidth + 10
            implicitHeight: 18
            radius: 4
            color: root.hasExpression
                ? (fxBadgeHover.hovered ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.35) : Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.18))
                : (fxBadgeHover.hovered ? Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.14) : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.05))
            border.color: root.hasExpression ? Theme.accent : (fxBadgeHover.hovered ? Theme.accent : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.14))
            border.width: 1

            Text {
                id: fxBadgeText
                anchors.centerIn: parent
                text: "fx"
                color: (root.hasExpression || fxBadgeHover.hovered) ? Theme.accent : Theme.muted
                font { family: Theme.fontFamily; pixelSize: 9; bold: true }
            }

            HoverHandler { id: fxBadgeHover }
            MouseArea {
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                onClicked: {
                    if (root.stateRef && typeof root.stateRef.openFxBuilder === "function") {
                        root.stateRef.openFxBuilder(root.propertyKey, root.label, "color")
                    }
                }
            }
        }

        // Botón para borrar expresión si existe
        Rectangle {
            visible: root.hasExpression
            width: 18; height: 18; radius: 9
            color: clearExprHover.hovered ? Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.15) : "transparent"
            HoverHandler { id: clearExprHover }

            Image {
                anchors.centerIn: parent
                width: 10; height: 10
                source: Theme.iconsPath + "close.svg"
                sourceSize: Qt.size(10, 10)
                layer.enabled: visible
                layer.effect: MultiEffect { colorization: 1.0; colorizationColor: Theme.text }
            }

            MouseArea {
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                onClicked: {
                    if (root.stateRef && typeof root.stateRef.setPropertyExpression === "function") {
                        root.stateRef.setPropertyExpression(root.propertyKey, "")
                    }
                    colorInput.text = ""
                }
            }
        }

        // Swatch de Color Actual
        Rectangle {
            width: 24
            height: 16
            radius: 4
            color: root.currentColor
            border.color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.25)
            border.width: 1
        }
    }

    // Input de Texto para Hex / Expresión (con tooltip flotante fuera del flujo del layout)
    Rectangle {
        id: inputBox
        Layout.fillWidth: true
        height: 28
        radius: 6
        color: Qt.hsva(Theme.surface.hsvHue, Theme.surface.hsvSaturation, Theme.surface.hsvValue - 0.04, 0.85)
        border.color: root.inputError !== ""
            ? Theme.danger
            : (colorInput.activeFocus ? Theme.accent : (root.hasExpression ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.4) : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.15)))
        border.width: (colorInput.activeFocus || root.inputError !== "") ? 1.5 : 1

        // Tooltip flotante sin desplazar el ColumnLayout
        Rectangle {
            id: fxTooltip
            visible: (root.inputError !== "" && colorInput.activeFocus) || (fxBadgeHover.hovered && root.hasExpression)
            z: 200
            anchors.bottom: parent.top
            anchors.bottomMargin: 4
            anchors.right: parent.right
            implicitWidth: Math.min(parent.width, fxTooltipText.implicitWidth + 12)
            implicitHeight: 20
            radius: 4
            color: Qt.hsva(Theme.surface.hsvHue, Theme.surface.hsvSaturation, Theme.surface.hsvValue * 0.9, 0.96)
            border.color: root.inputError !== "" ? Theme.danger : Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.4)
            border.width: 1

            Text {
                id: fxTooltipText
                anchors.centerIn: parent
                width: Math.min(implicitWidth, parent.width - 10)
                elide: Text.ElideRight
                text: root.inputError !== "" ? root.inputError : ("fx: " + root.currentExpression)
                color: root.inputError !== "" ? Theme.danger : Theme.accent
                font { family: Theme.fontFamily; pixelSize: 10; bold: true }
            }
        }

        RowLayout {
            anchors.fill: parent
            anchors.leftMargin: 8
            anchors.rightMargin: 6
            spacing: 4

            TextInput {
                id: colorInput
                Layout.fillWidth: true
                Layout.fillHeight: true
                verticalAlignment: TextInput.AlignVCenter
                color: root.hasExpression ? Theme.accent : Theme.text
                font { family: Theme.fontFamily; pixelSize: 10; bold: root.hasExpression }
                selectByMouse: true
                clip: true
                CustomTextCursor {}

                text: root.hasExpression ? root.currentExpression : ""

                onTextEdited: {
                    if (root.inputError !== "") root.inputError = ""
                }
                onAccepted: {
                    if (root.commitInput(text)) {
                        colorInput.focus = false
                    }
                }
                Keys.onPressed: (event) => {
                    if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
                        if (root.commitInput(text)) {
                            colorInput.focus = false
                        }
                        event.accepted = true
                    } else if (event.key === Qt.Key_Escape) {
                        root.inputError = ""
                        colorInput.text = root.hasExpression ? root.currentExpression : ""
                        colorInput.focus = false
                        event.accepted = true
                    }
                }
                onActiveFocusChanged: {
                    if (!activeFocus && root.inputError !== "") {
                        root.inputError = ""
                        colorInput.text = root.hasExpression ? root.currentExpression : ""
                    }
                }

                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: root.hasExpression ? "" : (root.currentHex ? root.currentHex : "#hex o expr()")
                    color: Theme.muted
                    opacity: 0.55
                    font: colorInput.font
                    visible: colorInput.text === "" && !colorInput.activeFocus
                }
            }
        }
    }
}
