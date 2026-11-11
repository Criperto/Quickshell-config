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

    SectionDivider { label: I18n.t("lockscreen.editor.composition_guides", "Guías de Composición (Encuadre)") }

    SquishySwitch {
        label: I18n.t("lockscreen.editor.show_composition_guides", "Mostrar Guías de Encuadre [G]")
        checked: root.stateRef.guidelinesVisible
        onToggled: val => root.stateRef.guidelinesVisible = val
    }

    ColumnLayout {
        Layout.fillWidth: true
        spacing: 8
        opacity: root.stateRef.guidelinesVisible ? 1.0 : 0.4
        enabled: root.stateRef.guidelinesVisible

        SquishySwitch {
            label: I18n.t("lockscreen.editor.rule_of_thirds", "Regla de los Tercios (3x3)")
            checked: root.stateRef.showThirds
            onToggled: val => root.stateRef.showThirds = val
        }

        SquishySwitch {
            label: I18n.t("lockscreen.editor.center_axis", "Eje Central y Mirilla (+)")
            checked: root.stateRef.showCenter
            onToggled: val => root.stateRef.showCenter = val
        }

        SquishySwitch {
            label: I18n.t("lockscreen.editor.safe_zone", "Zona Segura (Safe Area 5%)")
            checked: root.stateRef.showSafeZone
            onToggled: val => root.stateRef.showSafeZone = val
        }
    }

    SectionDivider { label: I18n.t("lockscreen.editor.mask_guides_section", "Vínculos de Máscara") }

    SquishySwitch {
        label: I18n.t("lockscreen.editor.show_mask_connections", "Mostrar Vínculos de Máscara")
        checked: root.stateRef.showMaskConnections
        onToggled: val => root.stateRef.showMaskConnections = val
    }

    SectionDivider { label: I18n.t("lockscreen.editor.magnetic_snapping", "Snapping Magnético") }

    SquishySwitch {
        label: I18n.t("lockscreen.editor.magnetic_snapping_active", "Snapping Magnético Activo")
        checked: root.stateRef.snapEnabled
        onToggled: val => root.stateRef.snapEnabled = val
    }

    KitchenSinkSlider {
        label: I18n.t("lockscreen.editor.magnetic_threshold", "Umbral de Atracción Magnética")
        value: root.stateRef.snapThreshold
        from: 2; to: 30; stepSize: 1; suffix: " px"
        onValueModified: val => root.stateRef.snapThreshold = val
    }
}
