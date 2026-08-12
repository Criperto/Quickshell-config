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

    readonly property int currentItemCount: {
        if (!currentApp) return SystemTray.items.values.length
        if (navStack.length > 0) {
            return subMenuOpener.children ? subMenuOpener.children.length : 0
        }
        return menuOpener.children ? menuOpener.children.length : 0
    }

    readonly property bool requiresFullHeight: currentApp !== null && currentItemCount > 4

    function pushSubmenu(entry) {
        var s = navStack.slice()
        s.push(entry)
        navStack = s
    }

    function popSubmenu() {
        if (navStack.length > 0) {
            var s = navStack.slice(0, navStack.length - 1)
            navStack = s
        } else {
            currentApp = null
        }
    }

    function resetView() {
        currentApp = null
        navStack = []
    }

    implicitHeight: mainLayout.implicitHeight + 28

    // Controllers DBus
    QsMenuOpener {
        id: menuOpener
        menu: root.currentApp ? root.currentApp.menu : null
    }

    QsMenuOpener {
        id: subMenuOpener
        menu: root.navStack.length > 0 ? root.navStack[root.navStack.length - 1] : null
    }

    ColumnLayout {
        id: mainLayout
        spacing: 12
        anchors {
            top: parent.top
            left: parent.left
            right: parent.right
            topMargin: 12
            leftMargin: 14
            rightMargin: 14
        }

        // ── ENCABEZADO ─────────────────────────────────────────────────────────
        RowLayout {
            Layout.fillWidth: true
            spacing: 10

            // Botón Volver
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

            // Título dinámico (Icono de la App o Título general)
            Text {
                text: {
                    if (root.currentApp === null) {
                        return I18n.t("applets.tray.title", "Bandeja del sistema")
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

        // ── VISTA 1: CUADRÍCULA DE ÍCONOS DEL SYSTEM TRAY ──────────────────────
        Item {
            visible: root.currentApp === null
            Layout.fillWidth: true
            implicitHeight: iconGrid.implicitHeight

            GridView {
                id: iconGrid
                anchors.fill: parent
                implicitHeight: cellHeight * Math.ceil(count / 4)
                cellWidth: Math.floor(width / 4)
                cellHeight: 52
                interactive: false
                model: SystemTray.items.values

                delegate: Item {
                    width: iconGrid.cellWidth
                    height: iconGrid.cellHeight

                    Rectangle {
                        id: tileBg
                        anchors.fill: parent
                        anchors.margins: 4
                        radius: 12
                        color: tileMa.containsPress
                            ? Qt.rgba(1, 1, 1, 0.18)
                            : (tileMa.containsMouse ? Qt.rgba(1, 1, 1, 0.10) : Qt.rgba(1, 1, 1, 0.04))

                        Image {
                            anchors.centerIn: parent
                            width: 22
                            height: 22
                            source: modelData.icon || (modelData.iconName ? "image://icon/" + modelData.iconName : "")
                            sourceSize: Qt.size(22, 22)
                        }

                        MouseArea {
                            id: tileMa
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            acceptedButtons: Qt.LeftButton | Qt.RightButton
                            onClicked: (mouse) => {
                                if (mouse.button === Qt.RightButton || (modelData.menu && !modelData.hasAction)) {
                                    root.currentApp = modelData
                                    root.navStack = []
                                } else {
                                    modelData.sendTriggered()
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

        // ── VISTA 2: LISTA DE OPCIONES / SUBMENÚ DBUS INLINE ───────────────────
        ScrollView {
            id: menuScrollView
            visible: root.currentApp !== null
            Layout.fillWidth: true
            Layout.fillHeight: root.requiresFullHeight
            implicitHeight: Math.min(360, menuColumn.implicitHeight)
            clip: true
            ScrollBar.horizontal.policy: ScrollBar.AlwaysOff

            Column {
                id: menuColumn
                width: menuScrollView.width
                spacing: 4

                Repeater {
                    model: root.navStack.length > 0 ? subMenuOpener.children : menuOpener.children

                    delegate: Item {
                        required property var modelData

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
                            anchors.leftMargin: 2
                            anchors.rightMargin: 2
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
                                        bold: modelData.hasChildren
                                    }
                                }

                                Image {
                                    visible: modelData.hasChildren || (modelData.children && modelData.children.length > 0)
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
                                    if (modelData.hasChildren || (modelData.children && modelData.children.length > 0)) {
                                        root.pushSubmenu(modelData)
                                    } else {
                                        modelData.sendTriggered()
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
