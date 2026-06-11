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

    LazyLoader {
        active: AppletManager.current === "tray" || AppletManager.previous === "tray"

        PanelWindow {
            // morphBg

            id: trayWindow

            readonly property real _sideMargin: 8
            readonly property real effectiveAnchorX: AppletManager.current === "tray" ? AppletManager.anchorX : AppletManager.prevAnchorX
            // null = vista de íconos  |  objeto = vista de menú de esa app
            property var menuItem: null
            // Pila de navegación: [] = L1, [entry] = L2, [entry, entry] = L3 …
            property var navStack: []

            function clampX(rawX, w) {
                return Math.max(_sideMargin, Math.min(width - w - _sideMargin, rawX));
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

            screen: AppletManager.anchorScreen ?? Quickshell.screens[0]
            WlrLayershell.namespace: "tray_applet"
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
            anchors.top: true
            anchors.bottom: true
            anchors.left: true
            anchors.right: true
            exclusiveZone: 0
            color: "transparent"

            // ── Safety timer: evita cierre inmediato al abrir ──────────────────────────
            Timer {
                id: _proximityGuard
                interval: 300
                running: false
                repeat: false
            }
            // Reiniciar el guard cada vez que el applet se abre
            Connections {
                target: AppletManager
                function onCurrentChanged() {
                    if (AppletManager.current === "tray") _proximityGuard.restart()
                }
            }

            MouseArea {
                anchors.fill: parent
                z: 0
                hoverEnabled: true
                acceptedButtons: Qt.LeftButton | Qt.RightButton

                // Margen horizontal = 10% de la dimensión menor de la pantalla, mínimo 80px
                readonly property real _marg: Math.max(80, Math.min(parent.width, parent.height) * 0.10)

                function _checkProx(mx, my) {
                    if (_proximityGuard.running) return
                    if (morphBg.width <= 0 || morphBg.height <= 0) return

                    // Solo verificamos la distancia horizontal (X).
                    // La distancia vertical se ignora para que el usuario pueda
                    // mover el mouse hacia arriba/abajo e interactuar con ventanas
                    // externas abiertas por iconos del tray (ej: config de DPI del ratón)
                    // sin que el applet se cierre.
                    var minX = morphBg.x - _marg
                    var maxX = morphBg.x + morphBg.width + _marg

                    var inZone = mx >= minX && mx <= maxX
                    if (!inZone) trayWindow.closeMenu()
                }

                onPositionChanged: (mouse) => _checkProx(mouse.x, mouse.y)

                onClicked: function(mouse) {
                    if (trayWindow.menuItem !== null) {
                        if (mouse.button === Qt.LeftButton) {
                            var localPos = menuList.mapFromItem(parent, mouse.x, mouse.y);
                            var child = menuList.childAt(localPos.x, localPos.y);
                            if (child && child.modelData && !child.modelData.isSeparator && child.modelData.enabled) {
                                if (child.modelData.hasChildren) {
                                    trayWindow.pushSubmenu(child.modelData);
                                } else {
                                    child.modelData.triggered();
                                    trayWindow.closeMenu();
                                }
                                return ;
                            }
                            // Click fuera de los ítems → cerrar todo
                            if (menuList.childAt(localPos.x, localPos.y) === null)
                                trayWindow.closeMenu();

                        }
                    } else {
                        AppletManager.close();
                    }
                }
            }

            // ── Fondo morfable ────────────────────────────────────────────────
            ClippingRectangle {
                id: morphBg

                property bool skipAnim: true
                property bool _rebound: false
                readonly property real targetX: {
                    var w = trayCard.width;
                    var raw = trayWindow.effectiveAnchorX - w / 2;
                    if (parent.width <= 0)
                        return raw;

                    return trayWindow.clampX(raw, w);
                }

                function rebindWhenReady() {
                    if (_rebound || parent.width <= 0)
                        return ;

                    _rebound = true;
                    var hasPrev = AppletManager.prevAnchorX > 0 && AppletManager.prevAnchorScreen === AppletManager.anchorScreen;
                    if (hasPrev) {
                        skipAnim = false;
                        width = Qt.binding(function() {
                            return trayCard.width;
                        });
                        height = Qt.binding(function() {
                            return trayCard.height;
                        });
                        x = Qt.binding(function() {
                            return morphBg.targetX;
                        });
                    } else {
                        width = Qt.binding(function() {
                            return trayCard.width;
                        });
                        height = Qt.binding(function() {
                            return trayCard.height;
                        });
                        x = Qt.binding(function() {
                            return morphBg.targetX;
                        });
                        skipAnim = false;
                    }
                }

                z: 1
                anchors.top:          AppletManager.barAtBottom ? undefined : parent.top
                anchors.bottom:       AppletManager.barAtBottom ? parent.bottom : undefined
                anchors.topMargin:    AppletManager.barAtBottom ? 0 : (trayWindow.margins.top + AppletManager.barTopOffset + 5)
                anchors.bottomMargin: AppletManager.barAtBottom ? (trayWindow.margins.bottom + AppletManager.barBottomOffset + 5) : 0
                x: targetX
                radius: 16
                color: BarStyleConfig.appletBgColor
                Component.onCompleted: {
                    width = AppletManager.prevCardWidth > 0 ? AppletManager.prevCardWidth : trayCard.width;
                    height = AppletManager.prevCardHeight > 0 ? AppletManager.prevCardHeight : trayCard.height;
                    var sameScreen = AppletManager.prevAnchorScreen === AppletManager.anchorScreen;
                    if (AppletManager.prevAnchorX > 0 && sameScreen)
                        x = AppletManager.prevAnchorX - width / 2;
                    else
                        x = parent.width > 0 ? targetX : (AppletManager.anchorX - width / 2);
                    rebindWhenReady();
                }

                Connections {
                    function onWidthChanged() {
                        morphBg.rebindWhenReady();
                    }

                    target: morphBg.parent
                }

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

                        property var hoveredItem: null

                        onHoveredItemChanged: {
                            if (hoveredItem !== null) {
                                if (globalTooltip.opacity > 0) {
                                    globalTooltip.showRequested = true
                                } else {
                                    tooltipDelayTimer.restart()
                                }
                            } else {
                                tooltipDelayTimer.stop()
                                globalTooltip.showRequested = false
                            }
                        }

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
                                            iconsGrid.hoveredItem = itemRect
                                        } else if (iconsGrid.hoveredItem === itemRect) {
                                            iconsGrid.hoveredItem = null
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

                                    // cursorShape centralizado aquí — el click lo maneja el MouseArea global
                                    HoverHandler {
                                        id: mHov

                                        cursorShape: modelData.enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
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
                                        ColorAnimation {
                                            duration: 80
                                        }

                                    }

                                }

                            }

                        }

                    }

                    Behavior on height {
                        NumberAnimation {
                            duration: 160
                            easing.type: Easing.OutCubic
                        }

                    }

                    Behavior on width {
                        NumberAnimation {
                            duration: 160
                            easing.type: Easing.OutCubic
                        }

                    }

                }

                Behavior on x {
                    enabled: !morphBg.skipAnim

                    NumberAnimation {
                        duration: 260
                        easing.type: Easing.OutCubic
                    }

                }

                Behavior on width {
                    enabled: !morphBg.skipAnim

                    NumberAnimation {
                        duration: 260
                        easing.type: Easing.OutCubic
                    }

                }

                Behavior on height {
                    enabled: !morphBg.skipAnim

                    NumberAnimation {
                        duration: 260
                        easing.type: Easing.OutCubic
                    }

                }

            }

            Timer {
                id: tooltipDelayTimer
                interval: 600
                repeat: false
                onTriggered: globalTooltip.showRequested = true
            }

            Item {
                id: globalTooltip
                property bool showRequested: false

                visible: opacity > 0.01
                opacity: (trayWindow.menuItem === null && showRequested && iconsGrid.hoveredItem !== null) ? 1 : 0
                Behavior on opacity { NumberAnimation { duration: 150; easing.type: Easing.OutCubic } }
                z: 100

                // Position it above the hovered item
                x: {
                    if (!iconsGrid.hoveredItem) return 0
                    const p = iconsGrid.hoveredItem.mapToItem(globalTooltip.parent, 0, 0)
                    return p.x + (iconsGrid.hoveredItem.width - width) / 2
                }
                y: {
                    if (!iconsGrid.hoveredItem) return 0
                    const p = iconsGrid.hoveredItem.mapToItem(globalTooltip.parent, 0, 0)
                    return p.y - height - 8
                }

                width: tipText.implicitWidth + 24
                height: tipText.implicitHeight + 12

                // Opaque surface backdrop — el tooltip comparte capa con el applet
                // (mismo layer Overlay). Dentro del rect del applet no hay wallpaper
                // detrás para que Hyprland haga blur, así que se vería "transparente"
                // sobre el contenido del applet. Alpha 1 lo hace consistente con la
                // parte que sobresale (que sí recibe blur del wallpaper).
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
                        if (!iconsGrid.hoveredItem) return ""
                        var item = iconsGrid.hoveredItem.modelData
                        return item.tooltipTitle !== "" ? item.tooltipTitle : item.title
                    }
                    color: Theme.text
                    font { family: Theme.fontFamily; pixelSize: 13 }
                }
            }

        }

    }

}
