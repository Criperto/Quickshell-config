import "."
import QtQuick
import QtQuick.Controls
import QtQuick.Effects
import QtQuick.Layouts
import Quickshell
import CripertoShell 1.0

// DockManager.qml — Vista integral del Dock en ConfigApp:
//   Tab 0: Apariencia y Física (SchemaForm reutilizado)
//   Tab 1: Apps, Separadores y Stacks (ordenar pinnedApps, buscador AppService, DockStackModal)
//   Tab 2: Monitores (monitorMode, enabledMonitors y overrides por monitor)
Item {
    id: root

    property int activeTab: 0
    property string _searchQuery: ""
    property string _debouncedQuery: ""

    readonly property bool _anyModalShowing: dockStackModal.isShowing
    readonly property bool _anyModalActive: dockStackModal.modalActive
    property real _bgBlurAmount: _anyModalShowing ? 1.0 : 0.0

    Behavior on _bgBlurAmount {
        enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
        NumberAnimation { duration: 240; easing.type: Easing.OutCubic }
    }

    Timer {
        id: searchDebounce
        interval: 80
        repeat: false
        onTriggered: root._debouncedQuery = root._searchQuery.trim().toLowerCase()
    }

    function resolveIconUrl(iconName) {
        var raw = iconName ? String(iconName).trim() : ""
        if (!raw) return Theme.iconsPath + "folder.svg"
        if (raw.indexOf("file://") === 0 || raw.indexOf("image://") === 0) return raw
        if (raw.indexOf("/") === 0) return "file://" + raw
        return Theme.iconsPath + raw
    }

    function appNameForId(appId) {
        if (!appId) return ""
        var apps = AppService.apps || []
        var clean = String(appId).replace(/\.desktop$/i, "").toLowerCase()
        for (var i = 0; i < apps.length; i++) {
            var a = apps[i]
            if (!a || !a.id) continue
            if (a.id === appId || String(a.id).replace(/\.desktop$/i, "").toLowerCase() === clean) {
                return a.name || a.id
            }
        }
        return String(appId)
    }

    function stackForItemId(itemId) {
        if (!itemId || itemId.indexOf("__stack:") !== 0) return null
        var sid = itemId.substring(8)
        var stacks = DockConfig.dockStacks || []
        for (var i = 0; i < stacks.length; i++) {
            if (stacks[i] && stacks[i].id === sid) return stacks[i]
        }
        return null
    }

    readonly property var filteredApps: {
        var apps = AppService.apps || []
        var q = root._debouncedQuery
        var out = []
        for (var i = 0; i < apps.length; i++) {
            var a = apps[i]
            if (!a || !a.id) continue
            if (q !== "") {
                var n = String(a.name || "").toLowerCase()
                var idStr = String(a.id || "").toLowerCase()
                if (n.indexOf(q) === -1 && idStr.indexOf(q) === -1) continue
            }
            out.push(a)
        }
        return out
    }

    function isMonitorEnabled(screenName) {
        var list = DockConfig.enabledMonitors
        return Array.isArray(list) && list.indexOf(screenName) !== -1
    }

    function toggleMonitorEnabled(screenName) {
        if (!screenName) return
        var list = Array.isArray(DockConfig.enabledMonitors) ? DockConfig.enabledMonitors.slice() : []
        var idx = list.indexOf(screenName)
        if (idx !== -1) list.splice(idx, 1)
        else list.push(screenName)
        DockConfig.enabledMonitors = list
    }

    function screenOverride(screenName) {
        var ovs = DockConfig.monitorOverrides
        return (screenName && ovs && ovs[screenName]) ? ovs[screenName] : ({})
    }

    function hasScreenOverride(screenName) {
        var ov = screenOverride(screenName)
        return Object.keys(ov).length > 0
    }

    ColumnLayout {
        id: mainCol
        anchors.fill: parent
        spacing: 12
        enabled: !root._anyModalActive
        opacity: 1.0 - (0.55 * root._bgBlurAmount)
        layer.enabled: root._bgBlurAmount > 0.005 && HyprlandConfig.blurEnabled && !GamemodeService.gamemodeActive

        layer.effect: MultiEffect {
            autoPaddingEnabled: false
            blurEnabled: HyprlandConfig.blurEnabled && !GamemodeService.gamemodeActive
            blur: 0.78 * root._bgBlurAmount
            blurMax: HyprlandConfig.quickshellBlurMax
        }

        // Cabecera unificada
        ColumnLayout {
            Layout.fillWidth: true
            Layout.leftMargin: 10
            Layout.rightMargin: 10
            Layout.topMargin: 2
            spacing: 4

            Text {
                text: I18n.t("config.modules.dock", "Dock")
                color: Theme.text
                font { pixelSize: Theme.fontSizeDisplay; bold: true; family: Theme.fontFamilyDisplay }
            }

            Text {
                text: I18n.t("config.dock.manager_subtitle", "Apariencia, física, apps fijadas, separadores, stacks y monitores")
                color: Theme.muted
                font { pixelSize: Theme.fontSizeBodySecondary; family: Theme.fontFamily }
                Layout.fillWidth: true
                elide: Text.ElideRight
            }
        }

        // 3 Pestañas
        RowLayout {
            Layout.fillWidth: true
            Layout.leftMargin: 10
            Layout.rightMargin: 10
            spacing: 8

            SettingsTabPill {
                Layout.fillWidth: true
                label: I18n.t("config.dock.tab_appearance", "Apariencia y Física")
                active: root.activeTab === 0
                onClicked: root.activeTab = 0
            }
            SettingsTabPill {
                Layout.fillWidth: true
                label: I18n.t("config.dock.tab_apps", "Apps, Separadores y Stacks")
                active: root.activeTab === 1
                onClicked: root.activeTab = 1
            }
            SettingsTabPill {
                Layout.fillWidth: true
                label: I18n.t("config.dock.tab_monitors", "Monitores")
                active: root.activeTab === 2
                onClicked: root.activeTab = 2
            }
        }

        // Contenido por pestaña
        Item {
            Layout.fillWidth: true
            Layout.fillHeight: true

            // ── TAB 0: Apariencia y Física (SchemaForm nativo) ──
            SchemaForm {
                anchors.fill: parent
                visible: root.activeTab === 0
                moduleId: "dock"
                showHeader: false
                showFooterButtons: true
            }

            // ── TAB 1: Apps, Separadores y Stacks ──
            Loader {
                anchors.fill: parent
                active: root.activeTab === 1
                visible: active
                sourceComponent: Flickable {
                    id: appsTabFlick
                    anchors.fill: parent
                    contentWidth: width
                    contentHeight: appsTabCol.implicitHeight + 24
                    clip: true
                    boundsBehavior: Flickable.StopAtBounds
                    ScrollBar.vertical: CustomScrollBar { id: appsVbar }

                    ColumnLayout {
                        id: appsTabCol
                        x: 10
                        width: appsTabFlick.width - 20 - appsVbar.reservedSpace
                        spacing: 16

                        // Sección 1: Apps fijadas y separadores
                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 8

                            RowLayout {
                                Layout.fillWidth: true
                                spacing: 10

                                Text {
                                    text: I18n.t("config.dock.pinned_section", "Apps fijadas y separadores")
                                    color: Theme.text
                                    font { family: Theme.fontFamilyDisplay; pixelSize: Theme.fontSizeTitle; bold: true }
                                    Layout.fillWidth: true
                                }

                                SettingsActionButton {
                                    iconSource: Theme.iconsPath + "add.svg"
                                    text: I18n.t("config.dock.add_separator", "Agregar separador")
                                    btnColor: Theme.accent
                                    implicitHeight: 30
                                    fontSize: Theme.fontSizeSmall
                                    onClicked: DockConfig.addCustomSeparator()
                                }
                            }

                            Repeater {
                                model: DockConfig.pinnedApps || []

                                delegate: Rectangle {
                                    id: pinRowCard
                                    required property var modelData
                                    required property int index
                                    readonly property string itemId: String(modelData || "")
                                    readonly property bool isSeparator: itemId.indexOf("__sep__") === 0
                                    readonly property bool isLauncher: itemId === "__launcher__"
                                    readonly property bool isStack: itemId.indexOf("__stack:") === 0
                                    readonly property var stackObj: isStack ? root.stackForItemId(itemId) : null

                                    Layout.fillWidth: true
                                    implicitHeight: pinRow.implicitHeight + 16
                                    radius: 10
                                    color: "transparent"
                                    border.width: 1
                                    border.color: Theme.tint(Theme.text, 0.06)

                                    RowLayout {
                                        id: pinRow
                                        anchors { top: parent.top; left: parent.left; right: parent.right; margins: 8 }
                                        spacing: 10

                                        Item {
                                            Layout.preferredWidth: 26
                                            Layout.preferredHeight: 26
                                            Layout.alignment: Qt.AlignVCenter
                                            width: 26; height: 26

                                            Image {
                                                visible: pinRowCard.isSeparator || pinRowCard.isLauncher || pinRowCard.isStack
                                                anchors.centerIn: parent
                                                width: 18; height: 18
                                                source: pinRowCard.isSeparator
                                                    ? (Theme.iconsPath + "remove.svg")
                                                    : (pinRowCard.isLauncher
                                                        ? (Theme.iconsPath + "apps.svg")
                                                        : (pinRowCard.isStack
                                                            ? root.resolveIconUrl(pinRowCard.stackObj ? pinRowCard.stackObj.icon : "folder.svg")
                                                            : ""))
                                                sourceSize: Qt.size(18, 18)
                                                fillMode: Image.PreserveAspectFit
                                                layer.enabled: pinRowCard.isSeparator || pinRowCard.isLauncher || pinRowCard.isStack
                                                layer.effect: MultiEffect {
                                                    colorization: 1.0
                                                    colorizationColor: pinRowCard.isSeparator
                                                        ? Theme.muted
                                                        : (pinRowCard.isStack ? Theme.accent : Theme.text)
                                                }
                                            }

                                            AppIcon {
                                                visible: !pinRowCard.isSeparator && !pinRowCard.isLauncher && !pinRowCard.isStack
                                                anchors.fill: parent
                                                appClass: (!pinRowCard.isSeparator && !pinRowCard.isLauncher && !pinRowCard.isStack)
                                                    ? pinRowCard.itemId
                                                    : ""
                                            }
                                        }

                                        Text {
                                            Layout.fillWidth: true
                                            text: pinRowCard.isSeparator
                                                ? I18n.t("config.dock.separator_label", "Separador")
                                                : (pinRowCard.isLauncher
                                                    ? I18n.t("config.dock.launcher_btn_label", "Lanzador de aplicaciones")
                                                    : (pinRowCard.isStack
                                                        ? ((pinRowCard.stackObj && pinRowCard.stackObj.label) ? pinRowCard.stackObj.label : "Stack")
                                                        : root.appNameForId(pinRowCard.itemId)))
                                            color: pinRowCard.isSeparator ? Theme.muted : Theme.text
                                            font { family: Theme.fontFamily; pixelSize: Theme.fontSizeBodySecondary; bold: !pinRowCard.isSeparator }
                                            elide: Text.ElideRight
                                        }

                                        SettingsActionButton {
                                            text: "↑"
                                            active: pinRowCard.index > 0
                                            btnColor: Theme.accent
                                            implicitHeight: 28
                                            horizontalPadding: 10
                                            fontSize: Theme.fontSizeSmall
                                            onClicked: DockConfig.movePinnedIndex(pinRowCard.index, pinRowCard.index - 1)
                                        }

                                        SettingsActionButton {
                                            text: "↓"
                                            active: pinRowCard.index < (DockConfig.pinnedApps ? DockConfig.pinnedApps.length - 1 : 0)
                                            btnColor: Theme.accent
                                            implicitHeight: 28
                                            horizontalPadding: 10
                                            fontSize: Theme.fontSizeSmall
                                            onClicked: DockConfig.movePinnedIndex(pinRowCard.index, pinRowCard.index + 1)
                                        }

                                        SettingsActionButton {
                                            text: I18n.t("common.actions.remove", "Quitar")
                                            btnColor: Theme.danger
                                            implicitHeight: 28
                                            horizontalPadding: 10
                                            fontSize: Theme.fontSizeSmall
                                            onClicked: DockConfig.unpin(pinRowCard.itemId)
                                        }
                                    }
                                }
                            }
                        }

                        // Sección 2: Buscador de apps para fijar en 1 clic
                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 8

                            Text {
                                text: I18n.t("config.dock.pin_apps_section", "Fijar aplicaciones")
                                color: Theme.text
                                font { family: Theme.fontFamilyDisplay; pixelSize: Theme.fontSizeTitle; bold: true }
                            }

                            QsSearchField {
                                Layout.fillWidth: true
                                placeholderText: I18n.t("config.dock.search_apps", "Buscar aplicación para fijar...")
                                onTextChanged: {
                                    root._searchQuery = text
                                    searchDebounce.restart()
                                }
                            }

                            Rectangle {
                                Layout.fillWidth: true
                                Layout.preferredHeight: 360
                                clip: true
                                radius: 10
                                color: "transparent"
                                border.width: 1
                                border.color: Theme.tint(Theme.text, 0.08)

                                ListView {
                                    id: appSearchList
                                    anchors.fill: parent
                                    anchors.margins: 6
                                    clip: true
                                    spacing: 4
                                    boundsBehavior: Flickable.StopAtBounds
                                    model: root.filteredApps
                                    ScrollBar.vertical: CustomScrollBar { id: searchVbar }

                                    delegate: Rectangle {
                                        id: appSearchCard
                                        required property var modelData
                                        readonly property string appId: (modelData && modelData.id) ? String(modelData.id) : ""
                                        readonly property string appName: (modelData && modelData.name) ? String(modelData.name) : appId
                                        readonly property bool pinned: DockConfig.isPinned(appId)

                                        width: appSearchList.width - searchVbar.reservedSpace
                                        height: Math.max(46, appSearchRow.implicitHeight + 14)
                                        radius: 10
                                        color: "transparent"
                                        border.width: 1
                                        border.color: Theme.tint(Theme.text, 0.06)

                                        RowLayout {
                                            id: appSearchRow
                                            anchors {
                                                verticalCenter: parent.verticalCenter
                                                left: parent.left
                                                right: parent.right
                                                leftMargin: 8
                                                rightMargin: 8
                                            }
                                            spacing: 10

                                            AppIcon {
                                                Layout.preferredWidth: 26
                                                Layout.preferredHeight: 26
                                                Layout.alignment: Qt.AlignVCenter
                                                appClass: appSearchCard.appId
                                            }

                                            ColumnLayout {
                                                Layout.fillWidth: true
                                                Layout.alignment: Qt.AlignVCenter
                                                spacing: 1

                                                Text {
                                                    text: appSearchCard.appName
                                                    color: Theme.text
                                                    font { family: Theme.fontFamily; pixelSize: Theme.fontSizeBodySecondary; bold: true }
                                                    elide: Text.ElideRight
                                                    Layout.fillWidth: true
                                                }

                                                Text {
                                                    text: appSearchCard.appId
                                                    color: Theme.muted
                                                    font { family: Theme.fontFamilyMonospace; pixelSize: Theme.fontSizeSmall }
                                                    elide: Text.ElideRight
                                                    Layout.fillWidth: true
                                                }
                                            }

                                            SettingsActionButton {
                                                Layout.alignment: Qt.AlignVCenter
                                                text: appSearchCard.pinned
                                                    ? I18n.t("config.dock.pinned_badge", "Fijada")
                                                    : I18n.t("config.dock.pin_btn", "+ Fijar")
                                                btnColor: appSearchCard.pinned ? Theme.muted : Theme.success
                                                active: !appSearchCard.pinned
                                                implicitHeight: 28
                                                horizontalPadding: 10
                                                fontSize: Theme.fontSizeSmall
                                                onClicked: DockConfig.pin(appSearchCard.appId)
                                            }
                                        }
                                    }
                                }

                                Text {
                                    visible: appSearchList.count === 0
                                    anchors.centerIn: parent
                                    width: parent.width - 24
                                    horizontalAlignment: Text.AlignHCenter
                                    wrapMode: Text.WordWrap
                                    text: I18n.t("config.dock.search_empty", "No se encontraron aplicaciones.")
                                    color: Theme.muted
                                    font { family: Theme.fontFamily; pixelSize: Theme.fontSizeBodySecondary }
                                }
                            }
                        }

                        // Sección 3: Stacks (Carpetas y Grupos)
                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 8

                            RowLayout {
                                Layout.fillWidth: true
                                spacing: 10

                                Text {
                                    text: I18n.t("config.dock.stacks_section", "Stacks (Carpetas y Grupos)")
                                    color: Theme.text
                                    font { family: Theme.fontFamilyDisplay; pixelSize: Theme.fontSizeTitle; bold: true }
                                    Layout.fillWidth: true
                                }

                                SettingsActionButton {
                                    id: newStackBtn
                                    iconSource: Theme.iconsPath + "add.svg"
                                    text: I18n.t("config.dock.new_stack", "Nuevo Stack")
                                    btnColor: Theme.accent
                                    implicitHeight: 30
                                    fontSize: Theme.fontSizeSmall
                                    onClicked: dockStackModal.openNew(newStackBtn)
                                }
                            }

                            Text {
                                visible: (DockConfig.dockStacks || []).length === 0
                                text: I18n.t("config.dock.stacks_empty", "No hay stacks configurados todavía.")
                                color: Theme.muted
                                font { family: Theme.fontFamily; pixelSize: Theme.fontSizeSmall }
                            }

                            Repeater {
                                model: DockConfig.dockStacks || []

                                delegate: Rectangle {
                                    id: stackCard
                                    required property var modelData

                                    Layout.fillWidth: true
                                    implicitHeight: stackRow.implicitHeight + 18
                                    radius: 10
                                    color: "transparent"
                                    border.width: 1
                                    border.color: Theme.tint(Theme.text, 0.06)

                                    RowLayout {
                                        id: stackRow
                                        anchors { top: parent.top; left: parent.left; right: parent.right; margins: 9 }
                                        spacing: 12

                                        Item {
                                            width: 28; height: 28

                                            Image {
                                                anchors.centerIn: parent
                                                width: 18; height: 18
                                                source: root.resolveIconUrl(stackCard.modelData.icon)
                                                sourceSize: Qt.size(18, 18)
                                                fillMode: Image.PreserveAspectFit
                                                layer.enabled: root.visible
                                                layer.effect: MultiEffect {
                                                    colorization: 1.0
                                                    colorizationColor: Theme.text
                                                }
                                            }
                                        }

                                        ColumnLayout {
                                            Layout.fillWidth: true
                                            spacing: 2

                                            Text {
                                                text: stackCard.modelData.label || "Stack"
                                                color: Theme.text
                                                font { family: Theme.fontFamily; pixelSize: Theme.fontSizeBody; bold: true }
                                                elide: Text.ElideRight
                                                Layout.fillWidth: true
                                            }

                                            Text {
                                                text: stackCard.modelData.type === "group"
                                                    ? (I18n.t("config.dock.stack_type_group", "Grupo") + " · " + (stackCard.modelData.apps ? stackCard.modelData.apps.length : 0) + " apps")
                                                    : (I18n.t("config.dock.stack_type_folder", "Carpeta") + " · " + (stackCard.modelData.path || "~"))
                                                color: Theme.muted
                                                font { family: Theme.fontFamily; pixelSize: Theme.fontSizeSmall }
                                                elide: Text.ElideRight
                                                Layout.fillWidth: true
                                            }
                                        }

                                        SettingsActionButton {
                                            id: editStackBtn
                                            text: I18n.t("common.actions.edit", "Editar")
                                            btnColor: Theme.accent
                                            implicitHeight: 28
                                            horizontalPadding: 10
                                            fontSize: Theme.fontSizeSmall
                                            onClicked: dockStackModal.openEdit(stackCard.modelData, editStackBtn)
                                        }

                                        SettingsActionButton {
                                            text: I18n.t("common.actions.delete", "Eliminar")
                                            btnColor: Theme.danger
                                            implicitHeight: 28
                                            horizontalPadding: 10
                                            fontSize: Theme.fontSizeSmall
                                            onClicked: DockConfig.removeStack(stackCard.modelData.id)
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }

            // ── TAB 2: Monitores ──
            Loader {
                anchors.fill: parent
                active: root.activeTab === 2
                visible: active
                sourceComponent: Flickable {
                    id: monTabFlick
                    anchors.fill: parent
                    contentWidth: width
                    contentHeight: monTabCol.implicitHeight + 24
                    clip: true
                    boundsBehavior: Flickable.StopAtBounds
                    ScrollBar.vertical: CustomScrollBar { id: monVbar }

                    ColumnLayout {
                        id: monTabCol
                        x: 10
                        width: monTabFlick.width - 20 - monVbar.reservedSpace
                        spacing: 14

                        SettingsSegmentedPicker {
                            Layout.fillWidth: true
                            title: I18n.t("config.dock.monitor_mode", "Modo de monitores")
                            comment: I18n.t("config.dock.monitor_mode_desc", "Elegí en qué pantallas se muestra el dock")
                            values: ["all", "primary", "selected"]
                            labels: [
                                I18n.t("config.monitors.all", "Todos"),
                                I18n.t("config.monitors.primary", "Principal"),
                                I18n.t("config.monitors.selected", "Seleccionados")
                            ]
                            currentValue: DockConfig.monitorMode
                            onSelected: val => DockConfig.monitorMode = val
                        }

                        // Chips de monitores habilitados
                        ColumnLayout {
                            Layout.fillWidth: true
                            visible: DockConfig.monitorMode === "selected"
                            spacing: 8

                            Text {
                                text: I18n.t("config.monitors.enabled_chips", "Monitores activos")
                                color: Theme.text
                                font { family: Theme.fontFamily; pixelSize: Theme.fontSizeBodySecondary; bold: true }
                            }

                            Flow {
                                Layout.fillWidth: true
                                spacing: 8

                                Repeater {
                                    model: (Quickshell.screens && Quickshell.screens.length > 0) ? Quickshell.screens : []

                                    delegate: SettingsTabPill {
                                        required property var modelData
                                        readonly property string screenName: modelData ? modelData.name : ""
                                        width: Math.max(110, screenName.length * 8 + 48)
                                        label: screenName
                                        active: root.isMonitorEnabled(screenName)
                                        onClicked: root.toggleMonitorEnabled(screenName)
                                    }
                                }
                            }
                        }

                        // Overrides por monitor
                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 10

                            Text {
                                text: I18n.t("config.monitors.overrides_title", "Ajustes por monitor")
                                color: Theme.text
                                font { family: Theme.fontFamilyDisplay; pixelSize: Theme.fontSizeTitle; bold: true }
                            }

                            Repeater {
                                model: (Quickshell.screens && Quickshell.screens.length > 0) ? Quickshell.screens : []

                                delegate: Rectangle {
                                    id: ovCard
                                    required property var modelData
                                    readonly property string screenName: modelData ? modelData.name : ""
                                    readonly property var ov: root.screenOverride(screenName)
                                    readonly property bool hasOv: root.hasScreenOverride(screenName)

                                    Layout.fillWidth: true
                                    implicitHeight: ovCol.implicitHeight + 20
                                    radius: 10
                                    color: "transparent"
                                    border.width: 1
                                    border.color: Theme.tint(Theme.text, 0.08)

                                    ColumnLayout {
                                        id: ovCol
                                        anchors { top: parent.top; left: parent.left; right: parent.right; margins: 10 }
                                        spacing: 8

                                        RowLayout {
                                            Layout.fillWidth: true
                                            spacing: 10

                                            Text {
                                                text: ovCard.screenName + (ovCard.modelData ? (" (" + ovCard.modelData.width + "×" + ovCard.modelData.height + ")") : "")
                                                color: Theme.text
                                                font { family: Theme.fontFamily; pixelSize: Theme.fontSizeBody; bold: true }
                                                Layout.fillWidth: true
                                            }

                                            SettingsSwitch {
                                                checked: ovCard.ov.enabled !== false
                                                onToggled: val => DockConfig.setMonitorOverride(ovCard.screenName, { enabled: val })
                                            }

                                            SettingsActionButton {
                                                visible: ovCard.hasOv
                                                text: I18n.t("common.actions.reset", "Restaurar")
                                                btnColor: Theme.muted
                                                implicitHeight: 28
                                                horizontalPadding: 10
                                                fontSize: Theme.fontSizeSmall
                                                onClicked: DockConfig.clearMonitorOverride(ovCard.screenName)
                                            }
                                        }

                                        SettingsSegmentedPicker {
                                            Layout.fillWidth: true
                                            title: I18n.t("config.dock.override_style", "Estilo")
                                            values: ["", "floating", "attached", "panel"]
                                            labels: [
                                                I18n.t("common.global", "Global"),
                                                I18n.t("config.dock.style_floating", "Flotante"),
                                                I18n.t("config.dock.style_attached", "Pegado"),
                                                I18n.t("config.dock.style_panel", "Panel")
                                            ]
                                            currentValue: ovCard.ov.dockStyle || ""
                                            onSelected: val => {
                                                if (val === "") {
                                                    var copy = Object.assign({}, ovCard.ov)
                                                    delete copy.dockStyle
                                                    if (Object.keys(copy).length === 0) DockConfig.clearMonitorOverride(ovCard.screenName)
                                                    else {
                                                        DockConfig.clearMonitorOverride(ovCard.screenName)
                                                        DockConfig.setMonitorOverride(ovCard.screenName, copy)
                                                    }
                                                } else {
                                                    DockConfig.setMonitorOverride(ovCard.screenName, { dockStyle: val })
                                                }
                                            }
                                        }

                                        SettingsSegmentedPicker {
                                            Layout.fillWidth: true
                                            title: I18n.t("config.dock.override_position", "Posición")
                                            values: ["", "bottom", "top", "left", "right"]
                                            labels: [
                                                I18n.t("common.global", "Global"),
                                                I18n.t("config.dock.pos_bottom", "Abajo"),
                                                I18n.t("config.dock.pos_top", "Arriba"),
                                                I18n.t("config.dock.pos_left", "Izq"),
                                                I18n.t("config.dock.pos_right", "Der")
                                            ]
                                            currentValue: ovCard.ov.position || ""
                                            onSelected: val => {
                                                if (val === "") {
                                                    var copy = Object.assign({}, ovCard.ov)
                                                    delete copy.position
                                                    if (Object.keys(copy).length === 0) DockConfig.clearMonitorOverride(ovCard.screenName)
                                                    else {
                                                        DockConfig.clearMonitorOverride(ovCard.screenName)
                                                        DockConfig.setMonitorOverride(ovCard.screenName, copy)
                                                    }
                                                } else {
                                                    DockConfig.setMonitorOverride(ovCard.screenName, { position: val })
                                                }
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    DockStackModal {
        id: dockStackModal
    }
}
