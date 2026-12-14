import QtQuick
import QtQuick.Effects
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Hyprland
import Quickshell.Services.Mpris
import CripertoShell 1.0

PanelWindow {
    id: w
    property string side: "left"

    signal closeRequested()
    signal menuSelected(string menuFile)

    property string targetScreenName: ""
    property bool hasMultipleScreens: false
    property bool targetHasFullscreen: false
    property bool _focusHandoffActive: false
    readonly property bool isTargetScreen: true
    readonly property bool isPrimary: true

    property string initialMenuName: ""
    onInitialMenuNameChanged: applyInitialMenu()
    property bool _initialized: false

    function applyInitialMenu() {
        if (!w.initialMenuName || w.initialMenuName === "" || w.menuItems.length === 0) return
        for (var k = 0; k < w.menuItems.length; k++) {
            var itemSrc = w.menuItems[k].source.toString()
            var itemBase = itemSrc.substring(itemSrc.lastIndexOf("/") + 1)
            if (itemBase === w.initialMenuName) {
                if (w.activeMenu !== k) {
                    w.activeMenu = k
                    w.sidebarCursor = k
                }
                break
            }
        }
    }

    // Índice del menú activo (-1 = ninguno)
    property int activeMenu: -1

    // Índice del ícono con foco en el sidebar (navegación teclado). -1 = sin foco aún.
    property int sidebarCursor: -1

    // Indica si el foco de teclado está en el .qml hijo (panel abierto) o en el sidebar padre.
    // Solo es relevante cuando activeMenu >= 0. Al abrir o cambiar de panel el input NO entra
    // automáticamente al hijo: se queda en el sidebar hasta que el user presione openKey/Enter.
    property bool inputInChild: false
    onActiveMenuChanged: {
        // Solo forzamos el input al padre al cerrar el panel. Nunca forzar a true.
        if (activeMenu < 0) inputInChild = false
        // Salir del modo reordenamiento al abrir un panel
        if (activeMenu >= 0) reorderMode = false

        if (_initialized && isTargetScreen) {
            if (activeMenu >= 0 && activeMenu < menuItems.length) {
                var src = menuItems[activeMenu].source.toString()
                var base = src.substring(src.lastIndexOf("/") + 1)
                w.menuSelected(base)
            }
        }
    }

    // Reordenamiento de íconos
    property string sideFilePath: ""   // pasado desde shell.qml
    property var    savedOrder:   []   // nombres de archivo en orden guardado
    property bool   reorderMode:  false
    property int    dragSourceIdx: -1
    property int    dragTargetIdx: -1

    function saveOrder() {
        if (!w.sideFilePath || !w.isTargetScreen) return
        var order = w.menuItems.map(function(item) {
            var src = item.source.toString()
            return src.substring(src.lastIndexOf("/") + 1)
        }).join(",")
        saveProc.command = [
            "bash", "-c",
            "mkdir -p \"$(dirname '" + w.sideFilePath + "')\" && printf '# Game Overlay config\\nside = " + w.side + "\\norder = " + order + "\\n' > '" + w.sideFilePath + "'"
        ]
        saveProc.running = true
    }

    Process {
        id: saveProc
        running: false
    }

    // Panel visible cuando cualquiera >= 0; input al hijo solo cuando activeMenu >= 0.
    readonly property int displayedMenu: activeMenu >= 0 ? activeMenu : sidebarCursor

    // Color compartido sidebar + panel de menú
    readonly property color panelColor: Qt.hsva(
        Theme.surface.hsvHue,
        Math.min(1.0, Theme.surface.hsvSaturation),
        Math.max(0.0, Math.min(1.0, Theme.surface.hsvValue + (Theme.isDark ? 0.08 : -0.08))),
        0.95
    )

    // Item del loader activo (usado para reenvío de teclas)
    readonly property var activeLoaderItem: {
        if (w.displayedMenu >= 0 && w.displayedMenu < w.menuItems.length) {
            var loader = menuPreloader.itemAt(w.displayedMenu)
            return loader ? loader.item : null
        }
        return null
    }

    // Catálogo modular de submenús (orden predeterminado antes de aplicar savedOrder)
    readonly property var _menuCatalog: [
        { icon: "screen-record",     label: I18n.t("gameoverlay.recording.menu_label", "Recording"),  source: Qt.resolvedUrl("RecordingMenu.qml") },
        { icon: "audio-volume-high", label: I18n.t("gameoverlay.audio.menu_label", "Audio"),            source: Qt.resolvedUrl("AudioMenu.qml") },
        { icon: "music-note",        label: I18n.t("gameoverlay.media.menu_label", "Media"),            source: Qt.resolvedUrl("MultimediaMenu.qml") },
        { icon: "chart-line",        label: I18n.t("gameoverlay.stats.menu_label", "Stats"),            source: Qt.resolvedUrl("StatsMenu.qml") },
        { icon: "battery",           label: I18n.t("gameoverlay.power.menu_label", "Power"),            source: Qt.resolvedUrl("PowerMenu.qml") },
        { icon: "settings",          label: I18n.t("gameoverlay.settings.menu_label", "Settings"),      source: Qt.resolvedUrl("SettingsMenu.qml") }
    ]
    property var menuItems: []

    function _buildMenuItems() {
        var items = w._menuCatalog.slice()
        if (w.savedOrder && w.savedOrder.length > 0) {
            var ordered   = []
            var remaining = items.slice()
            for (var i = 0; i < w.savedOrder.length; i++) {
                var fname = w.savedOrder[i]
                for (var j = 0; j < remaining.length; j++) {
                    var src  = remaining[j].source.toString()
                    var base = src.substring(src.lastIndexOf("/") + 1)
                    if (base === fname) {
                        ordered.push(remaining[j])
                        remaining.splice(j, 1)
                        break
                    }
                }
            }
            items = ordered.concat(remaining)
        }
        w.menuItems = items
        w.applyInitialMenu()
        w._initialized = true
    }

    onSavedOrderChanged: if (!w.reorderMode) w._buildMenuItems()
    onMenuItemsChanged: w.applyInitialMenu()

    // Título de la ventana activa en la pantalla objetivo (prioriza fullscreen/activa del monitor)
    property string windowTitle: ""

    function _syncActiveWindowTitle() {
        var screenName = w.screen ? w.screen.name : w.targetScreenName
        var bestTitle = ""
        if (screenName && typeof Hyprland !== "undefined" && Hyprland.toplevels && Hyprland.toplevels.values) {
            var targetMonObj = (typeof HyprlandEvents !== "undefined") ? HyprlandEvents.getMonitor(screenName) : null
            var targetWsId = (targetMonObj && targetMonObj.activeWorkspace) ? targetMonObj.activeWorkspace.id : -1
            var tls = Hyprland.toplevels.values
            var fallbackWin = ""
            for (var i = 0; i < tls.length; i++) {
                var tl = tls[i]
                if (!tl) continue
                var monName = (tl.monitor && tl.monitor.name)
                    ? tl.monitor.name
                    : ((tl.workspace && tl.workspace.monitor && tl.workspace.monitor.name) ? tl.workspace.monitor.name : "")
                if (monName !== screenName) continue
                if (targetWsId >= 0 && tl.workspace && tl.workspace.id !== targetWsId) continue
                var ipc = tl.lastIpcObject || ({})
                var t = String(ipc.initialTitle || tl.title || "").trim()
                if (!t) continue
                if (ipc.fullscreen && Number(ipc.fullscreen) > 0) {
                    bestTitle = t
                    break
                }
                if (tl.activated && !bestTitle) {
                    bestTitle = t
                }
                if (!fallbackWin) fallbackWin = t
            }
            if (!bestTitle) bestTitle = fallbackWin
        }
        if (!bestTitle) {
            var activeTl = Hyprland.activeToplevel
            if (activeTl) {
                var initTitle = (activeTl.lastIpcObject && activeTl.lastIpcObject.initialTitle) ? activeTl.lastIpcObject.initialTitle : ""
                bestTitle = String(initTitle || activeTl.title || "").trim()
            }
        }
        if (bestTitle !== "") w.windowTitle = bestTitle
    }

    Timer {
        id: focusHandoffTimer
        interval: 80
        repeat: false
        onTriggered: w._focusHandoffActive = false
    }

    Component.onCompleted: {
        w._buildMenuItems()
        _syncActiveWindowTitle()
    }

    onVisibleChanged: {
        if (visible) {
            if (w.hasMultipleScreens) {
                w._focusHandoffActive = true
                focusHandoffTimer.restart()
            } else {
                focusHandoffTimer.stop()
                w._focusHandoffActive = false
            }
            _syncActiveWindowTitle()
            if (w.activeMenu < 0 && w.initialMenuName !== "") {
                w.applyInitialMenu()
            }
            if (w.contentItem) w.contentItem.forceActiveFocus()
        } else {
            focusHandoffTimer.stop()
            w._focusHandoffActive = false
        }
    }

    // Dimensiones del layout
    readonly property int sidebarW:    68
    readonly property int menuPanelW:  300
    readonly property int iconSize:    24
    readonly property int circleSize:  46

    exclusionMode:               ExclusionMode.Ignore
    WlrLayershell.layer:         WlrLayer.Overlay
    WlrLayershell.keyboardFocus: !w.visible
        ? WlrKeyboardFocus.None
        : ((!w.hasMultipleScreens || w._focusHandoffActive)
            ? WlrKeyboardFocus.Exclusive
            : WlrKeyboardFocus.OnDemand)
    WlrLayershell.namespace:     "gameoverlay"
    color: "transparent"
    anchors { top: true; left: true; bottom: true; right: true }

    // Foco y teclado
    contentItem {
        focus: true

        // Cuando el input está en el hijo, reenviar teclas al .qml hijo primero.
        // Si el hijo acepta el evento (event.accepted = true) no llega acá.
        // Si el hijo no lo maneja (ej. Escape), llega al handler de abajo.
        Keys.forwardTo: w.inputInChild && w.activeLoaderItem ? [w.activeLoaderItem] : []

        Keys.onPressed: event => {
            // ESC: si está en modo reorden → salir y guardar; si no → comportamiento normal
            if (event.key === Qt.Key_Escape) {
                event.accepted = true
                if (w.reorderMode) {
                    w.reorderMode = false
                    w.dragSourceIdx = -1
                    w.dragTargetIdx = -1
                    w.saveOrder()
                    return
                }
                if (event.modifiers & Qt.ShiftModifier) {
                    if (w.activeMenu >= 0) {
                    w.sidebarCursor = w.activeMenu
                    w.activeMenu = -1
                    }
                } else {
                    closeRequested()
                }
                return
            }

            if (!w.isTargetScreen) return

            var n = w.menuItems.length
            if (n === 0) return

            // Shift+Enter: toggle modo reordenamiento (solo en sidebar, sin panel abierto)
            if (event.key === Qt.Key_Return && (event.modifiers & Qt.ShiftModifier)) {
                if (w.activeMenu < 0 && w.sidebarCursor >= 0) {
                    w.reorderMode = !w.reorderMode
                    if (!w.reorderMode) w.saveOrder()
                    event.accepted = true
                }
                return
            }

            // Flecha "hacia adentro" (opuesta al side): abre el panel del ícono seleccionado
            // Flecha "hacia afuera" (misma dirección del side): cierra el panel
            var openKey  = w.side === "left"  ? Qt.Key_Right : Qt.Key_Left
            var closeKey = w.side === "left"  ? Qt.Key_Left  : Qt.Key_Right

            if (event.key === Qt.Key_Down) {
                if (w.reorderMode && w.sidebarCursor >= 0) {
                    // Mover ítem hacia abajo en la lista
                    var idx = w.sidebarCursor
                    if (idx < n - 1) {
                        var items = w.menuItems.slice()
                        var tmp = items[idx]; items[idx] = items[idx + 1]; items[idx + 1] = tmp
                        w.menuItems = items
                        w.sidebarCursor = idx + 1
                    }
                } else if (w.activeMenu >= 0 && !w.inputInChild) {
                    w.activeMenu = (w.activeMenu + 1) % n
                } else if (w.activeMenu < 0) {
                    w.sidebarCursor = w.sidebarCursor < 0 ? 0 : (w.sidebarCursor + 1) % n
                }
                event.accepted = true
            } else if (event.key === Qt.Key_Up) {
                if (w.reorderMode && w.sidebarCursor >= 0) {
                    // Mover ítem hacia arriba en la lista
                    var idx = w.sidebarCursor
                    if (idx > 0) {
                        var items = w.menuItems.slice()
                        var tmp = items[idx]; items[idx] = items[idx - 1]; items[idx - 1] = tmp
                        w.menuItems = items
                        w.sidebarCursor = idx - 1
                    }
                } else if (w.activeMenu >= 0 && !w.inputInChild) {
                    w.activeMenu = (w.activeMenu - 1 + n) % n
                } else if (w.activeMenu < 0) {
                    w.sidebarCursor = w.sidebarCursor < 0 ? n - 1 : (w.sidebarCursor - 1 + n) % n
                }
                event.accepted = true
            } else if (event.key === openKey) {
                if (!w.reorderMode) {
                    // Un solo press: abre panel (si cerrado) Y transfiere foco al hijo.
                    if (w.activeMenu < 0) {
                        if (w.sidebarCursor < 0) w.sidebarCursor = 0
                        w.activeMenu = w.sidebarCursor
                    }
                    w.inputInChild = true
                    event.accepted = true
                }
            } else if (event.key === closeKey) {
                if (w.reorderMode) {
                    // En modo reorden, la flecha de cierre sale del modo y guarda
                    w.reorderMode = false
                    w.saveOrder()
                    event.accepted = true
                } else if (w.activeMenu >= 0 && w.inputInChild) {
                    w.inputInChild = false
                    event.accepted = true
                } else if (w.activeMenu >= 0) {
                    w.sidebarCursor = w.activeMenu
                    w.activeMenu = -1
                    event.accepted = true
                } else if (w.sidebarCursor >= 0) {
                    w.sidebarCursor = -1
                    event.accepted = true
                }
            } else if (event.key === Qt.Key_Return) {
                if (w.reorderMode) {
                    w.reorderMode = false
                    w.saveOrder()
                    event.accepted = true
                } else {
                    if (w.activeMenu < 0) {
                        if (w.sidebarCursor < 0) w.sidebarCursor = 0
                        w.activeMenu = w.sidebarCursor
                    }
                    w.inputInChild = true
                    event.accepted = true
                }
            }
        }
    }

    // Fondo semitransparente (clic fuera cierra / retrocede)
    Rectangle {
        anchors.fill: parent
        color: Qt.rgba(0, 0, 0, 0.65)

        MouseArea {
            anchors.fill: parent
            onClicked: (mouse) => {
                if (mouse.modifiers & Qt.ShiftModifier) {
                    if (w.activeMenu >= 0) {
                    w.sidebarCursor = w.activeMenu
                    w.activeMenu = -1
                    }
                } else {
                    closeRequested()
                }
            }
        }
    }

    // UI: solo en pantalla seleccionada
    Item {
        visible: w.isTargetScreen
        anchors.fill: parent

        // Reloj y Fecha (pegado al lado opuesto al sidebar, arriba)
        Item {
            id: clockBox
            anchors.top: parent.top
            anchors.topMargin: 24
            x: w.side === "left" ? parent.width - width - 24 : 24
            width: Math.max(clockText.implicitWidth, dateText.implicitWidth)
            height: clockText.implicitHeight + dateText.implicitHeight - 12

            SystemClock {
                id: overlayClock
                precision: SystemClock.Minutes
            }

            readonly property var dateObj: overlayClock.date
            readonly property string timeStr: Qt.formatTime(overlayClock.date, "hh:mm")

            Text {
                id: clockText
                anchors.top: parent.top
                anchors.horizontalCenter: parent.horizontalCenter
                text: clockBox.timeStr
                color: Theme.text
                font.family: Theme.fontFamilyDisplay
                font.pixelSize: Math.round(171 * Theme.fontSizeScale)
                font.weight: Font.Medium
            }

            Text {
                id: dateText
                anchors.top: clockText.bottom
                anchors.topMargin: -12
                anchors.horizontalCenter: parent.horizontalCenter
                font.pixelSize: Math.round(35 * Theme.fontSizeScale)
                font.family: Theme.fontFamily
                color: Theme.text
                opacity: 0.75
                text: {
                    var days = I18n.tArr("common.calendar.days_long")
                    if (days.length === 0) days = ["Domingo","Lunes","Martes","Miércoles","Jueves","Viernes","Sábado"]
                    var months = I18n.tArr("common.calendar.months_long")
                    if (months.length === 0) months = ["enero","febrero","marzo","abril","mayo","junio","julio","agosto","septiembre","octubre","noviembre","diciembre"]
                    var d = clockBox.dateObj
                    var dayName = days[d.getDay()]
                    var monthName = months[d.getMonth()]
                    if (I18n.currentLanguage === "en" || I18n.currentLanguage === "en_ca") {
                        var monthsTitle = I18n.tArr("common.calendar.months_title")
                        if (monthsTitle.length > 0) monthName = monthsTitle[d.getMonth()]
                        return dayName + ", " + monthName + " " + d.getDate()
                    } else {
                        var ofStr = I18n.t("common.calendar.of", "de")
                        return dayName + " " + d.getDate() + " " + ofStr + " " + monthName
                    }
                }
            }
        }

        // Título de la ventana activa (abajo, mismo lado que el reloj, marquee)
        MenuMarqueeText {
            id: windowTitleClip
            anchors.bottom: parent.bottom
            anchors.bottomMargin: 24
            x: w.side === "left" ? parent.width - width - 24 : 24
            width: Math.min(implicitWidth, parent.width / 2)
            height: implicitHeight
            visible: w.windowTitle !== ""
            text: w.windowTitle
            color: Theme.text
            textOpacity: 0.75
            pixelSize: Math.round(24 * Theme.fontSizeScale)
            gap: 64
            active: w.visible
            pauseDuration: 2000
            msPerPx: 10
            minDuration: 0
            elideWhenInactive: false
        }

        // Sidebar (barra de íconos)
        Rectangle {
            id: sidebar
            anchors.top: parent.top
            anchors.bottom: parent.bottom
            x: w.side === "left" ? 0 : parent.width - width
            width: w.sidebarW
            color: w.panelColor

            // Evita que clicks en la sidebar cierren el overlay
            MouseArea {
                anchors.fill: parent
                propagateComposedEvents: false
                onClicked: (mouse) => mouse.accepted = true
            }

            Item {
                id: iconList
                anchors {
                    top:       parent.top
                    left:      parent.left
                    right:     parent.right
                    topMargin: 20
                }
                readonly property int cellH: w.sidebarW + 8
                height: w.menuItems.length * cellH

                Repeater {
                    model: w.menuItems
                    delegate: Item {
                    id: btnItem
                    width:  sidebar.width
                    height: sidebar.width   // celda cuadrada → círculo centrado

                    // Índice visual con reflow en vivo durante arrastre
                    readonly property int visualIdx: {
                        if (w.dragSourceIdx < 0 || index === w.dragSourceIdx) return index
                        if (w.dragSourceIdx < w.dragTargetIdx) {
                            if (index > w.dragSourceIdx && index <= w.dragTargetIdx) return index - 1
                        } else if (w.dragSourceIdx > w.dragTargetIdx) {
                            if (index >= w.dragTargetIdx && index < w.dragSourceIdx) return index + 1
                        }
                        return index
                    }

                    readonly property bool isDragged: w.dragSourceIdx === index
                    property real dragY: 0
                    property bool snapping: false

                    y: isDragged ? dragY : visualIdx * iconList.cellH
                    z: isDragged ? 100 : 0

                    // Reflow suave de los vecinos
                    Behavior on y {
                        enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive && (!btnItem.isDragged)
                        NumberAnimation { duration: 180; easing.type: Easing.OutCubic }
                    }
                    // Animación sólo en el snap final (no durante drag)
                    Behavior on dragY {
                        enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive && (btnItem.snapping)
                        NumberAnimation { duration: 160; easing.type: Easing.OutCubic }
                    }

                    // Fondo cuadrado redondeado del botón
                    Rectangle {
                    anchors.centerIn: parent
                    width:  w.circleSize
                    height: w.circleSize
                    radius: 10
                    // Ligero lift al arrastrar
                    scale: btnItem.isDragged ? 1.1 : 1.0
                    Behavior on scale {
                        enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                         NumberAnimation { duration: 140; easing.type: Easing.OutCubic } }

                    property bool _selected: w.activeMenu >= 0
                    ? (!w.inputInChild && w.activeMenu === index)
                    : (w.sidebarCursor === index)
                    color: _selected
                    ? Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.18)
                    : (iconHover.containsMouse
                    ? Qt.rgba(1, 1, 1, 0.18)
                    : Qt.rgba(1, 1, 1, 0.08))
                    Behavior on color {
                        enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                         ColorAnimation { duration: 150 } }

                    // Borde: accent normal, foreground en modo reorden para el cursor
                    border.color: (w.reorderMode && w.sidebarCursor === index)
                        ? Theme.foreground
                        : (_selected ? Theme.accent : "transparent")
                    border.width: (w.reorderMode && w.sidebarCursor === index) ? 2 : 1.5
                    Behavior on border.color {
                        enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                         ColorAnimation { duration: 130 } }

                    // Ícono SVG con colorización
                    Item {
                    width:  w.iconSize
                    height: w.iconSize
                    anchors.centerIn: parent

                    Image {
                    id: btnIcon
                    anchors.fill: parent
                    source:       Theme.iconsPath + modelData.icon + ".svg"
                    sourceSize:   Qt.size(w.iconSize, w.iconSize)
                    smooth:       true
                    visible:      false
                    }
                    MultiEffect {
                    source:            btnIcon
                    anchors.fill:      btnIcon
                    colorization:      1.0
                    colorizationColor: Theme.foreground
                    }
                    }
                    }

                    MouseArea {
                    id:           iconHover
                    anchors.fill: parent
                    hoverEnabled: true
                    pressAndHoldInterval: 300
                    cursorShape:  btnItem.isDragged
                        ? Qt.DragMoveCursor
                        : (w.reorderMode ? Qt.SizeVerCursor : Qt.PointingHandCursor)

                    property real pressMouseY: 0
                    property real pressIconY:  0

                    onPressAndHold: {
                        if (!w.isPrimary) return
                        pressMouseY = mapToItem(iconList, mouseX, mouseY).y
                        pressIconY  = index * iconList.cellH
                        btnItem.snapping = false
                        btnItem.dragY    = pressIconY
                        w.dragSourceIdx  = index
                        w.dragTargetIdx  = index
                        w.reorderMode    = true
                        w.sidebarCursor  = index
                    }

                    onPositionChanged: {
                        if (!btnItem.isDragged || !w.isPrimary) return
                        var curY = mapToItem(iconList, mouseX, mouseY).y
                        btnItem.dragY = pressIconY + (curY - pressMouseY)

                        var centerY = btnItem.dragY + w.sidebarW / 2
                        var idx = Math.round(centerY / iconList.cellH)
                        idx = Math.max(0, Math.min(w.menuItems.length - 1, idx))
                        w.dragTargetIdx = idx
                        w.sidebarCursor = idx
                    }

                    onReleased: {
                        if (!btnItem.isDragged || !w.isPrimary) return
                        // Snap animado al slot destino, luego commit del reorder
                        btnItem.snapping = true
                        btnItem.dragY    = w.dragTargetIdx * iconList.cellH
                        dropSnap.srcIdx  = w.dragSourceIdx
                        dropSnap.tgtIdx  = w.dragTargetIdx
                        dropSnap.restart()
                    }

                    onClicked: {
                        // onClicked no se emite si hubo pressAndHold, así que es seguro
                        if (!w.reorderMode) {
                            w.activeMenu = (w.activeMenu === index) ? -1 : index
                        }
                    }
                    }
                    }
                }

                Timer {
                    id: dropSnap
                    interval: 160
                    property int srcIdx: -1
                    property int tgtIdx: -1
                    onTriggered: {
                        if (srcIdx !== tgtIdx && srcIdx >= 0 && tgtIdx >= 0) {
                            var items = w.menuItems.slice()
                            var moved = items.splice(srcIdx, 1)[0]
                            items.splice(tgtIdx, 0, moved)
                            w.menuItems     = items
                            w.sidebarCursor = tgtIdx
                        }
                        w.dragSourceIdx = -1
                        w.dragTargetIdx = -1
                        w.reorderMode   = false
                        w.saveOrder()
                    }
                }
            }
        }

        // Panel de menú (slide desde el sidebar)
        // Item exterior con clip para que el slide no se "derrame" sobre el overlay
        Item {
            anchors.top: parent.top
            anchors.bottom: parent.bottom
            x: w.side === "left" ? sidebar.width : sidebar.x - width
            width: w.menuPanelW
            clip:  true

            Rectangle {
                id: menuPanel
                anchors.top:    parent.top
                anchors.bottom: parent.bottom
                width:          parent.width

                // Bloquea eventos de mouse cuando está cerrado
                enabled: w.displayedMenu >= 0

                // Slide: entra desde el lado del sidebar
                property real slideX: w.displayedMenu >= 0
                    ? 0
                    : (w.side === "left" ? -w.menuPanelW : w.menuPanelW)
                Behavior on slideX {
                    enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                    
                    NumberAnimation { duration: 240; easing.type: Easing.OutCubic }
                }
                transform: Translate { x: menuPanel.slideX }

                color: w.panelColor

                // Evita que clicks en el panel cierren el overlay
                MouseArea {
                    anchors.fill: parent
                    propagateComposedEvents: false
                    onPressed: {
                    if (w.activeMenu >= 0 && !w.inputInChild)
                    w.inputInChild = true
                    }
                    onClicked: (mouse) => mouse.accepted = true
                }

                // Carga bajo demanda de cada menú al seleccionarlo por primera vez
                Repeater {
                    id: menuPreloader
                    model: w.isTargetScreen ? w.menuItems : []
                    delegate: Loader {
                        id: menuLoader
                        anchors.fill: parent
                        property bool _hasBeenDisplayed: false
                        visible: index === w.displayedMenu
                        active: w.isTargetScreen && (index === w.displayedMenu || _hasBeenDisplayed)
                        source: modelData.source
                        onVisibleChanged: {
                            if (visible && !_hasBeenDisplayed) _hasBeenDisplayed = true
                        }
                        Component.onCompleted: {
                            if (visible) _hasBeenDisplayed = true
                        }
                        onLoaded: {
                            if (!item) return
                            // Foco teclado
                            if (item.hasOwnProperty("inputFocused"))
                                item.inputFocused = Qt.binding(() => w.inputInChild && w.activeMenu === index)
                            // Side: conectar señal de cierre del overlay (conexión imperativa,
                            // siempre confiable a diferencia de Connections con target dinámico)
                            if (item.hasOwnProperty("overlayCloseRequested"))
                                item.overlayCloseRequested.connect(function() {
                                    closeRequested()
                                })
                        }
                        // Bindings hacia el item cargado
                        Binding {
                            target: menuLoader.item
                            property: "overlaySide"
                            value: w.side
                            when: menuLoader.item !== null
                                  && menuLoader.item.hasOwnProperty("overlaySide")
                        }
                        Binding {
                            target: menuLoader.item
                            property: "sideFilePath"
                            value: w.sideFilePath
                            when: menuLoader.item !== null
                                  && menuLoader.item.hasOwnProperty("sideFilePath")
                        }
                    }
                }


            }
        }
    }

    Component.onDestruction: {
        focusHandoffTimer.stop()
        dropSnap.stop()
        if (saveProc.running) saveProc.running = false
    }
}