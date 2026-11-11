import QtQuick
import QtQuick.Layouts
import QtQuick.Effects
import CripertoShell 1.0
import "../controls"
import "../.."
import "."

ColumnLayout {
    id: root
    required property var stateRef
    property bool isCurrentLocked: false
    property bool isGlobalParallaxEnabled: true
    property string screenName: ""
    property string wallpaperPath: ""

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

        Rectangle {
            Layout.fillWidth: true
            implicitHeight: bannerCol.implicitHeight + 16
            radius: 8
            color: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.15)
            border.color: Theme.accent
            border.width: 1
            visible: root.stateRef.isPasswordShapesGroup

            ColumnLayout {
                id: bannerCol
                anchors.fill: parent
                anchors.margins: 8
                spacing: 4

                RowLayout {
                    spacing: 6
                    Text { text: "🔒"; font.pixelSize: 13 }
                    Text {
                        text: "Paleta de Formas de Contraseña"
                        color: Theme.accent
                        font { family: Theme.fontFamily; pixelSize: 11; bold: true }
                    }
                }
                Text {
                    text: "Las formas y subgrupos dentro de este grupo se renderizan como glifos al teclear la contraseña. Agrupa formas para crear glifos compuestos únicos."
                    color: Theme.text
                    font { family: Theme.fontFamily; pixelSize: 10 }
                    wrapMode: Text.WordWrap
                    Layout.fillWidth: true
                }
            }
        }

        Text {
            text: "Los grupos actúan como contenedores organizativos. Los elementos dentro del grupo conservan sus propios estilos individuales."
            color: Theme.muted
            font { family: Theme.fontFamily; pixelSize: 11 }
            wrapMode: Text.WordWrap
            Layout.fillWidth: true
        }

        SectionDivider { label: "Estado Local del Grupo (State)" }

        Text {
            text: "Variables de estado compartidas con los elementos dentro del grupo (ej: expanded: 0). Se resuelven automáticamente en expresiones y condiciones."
            color: Theme.muted
            font { family: Theme.fontFamily; pixelSize: 10 }
            wrapMode: Text.WordWrap
            Layout.fillWidth: true
        }

        ColumnLayout {
            Layout.fillWidth: true
            spacing: 6

            Repeater {
                model: {
                    var st = root.stateRef ? root.stateRef.state : null
                    return st ? Object.keys(st) : []
                }

                delegate: Rectangle {
                    id: stateItemRow
                    required property string modelData
                    Layout.fillWidth: true
                    height: 32
                    radius: 6
                    color: Qt.hsva(Theme.surface.hsvHue, Theme.surface.hsvSaturation, Theme.surface.hsvValue - 0.02, 0.60)
                    border.color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.10)
                    border.width: 1

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 8
                        anchors.rightMargin: 6
                        spacing: 6

                        Text {
                            text: stateItemRow.modelData
                            color: Theme.accent
                            font { family: Theme.fontFamily; pixelSize: 11; bold: true }
                            Layout.preferredWidth: 90
                            elide: Text.ElideRight
                        }

                        Text {
                            text: "="
                            color: Theme.muted
                            font { family: Theme.fontFamily; pixelSize: 11 }
                        }

                        Rule9TextInput {
                            Layout.fillWidth: true
                            height: 24
                            text: {
                                var st = root.stateRef ? root.stateRef.state : null
                                return (st && st[stateItemRow.modelData] !== undefined) ? String(st[stateItemRow.modelData]) : "0"
                            }
                            onTextModified: newText => {
                                if (root.stateRef) {
                                    root.stateRef.setGroupState(stateItemRow.modelData, newText)
                                }
                            }
                        }

                        Rectangle {
                            width: 22; height: 22; radius: 4
                            color: delHov.hovered ? Qt.hsva(Theme.danger.hsvHue, Theme.danger.hsvSaturation, Theme.danger.hsvValue, 0.20) : "transparent"
                            HoverHandler { id: delHov }
                            Image {
                                anchors.centerIn: parent
                                width: 12; height: 12
                                source: Theme.iconsPath + "delete.svg"
                                sourceSize: Qt.size(12, 12)
                                layer.enabled: true
                                layer.effect: MultiEffect { colorization: 1.0; colorizationColor: Theme.danger }
                            }
                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    if (root.stateRef) {
                                        root.stateRef.removeGroupStateKey(stateItemRow.modelData)
                                    }
                                }
                            }
                        }
                    }
                }
            }

            // Fila para agregar nueva variable de estado
            Rectangle {
                Layout.fillWidth: true
                height: 36
                radius: 6
                color: Qt.hsva(Theme.surface.hsvHue, Theme.surface.hsvSaturation, Theme.surface.hsvValue - 0.04, 0.40)
                border.color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.08)
                border.width: 1

                RowLayout {
                    anchors.fill: parent
                    anchors.margins: 4
                    spacing: 6

                    Rule9TextInput {
                        id: newStateKeyInput
                        Layout.fillWidth: true
                        placeholder: "clave (ej: expanded)"
                    }

                    Rule9TextInput {
                        id: newStateValInput
                        Layout.preferredWidth: 60
                        placeholder: "0"
                        text: "0"
                    }

                    Rectangle {
                        width: 28; height: 28; radius: 5
                        color: addHov.hovered ? Theme.accent : Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.85)
                        HoverHandler { id: addHov }
                        Image {
                            anchors.centerIn: parent
                            width: 14; height: 14
                            source: Theme.iconsPath + "add.svg"
                            sourceSize: Qt.size(14, 14)
                            layer.enabled: true
                            layer.effect: MultiEffect { colorization: 1.0; colorizationColor: Theme.surface }
                        }
                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                var k = newStateKeyInput.text.trim()
                                if (k !== "" && root.stateRef) {
                                    root.stateRef.setGroupState(k, newStateValInput.text.trim())
                                    newStateKeyInput.text = ""
                                    newStateValInput.text = "0"
                                }
                            }
                        }
                    }
                }
            }
        }

        // ── Auto-Layout Estilo Figma ──
        SectionDivider { label: "Auto-Layout de Grupo (Figma Flow)" }

        ColumnLayout {
            Layout.fillWidth: true
            spacing: 6

            Text {
                text: "Dirección de Flujo"
                color: Theme.muted
                font { family: Theme.fontFamily; pixelSize: 10; bold: true }
            }

            Flow {
                Layout.fillWidth: true
                spacing: 6

                component DirBtn: Rectangle {
                    id: db
                    property string modeId: "none"
                    property string label: ""
                    readonly property bool isCur: (root.stateRef.groupLayoutMode || "none") === modeId

                    height: 26
                    implicitWidth: dbTxt.implicitWidth + 16
                    radius: 6
                    color: isCur ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.25) : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.06)
                    border.color: isCur ? Theme.accent : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.12)
                    border.width: 1

                    Text {
                        id: dbTxt
                        anchors.centerIn: parent
                        text: db.label
                        color: db.isCur ? Theme.accent : Theme.text
                        font { family: Theme.fontFamily; pixelSize: 10; bold: db.isCur }
                    }

                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            if (root.stateRef.selectedObjectId) {
                                root.stateRef.applyGroupLayout(root.stateRef.selectedObjectId, db.modeId, root.stateRef.groupLayoutGap, root.stateRef.groupLayoutAlign)
                            }
                        }
                    }
                }

                DirBtn { modeId: "none"; label: "Libre (Absoluto)" }
                DirBtn { modeId: "row"; label: "Fila (Horizontal)" }
                DirBtn { modeId: "column"; label: "Columna (Vertical)" }
            }

            // Deslizador de Separación (Gap)
            KitchenSinkSlider {
                visible: (root.stateRef.groupLayoutMode || "none") !== "none"
                label: "Separación entre Capas (Gap)"
                value: root.stateRef.groupLayoutGap !== undefined ? root.stateRef.groupLayoutGap : 16
                from: 0; to: 120; stepSize: 1; suffix: " px"
                onValueModified: val => {
                    if (root.stateRef.selectedObjectId) {
                        root.stateRef.applyGroupLayout(root.stateRef.selectedObjectId, root.stateRef.groupLayoutMode, val, root.stateRef.groupLayoutAlign)
                    }
                }
            }

            // Alineación de Eje Secundario
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 4
                visible: (root.stateRef.groupLayoutMode || "none") !== "none"

                Text {
                    text: "Alineación Cruzada"
                    color: Theme.muted
                    font { family: Theme.fontFamily; pixelSize: 10; bold: true }
                }

                Flow {
                    Layout.fillWidth: true
                    spacing: 6

                    component AlignChip: Rectangle {
                        id: ac
                        property string alignId: "center"
                        property string label: ""
                        readonly property bool isCur: (root.stateRef.groupLayoutAlign || "center") === alignId

                        height: 24
                        implicitWidth: acTxt.implicitWidth + 14
                        radius: 5
                        color: isCur ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.25) : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.06)
                        border.color: isCur ? Theme.accent : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.10)
                        border.width: 1

                        Text {
                            id: acTxt
                            anchors.centerIn: parent
                            text: ac.label
                            color: ac.isCur ? Theme.accent : Theme.text
                            font { family: Theme.fontFamily; pixelSize: 9; bold: ac.isCur }
                        }

                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                if (root.stateRef.selectedObjectId) {
                                    root.stateRef.applyGroupLayout(root.stateRef.selectedObjectId, root.stateRef.groupLayoutMode, root.stateRef.groupLayoutGap, ac.alignId)
                                }
                            }
                        }
                    }

                    AlignChip { alignId: "start"; label: "Inicio" }
                    AlignChip { alignId: "center"; label: "Centro" }
                    AlignChip { alignId: "end"; label: "Fin" }
                }
            }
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

        // ── Comportamiento de Recorte de Profundidad (si el grupo es objetivo de una máscara de fondo) ──
        DepthCutoutModeSection {
            visible: root.stateRef && root.stateRef.isSelectedObjectWallpaperMaskTarget
            stateRef: root.stateRef
        }

        // ── Alineación de Subgrupo en Campo de Contraseña (Glifo Compuesto) ──
        PasswordGlyphAlignmentSection {
            stateRef: root.stateRef
            visible: root.stateRef && root.stateRef.isSelectedInPasswordGroup
        }
    }

    // ── CONTROLES DE ESTILO (SÓLO PARA ELEMENTOS INDIVIDUALES) ──
    ColumnLayout {
        Layout.fillWidth: true
        spacing: 12
        visible: root.stateRef.selectedObject && root.stateRef.selectedObject.type !== "group"

        // ── 0. Formas de Contraseña (para password_input) ─────────
        PasswordShapesSection {
            visible: root.stateRef.selectedObject && root.stateRef.selectedObject.type === "password_input"
            stateRef: root.stateRef
        }

        // ── 0b. Feedback de Autenticación (para auth_feedback) ────
        AuthFeedbackSection {
            visible: root.stateRef.selectedObject && root.stateRef.selectedObject.type === "auth_feedback"
            stateRef: root.stateRef
        }

        // ── 1. Controles exclusivos de Formas Geométricas ─────────
        ShapeGeometrySection {
            visible: root.stateRef.selectedObject && root.stateRef.selectedObject.type === "shape"
            stateRef: root.stateRef
        }

        // ── 1b. Controles exclusivos de Portada Multimedia ────────
        MediaArtSection {
            visible: root.stateRef.selectedObject && WidgetRegistry.isMediaArt(root.stateRef.selectedObject.type)
            stateRef: root.stateRef
        }

        // ── 2. Controles exclusivos de Recorte de Fondo (rembg) ───
        WallpaperMaskSection {
            visible: root.stateRef.selectedObject && root.stateRef.selectedObject.type === "wallpaper_mask"
            stateRef: root.stateRef
            screenName: root.screenName
            wallpaperPath: root.wallpaperPath
        }

        // ── 2b. Comportamiento de Recorte de Profundidad (si es objetivo de un wallpaper_mask) ──
        DepthCutoutModeSection {
            visible: root.stateRef && root.stateRef.isSelectedObjectWallpaperMaskTarget
            stateRef: root.stateRef
        }

        // ── 3. Tipografía y Formato (para texto / reloj / fecha / password_input / auth_feedback / multimedia) ──
        TypographySection {
            visible: root.stateRef.selectedObject && root.stateRef.selectedObject.type !== "shape" && root.stateRef.selectedObject.type !== "wallpaper_mask" && root.stateRef.selectedObject.type !== "password_submit" && !WidgetRegistry.isPowerButton(root.stateRef.selectedObject.type) && !WidgetRegistry.isMediaArt(root.stateRef.selectedObject.type) && !WidgetRegistry.isMediaButton(root.stateRef.selectedObject.type) && !WidgetRegistry.isWeatherIcon(root.stateRef.selectedObject.type)
            stateRef: root.stateRef
        }

        // ── 3b. Condición de Visibilidad Universal ──────────────
        ColumnLayout {
            Layout.fillWidth: true
            spacing: 8
            visible: root.stateRef && root.stateRef.selectedObject !== null

            SectionDivider { label: "Condición de Visibilidad" }

            RowLayout {
                Layout.fillWidth: true
                spacing: 6

                Rule9TextInput {
                    Layout.fillWidth: true
                    text: root.stateRef ? (root.stateRef.visibleCondition || "") : ""
                    placeholder: "Condición (ej. hasMedia, isPlaying, battery < 20)"
                    showClearBtn: true
                    onTextModified: newTxt => {
                        if (root.stateRef) {
                            root.stateRef.setVisibleCondition(newTxt.trim())
                        }
                    }
                }
            }

            // Quick Chips / Presets interactivos
            Flow {
                Layout.fillWidth: true
                spacing: 6

                Repeater {
                    model: [
                        { label: "hasMedia", expr: "hasMedia" },
                        { label: "isPlaying", expr: "isPlaying" },
                        { label: "!hasMedia", expr: "!hasMedia" },
                        { label: "hasCover", expr: "hasCover" },
                        { label: "isCharging", expr: "isCharging" },
                        { label: "battery < 20", expr: "battery < 20" },
                        { label: "isCapsLock", expr: "isCapsLock" },
                        { label: "isHovered", expr: "isHovered" }
                    ]

                    delegate: Rectangle {
                        width: chipTxt.implicitWidth + 14
                        height: 24
                        radius: 6
                        readonly property bool isSelected: (root.stateRef && root.stateRef.visibleCondition === modelData.expr)
                        color: isSelected ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.25) : Qt.hsva(Theme.surface.hsvHue, Theme.surface.hsvSaturation, Theme.surface.hsvValue - 0.02, 0.6)
                        border.color: isSelected ? Theme.accent : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.15)
                        border.width: 1

                        Text {
                            id: chipTxt
                            anchors.centerIn: parent
                            text: modelData.label
                            color: isSelected ? Theme.accent : Theme.text
                            font { family: Theme.fontFamily; pixelSize: 10; bold: isSelected }
                        }

                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                if (root.stateRef) {
                                    if (root.stateRef.visibleCondition === modelData.expr) {
                                        root.stateRef.setVisibleCondition("")
                                    } else {
                                        root.stateRef.setVisibleCondition(modelData.expr)
                                    }
                                }
                            }
                        }
                    }
                }
            }

            Text {
                text: "Oculta o muestra este elemento con una transición suave de 150ms. Soporta variables del sistema (hasMedia, isPlaying, hasCover, battery, isCharging, isCapsLock, isWrongPassword, isHovered, isPressed) y comparaciones (<, >, ==, !=, &&, ||, !)."
                color: Theme.muted
                font { family: Theme.fontFamily; pixelSize: 10 }
                wrapMode: Text.WordWrap
                Layout.fillWidth: true
            }
        }

        // ── 4. Color del Elemento (para texto / reloj / fecha / botones) ────
        AppearanceSection {
            visible: root.stateRef.selectedObject && root.stateRef.selectedObject.type !== "shape" && root.stateRef.selectedObject.type !== "wallpaper_mask" && root.stateRef.selectedObject.type !== "auth_feedback" && !WidgetRegistry.isMediaArt(root.stateRef.selectedObject.type)
            stateRef: root.stateRef
        }

        // ── 4b. Interacción del Botón de Envío (exclusivo para password_submit) ──
        PasswordSubmitSection {
            visible: root.stateRef.selectedObject && root.stateRef.selectedObject.type === "password_submit"
            stateRef: root.stateRef
        }

        // ── 4c. Configuración e Interacción de Botones de Energía ───────────────
        PowerButtonSection {
            visible: root.stateRef.selectedObject && WidgetRegistry.isPowerButton(root.stateRef.selectedObject.type)
            stateRef: root.stateRef
        }

        // ── 4d. Configuración e Interacción de Botones Multimedia ─────────────
        MediaButtonSection {
            visible: root.stateRef.selectedObject && WidgetRegistry.isMediaButton(root.stateRef.selectedObject.type)
            stateRef: root.stateRef
        }

        // ── 5. Efectos (Parallax, Desenfoque, Liquid Glass y Sombras) ────────
        EffectsSection {
            visible: root.stateRef.selectedObject !== null && root.stateRef.selectedObject.type !== "wallpaper_mask"
            stateRef: root.stateRef
            isGlobalParallaxEnabled: root.isGlobalParallaxEnabled
        }

        // ── 6. Interacción y Acciones (Hitbox & Actions) ──────────
        InteractionSection {
            visible: root.stateRef.selectedObject !== null && root.stateRef.selectedObject.type !== "wallpaper_mask"
            stateRef: root.stateRef
        }

        // ── 7. Movimiento Cinemático (Motion / Spring) ────────────
        MotionSection {
            visible: root.stateRef.selectedObject !== null && root.stateRef.selectedObject.type !== "wallpaper_mask"
            stateRef: root.stateRef
        }
    }
}
