import QtQuick
import QtQuick.Layouts
import QtQuick.Controls
import QtQuick.Effects
import Quickshell
import quickshell 1.0

Item {
    id: root

    required property var stateRef
    property Item underLayer: null
    property var wallpaperItem: null
    property string wallpaperPath: ""
    property real screenWidth: 1920
    property real screenHeight: 1080
    property bool isGlobalParallaxEnabled: true

    // Fuentes del sistema filtradas
    property string fontSearchText: ""
    property bool fontDropdownOpen: false
    property var systemFonts: Qt.fontFamilies().sort()
    property var filteredSystemFonts: {
        if (!fontSearchText || fontSearchText.trim() === "") {
            return systemFonts.slice(0, 100)
        }
        var q = fontSearchText.toLowerCase().trim()
        var res = []
        for (var i = 0; i < systemFonts.length; i++) {
            if (systemFonts[i].toLowerCase().indexOf(q) !== -1) {
                res.push(systemFonts[i])
                if (res.length >= 100) break
            }
        }
        return res
    }

    width: 380
    height: Math.min(840, root.screenHeight - 80)

    visible: root.stateRef.panelVisible && root.stateRef.hudVisible

    // ─────────────────────────────────────────────────────────────────────────
    // COMPONENTES DE DISEÑO BASADOS EN CONFIGAPP & KITCHEN-SINK-V2
    // ─────────────────────────────────────────────────────────────────────────

    // Menú contextual compartido (Services/ContextMenu.qml)
    ContextMenu {
        id: sharedContextMenu
    }

    // Divisor de Sección Estilo Kitchen-Sink / ConfigApp
    component SectionDivider: RowLayout {
        required property string label
        Layout.fillWidth: true
        Layout.topMargin: 8
        Layout.bottomMargin: 4
        spacing: 8
        Rectangle {
            Layout.fillWidth: true; height: 1
            color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.08)
        }
        Text {
            text: label
            color: Theme.muted
            font { pixelSize: 9; family: Theme.fontFamily; capitalization: Font.AllUppercase; letterSpacing: 1.8; bold: true }
        }
        Rectangle {
            Layout.fillWidth: true; height: 1
            color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.08)
        }
    }

    // Slider con soporte de Gradiente Dinámico y Thumb de color reactivo
    component KitchenSinkSlider: ColumnLayout {
        id: slRoot
        property string label: ""
        property real value: 0
        property real from: 0
        property real to: 100
        property real stepSize: 1
        property int decimals: 0
        property string suffix: ""
        property var customTrackGradient: null
        property color thumbCustomColor: Theme.color2
        signal valueModified(real val)

        readonly property int effDecimals: (decimals > 0 ? decimals : (stepSize < 1 ? 2 : 0))
        readonly property real normVal: (to > from) ? Math.max(0, Math.min(1, (value - from) / (to - from))) : 0

        Layout.fillWidth: true
        spacing: 4

        RowLayout {
            Layout.fillWidth: true
            Text {
                text: slRoot.label
                color: Theme.muted
                font { family: Theme.fontFamily; pixelSize: 11; bold: true }
                Layout.fillWidth: true
            }
            Text {
                text: (slRoot.effDecimals > 0 ? slRoot.value.toFixed(slRoot.effDecimals) : Math.round(slRoot.value)) + slRoot.suffix
                color: Theme.accent
                font { family: Theme.fontFamily; pixelSize: 11; bold: true }
            }
        }

        Item {
            id: sliderTrack
            Layout.fillWidth: true
            Layout.preferredHeight: 8
            Layout.topMargin: 6
            Layout.bottomMargin: 6

            Rectangle {
                anchors.fill: parent
                radius: 4
                color: Qt.hsva(Theme.muted.hsvHue, Theme.muted.hsvSaturation, Theme.muted.hsvValue, 0.16)
                gradient: slRoot.customTrackGradient
            }

            Rectangle {
                visible: slRoot.customTrackGradient === null
                width: Math.max(height, slRoot.normVal * sliderTrack.width)
                height: parent.height
                radius: 4
                color: Theme.accent
            }

            // Thumb con scale elástico en hover/arrastre, libre de lag en X
            Rectangle {
                id: thumb
                z: 1
                width: 10; height: 18; radius: 5
                anchors.verticalCenter: parent.verticalCenter
                x: Math.round(slRoot.normVal * Math.max(0, sliderTrack.width - 10))
                color: slRoot.thumbCustomColor
                scale: thumbDrag.active ? 1.3 : (hThumb.hovered ? 1.15 : 1.0)
                Behavior on scale {
                    enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                    NumberAnimation { duration: 120; easing.type: Easing.OutBack }
                }

                HoverHandler { id: hThumb }
                DragHandler {
                    id: thumbDrag
                    target: null
                    xAxis.enabled: true
                    yAxis.enabled: false
                    onCentroidChanged: {
                        if (active && sliderTrack.width > 10) {
                            var nx = Math.max(0, Math.min(sliderTrack.width - 10, centroid.position.x + thumb.x))
                            var frac = nx / (sliderTrack.width - 10)
                            var raw = slRoot.from + frac * (slRoot.to - slRoot.from)
                            if (slRoot.stepSize > 0) {
                                raw = Math.round(raw / slRoot.stepSize) * slRoot.stepSize
                            }
                            slRoot.valueModified(raw)
                        }
                    }
                }
            }

            MouseArea {
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                onClicked: mouse => {
                    if (sliderTrack.width > 10) {
                        var frac = Math.max(0, Math.min(1, (mouse.x - 5) / (sliderTrack.width - 10)))
                        var raw = slRoot.from + frac * (slRoot.to - slRoot.from)
                        if (slRoot.stepSize > 0) {
                            raw = Math.round(raw / slRoot.stepSize) * slRoot.stepSize
                        }
                        slRoot.valueModified(raw)
                    }
                }
            }
        }
    }

    // Switch Líquido / Squishy Switch
    component SquishySwitch: Rectangle {
        id: swRoot
        property string label: ""
        property bool checked: false
        signal toggled(bool val)

        Layout.fillWidth: true
        height: 34
        radius: 8
        color: swHover.hovered
            ? Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.08)
            : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.04)
        border.color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.10)
        border.width: 1

        HoverHandler { id: swHover }

        RowLayout {
            anchors.fill: parent
            anchors.leftMargin: 10
            anchors.rightMargin: 10

            Text {
                text: swRoot.label
                color: Theme.text
                font { family: Theme.fontFamily; pixelSize: 11; bold: true }
                Layout.fillWidth: true
            }

            Rectangle {
                width: 42; height: 22; radius: 11
                color: swRoot.checked
                    ? Qt.hsva(Theme.success.hsvHue, Theme.success.hsvSaturation, Theme.success.hsvValue, 0.70)
                    : Qt.hsva(Theme.muted.hsvHue, Theme.muted.hsvSaturation, Theme.muted.hsvValue, 0.35)
                Behavior on color {
                    enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                    ColorAnimation { duration: 220 }
                }

                Rectangle {
                    id: swThumb
                    width: swMa.pressed ? 20 : 16
                    height: 16; radius: 8
                    color: Theme.text
                    anchors.verticalCenter: parent.verticalCenter
                    x: swRoot.checked ? parent.width - width - 3 : 3

                    Behavior on x {
                        enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                        NumberAnimation { duration: 250; easing.type: Easing.OutBack }
                    }
                    Behavior on width {
                        enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                        NumberAnimation { duration: 150; easing.type: Easing.OutCubic }
                    }
                }

                MouseArea {
                    id: swMa
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: swRoot.toggled(!swRoot.checked)
                }
            }
        }
    }

    // Campo de Texto Idéntico a ConfigApp.qml (con ContextMenu, cursor y clear)
    component Rule9TextInput: Rectangle {
        id: r9Root
        property string text: ""
        property string placeholder: ""
        property bool showClearBtn: false
        signal textModified(string newText)

        Layout.fillWidth: true
        height: 32
        radius: 8
        color: Qt.hsva(Theme.surface.hsvHue, Theme.surface.hsvSaturation, Theme.surface.hsvValue - 0.04, 0.85)
        border.color: tInput.activeFocus ? Theme.accent : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.15)
        border.width: tInput.activeFocus ? 1.5 : 1

        RowLayout {
            anchors.fill: parent
            anchors.leftMargin: 10
            anchors.rightMargin: 6
            spacing: 6

            TextInput {
                id: tInput
                Layout.fillWidth: true
                Layout.fillHeight: true
                verticalAlignment: TextInput.AlignVCenter
                text: r9Root.text
                color: Theme.text
                selectionColor: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.35)
                selectedTextColor: Theme.text
                font { family: Theme.fontFamily; pixelSize: Theme.fontSizeBody }
                selectByMouse: true
                clip: true
                onTextEdited: r9Root.textModified(text)

                cursorDelegate: Component {
                    Rectangle {
                        width: 2.5
                        radius: 1.25
                        color: Theme.accent
                    }
                }

                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: r9Root.placeholder
                    color: Theme.muted
                    opacity: 0.65
                    font: tInput.font
                    visible: tInput.text === "" && !tInput.activeFocus
                }

                MouseArea {
                    anchors.fill: parent
                    acceptedButtons: Qt.RightButton
                    onClicked: mouse => {
                        if (mouse.button === Qt.RightButton) {
                            tInput.forceActiveFocus()
                            sharedContextMenu.open(tInput)
                        }
                    }
                }
            }

            Rectangle {
                visible: r9Root.showClearBtn && tInput.text !== ""
                width: 18; height: 18; radius: 9
                color: clearHover.hovered ? Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.15) : "transparent"
                HoverHandler { id: clearHover }
                Image {
                    anchors.centerIn: parent
                    width: 10; height: 10
                    source: Theme.iconsPath + "close.svg"
                    sourceSize: Qt.size(10, 10)
                    layer.enabled: true
                    layer.effect: MultiEffect { colorization: 1.0; colorizationColor: Theme.muted }
                }
                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        tInput.text = ""
                        r9Root.textModified("")
                    }
                }
            }
        }
    }

    // ─────────────────────────────────────────────────────────────────────────
    // 1. BACKDROP BLUR REAL (Patrón AnimeContent con ShaderEffectSource)
    // ─────────────────────────────────────────────────────────────────────────
    Rectangle {
        id: panelMask
        anchors.fill: parent
        radius: 18
        visible: false
        layer.enabled: true
        layer.smooth: true
    }

    Item {
        anchors.fill: parent
        visible: root.underLayer !== null && Theme.animationsEnabled && HyprlandConfig.blurEnabled
        layer.enabled: Theme.animationsEnabled && HyprlandConfig.blurEnabled
        layer.effect: MultiEffect {
            maskEnabled: true
            maskSource: panelMask
        }

        Item {
            anchors.fill: parent
            clip: true

            ShaderEffectSource {
                x: -64
                y: -64
                width: parent.width + 128
                height: parent.height + 128
                sourceItem: root.underLayer
                sourceRect: root.underLayer ? Qt.rect(
                    Math.round(parent.mapToItem(root.underLayer, 0, 0).x - 64),
                    Math.round(parent.mapToItem(root.underLayer, 0, 0).y - 64),
                    Math.round(parent.width + 128),
                    Math.round(parent.height + 128)
                ) : Qt.rect(0, 0, 0, 0)
                live: Theme.animationsEnabled && HyprlandConfig.blurEnabled
                visible: Theme.animationsEnabled && HyprlandConfig.blurEnabled
                hideSource: false
                layer.enabled: Theme.animationsEnabled && HyprlandConfig.blurEnabled
                layer.smooth: true
                layer.effect: MultiEffect {
                    blurEnabled: HyprlandConfig.blurEnabled && Theme.animationsEnabled
                    blur: 1.0
                    blurMax: HyprlandConfig.quickshellBlurMax
                    saturation: 0.2
                }
            }
        }
    }

    // ─────────────────────────────────────────────────────────────────────────
    // 2. CONTENEDOR PRINCIPAL DEL PANEL INSPECTOR
    // ─────────────────────────────────────────────────────────────────────────
    Rectangle {
        id: panelCard
        anchors.fill: parent
        radius: 18
        color: (GamemodeService.gamemodeActive || !HyprlandConfig.blurEnabled)
            ? Qt.hsva(Theme.surface.hsvHue,
                      Math.min(1, Theme.surface.hsvSaturation),
                      Math.min(1, Theme.surface.hsvValue + 0.05), 1.0)
            : Qt.hsva(Theme.surface.hsvHue,
                      Math.min(1, Theme.surface.hsvSaturation),
                      Math.min(1, Theme.surface.hsvValue + 0.05),
                      Theme.panelOpacity)
        border.color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.12)
        border.width: 1

        layer.enabled: true
        layer.effect: MultiEffect {
            shadowEnabled: true
            shadowColor: "#80000000"
            shadowBlur: 0.7
            shadowVerticalOffset: 8
        }

        ColumnLayout {
            anchors.fill: parent
            anchors.margins: 14
            spacing: 12

            // ── Header del Inspector ─────────────────────────────────────────
            RowLayout {
                Layout.fillWidth: true
                spacing: 8

                Rectangle {
                    width: 8; height: 8; radius: 4
                    color: Theme.accent
                }

                Text {
                    text: "Editor de Lockscreen"
                    color: Theme.text
                    font { family: Theme.fontFamily; pixelSize: 13; bold: true }
                    Layout.fillWidth: true
                }

                Text {
                    text: root.stateRef.selectedObject ? (root.stateRef.selectedObject.name || "Elemento") : "Sin Selección"
                    color: Theme.accent
                    font { family: Theme.fontFamily; pixelSize: 11; bold: true }
                }

                Rectangle {
                    width: 22; height: 22; radius: 6
                    color: closeHover.hovered ? Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.15) : "transparent"
                    Image {
                        anchors.centerIn: parent
                        width: 12; height: 12
                        source: Theme.iconsPath + "close.svg"
                        sourceSize: Qt.size(12, 12)
                        layer.enabled: true
                        layer.effect: MultiEffect { colorization: 1.0; colorizationColor: Theme.muted }
                    }
                    HoverHandler { id: closeHover }
                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.stateRef.panelVisible = false
                    }
                }
            }

            // ── Tabs Segmentados Estilo ConfigApp.qml (con Cápsula Fluida) ─────
            Rectangle {
                id: tabNavContainer
                Layout.fillWidth: true
                height: 36
                radius: 8
                color: Qt.hsva(Theme.surface.hsvHue, Theme.surface.hsvSaturation, Theme.surface.hsvValue - 0.03, 0.40)
                border.color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.08)
                border.width: 1

                property var tabs: [
                    { label: "Presets", icon: "folder.svg" },
                    { label: "Transform", icon: "center-focus.svg" },
                    { label: "Estilo", icon: "adjust.svg" },
                    { label: "Guías", icon: "table.svg" }
                ]

                // Cápsula activa deslizante fluida
                Rectangle {
                    id: tabSliderIndicator
                    z: 1
                    y: 3
                    height: 30
                    radius: 6
                    width: tabNavContainer.width > 6 ? (tabNavContainer.width - 6) / 4 : 80
                    x: 3 + root.stateRef.activeTab * width
                    color: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.20)
                    border.color: Theme.accent
                    border.width: 1

                    Behavior on x {
                        enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                        NumberAnimation { duration: 220; easing.type: Easing.OutCubic }
                    }
                }

                RowLayout {
                    anchors.fill: parent
                    anchors.margins: 3
                    spacing: 0
                    z: 2

                    Repeater {
                        model: tabNavContainer.tabs

                        delegate: Rectangle {
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            color: "transparent"

                            readonly property bool isActive: root.stateRef.activeTab === index

                            RowLayout {
                                anchors.centerIn: parent
                                spacing: 6

                                Image {
                                    width: 14; height: 14
                                    source: Theme.iconsPath + modelData.icon
                                    sourceSize: Qt.size(14, 14)
                                    layer.enabled: true
                                    layer.effect: MultiEffect {
                                        colorization: 1.0
                                        colorizationColor: isActive ? Theme.accent : Theme.muted
                                    }
                                }

                                Text {
                                    text: modelData.label
                                    color: isActive ? Theme.accent : Theme.muted
                                    font { family: Theme.fontFamily; pixelSize: 11; bold: isActive }
                                }
                            }

                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: root.stateRef.activeTab = index
                            }
                        }
                    }
                }
            }

            // Separador
            Rectangle {
                Layout.fillWidth: true
                height: 1
                color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.08)
            }

            // ── Contenido de las Pestañas (Flickable) ─────────────────────────
            Flickable {
                Layout.fillWidth: true
                Layout.fillHeight: true
                contentWidth: width
                contentHeight: tabContentColumn.implicitHeight
                clip: true

                ColumnLayout {
                    id: tabContentColumn
                    width: parent.width
                    spacing: 12

                    // ═════════════════════════════════════════════════════════
                    // TAB 0: PRESETS
                    // ═════════════════════════════════════════════════════════
                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 12
                        visible: root.stateRef.activeTab === 0

                        SectionDivider { label: "Preset Activo" }

                        Rectangle {
                            Layout.fillWidth: true
                            implicitHeight: presetActiveCol.implicitHeight + 16
                            radius: 10
                            color: Qt.hsva(Theme.surface.hsvHue, Theme.surface.hsvSaturation, Theme.surface.hsvValue + 0.03, 0.40)
                            border.color: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.30)
                            border.width: 1

                            ColumnLayout {
                                id: presetActiveCol
                                anchors { fill: parent; margins: 10 }
                                spacing: 10

                                RowLayout {
                                    Layout.fillWidth: true
                                    spacing: 6
                                    Text { text: "Preset en edición:"; color: Theme.muted; font { family: Theme.fontFamily; pixelSize: 11 } }
                                    Text {
                                        text: root.stateRef.activePresetName
                                        color: Theme.accent
                                        font { family: Theme.fontFamily; pixelSize: 12; bold: true }
                                        Layout.fillWidth: true
                                        elide: Text.ElideRight
                                    }
                                    Rectangle {
                                        visible: root.stateRef.activePresetName === LockscreenConfig.activePreset
                                        height: 20
                                        implicitWidth: activeBadgeTxt.implicitWidth + 12
                                        radius: 4
                                        color: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.20)
                                        border.color: Theme.accent
                                        border.width: 1
                                        Text {
                                            id: activeBadgeTxt
                                            anchors.centerIn: parent
                                            text: "✓ Activo"
                                            color: Theme.accent
                                            font { family: Theme.fontFamily; pixelSize: 9; bold: true }
                                        }
                                    }
                                }

                                Rectangle {
                                    visible: root.stateRef.activePresetName !== LockscreenConfig.activePreset
                                    Layout.fillWidth: true
                                    height: 32
                                    radius: 8
                                    color: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.90)

                                    RowLayout {
                                        anchors.centerIn: parent
                                        spacing: 6
                                        Image {
                                            width: 14; height: 14
                                            source: Theme.iconsPath + "play.svg"
                                            sourceSize: Qt.size(14, 14)
                                            layer.enabled: true
                                            layer.effect: MultiEffect { colorization: 1.0; colorizationColor: "#ffffff" }
                                        }
                                        Text {
                                            text: "Aplicar como Preset Activo"
                                            color: "#ffffff"
                                            font { family: Theme.fontFamily; pixelSize: 11; bold: true }
                                        }
                                    }

                                    MouseArea {
                                        anchors.fill: parent
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: root.stateRef.applyPresetAsActive(root.stateRef.activePresetName)
                                    }
                                }

                                RowLayout {
                                    Layout.fillWidth: true
                                    spacing: 8

                                    Rectangle {
                                        Layout.fillWidth: true
                                        height: 32
                                        radius: 8
                                        color: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.35)
                                        border.color: Theme.accent
                                        border.width: 1

                                        RowLayout {
                                            anchors.centerIn: parent
                                            spacing: 6
                                            Image {
                                                width: 14; height: 14
                                                source: Theme.iconsPath + "download.svg"
                                                sourceSize: Qt.size(14, 14)
                                                layer.enabled: true
                                                layer.effect: MultiEffect { colorization: 1.0; colorizationColor: Theme.text }
                                            }
                                            Text { text: "Guardar Cambios"; color: Theme.text; font { family: Theme.fontFamily; pixelSize: 11; bold: true } }
                                        }

                                        MouseArea {
                                            anchors.fill: parent
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: root.stateRef.saveCurrentPreset()
                                        }
                                    }

                                    Rectangle {
                                        width: 80; height: 32; radius: 8
                                        color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.08)
                                        border.color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.12)
                                        border.width: 1

                                        RowLayout {
                                            anchors.centerIn: parent
                                            spacing: 4
                                            Image {
                                                width: 12; height: 12
                                                source: Theme.iconsPath + "refresh.svg"
                                                sourceSize: Qt.size(12, 12)
                                                layer.enabled: true
                                                layer.effect: MultiEffect { colorization: 1.0; colorizationColor: Theme.muted }
                                            }
                                            Text { text: "Recargar"; color: Theme.muted; font { family: Theme.fontFamily; pixelSize: 10 } }
                                        }

                                        MouseArea {
                                            anchors.fill: parent
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: root.stateRef.loadPreset(root.stateRef.activePresetName)
                                        }
                                    }
                                }
                            }
                        }

                        SectionDivider { label: "Presets Guardados" }

                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 6

                            Repeater {
                                model: root.stateRef.availablePresets

                                delegate: Rectangle {
                                    Layout.fillWidth: true
                                    height: 38
                                    radius: 8
                                    color: (root.stateRef.activePresetName === modelData)
                                        ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.18)
                                        : (pRowHover.hovered ? Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.08) : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.04))
                                    border.color: (root.stateRef.activePresetName === modelData) ? Theme.accent : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.10)
                                    border.width: 1

                                    HoverHandler { id: pRowHover }

                                    RowLayout {
                                        anchors.fill: parent
                                        anchors.margins: 8
                                        spacing: 6

                                        Image {
                                            width: 14; height: 14
                                            source: Theme.iconsPath + "folder.svg"
                                            sourceSize: Qt.size(14, 14)
                                            layer.enabled: true
                                            layer.effect: MultiEffect { colorization: 1.0; colorizationColor: (root.stateRef.activePresetName === modelData) ? Theme.accent : Theme.muted }
                                        }

                                        Text {
                                            text: modelData
                                            color: (root.stateRef.activePresetName === modelData) ? Theme.accent : Theme.text
                                            font { family: Theme.fontFamily; pixelSize: 11; bold: (root.stateRef.activePresetName === modelData) }
                                            Layout.fillWidth: true
                                            elide: Text.ElideRight
                                        }

                                        Rectangle {
                                            visible: LockscreenConfig.activePreset === modelData
                                            height: 20
                                            implicitWidth: sysActiveTxt.implicitWidth + 10
                                            radius: 4
                                            color: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.20)
                                            border.color: Theme.accent
                                            border.width: 1
                                            Text {
                                                id: sysActiveTxt
                                                anchors.centerIn: parent
                                                text: "✓ Activo"
                                                color: Theme.accent
                                                font { family: Theme.fontFamily; pixelSize: 9; bold: true }
                                            }
                                        }

                                        Rectangle {
                                            visible: LockscreenConfig.activePreset !== modelData
                                            height: 22
                                            implicitWidth: 52
                                            radius: 4
                                            color: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.35)
                                            border.color: Theme.accent
                                            border.width: 1
                                            Text {
                                                anchors.centerIn: parent
                                                text: "Aplicar"
                                                color: Theme.text
                                                font { family: Theme.fontFamily; pixelSize: 9; bold: true }
                                            }
                                            MouseArea {
                                                anchors.fill: parent
                                                cursorShape: Qt.PointingHandCursor
                                                onClicked: root.stateRef.applyPresetAsActive(modelData)
                                            }
                                        }

                                        Rectangle {
                                            visible: root.stateRef.activePresetName !== modelData
                                            height: 22
                                            implicitWidth: 48
                                            radius: 4
                                            color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.12)
                                            Text {
                                                anchors.centerIn: parent
                                                text: "Cargar"
                                                color: Theme.text
                                                font { family: Theme.fontFamily; pixelSize: 9; bold: true }
                                            }
                                            MouseArea {
                                                anchors.fill: parent
                                                cursorShape: Qt.PointingHandCursor
                                                onClicked: root.stateRef.loadPreset(modelData)
                                            }
                                        }

                                        Rectangle {
                                            visible: modelData !== "custom" && modelData !== "default"
                                            width: 22; height: 22; radius: 4
                                            color: "transparent"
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
                                                onClicked: root.stateRef.deletePreset(modelData)
                                            }
                                        }
                                    }
                                }
                            }
                        }

                        SectionDivider { label: "Crear Nuevo Preset" }

                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 8

                            Rule9TextInput {
                                id: newPresetInput
                                placeholder: "Nombre del preset…"
                                showClearBtn: true
                                Layout.fillWidth: true
                            }

                            Rectangle {
                                height: 32
                                implicitWidth: createBtnRow.implicitWidth + 16
                                radius: 8
                                color: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.25)
                                border.color: Theme.accent
                                border.width: 1

                                RowLayout {
                                    id: createBtnRow
                                    anchors.centerIn: parent
                                    spacing: 4
                                    Image {
                                        width: 12; height: 12
                                        source: Theme.iconsPath + "add.svg"
                                        sourceSize: Qt.size(12, 12)
                                        layer.enabled: true
                                        layer.effect: MultiEffect { colorization: 1.0; colorizationColor: Theme.accent }
                                    }
                                    Text { text: "Crear"; color: Theme.accent; font { family: Theme.fontFamily; pixelSize: 11; bold: true } }
                                }

                                MouseArea {
                                    anchors.fill: parent
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        if (newPresetInput.text.trim() !== "") {
                                            root.stateRef.createNewPresetFromDefault(newPresetInput.text.trim())
                                            newPresetInput.text = ""
                                        }
                                    }
                                }
                            }
                        }
                    }

                    // ═════════════════════════════════════════════════════════
                    // TAB 1: TRANSFORM
                    // ═════════════════════════════════════════════════════════
                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 12
                        visible: root.stateRef.activeTab === 1

                        SectionDivider { label: "Posición en Pantalla" }

                        KitchenSinkSlider {
                            label: "Posición X (Horizontal)"
                            value: root.stateRef.posX
                            from: 0; to: root.screenWidth; stepSize: 1; suffix: " px"
                            onValueModified: val => root.stateRef.posX = val
                        }

                        KitchenSinkSlider {
                            label: "Posición Y (Vertical)"
                            value: root.stateRef.posY
                            from: 0; to: root.screenHeight; stepSize: 1; suffix: " px"
                            onValueModified: val => root.stateRef.posY = val
                        }

                        SectionDivider { label: "Escala y Rotación" }

                        KitchenSinkSlider {
                            label: "Escala Uniforme"
                            value: root.stateRef.uniformScale
                            from: 0.2; to: 3.0; stepSize: 0.05; decimals: 2; suffix: "x"
                            onValueModified: val => root.stateRef.uniformScale = val
                        }

                        KitchenSinkSlider {
                            label: "Escala X (Ancho)"
                            value: root.stateRef.scaleX
                            from: 0.2; to: 3.0; stepSize: 0.05; decimals: 2; suffix: "x"
                            onValueModified: val => root.stateRef.scaleX = val
                        }

                        KitchenSinkSlider {
                            label: "Escala Y (Alto)"
                            value: root.stateRef.scaleY
                            from: 0.2; to: 3.0; stepSize: 0.05; decimals: 2; suffix: "x"
                            onValueModified: val => root.stateRef.scaleY = val
                        }

                        KitchenSinkSlider {
                            label: "Rotación"
                            value: root.stateRef.rotation
                            from: -180; to: 180; stepSize: 1; suffix: "°"
                            onValueModified: val => root.stateRef.rotation = val
                        }

                        KitchenSinkSlider {
                            label: "Opacidad del Elemento"
                            value: root.stateRef.elementOpacity * 100
                            from: 0; to: 100; stepSize: 1; suffix: "%"
                            onValueModified: val => root.stateRef.elementOpacity = val / 100.0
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
                                height: 28
                                radius: 6
                                color: abHover.hovered ? Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.12) : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.05)
                                border.color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.10)
                                border.width: 1

                                HoverHandler { id: abHover }
                                Text { anchors.centerIn: parent; text: ab.label; color: Theme.text; font { family: Theme.fontFamily; pixelSize: 10 } }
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

                    // ═════════════════════════════════════════════════════════
                    // TAB 2: ESTILO / GRUPO
                    // ═════════════════════════════════════════════════════════
                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 12
                        visible: root.stateRef.activeTab === 2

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

                            // ── Controles exclusivos de Formas Geométricas ─────────
                            ColumnLayout {
                                Layout.fillWidth: true
                                spacing: 10
                                visible: root.stateRef.selectedObject && root.stateRef.selectedObject.type === "shape"

                                SectionDivider { label: "Forma Geométrica" }

                                // Tipo de forma
                                ColumnLayout {
                                    Layout.fillWidth: true
                                    spacing: 4
                                    Text { text: "Tipo de Forma"; color: Theme.muted; font { family: Theme.fontFamily; pixelSize: 10 } }
                                    Flow {
                                        Layout.fillWidth: true
                                        spacing: 4

                                        component ShapeTypeBtn: Rectangle {
                                            id: stb
                                            property string shapeId: ""
                                            property string label: ""
                                            readonly property bool isSelected: root.stateRef.shapeType === shapeId
                                            implicitWidth: stbTxt.implicitWidth + 14; height: 26; radius: 6
                                            color: isSelected ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.25) : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.06)
                                            border.color: isSelected ? Theme.accent : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.10)
                                            border.width: 1
                                            Text { id: stbTxt; anchors.centerIn: parent; text: stb.label; color: stb.isSelected ? Theme.accent : Theme.text; font { family: Theme.fontFamily; pixelSize: 10; bold: stb.isSelected } }
                                            MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: root.stateRef.setShapeType(stb.shapeId) }
                                        }

                                        ShapeTypeBtn { shapeId: "rectangle"; label: "⬛ Rectángulo" }
                                        ShapeTypeBtn { shapeId: "circle"; label: "⬤ Círculo" }
                                        ShapeTypeBtn { shapeId: "triangle"; label: "▲ Triángulo" }
                                    }
                                }

                                // ── Máscara de Profundidad (Depth Cutout) ────
                                SectionDivider { label: "Máscara de Profundidad (Depth Cutout)" }

                                SquishySwitch {
                                    label: "Actuar como Máscara de Profundidad"
                                    checked: root.stateRef.isMask
                                    onToggled: val => {
                                        if (root.stateRef.selectedObjectId) {
                                            root.stateRef.setObjectMask(root.stateRef.selectedObjectId, val)
                                        }
                                    }
                                }

                                ColumnLayout {
                                    Layout.fillWidth: true
                                    visible: root.stateRef.isMask
                                    spacing: 6

                                    Text {
                                        text: "Elemento Objetivo a Ocultar:"
                                        color: Theme.muted
                                        font { family: Theme.fontFamily; pixelSize: 10; bold: true }
                                    }

                                    Flow {
                                        Layout.fillWidth: true
                                        spacing: 4

                                        Repeater {
                                            model: root.stateRef.getAvailableMaskTargets(root.stateRef.selectedObjectId)
                                            delegate: Rectangle {
                                                id: targetBtn
                                                required property var modelData
                                                readonly property bool isCurrentTarget: root.stateRef.maskTargetId === modelData.id
                                                implicitWidth: targetBtnTxt.implicitWidth + 16
                                                height: 26
                                                radius: 6
                                                color: isCurrentTarget
                                                    ? Qt.hsva(Theme.warning.hsvHue, Theme.warning.hsvSaturation, Theme.warning.hsvValue, 0.3)
                                                    : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.08)
                                                border.color: isCurrentTarget ? Theme.warning : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.15)
                                                border.width: isCurrentTarget ? 1.5 : 1

                                                Text {
                                                    id: targetBtnTxt
                                                    anchors.centerIn: parent
                                                    text: (modelData.name || (modelData.type === "clock" ? "Reloj" : "Forma"))
                                                    color: targetBtn.isCurrentTarget ? Theme.warning : Theme.text
                                                    font { family: Theme.fontFamily; pixelSize: 10; bold: targetBtn.isCurrentTarget }
                                                }

                                                MouseArea {
                                                    anchors.fill: parent
                                                    cursorShape: Qt.PointingHandCursor
                                                    onClicked: {
                                                        root.stateRef.setMaskTarget(root.stateRef.selectedObjectId, targetBtn.modelData.id)
                                                    }
                                                }
                                            }
                                        }
                                    }

                                    Rectangle {
                                        Layout.fillWidth: true
                                        implicitHeight: maskInfoCol.implicitHeight + 12
                                        radius: 6
                                        color: Qt.hsva(Theme.warning.hsvHue, Theme.warning.hsvSaturation, Theme.warning.hsvValue, 0.12)
                                        border.color: Qt.hsva(Theme.warning.hsvHue, Theme.warning.hsvSaturation, Theme.warning.hsvValue, 0.3)
                                        border.width: 1

                                        ColumnLayout {
                                            id: maskInfoCol
                                            anchors { fill: parent; margins: 6 }
                                            spacing: 2
                                            Text {
                                                text: "Recorte 3D de fondo activo"
                                                color: Theme.warning
                                                font { family: Theme.fontFamily; pixelSize: 10; bold: true }
                                            }
                                            Text {
                                                text: "Esta silueta dibuja el fondo de pantalla sobre el elemento objetivo, simulando que el elemento queda por detrás."
                                                color: Theme.text
                                                font { family: Theme.fontFamily; pixelSize: 9 }
                                                wrapMode: Text.WordWrap
                                                Layout.fillWidth: true
                                            }
                                        }
                                    }
                                }

                                // ── Color de Relleno ─────────────────────────
                                SectionDivider {
                                    label: "Color de Relleno"
                                    visible: !root.stateRef.isMask
                                }

                                // Opacidad de relleno
                                KitchenSinkSlider {
                                    visible: !root.stateRef.isMask
                                    label: "Opacidad de Relleno"
                                    value: root.stateRef.fillAlpha
                                    from: 0.0; to: 1.0; stepSize: 0.01; decimals: 2; suffix: ""
                                    onValueModified: val => root.stateRef.fillAlpha = val
                                }

                                ColumnLayout {
                                    Layout.fillWidth: true
                                    spacing: 10
                                    visible: !root.stateRef.isMask

                                    // Muestra del color actual con alpha
                                    RowLayout {
                                        Layout.fillWidth: true
                                        Text {
                                            text: "Color Actual"
                                            color: Theme.muted
                                            font { family: Theme.fontFamily; pixelSize: 11; bold: true }
                                            Layout.fillWidth: true
                                        }
                                        Rectangle {
                                            width: 36; height: 20; radius: 4
                                            color: Qt.hsva(root.stateRef.resolvedTextColor.hsvHue,
                                                           root.stateRef.resolvedTextColor.hsvSaturation,
                                                           root.stateRef.resolvedTextColor.hsvValue,
                                                           root.stateRef.fillAlpha)
                                            border.color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.3)
                                            border.width: 1
                                        }
                                    }

                                    // Paleta semántica de Theme.qml
                                    Flow {
                                        Layout.fillWidth: true
                                        spacing: 6

                                        readonly property var shapePalette: [
                                            { key: "text",       col: Theme.text },
                                            { key: "accent",     col: Theme.accent },
                                            { key: "color1",     col: Theme.color1 },
                                            { key: "color2",     col: Theme.color2 },
                                            { key: "color3",     col: Theme.color3 },
                                            { key: "color4",     col: Theme.color4 },
                                            { key: "color5",     col: Theme.color5 },
                                            { key: "color6",     col: Theme.color6 },
                                            { key: "color7",     col: Theme.color7 },
                                            { key: "color8",     col: Theme.color8 },
                                            { key: "color9",     col: Theme.color9 },
                                            { key: "color10",    col: Theme.color10 },
                                            { key: "color11",    col: Theme.color11 },
                                            { key: "color12",    col: Theme.color12 },
                                            { key: "color13",    col: Theme.color13 },
                                            { key: "color14",    col: Theme.color14 },
                                            { key: "color15",    col: Theme.color15 },
                                            { key: "background", col: Theme.background },
                                            { key: "white",      col: "#ffffff" },
                                            { key: "black",      col: "#000000" }
                                        ]

                                        Repeater {
                                            model: parent.shapePalette
                                            delegate: Rectangle {
                                                width: 22; height: 22; radius: 11
                                                color: modelData.col
                                                border.color: (!root.stateRef.isCustomColor && root.stateRef.textColorChoice === modelData.key) ? Theme.accent : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.2)
                                                border.width: (!root.stateRef.isCustomColor && root.stateRef.textColorChoice === modelData.key) ? 2.5 : 1
                                                MouseArea {
                                                    anchors.fill: parent
                                                    cursorShape: Qt.PointingHandCursor
                                                    onClicked: {
                                                        root.stateRef.isCustomColor = false
                                                        root.stateRef.textColorChoice = modelData.key
                                                    }
                                                }
                                            }
                                        }
                                    }

                                    // Toggle HSV fino
                                    SquishySwitch {
                                        label: "Ajuste Fino HSV"
                                        checked: root.stateRef.isCustomColor
                                        onToggled: val => root.stateRef.isCustomColor = val
                                    }

                                    ColumnLayout {
                                        Layout.fillWidth: true
                                        spacing: 4
                                        visible: root.stateRef.isCustomColor

                                        KitchenSinkSlider {
                                            label: "Tono (Hue)"
                                            value: root.stateRef.customHue * 360
                                            from: 0; to: 360; stepSize: 1; suffix: "°"
                                            customTrackGradient: Gradient {
                                                orientation: Gradient.Horizontal
                                                GradientStop { position: 0.0;   color: "#ff0000" }
                                                GradientStop { position: 0.167; color: "#ffff00" }
                                                GradientStop { position: 0.333; color: "#00ff00" }
                                                GradientStop { position: 0.5;   color: "#00ffff" }
                                                GradientStop { position: 0.667; color: "#0000ff" }
                                                GradientStop { position: 0.833; color: "#ff00ff" }
                                                GradientStop { position: 1.0;   color: "#ff0000" }
                                            }
                                            onValueModified: val => { root.stateRef.customHue = val / 360.0; root.stateRef.updateCustomHexFromHsv() }
                                        }
                                        KitchenSinkSlider {
                                            label: "Saturación"
                                            value: root.stateRef.customSat * 100
                                            from: 0; to: 100; stepSize: 1; suffix: "%"
                                            onValueModified: val => { root.stateRef.customSat = val / 100.0; root.stateRef.updateCustomHexFromHsv() }
                                        }
                                        KitchenSinkSlider {
                                            label: "Brillo (Value)"
                                            value: root.stateRef.customVal * 100
                                            from: 0; to: 100; stepSize: 1; suffix: "%"
                                            onValueModified: val => { root.stateRef.customVal = val / 100.0; root.stateRef.updateCustomHexFromHsv() }
                                        }
                                    }
                                }


                                ColumnLayout {
                                    Layout.fillWidth: true
                                    spacing: 6
                                    visible: root.stateRef.shapeType === "rectangle"

                                    Text { text: "Radio de Esquinas"; color: Theme.muted; font { family: Theme.fontFamily; pixelSize: 10; bold: true } }

                                    SquishySwitch {
                                        label: "Radio independiente por esquina"
                                        checked: root.stateRef.radiusIndependent
                                        onToggled: val => root.stateRef.radiusIndependent = val
                                    }

                                    // Modo Unificado
                                    KitchenSinkSlider {
                                        visible: !root.stateRef.radiusIndependent
                                        label: "Radio Unificado"
                                        value: root.stateRef.radiusUniform
                                        from: 0; to: 300; stepSize: 1; suffix: " px"
                                        onValueModified: val => root.stateRef.setUniformRadius(val)
                                    }

                                    // Modo Independiente - 4 sliders
                                    ColumnLayout {
                                        Layout.fillWidth: true
                                        visible: root.stateRef.radiusIndependent
                                        spacing: 4

                                        KitchenSinkSlider {
                                            label: "↖ Superior Izquierda"
                                            value: root.stateRef.radiusTopLeft
                                            from: 0; to: 300; stepSize: 1; suffix: " px"
                                            onValueModified: val => root.stateRef.setCornerRadius("tl", val)
                                        }
                                        KitchenSinkSlider {
                                            label: "↗ Superior Derecha"
                                            value: root.stateRef.radiusTopRight
                                            from: 0; to: 300; stepSize: 1; suffix: " px"
                                            onValueModified: val => root.stateRef.setCornerRadius("tr", val)
                                        }
                                        KitchenSinkSlider {
                                            label: "↘ Inferior Derecha"
                                            value: root.stateRef.radiusBottomRight
                                            from: 0; to: 300; stepSize: 1; suffix: " px"
                                            onValueModified: val => root.stateRef.setCornerRadius("br", val)
                                        }
                                        KitchenSinkSlider {
                                            label: "↙ Inferior Izquierda"
                                            value: root.stateRef.radiusBottomLeft
                                            from: 0; to: 300; stepSize: 1; suffix: " px"
                                            onValueModified: val => root.stateRef.setCornerRadius("bl", val)
                                        }
                                    }
                                }

                                // ── Borde y Contorno de Forma ────────────────
                                SectionDivider {
                                    label: "Borde y Contorno"
                                    visible: !root.stateRef.isMask
                                }

                                SquishySwitch {
                                    label: "Habilitar Borde / Contorno"
                                    visible: !root.stateRef.isMask
                                    checked: root.stateRef.strokeEnabled
                                    onToggled: val => root.stateRef.strokeEnabled = val
                                }

                                ColumnLayout {
                                    Layout.fillWidth: true
                                    spacing: 6
                                    visible: !root.stateRef.isMask && root.stateRef.strokeEnabled

                                    KitchenSinkSlider {
                                        label: "Grosor del Borde"
                                        value: root.stateRef.strokeWidth
                                        from: 0.5; to: 30; stepSize: 0.5; decimals: 1; suffix: " px"
                                        onValueModified: val => root.stateRef.strokeWidth = val
                                    }

                                    // Muestra de color actual de borde
                                    RowLayout {
                                        Layout.fillWidth: true
                                        Text {
                                            text: "Color de Borde"
                                            color: Theme.muted
                                            font { family: Theme.fontFamily; pixelSize: 11; bold: true }
                                            Layout.fillWidth: true
                                        }
                                        Rectangle {
                                            width: 36; height: 20; radius: 4
                                            color: root.stateRef.resolvedStrokeColor
                                            border.color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.3)
                                            border.width: 1
                                        }
                                    }

                                    // Paleta semántica Theme para el borde
                                    Flow {
                                        Layout.fillWidth: true
                                        spacing: 6

                                        readonly property var strokePalette: [
                                            { key: "accent",     col: Theme.accent },
                                            { key: "text",       col: Theme.text },
                                            { key: "color1",     col: Theme.color1 },
                                            { key: "color2",     col: Theme.color2 },
                                            { key: "color3",     col: Theme.color3 },
                                            { key: "color4",     col: Theme.color4 },
                                            { key: "color5",     col: Theme.color5 },
                                            { key: "color6",     col: Theme.color6 },
                                            { key: "color7",     col: Theme.color7 },
                                            { key: "color8",     col: Theme.color8 },
                                            { key: "color9",     col: Theme.color9 },
                                            { key: "color10",    col: Theme.color10 },
                                            { key: "color11",    col: Theme.color11 },
                                            { key: "color12",    col: Theme.color12 },
                                            { key: "color13",    col: Theme.color13 },
                                            { key: "color14",    col: Theme.color14 },
                                            { key: "color15",    col: Theme.color15 },
                                            { key: "background", col: Theme.background },
                                            { key: "white",      col: "#ffffff" },
                                            { key: "black",      col: "#000000" }
                                        ]

                                        Repeater {
                                            model: parent.strokePalette
                                            delegate: Rectangle {
                                                width: 22; height: 22; radius: 11
                                                color: modelData.col
                                                border.color: (!root.stateRef.isCustomStrokeColor && root.stateRef.strokeColorChoice === modelData.key) ? Theme.accent : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.2)
                                                border.width: (!root.stateRef.isCustomStrokeColor && root.stateRef.strokeColorChoice === modelData.key) ? 2.5 : 1
                                                MouseArea {
                                                    anchors.fill: parent
                                                    cursorShape: Qt.PointingHandCursor
                                                    onClicked: {
                                                        root.stateRef.isCustomStrokeColor = false
                                                        root.stateRef.strokeColorChoice = modelData.key
                                                    }
                                                }
                                            }
                                        }
                                    }

                                    // Toggle HSV fino para borde
                                    SquishySwitch {
                                        label: "Ajuste Fino HSV de Borde"
                                        checked: root.stateRef.isCustomStrokeColor
                                        onToggled: val => root.stateRef.isCustomStrokeColor = val
                                    }

                                    ColumnLayout {
                                        Layout.fillWidth: true
                                        spacing: 4
                                        visible: root.stateRef.isCustomStrokeColor

                                        KitchenSinkSlider {
                                            label: "Tono de Borde (Hue)"
                                            value: root.stateRef.customStrokeHue * 360
                                            from: 0; to: 360; stepSize: 1; suffix: "°"
                                            customTrackGradient: Gradient {
                                                orientation: Gradient.Horizontal
                                                GradientStop { position: 0.0;   color: "#ff0000" }
                                                GradientStop { position: 0.167; color: "#ffff00" }
                                                GradientStop { position: 0.333; color: "#00ff00" }
                                                GradientStop { position: 0.5;   color: "#00ffff" }
                                                GradientStop { position: 0.667; color: "#0000ff" }
                                                GradientStop { position: 0.833; color: "#ff00ff" }
                                                GradientStop { position: 1.0;   color: "#ff0000" }
                                            }
                                            onValueModified: val => { root.stateRef.customStrokeHue = val / 360.0; root.stateRef.updateStrokeHexFromHsv() }
                                        }
                                        KitchenSinkSlider {
                                            label: "Saturación de Borde"
                                            value: root.stateRef.customStrokeSat * 100
                                            from: 0; to: 100; stepSize: 1; suffix: "%"
                                            onValueModified: val => { root.stateRef.customStrokeSat = val / 100.0; root.stateRef.updateStrokeHexFromHsv() }
                                        }
                                        KitchenSinkSlider {
                                            label: "Brillo de Borde (Value)"
                                            value: root.stateRef.customStrokeVal * 100
                                            from: 0; to: 100; stepSize: 1; suffix: "%"
                                            onValueModified: val => { root.stateRef.customStrokeVal = val / 100.0; root.stateRef.updateStrokeHexFromHsv() }
                                        }
                                    }
                                }
                            }

                            // ── Parallax del Fondo ─────────────────────────────
                            ColumnLayout {
                                Layout.fillWidth: true
                                spacing: 6

                                SectionDivider { label: "Parallax del Fondo" }

                                Rectangle {
                                    Layout.fillWidth: true
                                    implicitHeight: warnCol.implicitHeight + 16
                                    radius: 8
                                    color: Qt.hsva(Theme.warning.hsvHue, Theme.warning.hsvSaturation, Theme.warning.hsvValue, 0.15)
                                    border.color: Theme.warning
                                    border.width: 1
                                    visible: !root.isGlobalParallaxEnabled

                                    ColumnLayout {
                                        id: warnCol
                                        anchors { fill: parent; margins: 8 }
                                        spacing: 4

                                        RowLayout {
                                            spacing: 6
                                            Image {
                                                width: 14; height: 14
                                                source: Theme.iconsPath + "alert.svg"
                                                sourceSize: Qt.size(14, 14)
                                                layer.enabled: true
                                                layer.effect: MultiEffect { colorization: 1.0; colorizationColor: Theme.warning }
                                            }
                                            Text {
                                                text: "Parallax Desactivado en Fondo"
                                                color: Theme.warning
                                                font { family: Theme.fontFamily; pixelSize: 11; bold: true }
                                            }
                                        }
                                        Text {
                                            text: "El parallax está desactivado en Background.qml o WallpaperConfig. Para activar el seguimiento, habilita el parallax en el fondo."
                                            color: Theme.text
                                            font { family: Theme.fontFamily; pixelSize: 10 }
                                            wrapMode: Text.WordWrap
                                            Layout.fillWidth: true
                                        }
                                    }
                                }

                                SquishySwitch {
                                    label: "Seguir Parallax del Fondo"
                                    enabled: root.isGlobalParallaxEnabled
                                    checked: root.isGlobalParallaxEnabled && root.stateRef.parallaxFollow
                                    onToggled: val => {
                                        if (root.isGlobalParallaxEnabled) {
                                            root.stateRef.parallaxFollow = val
                                        }
                                    }
                                }

                                KitchenSinkSlider {
                                    visible: root.isGlobalParallaxEnabled && root.stateRef.parallaxFollow
                                    label: "Factor de Profundidad"
                                    value: root.stateRef.parallaxFactor
                                    from: -2.0; to: 3.0; stepSize: 0.05; decimals: 2; suffix: "x"
                                    onValueModified: val => root.stateRef.parallaxFactor = val
                                }
                            }

                            // ── Tipografía y Formato (sólo para texto/reloj/fecha) ──
                            ColumnLayout {
                                Layout.fillWidth: true
                                spacing: 8
                                visible: root.stateRef.selectedObject && root.stateRef.selectedObject.type !== "shape"

                                SectionDivider { label: "Tipografía y Formato" }

                                // Formato según tipo de elemento
                                ColumnLayout {
                                    Layout.fillWidth: true
                                    spacing: 6
                                    visible: root.stateRef.selectedObject && root.stateRef.selectedObject.type === "clock"

                            Text { text: "Formato de Hora"; color: Theme.muted; font { family: Theme.fontFamily; pixelSize: 11; bold: true } }

                            Flow {
                                Layout.fillWidth: true
                                spacing: 4

                                component FormatBtn: Rectangle {
                                    id: fb
                                    property string label: ""
                                    property int formatIndex: 0
                                    readonly property bool isSelected: root.stateRef.timeFormat === formatIndex

                                    implicitWidth: fbTxt.implicitWidth + 14
                                    height: 26
                                    radius: 6
                                    color: isSelected ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.25) : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.05)
                                    border.color: isSelected ? Theme.accent : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.08)
                                    border.width: 1

                                    Text { id: fbTxt; anchors.centerIn: parent; text: fb.label; color: fb.isSelected ? Theme.accent : Theme.text; font { family: Theme.fontFamily; pixelSize: 10; bold: fb.isSelected } }
                                    MouseArea {
                                        anchors.fill: parent
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: root.stateRef.timeFormat = fb.formatIndex
                                    }
                                }

                                FormatBtn { label: "24h (hh:mm)"; formatIndex: 0 }
                                FormatBtn { label: "24h + Seg"; formatIndex: 1 }
                                FormatBtn { label: "12h AM/PM"; formatIndex: 2 }
                                FormatBtn { label: "Solo Horas"; formatIndex: 3 }
                                FormatBtn { label: "Solo Minutos"; formatIndex: 4 }
                                FormatBtn { label: "Solo Segundos"; formatIndex: 5 }
                                FormatBtn { label: "Vertical (hh/mm)"; formatIndex: 6 }
                            }
                        }

                        // Formato de Fecha
                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 6
                            visible: root.stateRef.selectedObject && root.stateRef.selectedObject.type === "date"

                            Text { text: "Formato de Fecha"; color: Theme.muted; font { family: Theme.fontFamily; pixelSize: 11; bold: true } }

                            Flow {
                                Layout.fillWidth: true
                                spacing: 4

                                component DateFmtBtn: Rectangle {
                                    id: dfb
                                    property string label: ""
                                    property int formatIndex: 0
                                    readonly property bool isSelected: (root.stateRef.selectedObject ? root.stateRef.selectedObject.dateFormat : 0) === formatIndex

                                    implicitWidth: dfbTxt.implicitWidth + 14
                                    height: 26
                                    radius: 6
                                    color: isSelected ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.25) : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.05)
                                    border.color: isSelected ? Theme.accent : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.08)
                                    border.width: 1

                                    Text { id: dfbTxt; anchors.centerIn: parent; text: dfb.label; color: dfb.isSelected ? Theme.accent : Theme.text; font { family: Theme.fontFamily; pixelSize: 10; bold: dfb.isSelected } }
                                    MouseArea {
                                        anchors.fill: parent
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: {
                                            if (root.stateRef.selectedObject) {
                                                root.stateRef.selectedObject.dateFormat = dfb.formatIndex
                                                root.stateRef.syncToSelectedObject()
                                            }
                                        }
                                    }
                                }

                                DateFmtBtn { label: "Largo (Lunes, 31 ago)"; formatIndex: 0 }
                                DateFmtBtn { label: "DD/MM/AAAA"; formatIndex: 1 }
                                DateFmtBtn { label: "Mes D, AAAA"; formatIndex: 2 }
                            }
                        }

                        // Texto Personalizado
                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 6
                            visible: root.stateRef.selectedObject && root.stateRef.selectedObject.type === "custom_text"

                            Text { text: "Contenido del Texto"; color: Theme.muted; font { family: Theme.fontFamily; pixelSize: 11; bold: true } }

                            Rule9TextInput {
                                text: root.stateRef.selectedObject ? (root.stateRef.selectedObject.customContent || "") : ""
                                placeholder: "Escribe tu texto personalizado…"
                                showClearBtn: true
                                onTextModified: newTxt => {
                                    if (root.stateRef.selectedObject) {
                                        root.stateRef.selectedObject.customContent = newTxt
                                        root.stateRef.syncToSelectedObject()
                                    }
                                }
                            }
                        }

                        // Selector de Fuentes y Variaciones
                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 8

                            RowLayout {
                                Layout.fillWidth: true
                                Text {
                                    text: "Tipografía Activa"
                                    color: Theme.muted
                                    font { family: Theme.fontFamily; pixelSize: 11; bold: true }
                                    Layout.fillWidth: true
                                }

                                Rectangle {
                                    height: 24
                                    implicitWidth: fontDropTxt.implicitWidth + 24
                                    radius: 6
                                    color: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.15)
                                    border.color: Theme.accent; border.width: 1

                                    RowLayout {
                                        anchors.centerIn: parent
                                        spacing: 4
                                        Text {
                                            id: fontDropTxt
                                            text: root.stateRef.useSystemFont ? (root.stateRef.customFontFamily || "Sistema") : "Preset Shell"
                                            color: Theme.accent
                                            font { family: Theme.fontFamily; pixelSize: 9; bold: true }
                                        }
                                        Image {
                                            width: 10; height: 10
                                            source: Theme.iconsPath + "chevron-down.svg"
                                            sourceSize: Qt.size(10, 10)
                                            layer.enabled: true
                                            layer.effect: MultiEffect { colorization: 1.0; colorizationColor: Theme.accent }
                                        }
                                    }

                                    MouseArea {
                                        anchors.fill: parent
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: root.fontDropdownOpen = !root.fontDropdownOpen
                                    }
                                }
                            }

                            // Presets Rápidos de Fuentes Shell y Variantes Populares
                            ColumnLayout {
                                Layout.fillWidth: true
                                spacing: 4

                                Text { text: "Fuentes del Shell:"; color: Theme.muted; font { family: Theme.fontFamily; pixelSize: 10 } }

                                Flow {
                                    Layout.fillWidth: true
                                    spacing: 4

                                    component FontPresetChip: Rectangle {
                                        id: fpc
                                        property string label: ""
                                        property int fcIdx: 0
                                        readonly property bool isSelected: !root.stateRef.useSystemFont && root.stateRef.fontChoice === fcIdx

                                        implicitWidth: fpcTxt.implicitWidth + 12
                                        height: 22
                                        radius: 4
                                        color: isSelected ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.25) : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.06)
                                        border.color: isSelected ? Theme.accent : "transparent"
                                        border.width: 1

                                        Text { id: fpcTxt; anchors.centerIn: parent; text: fpc.label; color: fpc.isSelected ? Theme.accent : Theme.text; font { family: Theme.fontFamily; pixelSize: 9; bold: fpc.isSelected } }
                                        MouseArea {
                                            anchors.fill: parent
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: {
                                                root.stateRef.useSystemFont = false
                                                root.stateRef.fontChoice = fpc.fcIdx
                                            }
                                        }
                                    }

                                    FontPresetChip { label: "Display (Títulos)"; fcIdx: 0 }
                                    FontPresetChip { label: "Principal (Body)"; fcIdx: 1 }
                                    FontPresetChip { label: "Redondeada"; fcIdx: 2 }
                                    FontPresetChip { label: "Monospace"; fcIdx: 3 }
                                }
                            }

                            // Campo de Entrada Directa de Nombre de Fuente / Variante
                            ColumnLayout {
                                Layout.fillWidth: true
                                spacing: 2

                                Text { text: "Nombre de Fuente / Variante Personalizada:"; color: Theme.muted; font { family: Theme.fontFamily; pixelSize: 10 } }

                                Rule9TextInput {
                                    text: root.stateRef.useSystemFont ? root.stateRef.customFontFamily : ""
                                    placeholder: "Ej: SF Pro Display, SF Pro Rounded, Noto Serif…"
                                    showClearBtn: true
                                    onTextModified: newFamily => {
                                        if (newFamily.trim() !== "") {
                                            root.stateRef.useSystemFont = true
                                            root.stateRef.customFontFamily = newFamily.trim()
                                        }
                                    }
                                }
                            }

                            // Menú desplegable con Explorador de Todas las Fuentes del Sistema
                            Rectangle {
                                visible: root.fontDropdownOpen
                                Layout.fillWidth: true
                                height: 200
                                radius: 8
                                color: Qt.hsva(Theme.surface.hsvHue, Theme.surface.hsvSaturation, Theme.surface.hsvValue - 0.04, 0.95)
                                border.color: Theme.accent
                                border.width: 1

                                ColumnLayout {
                                    anchors.fill: parent
                                    anchors.margins: 6
                                    spacing: 4

                                    RowLayout {
                                        Layout.fillWidth: true
                                        Rule9TextInput {
                                            placeholder: "Buscar en todas las fuentes del sistema…"
                                            showClearBtn: true
                                            Layout.fillWidth: true
                                            onTextModified: t => root.fontSearchText = t
                                        }
                                        Rectangle {
                                            width: 22; height: 22; radius: 4
                                            color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.10)
                                            Image {
                                                anchors.centerIn: parent
                                                width: 10; height: 10
                                                source: Theme.iconsPath + "close.svg"
                                                sourceSize: Qt.size(10, 10)
                                                layer.enabled: true
                                                layer.effect: MultiEffect { colorization: 1.0; colorizationColor: Theme.muted }
                                            }
                                            MouseArea {
                                                anchors.fill: parent
                                                cursorShape: Qt.PointingHandCursor
                                                onClicked: root.fontDropdownOpen = false
                                            }
                                        }
                                    }

                                    ListView {
                                        Layout.fillWidth: true
                                        Layout.fillHeight: true
                                        clip: true
                                        model: root.filteredSystemFonts
                                        delegate: Rectangle {
                                            width: ListView.view.width
                                            height: 26
                                            color: fHover.hovered ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.20) : "transparent"
                                            radius: 4

                                            HoverHandler { id: fHover }
                                            RowLayout {
                                                anchors.fill: parent
                                                anchors.leftMargin: 6
                                                anchors.rightMargin: 6
                                                spacing: 4

                                                Text {
                                                    Layout.fillWidth: true
                                                    text: modelData
                                                    color: (root.stateRef.useSystemFont && root.stateRef.customFontFamily === modelData) ? Theme.accent : Theme.text
                                                    font { family: modelData; pixelSize: 11; bold: (root.stateRef.useSystemFont && root.stateRef.customFontFamily === modelData) }
                                                    elide: Text.ElideRight
                                                }

                                                Rectangle {
                                                    visible: root.stateRef.useSystemFont && root.stateRef.customFontFamily === modelData
                                                    width: 6; height: 6; radius: 3
                                                    color: Theme.accent
                                                }
                                            }

                                            MouseArea {
                                                anchors.fill: parent
                                                cursorShape: Qt.PointingHandCursor
                                                onClicked: {
                                                    root.stateRef.useSystemFont = true
                                                    root.stateRef.customFontFamily = modelData
                                                    root.fontDropdownOpen = false
                                                }
                                            }
                                        }
                                    }
                                }
                            }

                            // Variantes de Peso Tipográfico (Thin a Black)
                            ColumnLayout {
                                Layout.fillWidth: true
                                spacing: 4

                                Text { text: "Peso de Fuente (Weight)"; color: Theme.muted; font { family: Theme.fontFamily; pixelSize: 10 } }

                                Flow {
                                    Layout.fillWidth: true
                                    spacing: 4

                                    component WeightChip: Rectangle {
                                        id: wc
                                        property string label: ""
                                        property int weightVal: Font.Normal
                                        readonly property bool isSelected: root.stateRef.fontWeight === weightVal

                                        implicitWidth: wcTxt.implicitWidth + 12
                                        height: 22
                                        radius: 4
                                        color: isSelected ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.25) : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.06)
                                        border.color: isSelected ? Theme.accent : "transparent"
                                        border.width: 1

                                        Text { id: wcTxt; anchors.centerIn: parent; text: wc.label; color: wc.isSelected ? Theme.accent : Theme.text; font { family: Theme.fontFamily; pixelSize: 9; bold: wc.isSelected } }
                                        MouseArea {
                                            anchors.fill: parent
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: root.stateRef.fontWeight = wc.weightVal
                                        }
                                    }

                                    WeightChip { label: "Thin"; weightVal: Font.Thin }
                                    WeightChip { label: "ExtraLight"; weightVal: Font.ExtraLight }
                                    WeightChip { label: "Light"; weightVal: Font.Light }
                                    WeightChip { label: "Regular"; weightVal: Font.Normal }
                                    WeightChip { label: "Medium"; weightVal: Font.Medium }
                                    WeightChip { label: "SemiBold"; weightVal: Font.DemiBold }
                                    WeightChip { label: "Bold"; weightVal: Font.Bold }
                                    WeightChip { label: "ExtraBold"; weightVal: Font.ExtraBold }
                                    WeightChip { label: "Black"; weightVal: Font.Black }
                                }
                            }

                            SquishySwitch {
                                label: "Estilo Cursiva (Italic)"
                                checked: root.stateRef.fontItalic
                                onToggled: val => root.stateRef.fontItalic = val
                            }

                            KitchenSinkSlider {
                                label: "Tamaño Base de Fuente"
                                value: root.stateRef.baseFontSize
                                from: 14; to: 300; stepSize: 1; suffix: " pt"
                                onValueModified: val => root.stateRef.baseFontSize = val
                            }

                            KitchenSinkSlider {
                                label: "Espaciado entre Letras (Tracking)"
                                value: root.stateRef.letterSpacing
                                from: -10; to: 30; stepSize: 0.5; decimals: 1; suffix: " px"
                                onValueModified: val => root.stateRef.letterSpacing = val
                            }
                        } // end typography ColumnLayout (visible when type !== shape)

                        // ═════════════════════════════════════════════════════
                        // COLOR DEL ELEMENTO (PALETA DINÁMICA THEME + SLIDERS HSV)
                        // ═════════════════════════════════════════════════════
                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 8
                            visible: root.stateRef.selectedObject !== null

                            SectionDivider { label: "Color del Elemento" }

                            RowLayout {
                                Layout.fillWidth: true
                                Text {
                                    text: "Muestra de Color Actual"
                                    color: Theme.muted
                                    font { family: Theme.fontFamily; pixelSize: 11; bold: true }
                                    Layout.fillWidth: true
                                }
                                Rectangle {
                                    width: 24; height: 24; radius: 12
                                    color: root.stateRef.resolvedTextColor
                                    border.color: "#ffffff"
                                    border.width: 1.5
                                }
                            }

                            // Paleta Dinámica Theme.qml
                            ColumnLayout {
                                Layout.fillWidth: true
                                spacing: 4
                                Text { text: "Paleta Semántica del Sistema (Pywal):"; color: Theme.muted; font { family: Theme.fontFamily; pixelSize: 10 } }

                                Flow {
                                    Layout.fillWidth: true
                                    spacing: 6

                                    readonly property var themePalette: [
                                        { key: "text", col: Theme.text },
                                        { key: "accent", col: Theme.accent },
                                        { key: "color1", col: Theme.color1 },
                                        { key: "color2", col: Theme.color2 },
                                        { key: "color3", col: Theme.color3 },
                                        { key: "color4", col: Theme.color4 },
                                        { key: "color5", col: Theme.color5 },
                                        { key: "color6", col: Theme.color6 },
                                        { key: "color7", col: Theme.color7 },
                                        { key: "color8", col: Theme.color8 },
                                        { key: "color9", col: Theme.color9 },
                                        { key: "color10", col: Theme.color10 },
                                        { key: "color11", col: Theme.color11 },
                                        { key: "color12", col: Theme.color12 },
                                        { key: "color13", col: Theme.color13 },
                                        { key: "color14", col: Theme.color14 },
                                        { key: "color15", col: Theme.color15 },
                                        { key: "background", col: Theme.background },
                                        { key: "white", col: "#ffffff" },
                                        { key: "black", col: "#000000" }
                                    ]

                                    Repeater {
                                        model: parent.themePalette

                                        delegate: Rectangle {
                                            width: 22; height: 22; radius: 11
                                            color: modelData.col
                                            border.color: (!root.stateRef.isCustomColor && root.stateRef.textColorChoice === modelData.key) ? Theme.accent : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.20)
                                            border.width: (!root.stateRef.isCustomColor && root.stateRef.textColorChoice === modelData.key) ? 2.5 : 1

                                            MouseArea {
                                                anchors.fill: parent
                                                cursorShape: Qt.PointingHandCursor
                                                onClicked: {
                                                    root.stateRef.isCustomColor = false
                                                    root.stateRef.textColorChoice = modelData.key
                                                }
                                            }
                                        }
                                    }
                                }
                            }

                            SquishySwitch {
                                label: "Ajuste Fino HSV Dinámico"
                                checked: root.stateRef.isCustomColor
                                onToggled: val => root.stateRef.isCustomColor = val
                            }

                            ColumnLayout {
                                Layout.fillWidth: true
                                visible: root.stateRef.isCustomColor
                                spacing: 8

                                // Slider Tono (Hue) con Arcoíris
                                KitchenSinkSlider {
                                    label: "Tono (Hue)"
                                    value: root.stateRef.customHue * 360
                                    from: 0; to: 360; stepSize: 1; suffix: "°"
                                    thumbCustomColor: Qt.hsva(root.stateRef.customHue, 1, 1, 1)
                                    customTrackGradient: Gradient {
                                        orientation: Gradient.Horizontal
                                        GradientStop { position: 0.00; color: "#ff0000" }
                                        GradientStop { position: 0.17; color: "#ffff00" }
                                        GradientStop { position: 0.33; color: "#00ff00" }
                                        GradientStop { position: 0.50; color: "#00ffff" }
                                        GradientStop { position: 0.67; color: "#0000ff" }
                                        GradientStop { position: 0.83; color: "#ff00ff" }
                                        GradientStop { position: 1.00; color: "#ff0000" }
                                    }
                                    onValueModified: val => { root.stateRef.customHue = val / 360.0; root.stateRef.updateHexFromHsv() }
                                }

                                // Slider Saturación reactivo
                                KitchenSinkSlider {
                                    label: "Saturación"
                                    value: root.stateRef.customSat * 100
                                    from: 0; to: 100; stepSize: 1; suffix: "%"
                                    thumbCustomColor: Qt.hsva(root.stateRef.customHue, root.stateRef.customSat, root.stateRef.customVal, 1)
                                    customTrackGradient: Gradient {
                                        orientation: Gradient.Horizontal
                                        GradientStop { position: 0.0; color: Qt.hsva(root.stateRef.customHue, 0.0, root.stateRef.customVal, 1.0) }
                                        GradientStop { position: 1.0; color: Qt.hsva(root.stateRef.customHue, 1.0, root.stateRef.customVal, 1.0) }
                                    }
                                    onValueModified: val => { root.stateRef.customSat = val / 100.0; root.stateRef.updateHexFromHsv() }
                                }

                                // Slider Brillo (Value) reactivo
                                KitchenSinkSlider {
                                    label: "Brillo (Value)"
                                    value: root.stateRef.customVal * 100
                                    from: 0; to: 100; stepSize: 1; suffix: "%"
                                    thumbCustomColor: Qt.hsva(root.stateRef.customHue, root.stateRef.customSat, root.stateRef.customVal, 1)
                                    customTrackGradient: Gradient {
                                        orientation: Gradient.Horizontal
                                        GradientStop { position: 0.0; color: "#000000" }
                                        GradientStop { position: 1.0; color: Qt.hsva(root.stateRef.customHue, root.stateRef.customSat, 1.0, 1.0) }
                                    }
                                    onValueModified: val => { root.stateRef.customVal = val / 100.0; root.stateRef.updateHexFromHsv() }
                                }
                            }
                        }

                        // ═════════════════════════════════════════════════════
                        // EFECTOS FROSTED GLASS & SOMBRAS (FORMAS Y TEXTOS)
                        // ═════════════════════════════════════════════════════
                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 12
                            visible: !root.stateRef.isMask

                            SectionDivider { label: "Frosted Glass" }

                        SquishySwitch {
                            label: "Efecto Frosted Glass (macOS)"
                            checked: root.stateRef.blurEnabled
                            onToggled: val => root.stateRef.blurEnabled = val
                        }

                        ColumnLayout {
                            Layout.fillWidth: true
                            visible: root.stateRef.blurEnabled
                            spacing: 8

                            KitchenSinkSlider {
                                label: "Intensidad del Desenfoque"
                                value: root.stateRef.blurAmount * 100
                                from: 0; to: 100; stepSize: 1; suffix: "%"
                                onValueModified: val => root.stateRef.blurAmount = val / 100.0
                            }
                            KitchenSinkSlider {
                                label: "Radio Máximo de Blur"
                                value: root.stateRef.blurMax
                                from: 8; to: 96; stepSize: 2; suffix: " px"
                                onValueModified: val => root.stateRef.blurMax = val
                            }
                            KitchenSinkSlider {
                                label: "Opacidad del Tinte de Vidrio"
                                value: root.stateRef.glassTintOpacity * 100
                                from: 0; to: 100; stepSize: 1; suffix: "%"
                                onValueModified: val => root.stateRef.glassTintOpacity = val / 100.0
                            }
                        }

                        // ═════════════════════════════════════════════════════
                        // SOMBRA PROYECTADA (DROP SHADOW)
                        // ═════════════════════════════════════════════════════
                        SectionDivider {
                            label: "Sombra Proyectada"
                            visible: !root.stateRef.isMask
                        }

                        SquishySwitch {
                            label: "Activar Sombra Proyectada"
                            visible: !root.stateRef.isMask
                            checked: root.stateRef.shadowEnabled
                            onToggled: val => root.stateRef.shadowEnabled = val
                        }

                        ColumnLayout {
                            Layout.fillWidth: true
                            visible: !root.stateRef.isMask && root.stateRef.shadowEnabled
                            spacing: 8

                            KitchenSinkSlider {
                                label: "Desplazamiento X"
                                value: root.stateRef.shadowOffsetX
                                from: -40; to: 40; stepSize: 1; suffix: " px"
                                onValueModified: val => root.stateRef.shadowOffsetX = val
                            }
                            KitchenSinkSlider {
                                label: "Desplazamiento Y"
                                value: root.stateRef.shadowOffsetY
                                from: -40; to: 40; stepSize: 1; suffix: " px"
                                onValueModified: val => root.stateRef.shadowOffsetY = val
                            }
                            KitchenSinkSlider {
                                label: "Difuminado (Blur)"
                                value: root.stateRef.shadowBlur * 100
                                from: 0; to: 100; stepSize: 1; suffix: "%"
                                onValueModified: val => root.stateRef.shadowBlur = val / 100.0
                            }

                            // Paleta de Colores de Sombra
                            ColumnLayout {
                                Layout.fillWidth: true
                                spacing: 4
                                Text { text: "Color de Sombra (Presets Pywal):"; color: Theme.muted; font { family: Theme.fontFamily; pixelSize: 10 } }

                                Flow {
                                    Layout.fillWidth: true
                                    spacing: 6

                                    readonly property var shadowPalette: [
                                        { key: "black", col: "#000000" },
                                        { key: "accent", col: Theme.accent },
                                        { key: "color1", col: Theme.color1 },
                                        { key: "color2", col: Theme.color2 },
                                        { key: "color3", col: Theme.color3 },
                                        { key: "color4", col: Theme.color4 },
                                        { key: "color7", col: Theme.color7 },
                                        { key: "white", col: "#ffffff" }
                                    ]

                                    Repeater {
                                        model: parent.shadowPalette

                                        delegate: Rectangle {
                                            width: 22; height: 22; radius: 11
                                            color: modelData.col
                                            border.color: (!root.stateRef.isCustomShadowColor && root.stateRef.shadowColorChoice === modelData.key) ? Theme.accent : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.20)
                                            border.width: (!root.stateRef.isCustomShadowColor && root.stateRef.shadowColorChoice === modelData.key) ? 2.5 : 1

                                            MouseArea {
                                                anchors.fill: parent
                                                cursorShape: Qt.PointingHandCursor
                                                onClicked: {
                                                    root.stateRef.isCustomShadowColor = false
                                                    root.stateRef.shadowColorChoice = modelData.key
                                                }
                                            }
                                        }
                                    }
                                }
                            }

                            SquishySwitch {
                                label: "Color de Sombra Personalizado HSV"
                                checked: root.stateRef.isCustomShadowColor
                                onToggled: val => root.stateRef.isCustomShadowColor = val
                            }

                            ColumnLayout {
                                Layout.fillWidth: true
                                visible: root.stateRef.isCustomShadowColor
                                spacing: 8

                                KitchenSinkSlider {
                                    label: "Tono de Sombra (Hue)"
                                    value: root.stateRef.customShadowHue * 360
                                    from: 0; to: 360; stepSize: 1; suffix: "°"
                                    thumbCustomColor: Qt.hsva(root.stateRef.customShadowHue, 1, 1, 1)
                                    customTrackGradient: Gradient {
                                        orientation: Gradient.Horizontal
                                        GradientStop { position: 0.00; color: "#ff0000" }
                                        GradientStop { position: 0.17; color: "#ffff00" }
                                        GradientStop { position: 0.33; color: "#00ff00" }
                                        GradientStop { position: 0.50; color: "#00ffff" }
                                        GradientStop { position: 0.67; color: "#0000ff" }
                                        GradientStop { position: 0.83; color: "#ff00ff" }
                                        GradientStop { position: 1.00; color: "#ff0000" }
                                    }
                                    onValueModified: val => { root.stateRef.customShadowHue = val / 360.0; root.stateRef.updateShadowHexFromHsv() }
                                }

                                KitchenSinkSlider {
                                    label: "Saturación de Sombra"
                                    value: root.stateRef.customShadowSat * 100
                                    from: 0; to: 100; stepSize: 1; suffix: "%"
                                    thumbCustomColor: Qt.hsva(root.stateRef.customShadowHue, root.stateRef.customShadowSat, root.stateRef.customShadowVal, 1)
                                    onValueModified: val => { root.stateRef.customShadowSat = val / 100.0; root.stateRef.updateShadowHexFromHsv() }
                                }

                                KitchenSinkSlider {
                                    label: "Brillo de Sombra (Value)"
                                    value: root.stateRef.customShadowVal * 100
                                    from: 0; to: 100; stepSize: 1; suffix: "%"
                                    thumbCustomColor: Qt.hsva(root.stateRef.customShadowHue, root.stateRef.customShadowSat, root.stateRef.customShadowVal, 1)
                                    onValueModified: val => { root.stateRef.customShadowVal = val / 100.0; root.stateRef.updateShadowHexFromHsv() }
                                }
                            }

                            KitchenSinkSlider {
                                label: "Opacidad de Sombra (Alpha)"
                                value: root.stateRef.customShadowAlpha * 100
                                from: 0; to: 100; stepSize: 1; suffix: "%"
                                onValueModified: val => root.stateRef.customShadowAlpha = val / 100.0
                            }
                        }
                        }
                    }
                } // end Tab 2 ColumnLayout

                    // ═════════════════════════════════════════════════════════
                    // TAB 3: GUÍAS DE CÁMARA & COMPOSICIÓN
                    // ═════════════════════════════════════════════════════════
                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 12
                        visible: root.stateRef.activeTab === 3

                        SectionDivider { label: "Guías de Composición" }

                        SquishySwitch {
                            label: "Mostrar Regla de los Tercios (3x3)"
                            checked: root.stateRef.showThirds
                            onToggled: val => root.stateRef.showThirds = val
                        }

                        SquishySwitch {
                            label: "Mostrar Eje Central (+)"
                            checked: root.stateRef.showCenter
                            onToggled: val => root.stateRef.showCenter = val
                        }

                        SquishySwitch {
                            label: "Mostrar Zona Segura (Safe Area 5%)"
                            checked: root.stateRef.showSafeZone
                            onToggled: val => root.stateRef.showSafeZone = val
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
                    }
                }
            }
        }
    }
}
