import QtQuick
import QtQuick.Layouts
import QtQuick.Effects
import Quickshell
import CripertoShell 1.0
import "../controls"
import "../.."

ColumnLayout {
    id: root
    required property var stateRef
    property real screenWidth: 1920
    property real screenHeight: 1080
    property bool isCurrentLocked: false
    readonly property bool isWallpaperMask: !!(root.stateRef && root.stateRef.selectedObject && root.stateRef.selectedObject.type === "wallpaper_mask")

    Layout.fillWidth: true
    spacing: 12
    enabled: !root.isCurrentLocked
    opacity: root.isCurrentLocked ? 0.45 : 1.0

    SectionDivider { label: "Identificación" }

    ColumnLayout {
        Layout.fillWidth: true
        spacing: 6

        ColumnLayout {
            Layout.fillWidth: true
            spacing: 2

            Text {
                text: "Alias (ID simbólico)"
                color: Theme.text
                font { family: Theme.fontFamily; pixelSize: 11; bold: true }
            }
            Text {
                text: "Para referencias y acciones (ej: player_bg)"
                color: Theme.muted
                font { family: Theme.fontFamily; pixelSize: 9 }
            }
        }

        Rule9TextInput {
            text: root.stateRef ? (root.stateRef.alias ?? "") : ""
            placeholder: "ej: player_bg, musica..."
            showClearBtn: true
            onTextModified: newText => {
                if (root.stateRef) {
                    root.stateRef.setAlias(newText)
                }
            }
        }
    }

    SectionDivider { label: "Pantalla y Visibilidad" }

    // Selector de Pantalla Destino (targetScreen)
    ColumnLayout {
        Layout.fillWidth: true
        spacing: 6

        Text {
            text: "Pantalla Asignada"
            color: Theme.text
            font { family: Theme.fontFamily; pixelSize: 11; bold: true }
        }

        Flow {
            Layout.fillWidth: true
            spacing: 6

            component ScreenTargetBtn: Rectangle {
                id: stBtn
                required property string screenId
                required property string label
                readonly property bool isCur: (root.stateRef ? (root.stateRef.targetScreen ?? "all") : "all") === screenId
                height: 26
                implicitWidth: stText.implicitWidth + 16
                radius: 6
                color: isCur ? Theme.accent : (stHover.hovered ? Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.12) : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.05))
                border.color: isCur ? Theme.accent : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.12)
                border.width: 1

                HoverHandler { id: stHover }
                Text {
                    id: stText
                    anchors.centerIn: parent
                    text: stBtn.label
                    color: stBtn.isCur ? Theme.surface : Theme.text
                    font { family: Theme.fontFamily; pixelSize: 10; bold: stBtn.isCur }
                }
                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        root.stateRef.targetScreen = stBtn.screenId
                        root.stateRef.setObjectTargetScreen(root.stateRef.selectedObjectId, stBtn.screenId)
                    }
                }
            }

            ScreenTargetBtn { screenId: "all"; label: "Todas" }
            ScreenTargetBtn { screenId: "primary"; label: "Primaria" }
            ScreenTargetBtn { screenId: "secondary"; label: "Secundaria" }
            Repeater {
                model: Quickshell.screens ?? []
                delegate: ScreenTargetBtn {
                    required property var modelData
                    screenId: modelData ? modelData.name : ""
                    label: modelData ? modelData.name : ""
                }
            }
        }
    }

    // Selector de Regla de Foco / Visibilidad (focusMode)
    ColumnLayout {
        Layout.fillWidth: true
        spacing: 6

        Text {
            text: "Regla de Enfoque"
            color: Theme.text
            font { family: Theme.fontFamily; pixelSize: 11; bold: true }
        }

        RowLayout {
            Layout.fillWidth: true
            spacing: 6

            component FocusModeBtn: Rectangle {
                id: fmBtn
                required property string modeId
                required property string label
                readonly property bool isCur: (root.stateRef ? (root.stateRef.focusMode ?? "always") : "always") === modeId
                Layout.fillWidth: true
                height: 26
                radius: 6
                color: isCur ? Theme.accent : (fmHover.hovered ? Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.12) : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.05))
                border.color: isCur ? Theme.accent : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.12)
                border.width: 1

                HoverHandler { id: fmHover }
                Text {
                    anchors.centerIn: parent
                    text: fmBtn.label
                    color: fmBtn.isCur ? Theme.surface : Theme.text
                    font { family: Theme.fontFamily; pixelSize: 10; bold: fmBtn.isCur }
                }
                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        root.stateRef.focusMode = fmBtn.modeId
                        root.stateRef.setObjectFocusMode(root.stateRef.selectedObjectId, fmBtn.modeId)
                    }
                }
            }

            FocusModeBtn { modeId: "always"; label: "Siempre" }
            FocusModeBtn { modeId: "focused_only"; label: "Con Foco" }
            FocusModeBtn { modeId: "ambient_only"; label: "Ambiente" }
        }
    }

    // Toggle de Escalado Responsivo (responsiveScale)
    Rectangle {
        Layout.fillWidth: true
        implicitHeight: respRow.implicitHeight + 14
        radius: 8
        color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.05)
        border.color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.10)
        border.width: 1

        RowLayout {
            id: respRow
            anchors.fill: parent
            anchors.leftMargin: 10
            anchors.rightMargin: 10
            spacing: 8

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 1
                Text {
                    text: "Escalado Proporcional (Auto DPI)"
                    color: Theme.text
                    font { family: Theme.fontFamily; pixelSize: 11; bold: true }
                }
                Text {
                    text: "Adapta dimensiones a la altura del monitor"
                    color: Theme.muted
                    font { family: Theme.fontFamily; pixelSize: 9 }
                }
            }

            Rectangle {
                width: 36; height: 20; radius: 10
                color: (root.stateRef && root.stateRef.responsiveScale) ? Theme.accent : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.20)
                Rectangle {
                    width: 16; height: 16; radius: 8
                    color: (root.stateRef && root.stateRef.responsiveScale) ? Theme.surface : Theme.text
                    anchors.verticalCenter: parent.verticalCenter
                    x: (root.stateRef && root.stateRef.responsiveScale) ? (parent.width - width - 2) : 2
                    Behavior on x { NumberAnimation { duration: 150; easing.type: Easing.OutCubic } }
                }
                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        var nVal = !root.stateRef.responsiveScale
                        root.stateRef.responsiveScale = nVal
                        root.stateRef.setObjectResponsiveScale(root.stateRef.selectedObjectId, nVal)
                    }
                }
            }
        }
    }

    // Acciones Rápidas de Pantalla (Duplicar para otra pantalla)
    RowLayout {
        Layout.fillWidth: true
        spacing: 6

        Repeater {
            model: {
                var scrs = Quickshell.screens ?? []
                var cur = root.stateRef ? (root.stateRef.targetScreen ?? "all") : "all"
                var list = []
                for (var i = 0; i < scrs.length; i++) {
                    if (scrs[i].name !== cur) list.push(scrs[i].name)
                }
                return list
            }

            delegate: Rectangle {
                required property string modelData
                Layout.fillWidth: true
                height: 28
                radius: 6
                color: dupHov.hovered ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.20) : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.05)
                border.color: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.30)
                border.width: 1

                HoverHandler { id: dupHov }
                RowLayout {
                    anchors.centerIn: parent
                    spacing: 4
                    Image {
                        width: 11; height: 11
                        source: Theme.iconsPath + "content-copy.svg"
                        sourceSize: Qt.size(11, 11)
                        layer.enabled: true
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
                    onClicked: root.stateRef.duplicateObjectToScreen(root.stateRef.selectedObjectId, modelData)
                }
            }
        }
    }

    // ── Aviso Informativo para Máscara de Fondo ──
    Rectangle {
        Layout.fillWidth: true
        visible: root.isWallpaperMask
        radius: 8
        color: Qt.hsva(Theme.warning.hsvHue, Theme.warning.hsvSaturation, Theme.warning.hsvValue, 0.12)
        border.color: Qt.hsva(Theme.warning.hsvHue, Theme.warning.hsvSaturation, Theme.warning.hsvValue, 0.25)
        border.width: 1
        implicitHeight: wpNoticeCol.implicitHeight + 20

        ColumnLayout {
            id: wpNoticeCol
            anchors.fill: parent
            anchors.margins: 10
            spacing: 4

            RowLayout {
                spacing: 6
                Image {
                    width: 14; height: 14
                    source: Theme.iconsPath + "wallpaper.svg"
                    sourceSize: Qt.size(14, 14)
                    layer.enabled: true
                    layer.effect: MultiEffect { colorization: 1.0; colorizationColor: Theme.warning }
                }
                Text {
                    text: "Posición Sincronizada con el Fondo"
                    color: Theme.warning
                    font { family: Theme.fontFamily; pixelSize: 11; bold: true }
                }
            }
            Text {
                Layout.fillWidth: true
                wrapMode: Text.WordWrap
                text: "La posición, tamaño y rotación de esta máscara se ajustan automáticamente al fondo de pantalla y no admiten transformación manual."
                color: Theme.muted
                font { family: Theme.fontFamily; pixelSize: 9 }
            }
        }
    }

    // ── Controles de Transformación Manual (ocultos si es wallpaper_mask) ──
    ColumnLayout {
        Layout.fillWidth: true
        spacing: 12
        visible: !root.isWallpaperMask

        SectionDivider { label: "Posición en Pantalla" }

    KitchenSinkSlider {
        label: "Posición X (Horizontal)"
        propertyKey: "posX"
        stateRef: root.stateRef
        value: root.stateRef ? root.stateRef.posX : 0
        from: Math.min(-Math.round(root.screenWidth * 2), Math.floor((root.stateRef ? root.stateRef.posX : 0) - 200))
        to: Math.max(Math.round(root.screenWidth * 3), Math.ceil((root.stateRef ? root.stateRef.posX : 0) + 200))
        stepSize: 1; suffix: " px"
        onValueModified: val => { if (root.stateRef) root.stateRef.posX = val }
    }

    KitchenSinkSlider {
        label: "Posición Y (Vertical)"
        propertyKey: "posY"
        stateRef: root.stateRef
        value: root.stateRef ? root.stateRef.posY : 0
        from: Math.min(-Math.round(root.screenHeight * 2), Math.floor((root.stateRef ? root.stateRef.posY : 0) - 200))
        to: Math.max(Math.round(root.screenHeight * 3), Math.ceil((root.stateRef ? root.stateRef.posY : 0) + 200))
        stepSize: 1; suffix: " px"
        onValueModified: val => { if (root.stateRef) root.stateRef.posY = val }
    }

    SectionDivider { label: "Escala y Rotación" }

    KitchenSinkSlider {
        label: "Escala Uniforme"
        propertyKey: "uniformScale"
        stateRef: root.stateRef
        value: root.stateRef ? root.stateRef.uniformScale : 1.0
        from: 0.05
        to: Math.max(5.0, Math.ceil(((root.stateRef ? root.stateRef.uniformScale : 1.0) + 0.5) / 5.0) * 5.0)
        stepSize: (root.stateRef ? root.stateRef.uniformScale : 1.0) > 5.0 ? 0.25 : ((root.stateRef ? root.stateRef.uniformScale : 1.0) > 2.0 ? 0.1 : 0.05)
        decimals: 2
        suffix: "x"
        onValueModified: val => { if (root.stateRef) root.stateRef.uniformScale = val }
    }

    KitchenSinkSlider {
        label: "Escala X (Ancho)"
        propertyKey: "scaleX"
        stateRef: root.stateRef
        value: root.stateRef ? root.stateRef.scaleX : 1.0
        from: 0.05
        to: Math.max(5.0, Math.ceil(((root.stateRef ? root.stateRef.scaleX : 1.0) + 0.5) / 5.0) * 5.0)
        stepSize: (root.stateRef ? root.stateRef.scaleX : 1.0) > 5.0 ? 0.25 : ((root.stateRef ? root.stateRef.scaleX : 1.0) > 2.0 ? 0.1 : 0.05)
        decimals: 2
        suffix: "x"
        onValueModified: val => { if (root.stateRef) root.stateRef.scaleX = val }
    }

    KitchenSinkSlider {
        label: "Escala Y (Alto)"
        propertyKey: "scaleY"
        stateRef: root.stateRef
        value: root.stateRef ? root.stateRef.scaleY : 1.0
        from: 0.05
        to: Math.max(5.0, Math.ceil(((root.stateRef ? root.stateRef.scaleY : 1.0) + 0.5) / 5.0) * 5.0)
        stepSize: (root.stateRef ? root.stateRef.scaleY : 1.0) > 5.0 ? 0.25 : ((root.stateRef ? root.stateRef.scaleY : 1.0) > 2.0 ? 0.1 : 0.05)
        decimals: 2
        suffix: "x"
        onValueModified: val => { if (root.stateRef) root.stateRef.scaleY = val }
    }

    KitchenSinkSlider {
        label: "Rotación"
        propertyKey: "rotation"
        stateRef: root.stateRef
        value: (root.stateRef && root.stateRef.rotation !== undefined) ? root.stateRef.rotation : 0
        from: -180; to: 180; stepSize: 1; suffix: "°"
        onValueModified: val => { if (root.stateRef) root.stateRef.rotation = val }
    }

    SectionDivider { label: "Punto de Pivote (Anclaje)" }

    ColumnLayout {
        Layout.fillWidth: true
        spacing: 8

        RowLayout {
            Layout.fillWidth: true
            spacing: 6

            Text {
                text: "Anclaje Rápido"
                color: Theme.text
                font { family: Theme.fontFamily; pixelSize: 11; bold: true }
            }
            Item { Layout.fillWidth: true }
            Text {
                text: "X: " + Math.round((root.stateRef ? (root.stateRef.pivotX ?? 0.5) : 0.5) * 100) + "%  Y: " + Math.round((root.stateRef ? (root.stateRef.pivotY ?? 0.5) : 0.5) * 100) + "%"
                color: Theme.muted
                font { family: Theme.fontFamily; pixelSize: 9 }
            }
        }

        RowLayout {
            Layout.alignment: Qt.AlignHCenter
            spacing: 12

            GridLayout {
                columns: 3
                rowSpacing: 4
                columnSpacing: 4

                component PivotGridBtn: Rectangle {
                    id: pgBtn
                    required property real pX
                    required property real pY
                    required property string tooltipText
                    readonly property bool isSelected: {
                        var curX = (root.stateRef && root.stateRef.pivotX !== undefined) ? root.stateRef.pivotX : 0.5
                        var curY = (root.stateRef && root.stateRef.pivotY !== undefined) ? root.stateRef.pivotY : 0.5
                        return Math.abs(curX - pX) < 0.05 && Math.abs(curY - pY) < 0.05
                    }
                    width: 26
                    height: 26
                    radius: 6
                    color: isSelected ? Theme.accent : (pgHov.hovered ? Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.15) : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.06))
                    border.color: isSelected ? Theme.accent : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.12)
                    border.width: 1

                    HoverHandler { id: pgHov }

                    Rectangle {
                        anchors.centerIn: parent
                        width: isSelected ? 8 : 4
                        height: isSelected ? 8 : 4
                        radius: isSelected ? 4 : 2
                        color: isSelected ? Theme.surface : (pgHov.hovered ? Theme.accent : Theme.muted)
                    }

                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            if (!root.stateRef) return
                            if (root.stateRef.keepVisualPosOnPivotEdit) {
                                root.stateRef.setPivotKeepVisualPosition(pgBtn.pX, pgBtn.pY)
                            } else {
                                root.stateRef.pivotX = pgBtn.pX
                                root.stateRef.pivotY = pgBtn.pY
                            }
                        }
                    }
                }

                PivotGridBtn { pX: 0.0; pY: 0.0; tooltipText: "Superior Izquierda" }
                PivotGridBtn { pX: 0.5; pY: 0.0; tooltipText: "Superior Centro" }
                PivotGridBtn { pX: 1.0; pY: 0.0; tooltipText: "Superior Derecha" }

                PivotGridBtn { pX: 0.0; pY: 0.5; tooltipText: "Centro Izquierda" }
                PivotGridBtn { pX: 0.5; pY: 0.5; tooltipText: "Centro Geométrico" }
                PivotGridBtn { pX: 1.0; pY: 0.5; tooltipText: "Centro Derecha" }

                PivotGridBtn { pX: 0.0; pY: 1.0; tooltipText: "Inferior Izquierda" }
                PivotGridBtn { pX: 0.5; pY: 1.0; tooltipText: "Inferior Centro (Manecilla)" }
                PivotGridBtn { pX: 1.0; pY: 1.0; tooltipText: "Inferior Derecha" }
            }

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 4

                Rectangle {
                    Layout.fillWidth: true
                    height: 28
                    radius: 6
                    color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.05)
                    border.color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.10)
                    border.width: 1

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 8
                        anchors.rightMargin: 8
                        spacing: 6

                        Text {
                            Layout.fillWidth: true
                            text: "Fijar posición visual"
                            color: Theme.text
                            font { family: Theme.fontFamily; pixelSize: 10 }
                        }

                        Rectangle {
                            width: 28; height: 16; radius: 8
                            color: (root.stateRef && root.stateRef.keepVisualPosOnPivotEdit) ? Theme.accent : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.20)
                            Rectangle {
                                width: 12; height: 12; radius: 6
                                color: (root.stateRef && root.stateRef.keepVisualPosOnPivotEdit) ? Theme.surface : Theme.text
                                anchors.verticalCenter: parent.verticalCenter
                                x: (root.stateRef && root.stateRef.keepVisualPosOnPivotEdit) ? (parent.width - width - 2) : 2
                                Behavior on x { NumberAnimation { duration: 150; easing.type: Easing.OutCubic } }
                            }
                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    if (root.stateRef) {
                                        root.stateRef.keepVisualPosOnPivotEdit = !root.stateRef.keepVisualPosOnPivotEdit
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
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

    KitchenSinkSlider {
        label: "Opacidad del Elemento"
        propertyKey: "elementOpacity"
        stateRef: root.stateRef
        value: (root.stateRef ? root.stateRef.elementOpacity : 1.0) * 100
        from: 0; to: 100; stepSize: 1; suffix: "%"
        onValueModified: val => { if (root.stateRef) root.stateRef.elementOpacity = val / 100.0 }
    }

    // Botón de Restablecer Transformaciones
    Rectangle {
        Layout.fillWidth: true
        height: 32
        radius: 8
        color: resetTransHover.hovered ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.25) : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.06)
        border.color: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.30)
        border.width: 1

        HoverHandler { id: resetTransHover }
        RowLayout {
            anchors.centerIn: parent
            spacing: 6
            Image {
                width: 14; height: 14
                source: Theme.iconsPath + "refresh.svg"
                sourceSize: Qt.size(14, 14)
                layer.enabled: true
                layer.effect: MultiEffect { colorization: 1.0; colorizationColor: Theme.accent }
            }
            Text {
                text: "Restablecer Transformación"
                color: Theme.accent
                font { family: Theme.fontFamily; pixelSize: 11; bold: true }
            }
        }
        MouseArea {
            anchors.fill: parent
            cursorShape: Qt.PointingHandCursor
            onClicked: root.stateRef.resetActiveObjectTransform()
        }
    }

    SectionDivider { label: "Perspectiva 3D" }

    KitchenSinkSlider {
        label: "Perspectiva Horizontal (X)"
        propertyKey: "perspectiveX"
        stateRef: root.stateRef
        value: root.stateRef ? root.stateRef.perspectiveX : 0
        from: -60; to: 60; stepSize: 1; suffix: "°"
        onValueModified: val => { if (root.stateRef) root.stateRef.perspectiveX = val }
    }

    KitchenSinkSlider {
        label: "Perspectiva Vertical (Y)"
        propertyKey: "perspectiveY"
        stateRef: root.stateRef
        value: root.stateRef ? root.stateRef.perspectiveY : 0
        from: -60; to: 60; stepSize: 1; suffix: "°"
        onValueModified: val => { if (root.stateRef) root.stateRef.perspectiveY = val }
    }

    KitchenSinkSlider {
        label: "Distancia Focal (Profundidad)"
        propertyKey: "perspectiveDistance"
        stateRef: root.stateRef
        value: root.stateRef ? root.stateRef.perspectiveDistance : 1000
        from: 200; to: 2000; stepSize: 25; suffix: " px"
        onValueModified: val => { if (root.stateRef) root.stateRef.perspectiveDistance = val }
    }

    // Botón de Restablecer Perspectiva
    Rectangle {
        Layout.fillWidth: true
        height: 30
        radius: 8
        color: resetPerspHover.hovered ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.22) : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.06)
        border.color: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.28)
        border.width: 1

        HoverHandler { id: resetPerspHover }
        RowLayout {
            anchors.centerIn: parent
            spacing: 6
            Image {
                width: 13; height: 13
                source: Theme.iconsPath + "refresh.svg"
                sourceSize: Qt.size(13, 13)
                layer.enabled: true
                layer.effect: MultiEffect { colorization: 1.0; colorizationColor: Theme.accent }
            }
            Text {
                text: "Restablecer Perspectiva"
                color: Theme.accent
                font { family: Theme.fontFamily; pixelSize: 11; bold: true }
            }
        }
        MouseArea {
            anchors.fill: parent
            cursorShape: Qt.PointingHandCursor
            onClicked: root.stateRef.resetActiveObjectPerspective()
        }
    }

    SectionDivider { label: "Alineaciones Rápidas" }

    GridLayout {
        Layout.fillWidth: true
        columns: 3
        rowSpacing: 6
        columnSpacing: 6

        component AlignBtn: Rectangle {
            id: ab
            property string label: ""
            signal triggered()
            Layout.fillWidth: true
            Layout.preferredWidth: 0
            height: 28
            radius: 6
            color: abHover.hovered ? Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.12) : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.05)
            border.color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.10)
            border.width: 1

            HoverHandler { id: abHover }
            Text {
                anchors.centerIn: parent
                width: parent.width - 4
                horizontalAlignment: Text.AlignHCenter
                elide: Text.ElideRight
                text: ab.label
                color: Theme.text
                font { family: Theme.fontFamily; pixelSize: 9 }
            }
            MouseArea {
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                onClicked: ab.triggered()
            }
        }

        AlignBtn { label: "↖ Arriba Izq"; onTriggered: root.stateRef.alignTopLeft() }
        AlignBtn { label: "↑ Arriba Centro"; onTriggered: root.stateRef.alignTopCenter() }
        AlignBtn { label: "↗ Arriba Der"; onTriggered: root.stateRef.alignTopRight() }
        AlignBtn { label: "← Centro Izq"; onTriggered: root.stateRef.alignCenterLeft() }
        AlignBtn { label: "┼ Centro"; onTriggered: root.stateRef.alignCenter() }
        AlignBtn { label: "→ Centro Der"; onTriggered: root.stateRef.alignCenterRight() }
        AlignBtn { label: "↙ Abajo Izq"; onTriggered: root.stateRef.alignBottomLeft() }
        AlignBtn { label: "↓ Abajo Centro"; onTriggered: root.stateRef.alignBottomCenter() }
        AlignBtn { label: "↘ Abajo Der"; onTriggered: root.stateRef.alignBottomRight() }
    }
    }

    // ── Alineación en Campo de Contraseña (visible si pertenece a Formas de Contraseña) ──
    PasswordGlyphAlignmentSection {
        stateRef: root.stateRef
        visible: root.stateRef && root.stateRef.isSelectedInPasswordGroup
    }
}
