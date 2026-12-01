import QtQuick
import QtQuick.Layouts
import CripertoShell 1.0
import "../controls"

ColumnLayout {
    id: root
    required property var stateRef

    Layout.fillWidth: true
    spacing: 10

    SectionDivider { label: I18n.t("lockscreen.editor.wsec.btn_interaction", "Button Interaction") }

    SquishySwitch {
        label: I18n.t("lockscreen.editor.wsec.auto_fingerprint", "Auto Fingerprint Icon")
        checked: root.stateRef ? root.stateRef.autoFingerprintIcon : true
        onToggled: val => {
            if (root.stateRef) {
                root.stateRef.setAutoFingerprintIcon(val)
            }
        }
    }

    Text {
        text: I18n.t("lockscreen.editor.wsec.auto_fingerprint_desc", "Automatically swaps the submit icon to the fingerprint icon when biometric unlock is available and the password field is empty.")
        color: Theme.muted
        font { family: Theme.fontFamily; pixelSize: 10 }
        wrapMode: Text.WordWrap
        Layout.fillWidth: true
    }

    SquishySwitch {
        label: I18n.t("lockscreen.editor.wsec.hover_press_anim", "Hover & Press Animation")
        checked: root.stateRef ? root.stateRef.hoverPressEffects : true
        onToggled: val => {
            if (root.stateRef) {
                root.stateRef.setHoverPressEffects(val)
            }
        }
    }

    Text {
        text: I18n.t("lockscreen.editor.wsec.pwd_sub_desc", "Enables or disables scale and brightness animations on hover or press during normal screen lock.")
        color: Theme.muted
        font { family: Theme.fontFamily; pixelSize: 10 }
        wrapMode: Text.WordWrap
        Layout.fillWidth: true
    }
}
