import QtQuick
import QtQuick.Layouts
import quickshell 1.0
import "../controls"
import "../.."

ColumnLayout {
    id: root
    required property var stateRef
    property bool isCurrentLocked: false
    property bool isGlobalParallaxEnabled: true

    Layout.fillWidth: true
    spacing: 12
    enabled: !root.isCurrentLocked
    opacity: root.isCurrentLocked ? 0.45 : 1.0

    // ── PANEL EXCLUSIVO PARA GRUPOS ───────────────────────
    ColumnLayout {
        Layout.fillWidth: true
        spacing: 12
        visible: root.stateRef.selectedObject && root.stateRef.selectedObject.type === "group"

        SectionDivider { label: "Ajustes de Grupo de Capas" }

        Text {
            text: "Los grupos actúan como contenedores organizativos. Los elementos dentro del grupo conservan sus propios estilos individuales."
            color: Theme.muted
            font { family: Theme.fontFamily; pixelSize: 11 }
            wrapMode: Text.WordWrap
            Layout.fillWidth: true
        }

        SectionDivider { label: "Máscara de Profundidad (Depth Effect)" }

        SquishySwitch {
            label: "Actuar como Grupo de Máscara"
            checked: root.stateRef.isMaskGroup
            onToggled: val => {
                if (root.stateRef.selectedObjectId) {
                    root.stateRef.toggleGroupMask(root.stateRef.selectedObjectId)
                }
            }
        }

        Text {
            text: "Cuando está activo, el primer elemento del grupo recorta a los demás elementos inferiores como una máscara de profundidad."
            color: Theme.muted
            font { family: Theme.fontFamily; pixelSize: 10 }
            wrapMode: Text.WordWrap
            Layout.fillWidth: true
        }
    }

    // ── CONTROLES DE ESTILO (SÓLO PARA ELEMENTOS INDIVIDUALES) ──
    ColumnLayout {
        Layout.fillWidth: true
        spacing: 12
        visible: root.stateRef.selectedObject && root.stateRef.selectedObject.type !== "group"

        // ── 1. Controles exclusivos de Formas Geométricas ─────────
        ShapeGeometrySection {
            visible: root.stateRef.selectedObject && root.stateRef.selectedObject.type === "shape"
            stateRef: root.stateRef
        }

        // ── 2. Tipografía y Formato (para texto / reloj / fecha) ──
        TypographySection {
            visible: root.stateRef.selectedObject && root.stateRef.selectedObject.type !== "shape"
            stateRef: root.stateRef
        }

        // ── 3. Color del Elemento (para texto / reloj / fecha) ────
        AppearanceSection {
            visible: root.stateRef.selectedObject && root.stateRef.selectedObject.type !== "shape"
            stateRef: root.stateRef
        }

        // ── 4. Efectos (Parallax, Frosted Glass y Sombras) ────────
        EffectsSection {
            visible: root.stateRef.selectedObject !== null
            stateRef: root.stateRef
            isGlobalParallaxEnabled: root.isGlobalParallaxEnabled
        }
    }
}
