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

    SectionDivider { label: I18n.t("lockscreen.editor.composition_guides", "Composition Guides (Framing)") }

    SquishySwitch {
        label: I18n.t("lockscreen.editor.show_composition_guides", "Show Composition Guides [G]")
        checked: root.stateRef.guidelinesVisible
        onToggled: val => root.stateRef.guidelinesVisible = val
    }

    ColumnLayout {
        Layout.fillWidth: true
        spacing: 8
        opacity: root.stateRef.guidelinesVisible ? 1.0 : 0.4
        enabled: root.stateRef.guidelinesVisible

        SquishySwitch {
            label: I18n.t("lockscreen.editor.rule_of_thirds", "Rule of Thirds (3x3)")
            checked: root.stateRef.showThirds
            onToggled: val => root.stateRef.showThirds = val
        }

        SquishySwitch {
            label: I18n.t("lockscreen.editor.center_axis", "Center Axis and Crosshair (+)")
            checked: root.stateRef.showCenter
            onToggled: val => root.stateRef.showCenter = val
        }

        SquishySwitch {
            label: I18n.t("lockscreen.editor.safe_zone", "Safe Area (5%)")
            checked: root.stateRef.showSafeZone
            onToggled: val => root.stateRef.showSafeZone = val
        }
    }

    SectionDivider { label: I18n.t("lockscreen.editor.mask_guides_section", "Mask Links") }

    SquishySwitch {
        label: I18n.t("lockscreen.editor.show_mask_connections", "Show Mask Connections")
        checked: root.stateRef.showMaskConnections
        onToggled: val => root.stateRef.showMaskConnections = val
    }

    SectionDivider { label: I18n.t("lockscreen.editor.magnetic_snapping", "Magnetic Snapping") }

    SquishySwitch {
        label: I18n.t("lockscreen.editor.magnetic_snapping_active", "Magnetic Snapping Active")
        checked: root.stateRef.snapEnabled
        onToggled: val => root.stateRef.snapEnabled = val
    }

    KitchenSinkSlider {
        label: I18n.t("lockscreen.editor.magnetic_threshold", "Magnetic Snapping Threshold")
        value: root.stateRef.snapThreshold
        from: 2; to: 30; stepSize: 1; suffix: " px"
        onValueModified: val => root.stateRef.snapThreshold = val
    }
}
