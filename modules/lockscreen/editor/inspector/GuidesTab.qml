import QtQuick
import QtQuick.Layouts
import "../controls"
import "../.."

ColumnLayout {
    id: root
    required property var stateRef

    Layout.fillWidth: true
    spacing: 12

    SectionDivider { label: "Guías de Composición (Encuadre)" }

    SquishySwitch {
        label: "Mostrar Guías de Encuadre [G]"
        checked: root.stateRef.guidelinesVisible
        onToggled: val => root.stateRef.guidelinesVisible = val
    }

    ColumnLayout {
        Layout.fillWidth: true
        spacing: 8
        opacity: root.stateRef.guidelinesVisible ? 1.0 : 0.4
        enabled: root.stateRef.guidelinesVisible

        SquishySwitch {
            label: "Regla de los Tercios (3x3)"
            checked: root.stateRef.showThirds
            onToggled: val => root.stateRef.showThirds = val
        }

        SquishySwitch {
            label: "Eje Central y Mirilla (+)"
            checked: root.stateRef.showCenter
            onToggled: val => root.stateRef.showCenter = val
        }

        SquishySwitch {
            label: "Zona Segura (Safe Area 5%)"
            checked: root.stateRef.showSafeZone
            onToggled: val => root.stateRef.showSafeZone = val
        }
    }

    SectionDivider { label: "Snapping Magnético" }

    SquishySwitch {
        label: "Snapping Magnético Activo"
        checked: root.stateRef.snapEnabled
        onToggled: val => root.stateRef.snapEnabled = val
    }

    KitchenSinkSlider {
        label: "Umbral de Atracción Magnética"
        value: root.stateRef.snapThreshold
        from: 2; to: 30; stepSize: 1; suffix: " px"
        onValueModified: val => root.stateRef.snapThreshold = val
    }
}
