import QtQuick
import QtQuick.Layouts
import CripertoShell 1.0
import "../controls"

ColumnLayout {
    id: root
    required property var stateRef

    Layout.fillWidth: true
    spacing: 12

    SectionDivider { label: I18n.t("lockscreen.editor.auth_feedback.title", "Authentication Message") }

    // 1. Selector de Previsualización en Canvas
    ColumnLayout {
        Layout.fillWidth: true
        spacing: 6

        Text {
            text: I18n.t("lockscreen.editor.auth_feedback.preview_mode", "Canvas Preview")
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
                        text: I18n.t("lockscreen.editor.auth_feedback.preview_fail", "Wrong Password")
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
                        text: I18n.t("lockscreen.editor.auth_feedback.preview_caps", "Caps Lock")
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
                        text: I18n.t("lockscreen.editor.auth_feedback.preview_action", "Power Action")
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

        RowLayout {
            Layout.fillWidth: true
            spacing: 6

            Rectangle {
                Layout.fillWidth: true
                height: 28
                radius: 6
                readonly property bool isActive: (root.stateRef && root.stateRef.authPreviewState === "pam")
                color: isActive
                    ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.25)
                    : Qt.hsva(Theme.surface.hsvHue, Theme.surface.hsvSaturation, Theme.surface.hsvValue, 0.40)
                border.color: isActive ? Theme.accent : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.12)
                border.width: isActive ? 1.5 : 1

                Text {
                    anchors.centerIn: parent
                    text: I18n.t("lockscreen.editor.auth_feedback.preview_pam", "PAM Message")
                    color: parent.isActive ? Theme.accent : Theme.text
                    font { family: Theme.fontFamily; pixelSize: Theme.fontSizeSmall; bold: parent.isActive }
                }
                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        if (root.stateRef) root.stateRef.authPreviewState = "pam"
                    }
                }
            }

            Rectangle {
                Layout.fillWidth: true
                height: 28
                radius: 6
                readonly property bool isActive: (root.stateRef && root.stateRef.authPreviewState === "fingerprint")
                color: isActive
                    ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.25)
                    : Qt.hsva(Theme.surface.hsvHue, Theme.surface.hsvSaturation, Theme.surface.hsvValue, 0.40)
                border.color: isActive ? Theme.accent : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.12)
                border.width: isActive ? 1.5 : 1

                Text {
                    anchors.centerIn: parent
                    text: I18n.t("lockscreen.editor.auth_feedback.preview_fp", "Fingerprint")
                    color: parent.isActive ? Theme.accent : Theme.text
                    font { family: Theme.fontFamily; pixelSize: Theme.fontSizeSmall; bold: parent.isActive }
                }
                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        if (root.stateRef) root.stateRef.authPreviewState = "fingerprint"
                    }
                }
            }
        }
    }

    // 1b. Modo Composable (Macros y Expresiones Simultáneas)
    ColumnLayout {
        Layout.fillWidth: true
        spacing: 6

        Text {
            text: I18n.t("lockscreen.editor.auth_feedback.composable_label", "Composable Text / Macros (optional)")
            color: Theme.muted
            font { family: Theme.fontFamily; pixelSize: Theme.fontSizeSmall; bold: true }
        }

        Rule9TextInput {
            text: (root.stateRef && root.stateRef.customContent && root.stateRef.customContent !== "Quickshell Lockscreen") ? root.stateRef.customContent : ""
            placeholder: I18n.t("lockscreen.editor.auth_feedback.composable_ph", "Empty = Auto priority | e.g. $CAPSLOCK or {{ join(\" · \", ...) }}")
            showClearBtn: true
            onTextModified: newText => {
                if (root.stateRef) root.stateRef.customContent = newText
            }
        }

        Flow {
            Layout.fillWidth: true
            spacing: 4

            component AuthMacroChip: Rectangle {
                id: amc
                property string chipLabel: ""
                property string chipTemplate: ""
                implicitWidth: amcTxt.implicitWidth + 12
                height: 22
                radius: 5
                color: amcHov.hovered
                    ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.22)
                    : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.06)
                border.color: amcHov.hovered ? Theme.accent : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.12)
                border.width: 1
                HoverHandler { id: amcHov }
                Text {
                    id: amcTxt
                    anchors.centerIn: parent
                    text: amc.chipLabel
                    color: amcHov.hovered ? Theme.accent : Theme.text
                    font { family: Theme.fontFamily; pixelSize: 9; bold: true }
                }
                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        if (root.stateRef) root.stateRef.customContent = amc.chipTemplate
                    }
                }
            }

            AuthMacroChip {
                chipLabel: I18n.t("lockscreen.editor.auth_feedback.preset_auto", "Auto (Single)")
                chipTemplate: ""
            }
            AuthMacroChip {
                chipLabel: I18n.t("lockscreen.editor.auth_feedback.preset_join", "Combine All (join)")
                chipTemplate: "{{ join(\" · \", $WRONG_PASS, $FAILLOCK, $PAM_MSG, $POWER_ACTION, $CAPSLOCK, $FINGERPRINT) }}"
            }
            AuthMacroChip { chipLabel: "$WRONG_PASS"; chipTemplate: "$WRONG_PASS" }
            AuthMacroChip { chipLabel: "$CAPSLOCK"; chipTemplate: "$CAPSLOCK" }
            AuthMacroChip { chipLabel: "$PAM_MSG"; chipTemplate: "$PAM_MSG" }
            AuthMacroChip { chipLabel: "$FAILLOCK"; chipTemplate: "$FAILLOCK" }
            AuthMacroChip { chipLabel: "$POWER_ACTION"; chipTemplate: "$POWER_ACTION" }
            AuthMacroChip { chipLabel: "$FINGERPRINT"; chipTemplate: "$FINGERPRINT" }
            AuthMacroChip { chipLabel: "$KB_LAYOUT"; chipTemplate: "$KB_LAYOUT" }
        }
    }

    // 2. Switch Animación Shake
    SquishySwitch {
        label: I18n.t("lockscreen.editor.auth_feedback.shake_switch", "Shake animation on failure")
        checked: root.stateRef ? root.stateRef.authShakeOnFail : true
        onToggled: val => {
            if (root.stateRef) root.stateRef.authShakeOnFail = val
        }
    }

    // 3. Color Contraseña Incorrecta
    ColorPickerSection {
        label: I18n.t("lockscreen.editor.auth_feedback.fail_color", "Incorrect Password Color")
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
        label: I18n.t("lockscreen.editor.auth_feedback.caps_color", "Caps Lock Color")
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
        label: I18n.t("lockscreen.editor.auth_feedback.action_color", "Action Required Color")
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
            text: I18n.t("lockscreen.editor.auth_feedback.custom_fail_text", "Custom error text")
            color: Theme.muted
            font { family: Theme.fontFamily; pixelSize: Theme.fontSizeSmall }
        }

        Rule9TextInput {
            text: root.stateRef ? root.stateRef.authWrongPasswordText : ""
            placeholder: I18n.t("lockscreen.editor.auth_feedback.placeholder_fail", "Default: Incorrect password")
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
            text: I18n.t("lockscreen.editor.auth_feedback.custom_caps_text", "Custom Caps Lock text")
            color: Theme.muted
            font { family: Theme.fontFamily; pixelSize: Theme.fontSizeSmall }
        }

        Rule9TextInput {
            text: root.stateRef ? root.stateRef.authCapsLockText : ""
            placeholder: I18n.t("lockscreen.editor.auth_feedback.placeholder_caps", "Default: ⇪ Caps Lock active")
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
            text: I18n.t("lockscreen.editor.auth_feedback.custom_action_text", "Custom action text")
            color: Theme.muted
            font { family: Theme.fontFamily; pixelSize: Theme.fontSizeSmall }
        }

        Rule9TextInput {
            text: root.stateRef ? root.stateRef.authActionRequiredText : ""
            placeholder: I18n.t("lockscreen.editor.auth_feedback.placeholder_action", "Default: Unlock to *")
            showClearBtn: true
            onTextModified: newText => {
                if (root.stateRef) root.stateRef.authActionRequiredText = newText
            }
        }
    }
}
