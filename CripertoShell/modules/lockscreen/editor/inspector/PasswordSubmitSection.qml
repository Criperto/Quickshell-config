import QtQuick
import QtQuick.Layouts
import CripertoShell 1.0
import "../controls"
import "../.."

ColumnLayout {
    id: root
    required property var stateRef

    Layout.fillWidth: true
    spacing: 10

    SectionDivider { label: "Interacción del Botón" }

    SquishySwitch {
        label: "Animación Hover y Presionado"
        checked: root.stateRef ? root.stateRef.hoverPressEffects : true
        onToggled: val => {
            if (root.stateRef) {
                root.stateRef.setHoverPressEffects(val)
            }
        }
    }

    Text {
        text: "Habilita o deshabilita las animaciones de escala y brillo al pasar el cursor o presionar el botón durante el bloqueo de pantalla normal."
        color: Theme.muted
        font { family: Theme.fontFamily; pixelSize: 10 }
        wrapMode: Text.WordWrap
        Layout.fillWidth: true
    }
}
