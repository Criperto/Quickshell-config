import QtQuick
import QtQuick.Layouts
import quickshell 1.0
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

        // ── 5. Efectos (Parallax, Frosted Glass y Sombras) ────────
        EffectsSection {
            visible: root.stateRef.selectedObject !== null && root.stateRef.selectedObject.type !== "wallpaper_mask"
            stateRef: root.stateRef
            isGlobalParallaxEnabled: root.isGlobalParallaxEnabled
        }
    }
}
