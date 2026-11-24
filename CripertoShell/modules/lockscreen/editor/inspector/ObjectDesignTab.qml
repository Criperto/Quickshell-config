import QtQuick
import QtQuick.Layouts
import QtQuick.Effects
import Quickshell
import CripertoShell 1.0
import "../controls"
import "../.."
import "."

ColumnLayout {
    id: root

    required property var stateRef
    property real screenWidth: 1920
    property real screenHeight: 1080
    property bool isCurrentLocked: false
    property string screenName: ""
    property string wallpaperPath: ""

    readonly property var selObj: root.stateRef ? root.stateRef.selectedObject : null
    readonly property string objType: selObj ? (selObj.type || "") : ""
    readonly property bool isGroup: objType === "group"
    readonly property bool isWallpaperMask: objType === "wallpaper_mask"

    readonly property bool hasTypography: !isGroup && !isWallpaperMask
        && objType !== "shape"
        && objType !== "password_submit"
        && objType !== "user_avatar"
        && objType !== "progress_widget"
        && !WidgetRegistry.isPowerButton(objType)
        && !WidgetRegistry.isMediaArt(objType)
        && !WidgetRegistry.isMediaButton(objType)
        && !WidgetRegistry.isWeatherIcon(objType)

    readonly property bool hasAppearance: !isGroup && !isWallpaperMask
        && objType !== "shape"
        && objType !== "auth_feedback"
        && !WidgetRegistry.isMediaArt(objType)

    readonly property bool hasWidgetSpecificCard: !isGroup && (
        objType === "password_input"
        || objType === "auth_feedback"
        || objType === "shape"
        || WidgetRegistry.isMediaArt(objType)
        || isWallpaperMask
        || objType === "password_submit"
        || WidgetRegistry.isPowerButton(objType)
        || WidgetRegistry.isMediaButton(objType)
        || objType === "progress_widget"
        || objType === "status_pill"
        || objType === "notif_badge"
    )

    Layout.fillWidth: true
    spacing: 8
    enabled: !root.isCurrentLocked
    opacity: root.isCurrentLocked ? 0.45 : 1.0

    // =========================================================================
    // CONTROLES DE GRUPO
    // =========================================================================
    ColumnLayout {
        visible: root.isGroup
        Layout.fillWidth: true
        spacing: 8

        // Banner informativo grupo de formas de contraseña (sin emoji)
        Rectangle {
            visible: !!(root.stateRef && root.stateRef.isPasswordShapesGroup)
            Layout.fillWidth: true
            implicitHeight: pwdGrpBanner.implicitHeight + 16
            radius: 8
            color: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.14)
            border.color: Theme.accent
            border.width: 1

            ColumnLayout {
                id: pwdGrpBanner
                anchors { fill: parent; margins: 8 }
                spacing: 4

                RowLayout {
                    spacing: 6
                    Image {
                        width: 13; height: 13
                        source: Theme.iconsPath + "lock.svg"
                        sourceSize: Qt.size(13, 13)
                        layer.enabled: root.visible && !GamemodeService.gamemodeActive
                        layer.effect: MultiEffect { colorization: 1.0; colorizationColor: Theme.accent }
                    }
                    Text {
                        text: "Paleta de Formas de Contraseña"
                        color: Theme.accent
                        font { family: Theme.fontFamily; pixelSize: 11; bold: true }
                    }
                }
                Text {
                    text: "Las formas y subgrupos dentro se renderizan como glifos al escribir la contraseña."
                    color: Theme.text
                    font { family: Theme.fontFamily; pixelSize: 9 }
                    wrapMode: Text.WordWrap
                    Layout.fillWidth: true
                }
            }
        }

        InspectorCard {
            title: "Auto-Layout de Grupo"
            iconName: "apps.svg"
            badgeText: (root.stateRef && root.stateRef.groupLayoutMode && root.stateRef.groupLayoutMode !== "none") ? root.stateRef.groupLayoutMode.toUpperCase() : ""
            badgeAccent: badgeText !== ""
            expanded: true

            Text {
                text: "Dirección de Flujo"
                color: Theme.muted
                font { family: Theme.fontFamily; pixelSize: 10; bold: true }
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: 5

                Repeater {
                    model: [
                        { id: "none", label: "Libre" },
                        { id: "row", label: "Fila" },
                        { id: "column", label: "Columna" }
                    ]
                    delegate: Rectangle {
                        required property var modelData
                        readonly property bool isCur: (root.stateRef && (root.stateRef.groupLayoutMode || "none") === modelData.id)
                        Layout.fillWidth: true
                        height: 26
                        radius: 6
                        color: isCur ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.24) : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.05)
                        border.color: isCur ? Theme.accent : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.12)
                        border.width: 1
                        Text {
                            anchors.centerIn: parent
                            text: modelData.label
                            color: isCur ? Theme.accent : Theme.text
                            font { family: Theme.fontFamily; pixelSize: 10; bold: isCur }
                        }
                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                if (root.stateRef && root.stateRef.selectedObjectId) {
                                    root.stateRef.applyGroupLayout(root.stateRef.selectedObjectId, modelData.id, root.stateRef.groupLayoutGap, root.stateRef.groupLayoutAlign)
                                }
                            }
                        }
                    }
                }
            }

            KitchenSinkSlider {
                visible: root.stateRef && (root.stateRef.groupLayoutMode || "none") !== "none"
                label: "Separación (Gap)"
                value: (root.stateRef && root.stateRef.groupLayoutGap !== undefined) ? root.stateRef.groupLayoutGap : 16
                from: 0; to: 120; stepSize: 1; suffix: " px"
                onValueModified: val => {
                    if (root.stateRef && root.stateRef.selectedObjectId) {
                        root.stateRef.applyGroupLayout(root.stateRef.selectedObjectId, root.stateRef.groupLayoutMode, val, root.stateRef.groupLayoutAlign)
                    }
                }
            }

            RowLayout {
                visible: root.stateRef && (root.stateRef.groupLayoutMode || "none") !== "none"
                Layout.fillWidth: true
                spacing: 5

                Repeater {
                    model: [
                        { id: "start", label: "Inicio" },
                        { id: "center", label: "Centro" },
                        { id: "end", label: "Fin" }
                    ]
                    delegate: Rectangle {
                        required property var modelData
                        readonly property bool isCur: root.stateRef && (root.stateRef.groupLayoutAlign || "center") === modelData.id
                        Layout.fillWidth: true
                        height: 24
                        radius: 5
                        color: isCur ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.24) : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.05)
                        border.color: isCur ? Theme.accent : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.10)
                        border.width: 1
                        Text {
                            anchors.centerIn: parent
                            text: modelData.label
                            color: isCur ? Theme.accent : Theme.text
                            font { family: Theme.fontFamily; pixelSize: 9; bold: isCur }
                        }
                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                if (root.stateRef && root.stateRef.selectedObjectId) {
                                    root.stateRef.applyGroupLayout(root.stateRef.selectedObjectId, root.stateRef.groupLayoutMode, root.stateRef.groupLayoutGap, modelData.id)
                                }
                            }
                        }
                    }
                }
            }
        }

        InspectorCard {
            title: "Máscara de Profundidad (Grupo)"
            iconName: "crop.svg"
            badgeText: (root.stateRef && root.stateRef.isMaskGroup) ? "ON" : "OFF"
            badgeAccent: !!(root.stateRef && root.stateRef.isMaskGroup)
            expanded: !!(root.stateRef && root.stateRef.isMaskGroup)

            SquishySwitch {
                label: "Actuar como Grupo de Máscara"
                checked: root.stateRef ? root.stateRef.isMaskGroup : false
                onToggled: val => {
                    if (root.stateRef && root.stateRef.selectedObjectId) {
                        root.stateRef.toggleGroupMask(root.stateRef.selectedObjectId)
                    }
                }
            }

            Text {
                text: "El primer elemento del grupo recorta a los demás elementos inferiores."
                color: Theme.muted
                font { family: Theme.fontFamily; pixelSize: 9 }
                wrapMode: Text.WordWrap
                Layout.fillWidth: true
            }

            DepthCutoutModeSection {
                visible: !!(root.stateRef && root.stateRef.isSelectedObjectWallpaperMaskTarget)
                stateRef: root.stateRef
                screenWidth: root.screenWidth
                screenHeight: root.screenHeight
            }
        }

        InspectorCard {
            visible: !!(root.stateRef && root.stateRef.isSelectedInPasswordGroup)
            title: "Alineación como Glifo"
            iconName: "center-focus.svg"
            expanded: true

            PasswordGlyphAlignmentSection {
                stateRef: root.stateRef
            }
        }
    }

    // =========================================================================
    // CONTROLES ESPECIFICOS DE WIDGET
    // =========================================================================
    InspectorCard {
        visible: root.hasWidgetSpecificCard
        title: {
            if (root.objType === "password_input") return "Campo de Contraseña"
            if (root.objType === "auth_feedback") return "Mensajes de Autenticación"
            if (root.objType === "shape") return "Geometría y Estilo de Forma"
            if (WidgetRegistry.isMediaArt(root.objType)) return "Portada Multimedia"
            if (root.isWallpaperMask) return "Recorte de Fondo IA"
            if (root.objType === "password_submit") return "Botón Enviar"
            if (WidgetRegistry.isPowerButton(root.objType)) return "Acción de Energía"
            if (WidgetRegistry.isMediaButton(root.objType)) return "Botón Multimedia"
            if (root.objType === "progress_widget") return "Medidor y Progreso"
            if (root.objType === "status_pill") return "Indicador de Estado"
            if (root.objType === "notif_badge") return "Comportamiento Notificaciones"
            return "Ajustes de Widget"
        }
        iconName: root.objType === "shape" ? "crop.svg" : (root.isWallpaperMask ? "wallpaper.svg" : "settings.svg")
        expanded: true

        PasswordShapesSection {
            visible: root.objType === "password_input"
            stateRef: root.stateRef
        }
        AuthFeedbackSection {
            visible: root.objType === "auth_feedback"
            stateRef: root.stateRef
        }
        ShapeGeometrySection {
            visible: root.objType === "shape"
            stateRef: root.stateRef
        }
        MediaArtSection {
            visible: WidgetRegistry.isMediaArt(root.objType)
            stateRef: root.stateRef
        }
        WallpaperMaskSection {
            visible: root.isWallpaperMask
            stateRef: root.stateRef
            screenName: root.screenName
            wallpaperPath: root.wallpaperPath
        }
        PasswordSubmitSection {
            visible: root.objType === "password_submit"
            stateRef: root.stateRef
        }
        PowerButtonSection {
            visible: WidgetRegistry.isPowerButton(root.objType)
            stateRef: root.stateRef
        }
        MediaButtonSection {
            visible: WidgetRegistry.isMediaButton(root.objType)
            stateRef: root.stateRef
        }
        ProgressWidgetSection {
            visible: root.objType === "progress_widget"
            stateRef: root.stateRef
        }
        StatusPillSection {
            visible: root.objType === "status_pill"
            stateRef: root.stateRef
        }
        SquishySwitch {
            visible: root.objType === "notif_badge"
            label: "Ocultar si no hay notificaciones"
            checked: root.stateRef ? root.stateRef.hideWhenEmpty : false
            onToggled: val => {
                if (root.stateRef) root.stateRef.hideWhenEmpty = val
            }
        }
    }

    // =========================================================================
    // TIPOGRAFIA Y FORMATO
    // =========================================================================
    InspectorCard {
        visible: root.hasTypography
        title: "Tipografía y Formato"
        iconName: "text-fields.svg"
        expanded: true

        TypographySection {
            stateRef: root.stateRef
        }
    }

    // =========================================================================
    // COLOR Y CONTORNO
    // =========================================================================
    InspectorCard {
        visible: root.hasAppearance
        title: "Color y Contorno"
        iconName: "format-highlight.svg"
        expanded: true

        AppearanceSection {
            stateRef: root.stateRef
        }
    }

    // =========================================================================
    // POSICION, ESCALA Y PIVOTE
    // =========================================================================
    InspectorCard {
        visible: !root.isWallpaperMask
        title: "Posición, Escala y Pivote"
        iconName: "center-focus.svg"
        expanded: !root.hasWidgetSpecificCard && !root.hasTypography

        // Tira compacta de alineación rápida SVG
        RowLayout {
            Layout.fillWidth: true
            spacing: 4

            Repeater {
                model: [
                    { mode: "left",     icon: "align-horizontal-left.svg" },
                    { mode: "center_h", icon: "align-horizontal-center.svg" },
                    { mode: "right",    icon: "align-horizontal-right.svg" },
                    { mode: "top",      icon: "align-vertical-top.svg" },
                    { mode: "center_v", icon: "align-vertical-center.svg" },
                    { mode: "bottom",   icon: "align-vertical-bottom.svg" }
                ]
                delegate: Rectangle {
                    required property var modelData
                    Layout.fillWidth: true
                    height: 26
                    radius: 6
                    color: alHov.hovered ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.22) : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.05)
                    border.color: alHov.hovered ? Theme.accent : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.10)
                    border.width: 1
                    HoverHandler { id: alHov }
                    Image {
                        anchors.centerIn: parent
                        width: 13; height: 13
                        source: Theme.iconsPath + modelData.icon
                        sourceSize: Qt.size(13, 13)
                        layer.enabled: root.visible && !GamemodeService.gamemodeActive
                        layer.effect: MultiEffect { colorization: 1.0; colorizationColor: alHov.hovered ? Theme.accent : Theme.text }
                    }
                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: if (root.stateRef) root.stateRef.alignSelectedObjects(modelData.mode)
                    }
                }
            }
        }

        KitchenSinkSlider {
            label: "Posición X"
            propertyKey: "posX"
            stateRef: root.stateRef
            value: root.stateRef ? root.stateRef.posX : 0
            from: Math.min(-Math.round(root.screenWidth * 2), Math.floor((root.stateRef ? root.stateRef.posX : 0) - 200))
            to: Math.max(Math.round(root.screenWidth * 3), Math.ceil((root.stateRef ? root.stateRef.posX : 0) + 200))
            stepSize: 1; suffix: " px"
            onValueModified: val => { if (root.stateRef) root.stateRef.posX = val }
        }

        KitchenSinkSlider {
            label: "Posición Y"
            propertyKey: "posY"
            stateRef: root.stateRef
            value: root.stateRef ? root.stateRef.posY : 0
            from: Math.min(-Math.round(root.screenHeight * 2), Math.floor((root.stateRef ? root.stateRef.posY : 0) - 200))
            to: Math.max(Math.round(root.screenHeight * 3), Math.ceil((root.stateRef ? root.stateRef.posY : 0) + 200))
            stepSize: 1; suffix: " px"
            onValueModified: val => { if (root.stateRef) root.stateRef.posY = val }
        }

        KitchenSinkSlider {
            label: "Escala Uniforme"
            propertyKey: "uniformScale"
            stateRef: root.stateRef
            value: root.stateRef ? root.stateRef.uniformScale : 1.0
            from: 0.05
            to: Math.max(5.0, Math.ceil(((root.stateRef ? root.stateRef.uniformScale : 1.0) + 0.5) / 5.0) * 5.0)
            stepSize: (root.stateRef ? root.stateRef.uniformScale : 1.0) > 5.0 ? 0.25 : ((root.stateRef ? root.stateRef.uniformScale : 1.0) > 2.0 ? 0.1 : 0.05)
            decimals: 2; suffix: "x"
            onValueModified: val => { if (root.stateRef) root.stateRef.uniformScale = val }
        }

        RowLayout {
            Layout.fillWidth: true
            spacing: 8

            KitchenSinkSlider {
                Layout.fillWidth: true
                label: "Escala X"
                propertyKey: "scaleX"
                stateRef: root.stateRef
                value: root.stateRef ? root.stateRef.scaleX : 1.0
                from: 0.05
                to: Math.max(5.0, Math.ceil(((root.stateRef ? root.stateRef.scaleX : 1.0) + 0.5) / 5.0) * 5.0)
                stepSize: 0.05; decimals: 2; suffix: "x"
                onValueModified: val => { if (root.stateRef) root.stateRef.scaleX = val }
            }

            KitchenSinkSlider {
                Layout.fillWidth: true
                label: "Escala Y"
                propertyKey: "scaleY"
                stateRef: root.stateRef
                value: root.stateRef ? root.stateRef.scaleY : 1.0
                from: 0.05
                to: Math.max(5.0, Math.ceil(((root.stateRef ? root.stateRef.scaleY : 1.0) + 0.5) / 5.0) * 5.0)
                stepSize: 0.05; decimals: 2; suffix: "x"
                onValueModified: val => { if (root.stateRef) root.stateRef.scaleY = val }
            }
        }

        KitchenSinkSlider {
            label: "Rotación"
            propertyKey: "rotation"
            stateRef: root.stateRef
            value: (root.stateRef && root.stateRef.rotation !== undefined) ? root.stateRef.rotation : 0
            from: -180; to: 180; stepSize: 1; suffix: "°"
            onValueModified: val => { if (root.stateRef) root.stateRef.rotation = val }
        }

        KitchenSinkSlider {
            label: "Opacidad del Elemento"
            propertyKey: "elementOpacity"
            stateRef: root.stateRef
            value: (root.stateRef ? root.stateRef.elementOpacity : 1.0) * 100
            from: 0; to: 100; stepSize: 1; suffix: "%"
            onValueModified: val => { if (root.stateRef) root.stateRef.elementOpacity = val / 100.0 }
        }

        SectionDivider { label: "Punto de Pivote (Anclaje)" }

        RowLayout {
            Layout.fillWidth: true
            spacing: 12

            GridLayout {
                columns: 3
                rowSpacing: 4
                columnSpacing: 4

                component PivotAnchorBtn: Rectangle {
                    id: paBtn
                    required property real pX
                    required property real pY
                    readonly property bool isSel: {
                        var curX = (root.stateRef && root.stateRef.pivotX !== undefined) ? root.stateRef.pivotX : 0.5
                        var curY = (root.stateRef && root.stateRef.pivotY !== undefined) ? root.stateRef.pivotY : 0.5
                        return Math.abs(curX - pX) < 0.05 && Math.abs(curY - pY) < 0.05
                    }
                    width: 24; height: 24; radius: 5
                    color: isSel ? Theme.accent : (paHov.hovered ? Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.14) : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.05))
                    border.color: isSel ? Theme.accent : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.12)
                    border.width: 1
                    HoverHandler { id: paHov }

                    Rectangle {
                        anchors.centerIn: parent
                        width: paBtn.isSel ? 7 : 4; height: paBtn.isSel ? 7 : 4; radius: 3.5
                        color: paBtn.isSel ? Theme.surface : (paHov.hovered ? Theme.accent : Theme.muted)
                    }
                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            if (!root.stateRef) return
                            if (root.stateRef.keepVisualPosOnPivotEdit) {
                                root.stateRef.setPivotKeepVisualPosition(paBtn.pX, paBtn.pY)
                            } else {
                                root.stateRef.pivotX = paBtn.pX
                                root.stateRef.pivotY = paBtn.pY
                            }
                        }
                    }
                }

                PivotAnchorBtn { pX: 0.0; pY: 0.0 }
                PivotAnchorBtn { pX: 0.5; pY: 0.0 }
                PivotAnchorBtn { pX: 1.0; pY: 0.0 }
                PivotAnchorBtn { pX: 0.0; pY: 0.5 }
                PivotAnchorBtn { pX: 0.5; pY: 0.5 }
                PivotAnchorBtn { pX: 1.0; pY: 0.5 }
                PivotAnchorBtn { pX: 0.0; pY: 1.0 }
                PivotAnchorBtn { pX: 0.5; pY: 1.0 }
                PivotAnchorBtn { pX: 1.0; pY: 1.0 }
            }

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 6

                SquishySwitch {
                    label: "Fijar posición visual"
                    checked: root.stateRef ? root.stateRef.keepVisualPosOnPivotEdit : false
                    onToggled: val => { if (root.stateRef) root.stateRef.keepVisualPosOnPivotEdit = val }
                }

                KitchenSinkSlider {
                    label: "Pivote X"
                    propertyKey: "pivotX"
                    stateRef: root.stateRef
                    value: (root.stateRef && root.stateRef.pivotX !== undefined ? root.stateRef.pivotX : 0.5) * 100
                    from: -50; to: 150; stepSize: 1; suffix: "%"
                    onValueModified: val => {
                        if (!root.stateRef) return
                        var nX = Number((val / 100.0).toFixed(4))
                        if (root.stateRef.keepVisualPosOnPivotEdit) {
                            root.stateRef.setPivotKeepVisualPosition(nX, (root.stateRef.pivotY !== undefined ? root.stateRef.pivotY : 0.5))
                        } else {
                            root.stateRef.pivotX = nX
                        }
                    }
                }

                KitchenSinkSlider {
                    label: "Pivote Y"
                    propertyKey: "pivotY"
                    stateRef: root.stateRef
                    value: (root.stateRef && root.stateRef.pivotY !== undefined ? root.stateRef.pivotY : 0.5) * 100
                    from: -50; to: 150; stepSize: 1; suffix: "%"
                    onValueModified: val => {
                        if (!root.stateRef) return
                        var nY = Number((val / 100.0).toFixed(4))
                        if (root.stateRef.keepVisualPosOnPivotEdit) {
                            root.stateRef.setPivotKeepVisualPosition((root.stateRef.pivotX !== undefined ? root.stateRef.pivotX : 0.5), nY)
                        } else {
                            root.stateRef.pivotY = nY
                        }
                    }
                }
            }
        }

        Rectangle {
            Layout.fillWidth: true
            height: 28
            radius: 7
            color: rstTHov.hovered ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.22) : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.05)
            border.color: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.30)
            border.width: 1
            HoverHandler { id: rstTHov }
            RowLayout {
                anchors.centerIn: parent
                spacing: 6
                Image {
                    width: 12; height: 12
                    source: Theme.iconsPath + "refresh.svg"
                    sourceSize: Qt.size(12, 12)
                    layer.enabled: root.visible && !GamemodeService.gamemodeActive
                    layer.effect: MultiEffect { colorization: 1.0; colorizationColor: Theme.accent }
                }
                Text {
                    text: "Restablecer Transformación"
                    color: Theme.accent
                    font { family: Theme.fontFamily; pixelSize: 10; bold: true }
                }
            }
            MouseArea {
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                onClicked: if (root.stateRef) root.stateRef.resetActiveObjectTransform()
            }
        }
    }

    // =========================================================================
    // IDENTIDAD, PANTALLA Y FOCO
    // =========================================================================
    InspectorCard {
        title: "Pantalla e Identidad"
        iconName: "monitor.svg"
        expanded: false

        Text {
            text: "Alias simbólico (ID para acciones y prop())"
            color: Theme.muted
            font { family: Theme.fontFamily; pixelSize: 9; bold: true }
        }

        Rule9TextInput {
            text: root.stateRef ? (root.stateRef.alias ?? "") : ""
            placeholder: "ej: player_bg, reloj…"
            showClearBtn: true
            onTextModified: newText => {
                if (root.stateRef) root.stateRef.setAlias(newText)
            }
        }

        Text {
            text: "Pantalla Destino"
            color: Theme.muted
            font { family: Theme.fontFamily; pixelSize: 9; bold: true }
        }

        Flow {
            Layout.fillWidth: true
            spacing: 5

            component TargetScreenChip: Rectangle {
                id: tsChip
                required property string screenId
                required property string label
                readonly property bool isCur: (root.stateRef ? (root.stateRef.targetScreen ?? "all") : "all") === screenId
                height: 24
                implicitWidth: tsTxt.implicitWidth + 14
                radius: 6
                color: isCur ? Theme.accent : (tsHov.hovered ? Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.12) : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.05))
                border.color: isCur ? Theme.accent : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.12)
                border.width: 1
                HoverHandler { id: tsHov }
                Text {
                    id: tsTxt
                    anchors.centerIn: parent
                    text: tsChip.label
                    color: tsChip.isCur ? Theme.surface : Theme.text
                    font { family: Theme.fontFamily; pixelSize: 9; bold: tsChip.isCur }
                }
                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        if (!root.stateRef) return
                        root.stateRef.targetScreen = tsChip.screenId
                        root.stateRef.setObjectTargetScreen(root.stateRef.selectedObjectId, tsChip.screenId)
                    }
                }
            }

            TargetScreenChip { screenId: "all"; label: "Todas" }
            TargetScreenChip { screenId: "primary"; label: "Primaria" }
            TargetScreenChip { screenId: "secondary"; label: "Secundaria" }
            Repeater {
                model: Quickshell.screens ?? []
                delegate: TargetScreenChip {
                    required property var modelData
                    screenId: modelData ? modelData.name : ""
                    label: modelData ? modelData.name : ""
                }
            }
        }

        Text {
            text: "Regla de Enfoque"
            color: Theme.muted
            font { family: Theme.fontFamily; pixelSize: 9; bold: true }
        }

        RowLayout {
            Layout.fillWidth: true
            spacing: 5

            Repeater {
                model: [
                    { id: "always", label: "Siempre" },
                    { id: "focused_only", label: "Con Foco" },
                    { id: "ambient_only", label: "Ambiente" }
                ]
                delegate: Rectangle {
                    required property var modelData
                    readonly property bool isCur: (root.stateRef ? (root.stateRef.focusMode ?? "always") : "always") === modelData.id
                    Layout.fillWidth: true
                    height: 24
                    radius: 6
                    color: isCur ? Theme.accent : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.05)
                    border.color: isCur ? Theme.accent : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.12)
                    border.width: 1
                    Text {
                        anchors.centerIn: parent
                        text: modelData.label
                        color: isCur ? Theme.surface : Theme.text
                        font { family: Theme.fontFamily; pixelSize: 9; bold: isCur }
                    }
                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            if (!root.stateRef) return
                            root.stateRef.focusMode = modelData.id
                            root.stateRef.setObjectFocusMode(root.stateRef.selectedObjectId, modelData.id)
                        }
                    }
                }
            }
        }

        SquishySwitch {
            label: "Escalado Proporcional (Auto DPI)"
            checked: root.stateRef ? root.stateRef.responsiveScale : true
            onToggled: val => {
                if (!root.stateRef) return
                root.stateRef.responsiveScale = val
                root.stateRef.setObjectResponsiveScale(root.stateRef.selectedObjectId, val)
            }
        }

        RowLayout {
            Layout.fillWidth: true
            spacing: 6
            Repeater {
                model: {
                    var scrs = Quickshell.screens ?? []
                    var cur = root.stateRef ? (root.stateRef.targetScreen ?? "all") : "all"
                    var list = []
                    for (var i = 0; i < scrs.length; i++) {
                        if (scrs[i] && scrs[i].name !== cur) list.push(scrs[i].name)
                    }
                    return list
                }
                delegate: Rectangle {
                    required property string modelData
                    Layout.fillWidth: true
                    height: 26
                    radius: 6
                    color: dupScrHov.hovered ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.20) : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.05)
                    border.color: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.30)
                    border.width: 1
                    HoverHandler { id: dupScrHov }
                    RowLayout {
                        anchors.centerIn: parent
                        spacing: 4
                        Image {
                            width: 11; height: 11
                            source: Theme.iconsPath + "content-copy.svg"
                            sourceSize: Qt.size(11, 11)
                            layer.enabled: root.visible && !GamemodeService.gamemodeActive
                            layer.effect: MultiEffect { colorization: 1.0; colorizationColor: Theme.accent }
                        }
                        Text {
                            text: "Duplicar a " + modelData
                            color: Theme.accent
                            font { family: Theme.fontFamily; pixelSize: 9; bold: true }
                        }
                    }
                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: if (root.stateRef) root.stateRef.duplicateObjectToScreen(root.stateRef.selectedObjectId, modelData)
                    }
                }
            }
        }
    }
}
