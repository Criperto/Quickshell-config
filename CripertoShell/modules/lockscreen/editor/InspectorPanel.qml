import QtQuick
import QtQuick.Layouts
import QtQuick.Controls
import QtQuick.Effects
import Quickshell
import CripertoShell 1.0
import "controls"
import "inspector"

Item {
    id: root

    required property var stateRef
    property Item underLayer: null
    property var wallpaperItem: null
    property string wallpaperPath: ""
    property real screenWidth: 1920
    property real screenHeight: 1080
    property string screenName: ""
    property bool isGlobalParallaxEnabled: true
    readonly property bool isCurrentLocked: {
        if (!root.stateRef || !root.stateRef.selectedObject) return false
        if (root.stateRef.selectedObject.locked) return true
        if (root.stateRef.selectedObject.groupId) {
            var grp = root.stateRef.getObjectById(root.stateRef.selectedObject.groupId)
            if (grp && grp.locked) return true
        }
        return false
    }

    // Tooltip flotante global del panel inspector (fuera de layouts para evitar recortes)
    property string activeTooltipText: ""
    property real activeTooltipGlobalX: 0
    property real activeTooltipGlobalY: 0
    property bool activeTooltipVisible: false
    onVisibleChanged: if (!visible) activeTooltipVisible = false


    width: Math.min(340, Math.max(296, Math.round(root.screenWidth * 0.22)))
    height: Math.min(760, Math.max(440, Math.round((root.screenHeight - 96) * 0.85)))

    visible: root.stateRef ? (root.stateRef.panelVisible && root.stateRef.hudVisible) : false

    // ─────────────────────────────────────────────────────────────────────────
    // COMPONENTES DE DISEÑO BASADOS EN CONFIGAPP & KITCHEN-SINK-V2
    // ─────────────────────────────────────────────────────────────────────────



    readonly property real wallpaperX: root.wallpaperItem ? root.wallpaperItem.x : 0
    readonly property real wallpaperY: root.wallpaperItem ? root.wallpaperItem.y : 0
    readonly property real wallpaperW: root.wallpaperItem ? root.wallpaperItem.width : root.screenWidth
    readonly property real wallpaperH: root.wallpaperItem ? root.wallpaperItem.height : root.screenHeight
    readonly property bool isSelectedWallpaperMask: !!(root.stateRef && root.stateRef.selectedObject && root.stateRef.selectedObject.type === "wallpaper_mask")

    // ─────────────────────────────────────────────────────────────────────────
    // 2. CONTENEDOR PRINCIPAL DEL PANEL INSPECTOR
    // ─────────────────────────────────────────────────────────────────────────
    Rectangle {
        id: panelCard
        anchors.fill: parent
        radius: 14
        color: Qt.hsva(Theme.surface.hsvHue,
                       Math.min(1, Theme.surface.hsvSaturation),
                       Math.min(1, Theme.surface.hsvValue + 0.05),
                       1.0)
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
            anchors.margins: 10
            spacing: 8

            // ── Header del Inspector ─────────────────────────────────────────
            RowLayout {
                Layout.fillWidth: true
                spacing: 6

                Rectangle {
                    width: 7; height: 7; radius: 3.5
                    color: Theme.accent
                }

                Text {
                    text: "Editor de Lockscreen"
                    color: Theme.text
                    font { family: Theme.fontFamily; pixelSize: 11; bold: true }
                    Layout.fillWidth: true
                    elide: Text.ElideRight
                }

                Text {
                    text: root.stateRef.selectedObject ? (root.stateRef.selectedObject.name || "Elemento") : "Sin Selección"
                    color: Theme.accent
                    font { family: Theme.fontFamily; pixelSize: 10; bold: true }
                    elide: Text.ElideRight
                    Layout.maximumWidth: 100
                }

                Rectangle {
                    visible: root.stateRef.selectedObjectIds && root.stateRef.selectedObjectIds.length > 1
                    height: 15; radius: 7.5
                    implicitWidth: multiTxt.implicitWidth + 8
                    color: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.18)
                    Text {
                        id: multiTxt
                        anchors.centerIn: parent
                        text: "+" + ((root.stateRef.selectedObjectIds ? root.stateRef.selectedObjectIds.length : 1) - 1) + " más"
                        color: Theme.accent
                        font { family: Theme.fontFamily; pixelSize: 9; bold: true }
                    }
                }

                // Botón Modo Preview [F8]
                Rectangle {
                    height: 20; radius: 5
                    implicitWidth: prevBtnRow.implicitWidth + 10
                    color: (root.stateRef && root.stateRef.passwordTestingActive) ? Theme.accent : (prevBtnHov.hovered ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.25) : Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.12))
                    border.color: Theme.accent
                    border.width: 1

                    RowLayout {
                        id: prevBtnRow
                        anchors.centerIn: parent
                        spacing: 4
                        Image {
                            width: 10; height: 10
                            source: Theme.iconsPath + "play.svg"
                            sourceSize: Qt.size(10, 10)
                            layer.enabled: true
                            layer.effect: MultiEffect {
                                colorization: 1.0
                                colorizationColor: (root.stateRef && root.stateRef.passwordTestingActive) ? Theme.surface : Theme.accent
                            }
                        }
                        Text {
                            text: (root.stateRef && root.stateRef.passwordTestingActive) ? "Preview" : "Preview"
                            color: (root.stateRef && root.stateRef.passwordTestingActive) ? Theme.surface : Theme.accent
                            font { family: Theme.fontFamily; pixelSize: 9; bold: true }
                        }
                    }

                    HoverHandler {
                        id: prevBtnHov
                        onHoveredChanged: {
                            if (hovered) {
                                var p = prevBtnRow.mapToItem(root, prevBtnRow.width / 2, 0)
                                root.activeTooltipGlobalX = p.x
                                root.activeTooltipGlobalY = p.y
                                root.activeTooltipText = (root.stateRef && root.stateRef.passwordTestingActive) ? "Desactivar Preview [F8]" : "Activar Modo Preview [F8] (Interactivo)"
                                root.activeTooltipVisible = true
                            } else {
                                root.activeTooltipVisible = false
                            }
                        }
                    }

                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            if (root.stateRef) {
                                root.stateRef.passwordTestingActive = !root.stateRef.passwordTestingActive
                            }
                        }
                    }
                }

                Rectangle {
                    width: 20; height: 20; radius: 5
                    color: closeHover.hovered ? Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.15) : "transparent"
                    Image {
                        anchors.centerIn: parent
                        width: 11; height: 11
                        source: Theme.iconsPath + "close.svg"
                        sourceSize: Qt.size(11, 11)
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

            // ── Barra Rápida de Herramientas (Deshacer, Rehacer y Alineación) ───
            Rectangle {
                id: quickActionToolbar
                Layout.fillWidth: true
                height: 26
                radius: 6
                color: Qt.hsva(Theme.surface.hsvHue, Theme.surface.hsvSaturation, Theme.surface.hsvValue - 0.03, 0.40)
                border.color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.08)
                border.width: 1

                RowLayout {
                    anchors.fill: parent
                    anchors.margins: 2
                    spacing: 1

                    // Componente de botón de herramienta compacto
                    component ToolBtn: Rectangle {
                        id: tbRoot
                        property string iconName: ""
                        property string tooltipText: ""
                        property bool toolEnabled: true
                        signal triggered()

                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        radius: 4
                        color: tbHov.hovered && toolEnabled ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.20) : "transparent"
                        opacity: toolEnabled ? 1.0 : 0.28

                        Image {
                            anchors.centerIn: parent
                            width: 12
                            height: 12
                            source: Theme.iconsPath + tbRoot.iconName
                            sourceSize: Qt.size(12, 12)
                            layer.enabled: true
                            layer.effect: MultiEffect {
                                colorization: 1.0
                                colorizationColor: tbHov.hovered && tbRoot.toolEnabled ? Theme.accent : Theme.text
                            }
                        }

                        HoverHandler {
                            id: tbHov
                            onHoveredChanged: {
                                if (hovered && tbRoot.tooltipText !== "") {
                                    var p = tbRoot.mapToItem(root, tbRoot.width / 2, 0)
                                    root.activeTooltipGlobalX = p.x
                                    root.activeTooltipGlobalY = p.y
                                    root.activeTooltipText = tbRoot.tooltipText
                                    root.activeTooltipVisible = true
                                } else if (!hovered && root.activeTooltipText === tbRoot.tooltipText) {
                                    root.activeTooltipVisible = false
                                }
                            }
                        }

                        MouseArea {
                            anchors.fill: parent
                            cursorShape: tbRoot.toolEnabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                            enabled: tbRoot.toolEnabled
                            onClicked: tbRoot.triggered()
                        }
                    }

                    // 1. Deshacer
                    ToolBtn {
                        iconName: "undo.svg"
                        tooltipText: "Deshacer (Ctrl+Z)"
                        toolEnabled: root.stateRef.canUndo
                        onTriggered: root.stateRef.undo()
                    }

                    // 2. Rehacer
                    ToolBtn {
                        iconName: "redo.svg"
                        tooltipText: "Rehacer (Ctrl+Y / Ctrl+Shift+Z)"
                        toolEnabled: root.stateRef.canRedo
                        onTriggered: root.stateRef.redo()
                    }

                    // Separador 1
                    Rectangle {
                        width: 1
                        Layout.fillHeight: true
                        Layout.topMargin: 4
                        Layout.bottomMargin: 4
                        color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.12)
                    }

                    // 3. Alinear Izquierda
                    ToolBtn {
                        iconName: "align-horizontal-left.svg"
                        tooltipText: "Alinear a la izquierda"
                        toolEnabled: root.stateRef.selectedObject !== null && !root.isCurrentLocked && !root.isSelectedWallpaperMask
                        onTriggered: root.stateRef.alignSelectedObjects("left")
                    }

                    // 4. Centrar Horizontal
                    ToolBtn {
                        iconName: "align-horizontal-center.svg"
                        tooltipText: "Centrar horizontalmente"
                        toolEnabled: root.stateRef.selectedObject !== null && !root.isCurrentLocked && !root.isSelectedWallpaperMask
                        onTriggered: root.stateRef.alignSelectedObjects("center_h")
                    }

                    // 5. Alinear Derecha
                    ToolBtn {
                        iconName: "align-horizontal-right.svg"
                        tooltipText: "Alinear a la derecha"
                        toolEnabled: root.stateRef.selectedObject !== null && !root.isCurrentLocked && !root.isSelectedWallpaperMask
                        onTriggered: root.stateRef.alignSelectedObjects("right")
                    }

                    // 6. Alinear Arriba
                    ToolBtn {
                        iconName: "align-vertical-top.svg"
                        tooltipText: "Alinear arriba"
                        toolEnabled: root.stateRef.selectedObject !== null && !root.isCurrentLocked && !root.isSelectedWallpaperMask
                        onTriggered: root.stateRef.alignSelectedObjects("top")
                    }

                    // 7. Centrar Vertical
                    ToolBtn {
                        iconName: "align-vertical-center.svg"
                        tooltipText: "Centrar verticalmente"
                        toolEnabled: root.stateRef.selectedObject !== null && !root.isCurrentLocked && !root.isSelectedWallpaperMask
                        onTriggered: root.stateRef.alignSelectedObjects("center_v")
                    }

                    // 8. Alinear Abajo
                    ToolBtn {
                        iconName: "align-vertical-bottom.svg"
                        tooltipText: "Alinear abajo"
                        toolEnabled: root.stateRef.selectedObject !== null && !root.isCurrentLocked && !root.isSelectedWallpaperMask
                        onTriggered: root.stateRef.alignSelectedObjects("bottom")
                    }

                    // Separador 2
                    Rectangle {
                        width: 1
                        Layout.fillHeight: true
                        Layout.topMargin: 4
                        Layout.bottomMargin: 4
                        color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.12)
                    }

                    // 9. Distribuir Horizontal
                    ToolBtn {
                        iconName: "distribute-horizontal.svg"
                        tooltipText: "Distribuir espacio horizontal (3+ capas)"
                        toolEnabled: root.stateRef.selectedObjectIds && root.stateRef.selectedObjectIds.length >= 3 && !root.isCurrentLocked
                        onTriggered: root.stateRef.alignSelectedObjects("distribute_h")
                    }

                    // 10. Distribuir Vertical
                    ToolBtn {
                        iconName: "distribute-vertical.svg"
                        tooltipText: "Distribuir espacio vertical (3+ capas)"
                        toolEnabled: root.stateRef.selectedObjectIds && root.stateRef.selectedObjectIds.length >= 3 && !root.isCurrentLocked
                        onTriggered: root.stateRef.alignSelectedObjects("distribute_v")
                    }
                }
            }

            // Banner de Bloqueo si la capa seleccionada está bloqueada
            Rectangle {
                Layout.fillWidth: true
                height: 28
                radius: 6
                color: Qt.hsva(Theme.warning.hsvHue, Theme.warning.hsvSaturation, Theme.warning.hsvValue, 0.14)
                border.color: Theme.warning
                border.width: 1
                visible: root.isCurrentLocked

                RowLayout {
                    anchors.centerIn: parent
                    spacing: 6
                    Image {
                        width: 12
                        height: 12
                        source: Theme.iconsPath + "lock.svg"
                        sourceSize: Qt.size(12, 12)
                        layer.enabled: true
                        layer.effect: MultiEffect { colorization: 1.0; colorizationColor: Theme.warning }
                    }
                    Text {
                        text: "Capa bloqueada: protegida contra edición"
                        color: Theme.warning
                        font { family: Theme.fontFamily; pixelSize: 10; bold: true }
                    }
                }
            }

            // ── Tabs Segmentados Estilo ConfigApp.qml (con Cápsula Fluida) ─────
            Rectangle {
                id: tabNavContainer
                Layout.fillWidth: true
                height: 28
                radius: 6
                color: Qt.hsva(Theme.surface.hsvHue, Theme.surface.hsvSaturation, Theme.surface.hsvValue - 0.03, 0.40)
                border.color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.08)
                border.width: 1

                property var tabs: [
                    { label: "Presets", icon: "folder.svg" },
                    { label: "Transform", icon: "center-focus.svg" },
                    { label: "Estilo", icon: "adjust.svg" },
                    { label: "Estados", icon: "activity.svg" },
                    { label: "Guías", icon: "table.svg" }
                ]

                // Cápsula activa deslizante fluida
                Rectangle {
                    id: tabSliderIndicator
                    z: 1
                    y: 2
                    height: 24
                    radius: 5
                    width: tabNavContainer.width > 4 ? (tabNavContainer.width - 4) / tabNavContainer.tabs.length : 50
                    x: 2 + (root.stateRef ? root.stateRef.activeTab : 0) * width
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
                    anchors.margins: 2
                    spacing: 0
                    z: 2

                    Repeater {
                        model: tabNavContainer.tabs

                        delegate: Rectangle {
                            id: tabDelegateRoot
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            color: "transparent"

                            readonly property bool isActive: root.stateRef ? (root.stateRef.activeTab === index) : false

                            RowLayout {
                                width: Math.min(implicitWidth, tabDelegateRoot.width - 6)
                                anchors.centerIn: parent
                                spacing: 3

                                Image {
                                    Layout.alignment: Qt.AlignVCenter
                                    Layout.preferredWidth: 12
                                    Layout.preferredHeight: 12
                                    source: Theme.iconsPath + modelData.icon
                                    sourceSize: Qt.size(12, 12)
                                    layer.enabled: true
                                    layer.effect: MultiEffect {
                                        colorization: 1.0
                                        colorizationColor: tabDelegateRoot.isActive ? Theme.accent : Theme.muted
                                    }
                                }

                                Item {
                                    id: tabTextClip
                                    Layout.fillWidth: true
                                    Layout.alignment: Qt.AlignVCenter
                                    implicitWidth: tabLabelA.implicitWidth
                                    height: tabLabelA.implicitHeight
                                    clip: true

                                    readonly property bool overflows: tabLabelA.implicitWidth > tabTextClip.width
                                    readonly property real gap: 16
                                    readonly property real stride: tabLabelA.implicitWidth + gap
                                    property real offset: 0

                                    SequentialAnimation on offset {
                                        running: tabTextClip.overflows && (tabDelegateRoot.isActive || tabMA.containsMouse) && Theme.animationsEnabled && !GamemodeService.gamemodeActive
                                        loops: Animation.Infinite
                                        PauseAnimation { duration: 1200 }
                                        NumberAnimation {
                                            from: 0; to: -tabTextClip.stride
                                            duration: Math.max(1200, tabTextClip.stride * 18)
                                            easing.type: Easing.Linear
                                        }
                                    }

                                    Connections {
                                        target: tabMA
                                        function onContainsMouseChanged() {
                                            if (!tabMA.containsMouse && !tabDelegateRoot.isActive)
                                                tabTextClip.offset = 0
                                        }
                                    }

                                    Connections {
                                        target: tabDelegateRoot
                                        function onIsActiveChanged() {
                                            if (!tabDelegateRoot.isActive && !tabMA.containsMouse)
                                                tabTextClip.offset = 0
                                        }
                                    }

                                    Text {
                                        id: tabLabelA
                                        x: tabTextClip.overflows ? tabTextClip.offset : 0
                                        anchors.verticalCenter: parent.verticalCenter
                                        text: modelData.label
                                        color: tabDelegateRoot.isActive ? Theme.accent : Theme.muted
                                        font { family: Theme.fontFamily; pixelSize: 10; bold: tabDelegateRoot.isActive }
                                        onTextChanged: tabTextClip.offset = 0
                                    }

                                    Text {
                                        x: tabTextClip.offset + tabTextClip.stride
                                        anchors.verticalCenter: parent.verticalCenter
                                        visible: tabTextClip.overflows
                                        text: tabLabelA.text
                                        color: tabLabelA.color
                                        font: tabLabelA.font
                                    }
                                }
                            }

                            MouseArea {
                                id: tabMA
                                anchors.fill: parent
                                hoverEnabled: true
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
                    spacing: 8

                    Loader {
                        id: activeTabLoader
                        Layout.fillWidth: true
                        sourceComponent: {
                            var tab = root.stateRef ? root.stateRef.activeTab : 1
                            if (tab === 0) return compPresetsTab
                            if (tab === 1) return compTransformTab
                            if (tab === 2) return compStyleTab
                            if (tab === 3) return compStateSimTab
                            if (tab === 4) return compGuidesTab
                            return compTransformTab
                        }
                    }

                    Component {
                        id: compPresetsTab
                        PresetsTab {
                            stateRef: root.stateRef
                        }
                    }

                    Component {
                        id: compTransformTab
                        TransformTab {
                            stateRef: root.stateRef
                            screenWidth: root.screenWidth
                            screenHeight: root.screenHeight
                            isCurrentLocked: root.isCurrentLocked
                        }
                    }

                    Component {
                        id: compStyleTab
                        StyleTab {
                            stateRef: root.stateRef
                            isCurrentLocked: root.isCurrentLocked
                            isGlobalParallaxEnabled: root.isGlobalParallaxEnabled
                            screenName: root.screenName
                            wallpaperPath: root.wallpaperPath
                        }
                    }

                    Component {
                        id: compStateSimTab
                        StateSimTab {
                            stateRef: root.stateRef
                        }
                    }

                    Component {
                        id: compGuidesTab
                        GuidesTab {
                            stateRef: root.stateRef
                        }
                    }
                }
            }
        }
    }

    // ─────────────────────────────────────────────────────────────────────────
    // TOOLTIP FLOTANTE GLOBAL (Fuera de los layouts para evitar recortes)
    // ─────────────────────────────────────────────────────────────────────────
    Rectangle {
        id: globalInspectorTooltip
        visible: root.activeTooltipVisible && root.activeTooltipText !== ""
        z: 99999
        x: Math.max(8, Math.min(root.width - width - 8, root.activeTooltipGlobalX - width / 2))
        y: Math.max(8, root.activeTooltipGlobalY - height - 6)
        implicitWidth: gTipTxt.implicitWidth + 18
        height: 26
        radius: 6
        color: Qt.hsva(Theme.surface.hsvHue, Theme.surface.hsvSaturation, Theme.surface.hsvValue - 0.08, 0.98)
        border.color: Theme.accent
        border.width: 1

        layer.enabled: true
        layer.effect: MultiEffect {
            shadowEnabled: true
            shadowColor: "#80000000"
            shadowBlur: 0.4
            shadowVerticalOffset: 2
        }

        Text {
            id: gTipTxt
            anchors.centerIn: parent
            text: root.activeTooltipText
            color: Theme.text
            font { family: Theme.fontFamily; pixelSize: 11; bold: true }
        }
    }
}
