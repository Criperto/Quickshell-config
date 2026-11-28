import QtQuick
import QtQuick.Layouts
import QtQuick.Effects
import CripertoShell 1.0
import ".."
import "./inspector"
import "./controls"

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

    width: Math.min(344, Math.max(255, Math.round(root.screenWidth * 0.245)))
    height: Math.min(680, Math.max(300, Math.round(root.screenHeight - 96)))

    visible: root.stateRef ? (root.stateRef.panelVisible && root.stateRef.hudVisible) : false

    readonly property var selObj: root.stateRef ? root.stateRef.selectedObject : null
    readonly property bool hasSelection: selObj !== null
    readonly property bool isSelectedWallpaperMask: selObj ? (selObj.type === "wallpaper_mask") : false
    readonly property bool isCurrentLocked: {
        if (!root.stateRef || !selObj) return false
        if (selObj.locked === true) return true
        var gid = selObj.groupId
        var guard = 0
        while (gid && guard++ < 16) {
            var g = root.stateRef.getObjectById ? root.stateRef.getObjectById(gid) : null
            if (!g) break
            if (g.locked === true) return true
            gid = g.groupId
        }
        return false
    }

    readonly property string utilityMode: root.stateRef ? (root.stateRef.inspectorUtilityMode || "") : "presets"
    readonly property bool showingUtility: (utilityMode !== "") || !hasSelection
    readonly property string effectiveUtilityMode: utilityMode !== "" ? utilityMode : "presets"
    readonly property int objTab: root.stateRef ? root.stateRef.activeObjectTab : 0

    readonly property bool hasDynamicConfig: {
        if (!root.stateRef || !selObj) return false
        if (root.stateRef.visibleCondition && String(root.stateRef.visibleCondition).trim() !== "") return true
        if (root.stateRef.expressions && Object.keys(root.stateRef.expressions).length > 0) return true
        if (root.stateRef.motion && Object.keys(root.stateRef.motion).length > 0) return true
        var hb = root.stateRef.hitbox
        var ac = root.stateRef.actions
        return Boolean((hb && hb.enabled) || (ac && Object.keys(ac).length > 0))
    }

    // Tooltip flotante de toolbar / acciones
    property string activeToolTip: ""
    property real activeToolTipX: 0
    property real activeToolTipY: 0
    property bool activeToolTipVisible: false

    function showTooltip(tip, item) {
        if (!tip || !item) return
        var pt = item.mapToItem(root, item.width / 2, item.height)
        activeToolTip = tip
        activeToolTipX = pt.x
        activeToolTipY = pt.y + 6
        activeToolTipVisible = true
    }

    function hideTooltip() {
        activeToolTipVisible = false
    }

    Rectangle {
        id: inspectorShadowBg
        anchors.fill: parent
        z: -1
        radius: 14
        color: Qt.hsva(Theme.surface.hsvHue,
                       Math.min(1, Theme.surface.hsvSaturation),
                       Math.min(1, Theme.surface.hsvValue + 0.05),
                       1.0)
        border.color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.12)
        border.width: 1

        layer.enabled: root.visible && !GamemodeService.gamemodeActive
        layer.effect: MultiEffect {
            shadowEnabled: true
            shadowColor: "#80000000"
            shadowBlur: 0.7
            shadowVerticalOffset: 8
        }
    }

    Item {
        id: inspectorCard
        anchors.fill: parent

        // Captura clics internos para no propagar al lienzo
        MouseArea {
            anchors.fill: parent
            acceptedButtons: Qt.LeftButton | Qt.RightButton
            onClicked: mouse => mouse.accepted = true
        }

        ColumnLayout {
            anchors {
                fill: parent
                margins: 10
            }
            spacing: 8

            // =================================================================
            // CABECERA NIVEL 1: Título + Utilidades Globales + Cerrar
            // =================================================================
            RowLayout {
                Layout.fillWidth: true
                spacing: 6

                Rectangle {
                    width: 7; height: 7; radius: 3.5
                    color: (root.stateRef && root.stateRef.hasUnsavedChanges) ? Theme.warning : Theme.accent
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 0

                    Text {
                        text: {
                            if (root.showingUtility) {
                                if (root.effectiveUtilityMode === "simulator") return I18n.t("lockscreen.editor.inspector_ui.sim_title", "State Simulator")
                                if (root.effectiveUtilityMode === "canvas") return I18n.t("lockscreen.editor.inspector_ui.guides_title", "Canvas & Guides")
                                return I18n.t("lockscreen.editor.inspector_ui.presets_title", "Lockscreen Presets")
                            }
                            return root.selObj ? (root.selObj.name || root.selObj.type) : I18n.t("lockscreen.editor.inspector", "Inspector")
                        }
                        color: Theme.text
                        font { family: Theme.fontFamily; pixelSize: 12; bold: true }
                        elide: Text.ElideRight
                        Layout.fillWidth: true
                    }

                    Text {
                        visible: !root.showingUtility && root.selObj !== null
                        text: root.selObj ? ((root.selObj.type || "widget") + (root.isCurrentLocked ? I18n.t("lockscreen.editor.inspector_ui.locked_suffix", " · Locked") : "")) : ""
                        color: root.isCurrentLocked ? Theme.warning : Theme.muted
                        font { family: Theme.fontFamily; pixelSize: 9 }
                        elide: Text.ElideRight
                        Layout.fillWidth: true
                    }
                }

                // Tira compacta de utilidades globales: [Presets | Sim | Lienzo]
                Rectangle {
                    height: 26
                    implicitWidth: utilRow.implicitWidth + 4
                    radius: 7
                    color: Qt.hsva(Theme.surface.hsvHue, Theme.surface.hsvSaturation, Math.max(0, Theme.surface.hsvValue - 0.05), 0.85)
                    border.color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.10)
                    border.width: 1

                    RowLayout {
                        id: utilRow
                        anchors.centerIn: parent
                        spacing: 2

                        component UtilBtn: Rectangle {
                            id: ub
                            required property string modeId
                            required property string iconName
                            required property string tipText
                            readonly property bool isCur: root.showingUtility && root.effectiveUtilityMode === modeId
                            width: 24; height: 22; radius: 5
                            color: isCur ? Theme.accent : (ubHov.hovered ? Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.12) : "transparent")
                            HoverHandler {
                                id: ubHov
                                onHoveredChanged: hovered ? root.showTooltip(ub.tipText, ub) : root.hideTooltip()
                            }
                            Image {
                                anchors.centerIn: parent
                                width: 12; height: 12
                                source: Theme.iconsPath + ub.iconName
                                sourceSize: Qt.size(12, 12)
                                layer.enabled: root.visible && !GamemodeService.gamemodeActive
                                layer.effect: MultiEffect { colorization: 1.0; colorizationColor: ub.isCur ? Theme.surface : Theme.text }
                            }
                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    if (!root.stateRef) return
                                    if (ub.isCur && root.hasSelection) {
                                        root.stateRef.inspectorUtilityMode = ""
                                    } else {
                                        root.stateRef.inspectorUtilityMode = ub.modeId
                                    }
                                }
                            }
                        }

                        UtilBtn { modeId: "presets"; iconName: "folder.svg"; tipText: I18n.t("lockscreen.editor.inspector_ui.presets_tab_tt", "Screen presets") }
                        UtilBtn { modeId: "simulator"; iconName: "apps.svg"; tipText: I18n.t("lockscreen.editor.inspector_ui.sim_tab_tt", "LockEnv Variables Simulator") }
                        UtilBtn { modeId: "canvas"; iconName: "center-focus.svg"; tipText: I18n.t("lockscreen.editor.inspector_ui.guides_tab_tt", "Guides, snapping and framing") }
                    }
                }

                // Cerrar panel (F4)
                Rectangle {
                    width: 24; height: 24; radius: 6
                    color: closeHov.hovered ? Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.14) : "transparent"
                    HoverHandler {
                        id: closeHov
                        onHoveredChanged: hovered ? root.showTooltip(I18n.t("lockscreen.editor.inspector_ui.hide_tt", "Hide Inspector (F4)"), this) : root.hideTooltip()
                    }
                    Image {
                        anchors.centerIn: parent
                        width: 11; height: 11
                        source: Theme.iconsPath + "close.svg"
                        sourceSize: Qt.size(11, 11)
                        layer.enabled: root.visible && !GamemodeService.gamemodeActive
                        layer.effect: MultiEffect { colorization: 1.0; colorizationColor: Theme.muted }
                    }
                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: if (root.stateRef) root.stateRef.panelVisible = false
                    }
                }
            }

            // =================================================================
            // BANNER DE VOLVER AL OBJETO (si está viendo utilidad con selección)
            // =================================================================
            Rectangle {
                visible: root.showingUtility && root.hasSelection
                Layout.fillWidth: true
                height: 28
                radius: 7
                color: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.14)
                border.color: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.45)
                border.width: 1

                RowLayout {
                    anchors { fill: parent; leftMargin: 8; rightMargin: 8 }
                    spacing: 6

                    Image {
                        width: 11; height: 11
                        source: Theme.iconsPath + "chevron-left.svg"
                        sourceSize: Qt.size(11, 11)
                        layer.enabled: root.visible && !GamemodeService.gamemodeActive
                        layer.effect: MultiEffect { colorization: 1.0; colorizationColor: Theme.accent }
                    }
                    Text {
                        text: I18n.t("lockscreen.editor.inspector_ui.edit_prefix", "Edit: ") + (root.selObj ? (root.selObj.name || root.selObj.type) : "")
                        color: Theme.accent
                        font { family: Theme.fontFamily; pixelSize: 10; bold: true }
                        elide: Text.ElideRight
                        Layout.fillWidth: true
                    }
                }
                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: if (root.stateRef) root.stateRef.inspectorUtilityMode = ""
                }
            }

            // =================================================================
            // NIVEL 2: PESTAÑAS DE OBJETO [ Diseño | Efectos | Dinámico ]
            // =================================================================
            Rectangle {
                id: objTabBar
                visible: !root.showingUtility && root.hasSelection
                Layout.fillWidth: true
                height: 32
                radius: 9
                color: Qt.hsva(Theme.surface.hsvHue, Theme.surface.hsvSaturation, Math.max(0, Theme.surface.hsvValue - 0.05), 0.72)
                border.color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.09)
                border.width: 1

                readonly property real tabW: (width - 6) / 3

                // Píldora activa animada
                Rectangle {
                    y: 3
                    height: parent.height - 6
                    width: objTabBar.tabW
                    x: 3 + root.objTab * objTabBar.tabW
                    radius: 6
                    color: Theme.accent
                    Behavior on x {
                        enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                        NumberAnimation { duration: 150; easing.type: Easing.OutCubic }
                    }
                }

                Row {
                    anchors { fill: parent; margins: 3 }
                    spacing: 0

                    Repeater {
                        model: [
                            { idx: 0, label: I18n.t("lockscreen.editor.inspector_ui.tab_design", "Design"),   icon: "edit.svg" },
                            { idx: 1, label: I18n.t("lockscreen.editor.inspector_ui.tab_effects", "Effects"),  icon: "adjust.svg" },
                            { idx: 2, label: I18n.t("lockscreen.editor.inspector_ui.tab_dynamic", "Dynamic"), icon: "code-blocks.svg" }
                        ]
                        delegate: Item {
                            required property var modelData
                            readonly property bool isCur: root.objTab === modelData.idx
                            width: objTabBar.tabW
                            height: parent.height

                            Row {
                                anchors.centerIn: parent
                                spacing: 5

                                Image {
                                    anchors.verticalCenter: parent.verticalCenter
                                    width: 12; height: 12
                                    source: Theme.iconsPath + modelData.icon
                                    sourceSize: Qt.size(12, 12)
                                    layer.enabled: root.visible && !GamemodeService.gamemodeActive
                                    layer.effect: MultiEffect {
                                        colorization: 1.0
                                        colorizationColor: isCur ? Theme.surface : Theme.muted
                                    }
                                }

                                Text {
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: modelData.label
                                    color: isCur ? Theme.surface : Theme.text
                                    font { family: Theme.fontFamily; pixelSize: 10; bold: isCur }
                                }

                                Rectangle {
                                    visible: modelData.idx === 2 && root.hasDynamicConfig
                                    anchors.verticalCenter: parent.verticalCenter
                                    width: 5; height: 5; radius: 2.5
                                    color: isCur ? Theme.surface : Theme.accent
                                }
                            }

                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: if (root.stateRef) root.stateRef.activeObjectTab = modelData.idx
                            }
                        }
                    }
                }
            }

            // Banner Bloqueado
            Rectangle {
                visible: !root.showingUtility && root.isCurrentLocked
                Layout.fillWidth: true
                height: 28
                radius: 7
                color: Qt.hsva(Theme.warning.hsvHue, Theme.warning.hsvSaturation, Theme.warning.hsvValue, 0.14)
                border.color: Theme.warning
                border.width: 1
                RowLayout {
                    anchors { fill: parent; leftMargin: 8; rightMargin: 8 }
                    spacing: 6
                    Image {
                        width: 12; height: 12
                        source: Theme.iconsPath + "lock.svg"
                        sourceSize: Qt.size(12, 12)
                        layer.enabled: root.visible && !GamemodeService.gamemodeActive
                        layer.effect: MultiEffect { colorization: 1.0; colorizationColor: Theme.warning }
                    }
                    Text {
                        text: I18n.t("lockscreen.editor.inspector_ui.locked_banner", "Locked layer (unlock in Layers)")
                        color: Theme.warning
                        font { family: Theme.fontFamily; pixelSize: 10; bold: true }
                        Layout.fillWidth: true
                    }
                }
            }

            // =================================================================
            // CONTENIDO DESLIZABLE PRINCIPAL (Con CustomScrollBar)
            // =================================================================
            Item {
                Layout.fillWidth: true
                Layout.fillHeight: true

                Flickable {
                    id: inspFlick
                    anchors.fill: parent
                    contentWidth: width - inspVbar.reservedSpace
                    contentHeight: inspContentCol.implicitHeight
                    clip: true
                    boundsBehavior: Flickable.StopAtBounds

                    CustomScrollBar {
                        id: inspVbar
                        flickable: inspFlick
                    }

                    ColumnLayout {
                        id: inspContentCol
                        width: inspFlick.contentWidth
                        spacing: 8

                        // Utilidades Globales (carga perezosa por pestaña activa)
                        Loader {
                            id: presetsTabLoader
                            Layout.fillWidth: true
                            Layout.preferredHeight: item ? item.implicitHeight : 0
                            active: root.visible && root.showingUtility && root.effectiveUtilityMode === "presets"
                            visible: active
                            sourceComponent: Component {
                                PresetsTab {
                                    width: presetsTabLoader.width
                                    stateRef: root.stateRef
                                }
                            }
                        }
                        Loader {
                            id: stateSimTabLoader
                            Layout.fillWidth: true
                            Layout.preferredHeight: item ? item.implicitHeight : 0
                            active: root.visible && root.showingUtility && root.effectiveUtilityMode === "simulator"
                            visible: active
                            sourceComponent: Component {
                                StateSimTab {
                                    width: stateSimTabLoader.width
                                    stateRef: root.stateRef
                                }
                            }
                        }
                        Loader {
                            id: guidesTabLoader
                            Layout.fillWidth: true
                            Layout.preferredHeight: item ? item.implicitHeight : 0
                            active: root.visible && root.showingUtility && root.effectiveUtilityMode === "canvas"
                            visible: active
                            sourceComponent: Component {
                                GuidesTab {
                                    width: guidesTabLoader.width
                                    stateRef: root.stateRef
                                }
                            }
                        }

                        // Pestañas de Objeto (carga perezosa por pestaña activa)
                        Loader {
                            id: objectDesignTabLoader
                            Layout.fillWidth: true
                            Layout.preferredHeight: item ? item.implicitHeight : 0
                            active: root.visible && !root.showingUtility && root.hasSelection && root.objTab === 0
                            visible: active
                            sourceComponent: Component {
                                ObjectDesignTab {
                                    width: objectDesignTabLoader.width
                                    stateRef: root.stateRef
                                    screenWidth: root.screenWidth
                                    screenHeight: root.screenHeight
                                    isCurrentLocked: root.isCurrentLocked
                                    screenName: root.screenName
                                    wallpaperPath: root.wallpaperPath
                                }
                            }
                        }
                        Loader {
                            id: objectEffectsTabLoader
                            Layout.fillWidth: true
                            Layout.preferredHeight: item ? item.implicitHeight : 0
                            active: root.visible && !root.showingUtility && root.hasSelection && root.objTab === 1
                            visible: active
                            sourceComponent: Component {
                                ObjectEffectsTab {
                                    width: objectEffectsTabLoader.width
                                    stateRef: root.stateRef
                                    screenWidth: root.screenWidth
                                    screenHeight: root.screenHeight
                                    isCurrentLocked: root.isCurrentLocked
                                    isGlobalParallaxEnabled: root.isGlobalParallaxEnabled
                                }
                            }
                        }
                        Loader {
                            id: objectDynamicTabLoader
                            Layout.fillWidth: true
                            Layout.preferredHeight: item ? item.implicitHeight : 0
                            active: root.visible && !root.showingUtility && root.hasSelection && root.objTab === 2
                            visible: active
                            sourceComponent: Component {
                                ObjectDynamicTab {
                                    width: objectDynamicTabLoader.width
                                    stateRef: root.stateRef
                                    isCurrentLocked: root.isCurrentLocked
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    // Tooltip flotante de toolbar
    Rectangle {
        visible: root.activeToolTipVisible && root.activeToolTip !== ""
        z: 99999
        x: Math.max(8, Math.min(root.width - width - 8, root.activeToolTipX - width / 2))
        y: Math.max(8, root.activeToolTipY)
        implicitWidth: tipTxt.implicitWidth + 14
        height: 22
        radius: 5
        color: Qt.hsva(Theme.surface.hsvHue, Theme.surface.hsvSaturation, Math.max(0, Theme.surface.hsvValue - 0.08), 0.96)
        border.color: Theme.accent
        border.width: 1

        Text {
            id: tipTxt
            anchors.centerIn: parent
            text: root.activeToolTip
            color: Theme.text
            font { family: Theme.fontFamily; pixelSize: 9; bold: true }
        }
    }
}
