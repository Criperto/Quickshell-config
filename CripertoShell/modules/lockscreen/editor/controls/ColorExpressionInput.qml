import QtQuick
import QtQuick.Layouts
import CripertoShell 1.0
import "../.."

ColumnLayout {
    id: root
    property string label: "Color / Expresión"
    property string propertyKey: "textColor"
    property var stateRef: null
    property color currentColor: Theme.text
    property string currentHex: "#ffffff"

    readonly property string currentExpression: (stateRef && propertyKey !== "" && typeof stateRef.getPropertyExpression === "function") ? (stateRef.getPropertyExpression(propertyKey) || "") : ""
    readonly property bool hasExpression: currentExpression !== ""

    Layout.fillWidth: true
    spacing: 4

    function commitInput(txt) {
        var raw = txt.trim()
        if (raw === "") {
            if (hasExpression && stateRef && typeof stateRef.setPropertyExpression === "function") {
                stateRef.setPropertyExpression(propertyKey, "")
            }
            return
        }

        if (LockExpressionEngine.isExpression(raw)) {
            if (stateRef && typeof stateRef.setPropertyExpression === "function") {
                stateRef.setPropertyExpression(propertyKey, raw)
            }
            return
        }

        // Es un color Hex o nombre semántico
        if (hasExpression && stateRef && typeof stateRef.setPropertyExpression === "function") {
            stateRef.setPropertyExpression(propertyKey, "")
        }

        var isHex = raw.startsWith("#") || /^[0-9a-fA-F]{3,8}$/.test(raw)
        if (isHex) {
            var fullHex = raw.startsWith("#") ? raw : "#" + raw
            if (!stateRef) return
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
            return
        }

        // Clave semántica (accent, text, color1...15, surface, background, etc.)
        if (!stateRef) return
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

        // Badge [fx] si hay expresión activa
        Rectangle {
            id: fxBadge
            visible: root.hasExpression
            implicitWidth: fxBadgeText.implicitWidth + 8
            implicitHeight: 18
            radius: 3
            color: (fxBadgeHover.hovered) ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.35) : Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.18)
            border.color: Theme.accent
            border.width: 1

            Text {
                id: fxBadgeText
                anchors.centerIn: parent
                text: "fx"
                color: Theme.accent
                font { family: Theme.fontFamily; pixelSize: 9; bold: true }
            }

            HoverHandler { id: fxBadgeHover }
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

    // Tooltip flotante con la fórmula activa si se pasa el mouse por el badge
    Rectangle {
        id: fxTooltip
        visible: fxBadgeHover.hovered && root.hasExpression
        z: 200
        implicitWidth: fxTooltipText.implicitWidth + 12
        implicitHeight: 20
        radius: 4
        color: Qt.hsva(Theme.surface.hsvHue, Theme.surface.hsvSaturation, Theme.surface.hsvValue * 0.9, 0.96)
        border.color: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.4)
        border.width: 1

        Text {
            id: fxTooltipText
            anchors.centerIn: parent
            text: "fx: " + root.currentExpression
            color: Theme.accent
            font { family: Theme.fontFamily; pixelSize: 10; bold: true }
        }
    }

    // Input de Texto para Hex / Expresión
    Rectangle {
        Layout.fillWidth: true
        height: 28
        radius: 6
        color: Qt.hsva(Theme.surface.hsvHue, Theme.surface.hsvSaturation, Theme.surface.hsvValue - 0.04, 0.85)
        border.color: colorInput.activeFocus ? Theme.accent : (root.hasExpression ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.4) : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.15))
        border.width: colorInput.activeFocus ? 1.5 : 1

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

                onAccepted: {
                    root.commitInput(text)
                    colorInput.focus = false
                }
                Keys.onPressed: (event) => {
                    if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter || event.key === Qt.Key_Escape) {
                        root.commitInput(text)
                        colorInput.focus = false
                        event.accepted = true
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
