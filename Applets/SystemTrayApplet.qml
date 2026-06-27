// ─────────────────────────────────────────────────────────────────────────────
// SystemTrayOsd.qml  —  Popup de la bandeja del sistema
// El menú contextual se renderiza INLINE en la misma tarjeta usando
// QsMenuOpener.children — único enfoque que funciona en layer-shell Wayland
// (xdg_popup no puede tener un layer-surface como padre).
// Flujo:
//   click derecho en ícono → se expande la tarjeta mostrando los ítems
//   del menú de esa app dentro del mismo card.
//   click en ítem → sendTriggered() + vuelve a la vista de íconos.
//   click en ← o fuera → vuelve a la vista de íconos.
// ─────────────────────────────────────────────────────────────────────────────

import ".."
import QtQuick
import QtQuick.Controls
import QtQuick.Effects
import QtQuick.Layouts
import Quickshell
import Quickshell.Services.SystemTray
import Quickshell.Wayland
import Quickshell.Widgets

Scope {
    id: root

    // ── LÓGICA DE MENÚ Y NAVEGACIÓN (Vivas en Scope) ───────────────────────
    readonly property var trayWindow: root
    property var menuItem: null
    property var navStack: []
    property bool tooltipActive: false
    property var hoveredItem: null

    onHoveredItemChanged: {
        if (hoveredItem !== null) {
            tooltipHideTimer.stop()
            if (tooltipActive) {
                // already active, keep it active
            } else {
                tooltipDelayTimer.restart()
            }
        } else {
            tooltipDelayTimer.stop()
            hideTooltip()
        }
    }

    function hideTooltip() {
        tooltipHideTimer.restart()
    }

    Timer {
        id: tooltipDelayTimer
        interval: 600
        repeat: false
        onTriggered: tooltipActive = true
    }

    Timer {
        id: tooltipHideTimer
        interval: 120
        repeat: false
        onTriggered: {
            tooltipActive = false
        }
    }

    function pushSubmenu(entry) {
        var s = navStack.slice();
        s.push(entry);
        navStack = s;
    }

    function popSubmenu() {
        if (navStack.length > 0) {
            var s = navStack.slice(0, navStack.length - 1);
            navStack = s;
        } else {
            menuItem = null;
        }
    }

    function closeMenu() {
        menuItem = null;
        navStack = [];
        AppletManager.close();
    }

    Connections {
        target: AppletManager
        function onCurrentChanged() {
            if (!AppletManager.isOpen("tray")) {
                root.menuItem = null
                root.navStack = []
            }
        }
    }

    AppletPopup {
        id: popup
        appletName: "tray"
        proximityXOnly: true

        overlayComponent: Component {
            Item {
                id: globalTooltip

                visible: opacity > 0.01
                opacity: (trayWindow.menuItem === null && trayWindow.tooltipActive && trayWindow.hoveredItem !== null) ? 1 : 0
                Behavior on opacity {
                    enabled: !GamemodeService.gamemodeActive
                     NumberAnimation { duration: 150; easing.type: Easing.OutCubic } }
                z: 100

                // Position it above the hovered item, keeping last position during fade-out
                x: {
                    if (trayWindow.hoveredItem) {
                        const p = trayWindow.hoveredItem.mapToItem(globalTooltip.parent, 0, 0)
                        return p.x + (trayWindow.hoveredItem.width - width) / 2
                    }
                    return x
                }
                y: {
                    if (trayWindow.hoveredItem) {
                        const p = trayWindow.hoveredItem.mapToItem(globalTooltip.parent, 0, 0)
                        return p.y - height - 8
                    }
                    return y
                }

                width: tipText.implicitWidth + 24
                height: tipText.implicitHeight + 12

                Rectangle {
                    anchors.fill: parent
                    radius: 8
                    color: Qt.hsva(Theme.surface.hsvHue,
                                   Theme.surface.hsvSaturation,
                                   Theme.surface.hsvValue + 0.1,
                                   1.0)
                    border.width: 1
                    border.color: Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.1)
                }

                Text {
                    id: tipText
                    anchors.centerIn: parent
                    text: {
                        if (trayWindow.hoveredItem) {
                            var item = trayWindow.hoveredItem.modelData
                            return item.tooltipTitle !== "" ? item.tooltipTitle : item.title
                        }
                        return text
                    }
                    color: Theme.text
                    font { family: Theme.fontFamily; pixelSize: 13 }
                }
            }
        }

        contentComponent: Component {
            Item {
                id: trayCardContainer
                width: trayCard.width
                height: trayCard.height

                // ── Tarjeta principal (hijo de morphBg, clippeada por él) ──────
                Rectangle {
                    id: trayCard

                    width: 200
                    // Altura dinámica: encabezado + sep + contenido (íconos o menú)
                    height: 12 + headerRow.height + 6 + sep.height + 8 + (trayWindow.menuItem === null ? iconsGrid.height : menuList.height) + 12
                    radius: 16
                    color: "transparent"
                    Component.onCompleted: {
                        AppletManager.cardWidth = width;
                        AppletManager.cardHeight = height;
                    }
                    onWidthChanged: AppletManager.cardWidth = width
                    onHeightChanged: AppletManager.cardHeight = height

                    // ── Encabezado ────────────────────────────────────────────────
                    RowLayout {
                        id: headerRow

                        anchors {
                            top: parent.top
                            left: parent.left
                            right: parent.right
                            topMargin: 12
                            leftMargin: 14
                            rightMargin: 14
                        }

                        // Botón volver (solo en vista de menú)
                        Rectangle {
                            visible: trayWindow.menuItem !== null
                            width: 20
                            height: 20
                            radius: 4
                            color: backHov.hovered ? Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.15) : "transparent"

                            HoverHandler {
                                id: backHov
                            }

                            Image {
                                anchors.centerIn: parent
                                width: 14
                                height: 14
                                fillMode: Image.PreserveAspectFit
                                source: Theme.iconsPath + "chevron-left.svg"
                                layer.enabled: true

                                layer.effect: MultiEffect {
                                    colorization: 1
                                    colorizationColor: Theme.muted
                                }

                            }

                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: trayWindow.popSubmenu()
                            }

                            Behavior on color {
                                enabled: !GamemodeService.gamemodeActive
                                
                                ColorAnimation {
                                    duration: 80
                                }

                            }

                        }

                        Text {
                            text: {
                                if (trayWindow.menuItem === null)
                                    return I18n.t("applets.tray.title");

                                if (trayWindow.navStack.length > 0)
                                    return trayWindow.navStack[trayWindow.navStack.length - 1].text ?? I18n.t("applets.tray.submenu");

                                return trayWindow.menuItem.tooltipTitle !== "" ? trayWindow.menuItem.tooltipTitle : (trayWindow.menuItem.title !== "" ? trayWindow.menuItem.title : I18n.t("applets.tray.menu"));
                            }
                            color: Theme.text
                            elide: Text.ElideRight
                            Layout.fillWidth: true

                            font {
                                family: Theme.fontFamily
                                pixelSize: 13
                                bold: true
                            }

                        }

                        // Contador solo en vista de íconos
                        Text {
                            visible: trayWindow.menuItem === null
                            text: trayItems.values.length + " apps"
                            color: Theme.muted

                            font {
                                family: Theme.fontFamily
                                pixelSize: 10
                            }

                        }

                    }

                    Rectangle {
                        id: sep

                        height: 1
                        color: Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.1)

                        anchors {
                            top: headerRow.bottom
                            left: parent.left
                            right: parent.right
                            topMargin: 6
                            leftMargin: 14
                            rightMargin: 14
                        }

                    }

                    ScriptModel {
                        id: trayItems

                        values: SystemTray.items.values
                    }

                    // ── VISTA 1: Grid de íconos ───────────────────────────────────
                    Grid {
                        id: iconsGrid

                        visible: trayWindow.menuItem === null
                        columns: Math.max(1, Math.floor((trayCard.width - 20) / 42))
                        spacing: 4

                        anchors {
                            top: sep.bottom
                            left: parent.left
                            right: parent.right
                            topMargin: 8
                            leftMargin: 10
                            rightMargin: 10
                        }

                        Repeater {
                            model: trayItems

                            Rectangle {
                                id: itemRect

                                required property var modelData

                                width: 38
                                height: 38
                                radius: 7
                                color: (itemHov.hovered) ? Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.12) : "transparent"
                                HoverHandler {
                                    id: itemHov
                                    onHoveredChanged: {
                                        if (hovered) {
                                            trayWindow.hoveredItem = itemRect
                                        } else if (trayWindow.hoveredItem === itemRect) {
                                            trayWindow.hoveredItem = null
                                        }
                                    }
                                }

                                IconImage {
                                    anchors.centerIn: parent
                                    implicitSize: 24
                                    source: itemRect.modelData.icon
                                }

                                MouseArea {
                                    anchors.fill: parent
                                    acceptedButtons: Qt.LeftButton | Qt.RightButton
                                    cursorShape: Qt.PointingHandCursor
                                    z: 2
                                    onClicked: function(mouse) {
                                        var item = itemRect.modelData;
                                        if (mouse.button === Qt.RightButton) {
                                            if (item.hasMenu)
                                                trayWindow.menuItem = item;
                                            else
                                                item.secondaryActivate();
                                        } else {
                                            item.activate();
                                        }
                                    }
                                }

                                Behavior on color {
                                    enabled: !GamemodeService.gamemodeActive
                                    
                                    ColorAnimation {
                                        duration: 100
                                    }

                                }

                            }

                        }

                        Text {
                            visible: trayItems.values.length === 0
                            text: "Sin apps en la bandeja"
                            color: Theme.muted
                            width: trayCard.width - 24
                            wrapMode: Text.WordWrap

                            font {
                                family: Theme.fontFamily
                                pixelSize: 11
                            }

                        }

                    }

                    // ── VISTA 2: Lista de ítems del menú contextual ───────────────
                    // QsMenuOpener L1: ítems del menú raíz del tray item
                    QsMenuOpener {
                        id: menuOpener

                        menu: trayWindow.menuItem ? trayWindow.menuItem.menu : null
                    }

                    // QsMenuOpener L2+: ítems del submenú actualmente activo en la pila.
                    // Se le pasa el QsMenuEntry directamente; Quickshell lo trata como
                    // QsMenuHandle y solicita sus hijos vía D-Bus al activarlo.
                    QsMenuOpener {
                        id: subMenuOpener

                        menu: trayWindow.navStack.length > 0 ? trayWindow.navStack[trayWindow.navStack.length - 1] : null
                    }

                    Column {
                        id: menuList

                        property bool waitingForContent: false

                        visible: trayWindow.menuItem !== null
                        opacity: 0
                        spacing: 0

                        NumberAnimation {
                            id: menuFadeIn

                            target: menuList
                            property: "opacity"
                            from: 0
                            to: 1
                            duration: 320
                            easing.type: Easing.InOutQuad
                        }
                        // Seguridad: si el count no cambió (mismo nº de ítems que el nivel

                        // anterior), onCountChanged no dispara y la opacidad se queda en 0.
                        // Este timer verifica un tick después si ya hay contenido.
                        Timer {
                            id: contentCheckTimer

                            interval: 50
                            repeat: false
                            onTriggered: {
                                if (menuList.waitingForContent && menuRepeater.count > 0) {
                                    menuList.waitingForContent = false;
                                    menuFadeIn.restart();
                                }
                            }
                        }

                        // Resetear opacity y armar la espera cuando cambia el nivel
                        Connections {
                            function onMenuItemChanged() {
                                if (trayWindow.menuItem !== null) {
                                    menuFadeIn.stop();
                                    menuList.opacity = 0;
                                    menuList.waitingForContent = true;
                                    contentCheckTimer.restart();
                                }
                            }

                            function onNavStackChanged() {
                                menuFadeIn.stop();
                                menuList.opacity = 0;
                                menuList.waitingForContent = true;
                                contentCheckTimer.restart();
                            }

                            target: trayWindow
                        }

                        anchors {
                            top: sep.bottom
                            left: parent.left
                            right: parent.right
                            topMargin: 4
                            leftMargin: 4
                            rightMargin: 4
                        }

                        Repeater {
                            id: menuRepeater

                            // Cambia de modelo según la profundidad de navegación
                            model: trayWindow.navStack.length > 0 ? subMenuOpener.children : menuOpener.children
                            // Iniciar fade-in solo cuando la lista ya tiene ítems
                            onCountChanged: {
                                if (menuList.waitingForContent && count > 0) {
                                    menuList.waitingForContent = false;
                                    menuFadeIn.restart();
                                }
                            }

                            Item {
                                required property var modelData

                                width: menuList.width
                                height: modelData.isSeparator ? 9 : 32

                                // Separador
                                Rectangle {
                                    visible: modelData.isSeparator
                                    height: 1
                                    color: Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.1)

                                    anchors {
                                        left: parent.left
                                        right: parent.right
                                        leftMargin: 8
                                        rightMargin: 8
                                        verticalCenter: parent.verticalCenter
                                    }

                                }

                                // Ítem normal
                                Rectangle {
                                    id: menuItemBg

                                    visible: !modelData.isSeparator
                                    anchors.fill: parent
                                    anchors.leftMargin: 2
                                    anchors.rightMargin: 2
                                    radius: 5
                                    color: mHov.hovered && modelData.enabled ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.22) : "transparent"

                                    HoverHandler {
                                        id: mHov

                                        cursorShape: modelData.enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                                    }

                                    MouseArea {
                                        anchors.fill: parent
                                        enabled: modelData.enabled
                                        onClicked: {
                                            if (modelData.hasChildren) {
                                                trayWindow.pushSubmenu(modelData);
                                            } else {
                                                modelData.triggered();
                                                trayWindow.closeMenu();
                                            }
                                        }
                                    }

                                    RowLayout {
                                        spacing: 8

                                        anchors {
                                            fill: parent
                                            leftMargin: 10
                                            rightMargin: 10
                                        }

                                        // Ícono del ítem
                                        IconImage {
                                            visible: modelData.icon !== ""
                                            implicitSize: 14
                                            source: modelData.icon ?? ""
                                        }

                                        Text {
                                            text: modelData.text ?? ""
                                            color: modelData.enabled ? Theme.text : Theme.muted
                                            elide: Text.ElideRight
                                            Layout.fillWidth: true

                                            font {
                                                family: Theme.fontFamily
                                                pixelSize: 12
                                            }

                                        }

                                        // Indicador de submenú
                                        Image {
                                            width: 14
                                            height: 14
                                            fillMode: Image.PreserveAspectFit
                                            visible: modelData.hasChildren
                                            source: Theme.iconsPath + "chevron-right.svg"
                                            layer.enabled: true

                                            layer.effect: MultiEffect {
                                                colorization: 1
                                                colorizationColor: Theme.color2
                                            }

                                        }

                                    }

                                    Behavior on color {
                                        enabled: !GamemodeService.gamemodeActive
                                        
                                        ColorAnimation {
                                            duration: 80
                                        }

                                    }

                                }

                            }

                        }

                    }

                    Behavior on height {
                        enabled: !GamemodeService.gamemodeActive
                        
                        NumberAnimation {
                            duration: 160
                            easing.type: Easing.OutCubic
                        }

                    }

                    Behavior on width {
                        enabled: !GamemodeService.gamemodeActive
                        
                        NumberAnimation {
                            duration: 160
                            easing.type: Easing.OutCubic
                        }

                    }

                }

        }
    }
}
}
