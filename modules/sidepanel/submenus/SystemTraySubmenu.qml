import QtQuick
import QtQuick.Layouts
import QtQuick.Controls
import QtQuick.Effects
import Quickshell
import Quickshell.Widgets
import Quickshell.Services.SystemTray
import quickshell 1.0

Item {
    id: root

    required property var panelRoot
    required property var morphingCard

    property var currentApp: null
    property var navStack: []
    property bool slideForward: true

    readonly property bool isScrollbarActive: !Theme.hideScrollbars && menuColumn.implicitHeight > menuScrollView.height

    function pushApp(app) {
        slideForward = true
        currentApp = app
        navStack = []
        menuSlideAnim.restart()
    }

    function pushSubmenu(entry) {
        slideForward = true
        var s = navStack.slice()
        s.push(entry)
        navStack = s
        menuSlideAnim.restart()
    }

    function popSubmenu() {
        slideForward = false
        if (navStack.length > 0) {
            var s = navStack.slice(0, navStack.length - 1)
            navStack = s
            menuSlideAnim.restart()
        } else {
            currentApp = null
        }
    }

    function resetView() {
        currentApp = null
        navStack = []
        slideForward = true
    }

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
        running: root.currentApp !== null && root.visible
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
        anchors {
            top: parent.top
            left: parent.left
            right: parent.right
            bottom: parent.bottom
            topMargin: 12
            bottomMargin: 12
            leftMargin: 14
            rightMargin: 14
        }

        // ── ENCABEZADO ─────────────────────────────────────────────────────────
        RowLayout {
            Layout.fillWidth: true
            spacing: 10

            // Botón Volver (Chevron Left)
            Rectangle {
                width: 32
                height: 32
                radius: 10
                color: backMa.containsPress
                    ? Qt.rgba(0, 0, 0, 0.35)
                    : (backMa.containsMouse ? Qt.rgba(0, 0, 0, 0.28) : Qt.rgba(0, 0, 0, 0.20))

                Image {
                    anchors.centerIn: parent
                    width: 16
                    height: 16
                    source: Theme.iconsPath + "chevron-left.svg"
                    sourceSize: Qt.size(16, 16)
                    layer.enabled: true
                    layer.effect: MultiEffect {
                        colorization: 1
                        colorizationColor: Theme.text
                    }
                }

                MouseArea {
                    id: backMa
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        if (root.currentApp !== null) {
                            root.popSubmenu()
                        } else {
                            if (root.panelRoot && typeof root.panelRoot.closeTrayMenu === "function") {
                                root.panelRoot.closeTrayMenu()
                            }
                        }
                    }
                }

                Behavior on color {
                    enabled: Theme.animationsEnabled
                    ColorAnimation { duration: 150 }
                }
            }

            // Título dinámico
            Text {
                text: {
                    if (root.currentApp === null) {
                        return I18n.t("applets.tray.title", "Bandeja de sistema")
                    } else if (root.navStack.length > 0) {
                        var lastNav = root.navStack[root.navStack.length - 1]
                        return lastNav.text || lastNav.label || root.currentApp.title
                    } else {
                        return root.currentApp.title || root.currentApp.tooltipTitle || "Aplicación"
                    }
                }
                color: Theme.text
                Layout.fillWidth: true
                elide: Text.ElideRight
                font {
                    family: Theme.fontFamily
                    pixelSize: Theme.fontSizeSubheading
                    bold: true
                }
            }
        }

        // ── LÍNEA DIVISORIA ────────────────────────────────────────────────────
        Rectangle {
            Layout.fillWidth: true
            height: 1
            color: Theme.text
            opacity: 0.15
        }

        // ── CONTENEDOR DE VISTAS CON DESPLAZAMIENTO LATERAL (SLIDE) ─────────────
        Item {
            id: contentContainer
            Layout.fillWidth: true
            Layout.fillHeight: true
            implicitHeight: root.currentApp !== null ? 320 : 146
            clip: true

            // ── VISTA 1: CUADRÍCULA DE ÍCONOS (IZQ A DER, ARRIBA A ABAJO) ───────
            Item {
                id: iconGridView
                anchors.fill: parent
                x: root.currentApp === null ? 0 : -35
                opacity: root.currentApp === null ? 1 : 0
                visible: opacity > 0

                Behavior on x {
                    enabled: Theme.animationsEnabled
                    NumberAnimation { duration: 240; easing.type: Easing.OutCubic }
                }
                Behavior on opacity {
                    enabled: Theme.animationsEnabled
                    NumberAnimation { duration: 220; easing.type: Easing.OutCubic }
                }

                readonly property int tileSize: SidePanelConfig.trayTileSize

                Flow {
                    id: iconFlow
                    anchors {
                        top: parent.top
                        left: parent.left
                        right: parent.right
                        topMargin: 4
                        leftMargin: 2
                        rightMargin: 2
                    }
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
                                    ? Qt.rgba(1, 1, 1, 0.18)
                                    : (tileMa.containsMouse ? Qt.rgba(1, 1, 1, 0.10) : Qt.rgba(1, 1, 1, 0.05))

                                Image {
                                    anchors.centerIn: parent
                                    width: Math.round(iconGridView.tileSize * 0.5)
                                    height: width
                                    source: modelData.icon || (modelData.iconName ? "image://icon/" + modelData.iconName : "")
                                    sourceSize: Qt.size(width, height)
                                }

                                MouseArea {
                                    id: tileMa
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    acceptedButtons: Qt.LeftButton | Qt.RightButton
                                    onClicked: (mouse) => {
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
                                    enabled: Theme.animationsEnabled
                                    ColorAnimation { duration: 120 }
                                }
                            }
                        }
                    }
                }

                // Estado Vacío
                Text {
                    visible: SystemTray.items.values.length === 0
                    anchors.centerIn: parent
                    text: I18n.t("applets.tray.empty", "No hay aplicaciones en segundo plano")
                    color: Theme.muted
                    font {
                        family: Theme.fontFamily
                        pixelSize: Theme.fontSizeBody
                    }
                }
            }

            // ── VISTA 2: LISTA DE MENÚ CON TRANSICIÓN HORIZONTAL ──────────────
            ScrollView {
                id: menuScrollView
                anchors.fill: parent
                x: root.currentApp !== null ? 0 : 35
                opacity: root.currentApp !== null ? 1 : 0
                visible: opacity > 0

                Behavior on x {
                    enabled: Theme.animationsEnabled
                    NumberAnimation { duration: 240; easing.type: Easing.OutCubic }
                }
                Behavior on opacity {
                    enabled: Theme.animationsEnabled
                    NumberAnimation { duration: 220; easing.type: Easing.OutCubic }
                }

                ScrollBar.horizontal.policy: ScrollBar.AlwaysOff
                ScrollBar.vertical: ScrollBar {
                    id: customSb
                    policy: GeneralConfig.hideScrollbars ? ScrollBar.AlwaysOff : ScrollBar.AsNeeded
                    visible: !Theme.hideScrollbars && (size < 1.0)
                    contentItem: Rectangle {
                        implicitWidth: 4
                        radius: 2
                        color: Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.30)
                    }
                }

                Column {
                    id: menuColumn
                    width: menuScrollView.width - (root.isScrollbarActive ? 8 : 0)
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
                            readonly property bool isSubmenu: modelData.hasChildren

                            width: menuColumn.width
                            height: modelData.isSeparator ? 9 : 36

                            // Separador
                            Rectangle {
                                visible: modelData.isSeparator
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
                                visible: !modelData.isSeparator
                                anchors.fill: parent
                                radius: 8
                                color: itemMa.containsPress
                                    ? Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.30)
                                    : (itemMa.containsMouse && modelData.enabled
                                        ? Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.15)
                                        : "transparent")

                                RowLayout {
                                    anchors.fill: parent
                                    anchors.leftMargin: 10
                                    anchors.rightMargin: 10
                                    spacing: 8

                                    Text {
                                        text: modelData.text || modelData.label || ""
                                        color: modelData.enabled ? Theme.text : Theme.muted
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
                                        layer.enabled: true
                                        layer.effect: MultiEffect {
                                            colorization: 1
                                            colorizationColor: Theme.muted
                                        }
                                    }
                                }

                                MouseArea {
                                    id: itemMa
                                    anchors.fill: parent
                                    enabled: modelData.enabled && !modelData.isSeparator
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: {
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
                                    enabled: Theme.animationsEnabled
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
