import QtQuick
import QtQuick.Layouts
import CripertoShell 1.0
import "../controls"
import "../.."

ColumnLayout {
    id: root
    required property var stateRef

    Layout.fillWidth: true
    spacing: 12

    SectionDivider { label: I18n.t("lockscreen.editor.auth_feedback.title", "Mensaje de Autenticación") }

    // 1. Selector de Previsualización en Canvas
    ColumnLayout {
        Layout.fillWidth: true
        spacing: 6

        Text {
            text: I18n.t("lockscreen.editor.auth_feedback.preview_mode", "Previsualización en Canvas")
            color: Theme.muted
            font { family: Theme.fontFamily; pixelSize: Theme.fontSizeSmall; bold: true }
        }

        RowLayout {
            Layout.fillWidth: true
            spacing: 6

            Rectangle {
                Layout.fillWidth: true
                height: 30
                radius: 6
                readonly property bool isActive: (root.stateRef && root.stateRef.authPreviewState === "fail")
                color: isActive
                    ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.25)
                    : Qt.hsva(Theme.surface.hsvHue, Theme.surface.hsvSaturation, Theme.surface.hsvValue, 0.40)
                border.color: isActive ? Theme.accent : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.12)
                border.width: isActive ? 1.5 : 1

                RowLayout {
                    anchors.centerIn: parent
                    spacing: 6

                    Rectangle {
                        width: 8; height: 8; radius: 4
                        color: root.stateRef ? root.stateRef.authWrongPasswordColor : Theme.danger
                    }

                    Text {
                        text: I18n.t("lockscreen.editor.auth_feedback.preview_fail", "Error Contraseña")
                        color: parent.parent.isActive ? Theme.accent : Theme.text
                        font { family: Theme.fontFamily; pixelSize: Theme.fontSizeSmall; bold: parent.parent.isActive }
                    }
                }

                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        if (root.stateRef) root.stateRef.authPreviewState = "fail"
                    }
                }
            }

            Rectangle {
                Layout.fillWidth: true
                height: 30
                radius: 6
                readonly property bool isActive: (root.stateRef && root.stateRef.authPreviewState === "caps")
                color: isActive
                    ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.25)
                    : Qt.hsva(Theme.surface.hsvHue, Theme.surface.hsvSaturation, Theme.surface.hsvValue, 0.40)
                border.color: isActive ? Theme.accent : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.12)
                border.width: isActive ? 1.5 : 1

                RowLayout {
                    anchors.centerIn: parent
                    spacing: 6

                    Rectangle {
                        width: 8; height: 8; radius: 4
                        color: root.stateRef ? root.stateRef.authCapsLockColor : Theme.warning
                    }

                    Text {
                        text: I18n.t("lockscreen.editor.auth_feedback.preview_caps", "Bloq Mayús")
                        color: parent.parent.isActive ? Theme.accent : Theme.text
                        font { family: Theme.fontFamily; pixelSize: Theme.fontSizeSmall; bold: parent.parent.isActive }
                    }
                }

                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        if (root.stateRef) root.stateRef.authPreviewState = "caps"
                    }
                }
            }

            Rectangle {
                Layout.fillWidth: true
                height: 30
                radius: 6
                readonly property bool isActive: (root.stateRef && root.stateRef.authPreviewState === "action")
                color: isActive
                    ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.25)
                    : Qt.hsva(Theme.surface.hsvHue, Theme.surface.hsvSaturation, Theme.surface.hsvValue, 0.40)
                border.color: isActive ? Theme.accent : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.12)
                border.width: isActive ? 1.5 : 1

                RowLayout {
                    anchors.centerIn: parent
                    spacing: 6

                    Rectangle {
                        width: 8; height: 8; radius: 4
                        color: root.stateRef ? root.stateRef.authActionRequiredColor : Theme.warning
                    }

                    Text {
                        text: I18n.t("lockscreen.editor.auth_feedback.preview_action", "Acción de Energía")
                        color: parent.parent.isActive ? Theme.accent : Theme.text
                        font { family: Theme.fontFamily; pixelSize: Theme.fontSizeSmall; bold: parent.parent.isActive }
                    }
                }

                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        if (root.stateRef) root.stateRef.authPreviewState = "action"
                    }
                }
            }
        }
    }

    // 2. Switch Animación Shake
    SquishySwitch {
        label: I18n.t("lockscreen.editor.auth_feedback.shake_switch", "Animación de sacudida al fallar")
        checked: root.stateRef ? root.stateRef.authShakeOnFail : true
        onToggled: val => {
            if (root.stateRef) root.stateRef.authShakeOnFail = val
        }
    }

    // 3. Color Contraseña Incorrecta
    ColorPickerSection {
        label: I18n.t("lockscreen.editor.auth_feedback.fail_color", "Color Contraseña Incorrecta")
        currentColor: root.stateRef ? root.stateRef.authWrongPasswordColor : Theme.danger
        placeholder: "#ff5555"
        palette: [
            Theme.danger, "#ff5555", "#e06c75", "#f38ba8", "#ea6962", "#ff3333", Theme.accent, Theme.text
        ]
        onColorSelected: val => {
            if (root.stateRef) root.stateRef.authWrongPasswordColor = val
        }
    }

    // 4. Color Bloq Mayús
    ColorPickerSection {
        label: I18n.t("lockscreen.editor.auth_feedback.caps_color", "Color Bloq Mayús")
        currentColor: root.stateRef ? root.stateRef.authCapsLockColor : Theme.warning
        placeholder: "#f5a97f"
        palette: [
            Theme.warning, "#fab387", "#f5a97f", "#e5c07b", "#fabd2f", "#eed49f", Theme.text, Theme.accent
        ]
        onColorSelected: val => {
            if (root.stateRef) root.stateRef.authCapsLockColor = val
        }
    }

    // 4b. Color Acción Requerida
    ColorPickerSection {
        label: I18n.t("lockscreen.editor.auth_feedback.action_color", "Color Acción Requerida")
        currentColor: root.stateRef ? root.stateRef.authActionRequiredColor : Theme.warning
        placeholder: "#fab387"
        palette: [
            Theme.warning, "#fab387", "#f9e2af", "#eed49f", "#e5c07b", Theme.accent, Theme.text, "#89b4fa"
        ]
        onColorSelected: val => {
            if (root.stateRef) root.stateRef.authActionRequiredColor = val
        }
    }

    // 5. Textos Personalizados (Opcional)
    ColumnLayout {
        Layout.fillWidth: true
        spacing: 6

        Text {
            text: I18n.t("lockscreen.editor.auth_feedback.custom_fail_text", "Texto personalizado de error")
            color: Theme.muted
            font { family: Theme.fontFamily; pixelSize: Theme.fontSizeSmall }
        }

        Rule9TextInput {
            text: root.stateRef ? root.stateRef.authWrongPasswordText : ""
            placeholder: I18n.t("lockscreen.editor.auth_feedback.placeholder_fail", "Por defecto: Contraseña incorrecta")
            showClearBtn: true
            onTextModified: newText => {
                if (root.stateRef) root.stateRef.authWrongPasswordText = newText
            }
        }
    }

    ColumnLayout {
        Layout.fillWidth: true
        spacing: 6

        Text {
            text: I18n.t("lockscreen.editor.auth_feedback.custom_caps_text", "Texto personalizado de Bloq Mayús")
            color: Theme.muted
            font { family: Theme.fontFamily; pixelSize: Theme.fontSizeSmall }
        }

        Rule9TextInput {
            text: root.stateRef ? root.stateRef.authCapsLockText : ""
            placeholder: I18n.t("lockscreen.editor.auth_feedback.placeholder_caps", "Por defecto: ⇪ Bloq Mayús activado")
            showClearBtn: true
            onTextModified: newText => {
                if (root.stateRef) root.stateRef.authCapsLockText = newText
            }
        }
    }

    ColumnLayout {
        Layout.fillWidth: true
        spacing: 6

        Text {
            text: I18n.t("lockscreen.editor.auth_feedback.custom_action_text", "Texto personalizado de acción")
            color: Theme.muted
            font { family: Theme.fontFamily; pixelSize: Theme.fontSizeSmall }
        }

        Rule9TextInput {
            text: root.stateRef ? root.stateRef.authActionRequiredText : ""
            placeholder: I18n.t("lockscreen.editor.auth_feedback.placeholder_action", "Por defecto: Ingrese su contraseña para continuar")
            showClearBtn: true
            onTextModified: newText => {
                if (root.stateRef) root.stateRef.authActionRequiredText = newText
            }
        }
    }
}
