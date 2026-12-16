import QtQuick
import QtQuick.Layouts
import QtQuick.Controls
import QtQuick.Effects
import Quickshell
import Quickshell.Widgets
import Quickshell.Services.SystemTray
import CripertoShell 1.0

Item {
    id: root

    required property var panelRoot
    required property var morphingCard

    property var currentApp: null
    property var navStack: []
    property bool slideForward: true
    property string initialAppKey: ""
    property var externalMenuHeightEstimator: null
    property bool _viewAnimEnabled: true

    readonly property bool isScrollbarActive: customSb ? customSb.isShowing : false

    Component.onCompleted: {
        if (initialAppKey !== "") {
            openAppByKey(initialAppKey, true)
        }
    }

    function _allTrayItems() {
        return (SystemTray.items && SystemTray.items.values) ? SystemTray.items.values : []
    }

    function findAppByKey(key) {
        var k = (key !== undefined && key !== null) ? key.toString().trim() : ""
        if (k === "") return null
        var items = _allTrayItems()
        if (items.length === 0) return null

        if (k.indexOf("__idx:") === 0) {
            var idx = parseInt(k.slice(6), 10)
            if (!isNaN(idx) && idx >= 0 && idx < items.length) {
                return items[idx]
            }
            return null
        }

        var lower = k.toLowerCase()
        var i, it
        for (i = 0; i < items.length; i++) {
            it = items[i]
            if (it && (it.id || "").toString().trim() === k) return it
        }
        for (i = 0; i < items.length; i++) {
            it = items[i]
            if (!it) continue
            var idLow = (it.id || "").toString().trim().toLowerCase()
            var titleLow = (it.title || "").toString().trim().toLowerCase()
            var tipLow = (it.tooltipTitle || "").toString().trim().toLowerCase()
            if (idLow === lower || titleLow === lower || tipLow === lower) return it
        }
        for (i = 0; i < items.length; i++) {
            it = items[i]
            if (!it) continue
            var idSub = (it.id || "").toString().toLowerCase()
            var titleSub = (it.title || "").toString().toLowerCase()
            var tipSub = (it.tooltipTitle || "").toString().toLowerCase()
            if (idSub.indexOf(lower) !== -1 || titleSub.indexOf(lower) !== -1 || tipSub.indexOf(lower) !== -1)
                return it
        }
        return null
    }

    function isAppMatchKey(app, key) {
        if (!app || !key || key === "") return false
        return findAppByKey(key) === app
    }

    function openAppByKey(key, immediate) {
        var target = findAppByKey(key)
        if (!target) return false
        if (immediate) {
            if (currentApp === target && navStack.length === 0) return true
            // Evita cruzar visualmente la grilla de íconos al abrir directo en una app
            _viewAnimEnabled = false
            currentApp = target
            navStack = []
            slideForward = true
            menuSlideAnim.stop()
            menuColumn.animX = 0
            menuColumn.animOpacity = 1
            Qt.callLater(function() {
                if (root) root._viewAnimEnabled = true
            })
            return true
        }
        if (currentApp === target && navStack.length === 0) return true
        pushApp(target)
        return true
    }

    Connections {
        target: SystemTray.items
        function onValuesChanged() {
            if (!root.currentApp) return
            if (root._allTrayItems().indexOf(root.currentApp) === -1) {
                root.resetView(true)
            }
        }
    }

    function _triggerSlide() {
        if (Theme.animationsEnabled && !GamemodeService.gamemodeActive) {
            menuSlideAnim.restart()
        } else {
            menuSlideAnim.stop()
            menuColumn.animX = 0
            menuColumn.animOpacity = 1
        }
    }

    function pushApp(app) {
        slideForward = true
        currentApp = app
        navStack = []
        _triggerSlide()
    }

    function pushSubmenu(entry) {
        slideForward = true
        var s = navStack.slice()
        s.push(entry)
        navStack = s
        _triggerSlide()
    }

    function popSubmenu() {
        slideForward = false
        if (navStack.length > 0) {
            var s = navStack.slice(0, navStack.length - 1)
            navStack = s
            _triggerSlide()
        } else {
            currentApp = null
            if (panelRoot && "requestedTrayApp" in panelRoot)
                panelRoot.requestedTrayApp = ""
        }
    }

    function resetView(animate) {
        if (!animate) {
            _viewAnimEnabled = false
            Qt.callLater(function() {
                if (root) root._viewAnimEnabled = true
            })
        }
        menuSlideAnim.stop()
        menuColumn.animX = 0
        menuColumn.animOpacity = 1
        currentApp = null
        navStack = []
        slideForward = true
        if (panelRoot && "requestedTrayApp" in panelRoot)
            panelRoot.requestedTrayApp = ""
    }

    readonly property real targetCardWidth: (morphingCard && morphingCard.expandedWidth > 0)
        ? morphingCard.expandedWidth
        : ((panelRoot && panelRoot.width > 0) ? Math.max(300, panelRoot.width - 32) : 388)
    readonly property real panelHeightBudget: (panelRoot && panelRoot.height > 0) ? panelRoot.height : 900
    readonly property real topBaseHeight: (panelRoot && panelRoot.topSectionHeight > 0) ? panelRoot.topSectionHeight : 220
    readonly property real headerHeight: trayHeader.implicitHeight > 0 ? trayHeader.implicitHeight : 32
    readonly property real chromeHeight: headerHeight
        + (currentApp !== null ? (trayDivider.implicitHeight + mainLayout.spacing * 2) : mainLayout.spacing)
        + 28
    readonly property int emptyMenuH: 52
    readonly property int menuChildrenEstimate: {
        var targetModel = root.navStack.length > 0 ? subMenuOpener.children : menuOpener.children
        var vals = (targetModel && targetModel.values) ? targetModel.values : []
        if (vals.length === 0) return 0
        var h = 0
        for (var i = 0; i < vals.length; i++) {
            var c = vals[i]
            h += (c && c.isSeparator) ? 9 : 36
        }
        return h + Math.max(0, vals.length - 1) * 4 + 4
    }
    readonly property int prewarmedMenuEstimate: (root.navStack.length === 0 && menuChildrenEstimate === 0 && root.currentApp && externalMenuHeightEstimator)
        ? externalMenuHeightEstimator(root.currentApp)
        : 0
    readonly property int menuRawH: {
        var measured = menuColumn.implicitHeight > 0 ? Math.ceil(menuColumn.implicitHeight) + 4 : 0
        var best = Math.max(measured, menuChildrenEstimate, prewarmedMenuEstimate)
        return best > 0 ? best : emptyMenuH
    }
    readonly property real maxExpandedCardHeight: Math.max(400, panelHeightBudget - 32)
    readonly property real maxMenuViewportH: Math.max(120, maxExpandedCardHeight - chromeHeight)
    readonly property real neededMenuCardHeight: chromeHeight + menuRawH
    readonly property real compactMenuMaxCardHeight: Math.max(topBaseHeight, Math.min(Math.floor(panelHeightBudget * 0.42), panelHeightBudget - 220))
    readonly property bool needsFullExpand: currentApp !== null && neededMenuCardHeight > compactMenuMaxCardHeight
    readonly property real targetCardHeight: needsFullExpand
        ? maxExpandedCardHeight
        : Math.max(topBaseHeight, chromeHeight + (currentApp !== null ? menuRawH : contentContainer.gridContentH))

    implicitHeight: mainLayout.implicitHeight + 28

    // Controladores DBus Menu Opener
    QsMenuOpener {
        id: menuOpener
        menu: root.currentApp ? root.currentApp.menu : null
    }

    QsMenuOpener {
        id: subMenuOpener
        menu: root.navStack.length > 0 ? root.navStack[root.navStack.length - 1] : null
    }

    // Refresco periódico de información dinámica DBusMenu mientras la app esté abierta
    Timer {
        id: dbusRefreshTimer
        interval: 5000
        repeat: true
        running: root.currentApp !== null && root.visible && (root.Window.window ? root.Window.window.visible : false)
        onTriggered: {
            var targetMenu = root.navStack.length > 0
                ? root.navStack[root.navStack.length - 1]
                : (root.currentApp ? root.currentApp.menu : null);
            if (targetMenu && typeof targetMenu.updateLayout === "function") {
                targetMenu.updateLayout();
            } else if (targetMenu && typeof targetMenu.sendOpened === "function") {
                targetMenu.sendOpened();
            }
        }
    }

    ColumnLayout {
        id: mainLayout
        spacing: 10
        x: 14
        y: 14
        width: Math.max(240, root.targetCardWidth - 28)
        height: Math.max(120, root.targetCardHeight - 28)

        // Encabezado
        SubmenuHeader {
            id: trayHeader
            contentColor: Theme.text
            backRadius: 10
            backIconSize: 16
            backBgColor: Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.10)
            backHoverColor: Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.16)
            backPressColor: Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.22)
            animateBack: true
            title: {
                if (root.currentApp === null) {
                    return I18n.t("applets.tray.title", "System tray")
                } else if (root.navStack.length > 0) {
                    var lastNav = root.navStack[root.navStack.length - 1]
                    return lastNav.text || lastNav.label || root.currentApp.title
                } else {
                    return root.currentApp.title || root.currentApp.tooltipTitle || I18n.t("applets.tray.app_fallback", "Application")
                }
            }
            titlePixelSize: Theme.fontSizeSubheading
            onBackClicked: {
                if (root.currentApp !== null) {
                    root.popSubmenu()
                } else if (root.panelRoot && typeof root.panelRoot.closeTrayMenu === "function") {
                    root.panelRoot.closeTrayMenu()
                }
            }
        }

        // Línea divisoria (solo dentro del menú de una app; la vista inicial de íconos queda limpia)
        Rectangle {
            id: trayDivider
            visible: root.currentApp !== null
            Layout.fillWidth: true
            Layout.preferredHeight: 1
            implicitHeight: 1
            color: Theme.text
            opacity: 0.15
        }

        // Contenedor de vistas con desplazamiento lateral (slide)
        Item {
            id: contentContainer
            Layout.fillWidth: true
            Layout.fillHeight: true
            readonly property int iconCount: SystemTray.items.values ? SystemTray.items.values.length : 0
            readonly property int emptyH: Math.max(52, emptyTrayText.implicitHeight + 18)
            readonly property int gridH: Math.max(iconGridView.tileSize + 18, Math.ceil(iconFlow.implicitHeight) + 8)
            readonly property int maxGridH: Math.max(160, Math.floor(root.panelHeightBudget * 0.42))
            readonly property int gridContentH: iconCount === 0 ? emptyH : Math.min(maxGridH, gridH)
            implicitHeight: root.currentApp !== null
                ? Math.min(root.menuRawH, root.maxMenuViewportH)
                : gridContentH
            Layout.minimumHeight: (root.currentApp !== null && root.needsFullExpand) ? 160 : implicitHeight
            clip: true

            // Vista 1: cuadrícula de íconos (izq a der, arriba a abajo)
            Item {
                id: iconGridView
                anchors.fill: parent
                property real slideX: root.currentApp === null ? 0 : -35
                opacity: root.currentApp === null ? 1 : 0
                visible: opacity > 0
                enabled: root.currentApp === null

                transform: Translate { x: iconGridView.slideX }

                Behavior on slideX {
                    enabled: root._viewAnimEnabled && Theme.animationsEnabled && !GamemodeService.gamemodeActive
                    NumberAnimation { duration: 240; easing.type: Easing.OutCubic }
                }
                Behavior on opacity {
                    enabled: root._viewAnimEnabled && Theme.animationsEnabled && !GamemodeService.gamemodeActive
                    NumberAnimation { duration: 220; easing.type: Easing.OutCubic }
                }

                readonly property int tileSize: SidePanelConfig.trayTileSize

                Flickable {
                    anchors.fill: parent
                    contentWidth: width
                    contentHeight: iconFlow.implicitHeight + 8
                    interactive: contentHeight > height
                    clip: true
                    boundsBehavior: Flickable.StopAtBounds

                    Flow {
                        id: iconFlow
                        x: 2
                        y: Math.min(24, Math.max(4, Math.round((parent.height - implicitHeight) * 0.35)))
                        width: Math.max(100, parent.width - 4)
                        spacing: 8

                    Repeater {
                        model: SystemTray.items.values

                        delegate: Item {
                            width: iconGridView.tileSize + 10
                            height: iconGridView.tileSize + 10

                            // Tile Cuadrado Dinámico
                            Rectangle {
                                id: tileBg
                                width: iconGridView.tileSize
                                height: iconGridView.tileSize
                                anchors.centerIn: parent
                                radius: Math.round(iconGridView.tileSize * 0.27)
                                color: tileMa.containsPress
                                    ? Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.18)
                                    : (tileMa.containsMouse ? Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.10) : Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.05))

                                Image {
                                    anchors.centerIn: parent
                                    width: Math.round(iconGridView.tileSize * 0.5)
                                    height: width
                                    source: modelData ? (modelData.icon || (modelData.iconName && IconResolver.hasIcon(modelData.iconName) ? ("image://icon/" + modelData.iconName) : "")) : ""
                                    sourceSize: Qt.size(width, height)
                                }

                                MouseArea {
                                    id: tileMa
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    acceptedButtons: Qt.LeftButton | Qt.RightButton
                                    onClicked: (mouse) => {
                                        mouse.accepted = true
                                        if (!modelData) return
                                        if (mouse.button === Qt.RightButton || modelData.onlyMenu || (modelData.hasMenu && typeof modelData.activate !== "function")) {
                                            root.pushApp(modelData)
                                        } else {
                                            if (typeof modelData.activate === "function") {
                                                modelData.activate(0, 0)
                                            } else if (modelData.hasMenu) {
                                                root.pushApp(modelData)
                                            }
                                        }
                                    }
                                }

                                Behavior on color {
                                    enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                                    ColorAnimation { duration: 120 }
                                }
                            }
                        }
                    }
                    }
                }

                // Estado Vacío
                Text {
                    id: emptyTrayText
                    visible: SystemTray.items.values.length === 0
                    anchors.centerIn: parent
                    text: I18n.t("applets.tray.empty", "No background applications")
                    color: Theme.muted
                    font {
                        family: Theme.fontFamily
                        pixelSize: Theme.fontSizeBody
                    }
                }
            }

            // Vista 2: lista de menú con transición horizontal
            ScrollView {
                id: menuScrollView
                anchors.fill: parent
                contentWidth: availableWidth
                property real slideX: root.currentApp !== null ? 0 : 35
                opacity: root.currentApp !== null ? 1 : 0
                visible: opacity > 0
                enabled: root.currentApp !== null

                transform: Translate { x: menuScrollView.slideX }

                Behavior on slideX {
                    enabled: root._viewAnimEnabled && Theme.animationsEnabled && !GamemodeService.gamemodeActive
                    NumberAnimation { duration: 240; easing.type: Easing.OutCubic }
                }
                Behavior on opacity {
                    enabled: root._viewAnimEnabled && Theme.animationsEnabled && !GamemodeService.gamemodeActive
                    NumberAnimation { duration: 220; easing.type: Easing.OutCubic }
                }

                ScrollBar.horizontal.policy: ScrollBar.AlwaysOff
                ScrollBar.vertical: CustomScrollBar {
                    id: customSb
                }

                Column {
                    id: menuColumn
                    width: menuScrollView.width - customSb.reservedSpace
                    spacing: 4

                    // Animación de entrada/salida lateral de contenido al navegar submenús
                    property real animX: 0
                    property real animOpacity: 1
                    transform: Translate { x: menuColumn.animX }
                    opacity: menuColumn.animOpacity

                    ParallelAnimation {
                        id: menuSlideAnim

                        NumberAnimation {
                            target: menuColumn
                            property: "animX"
                            from: root.slideForward ? 30 : -30
                            to: 0
                            duration: 200
                            easing.type: Easing.OutCubic
                        }
                        NumberAnimation {
                            target: menuColumn
                            property: "animOpacity"
                            from: 0
                            to: 1
                            duration: 180
                            easing.type: Easing.OutCubic
                        }
                    }

                    Repeater {
                        model: root.navStack.length > 0 ? subMenuOpener.children : menuOpener.children

                        delegate: Item {
                            required property var modelData

                            // Submenú DBus activo si tiene sub-elementos (hasChildren)
                            readonly property bool isSubmenu: Boolean(modelData && modelData.hasChildren)
                            readonly property bool isSep: Boolean(modelData && modelData.isSeparator)
                            readonly property bool itemEnabled: Boolean(modelData && modelData.enabled)

                            width: menuColumn.width
                            height: isSep ? 9 : 36

                            // Separador
                            Rectangle {
                                visible: isSep
                                height: 1
                                color: Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.12)
                                anchors {
                                    left: parent.left
                                    right: parent.right
                                    leftMargin: 8
                                    rightMargin: 8
                                    verticalCenter: parent.verticalCenter
                                }
                            }

                            // Opción de menú
                            Rectangle {
                                id: itemBg
                                visible: !isSep
                                anchors.fill: parent
                                radius: 8
                                color: itemMa.containsPress
                                    ? Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.30)
                                    : (itemMa.containsMouse && itemEnabled
                                        ? Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.15)
                                        : "transparent")

                                RowLayout {
                                    anchors.fill: parent
                                    anchors.leftMargin: 10
                                    anchors.rightMargin: 10
                                    spacing: 8

                                    Text {
                                        text: modelData ? (modelData.text || modelData.label || "") : ""
                                        color: itemEnabled ? Theme.text : Theme.muted
                                        Layout.fillWidth: true
                                        elide: Text.ElideRight
                                        font {
                                            family: Theme.fontFamily
                                            pixelSize: Theme.fontSizeBody
                                            bold: isSubmenu
                                        }
                                    }

                                    Image {
                                        visible: isSubmenu
                                        width: 14
                                        height: 14
                                        source: Theme.iconsPath + "chevron-right.svg"
                                        sourceSize: Qt.size(14, 14)
                                        layer.enabled: visible && root.visible
                                        layer.effect: MultiEffect {
                                            colorization: 1
                                            colorizationColor: Theme.muted
                                        }
                                    }
                                }

                                MouseArea {
                                    id: itemMa
                                    anchors.fill: parent
                                    enabled: itemEnabled && !isSep
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        if (!modelData) return
                                        if (isSubmenu) {
                                            root.pushSubmenu(modelData)
                                        } else {
                                            if (typeof modelData.triggered === "function") {
                                                modelData.triggered()
                                            }
                                        }
                                    }
                                }

                                Behavior on color {
                                    enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                                    ColorAnimation { duration: 120 }
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
