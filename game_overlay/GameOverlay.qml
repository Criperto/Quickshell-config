import QtQuick
import QtQuick.Effects
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Services.Mpris
import quickshell 1.0

PanelWindow {
    id: w
    property var modelData
    property string side: "left"

    signal closeRequested()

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
    }

    // ── Reordenamiento de íconos ────
    property string sideFilePath: ""   // pasado desde shell.qml
    property var    savedOrder:   []   // nombres de archivo en orden guardado
    property bool   reorderMode:  false
    property int    dragSourceIdx: -1
    property int    dragTargetIdx: -1

    function saveOrder() {
        if (!w.sideFilePath || !w.isPrimary) return
        var order = w.menuItems.map(function(item) {
            var src = item.source.toString()
            return src.substring(src.lastIndexOf("/") + 1)
        }).join(",")
        saveProc.command = [
            "bash", "-c",
            "printf '%s\\n%s\\n' '" + w.side + "' '" + order + "' > '" + w.sideFilePath + "'"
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

    readonly property bool isPrimary: screen === Quickshell.screens[0]

    // Item del loader activo (usado para reenvío de teclas)
    readonly property var activeLoaderItem: {
        if (w.displayedMenu >= 0 && w.displayedMenu < w.menuItems.length) {
            var loader = menuPreloader.itemAt(w.displayedMenu)
            return loader ? loader.item : null
        }
        return null
    }

    // ── Descubrimiento dinámico de menús ────
    // Cada .qml con  menuIcon / menuLabel  al nivel raíz es detectado automáticamente.
    property var menuItems: []

    readonly property string scanScript: Qt.resolvedUrl("scan_menus.sh").toString().replace("file://", "")

    // Acumulador temporal — evita reasignar w.menuItems en cada línea (O(n²))
    property var _scanBuffer: []

    Process {
        id: scanProc
        command: ["bash", w.scanScript]
        running: true
        stdout: SplitParser {
            onRead: (line) => {
                try {
                    var meta = JSON.parse(line.trim())
                    if (!meta.icon) return
                    w._scanBuffer.push({
                        icon:   meta.icon,
                        label:  meta.label,
                        source: Qt.resolvedUrl(meta.file)
                    })
                } catch(e) {}
            }
        }
        onExited: {
            // Asignación única tras todas las líneas
            var items = w._scanBuffer
            w._scanBuffer = []

            // Aplicar el orden guardado una vez que el scan terminó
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
        }
    }

    // ── Título de la ventana activa (hyprctl) ────
    property string windowTitle: ""
    property string _hyprBuf: ""

    Process {
        id: hyprctlProc
        command: ["hyprctl", "activewindow", "-j"]
        running: true
        stdout: SplitParser {
            onRead: (line) => { w._hyprBuf += line + "\n" }
        }
        onExited: (exitCode, exitStatus) => {
            try {
                var obj = JSON.parse(w._hyprBuf.trim())
                if (obj && obj.initialTitle) w.windowTitle = obj.initialTitle
            } catch(e) {}
        }
    }

    // Re-fetch título si el overlay se vuelve a mostrar en mismo proceso.
    // Con WlrKeyboardFocus.Exclusive el usuario no puede cambiar de ventana
    // mientras el overlay esté abierto, así que un disparo al abrir basta.
    onVisibleChanged: {
        if (visible) {
            w._hyprBuf = ""
            if (!hyprctlProc.running) hyprctlProc.running = true
        }
    }

    // ── Dimensiones del layout ────
    readonly property int sidebarW:    68
    readonly property int menuPanelW:  300
    readonly property int iconSize:    24
    readonly property int circleSize:  46

    screen: modelData
    exclusionMode:               ExclusionMode.Ignore
    WlrLayershell.layer:         WlrLayer.Overlay
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive
    WlrLayershell.namespace:     "gameoverlay"
    color: "transparent"
    anchors { top: true; left: true; bottom: true; right: true }

    // ── Foco y teclado ────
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

            if (!w.isPrimary) return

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

    // ── Fondo semitransparente (clic fuera cierra / retrocede) ────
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

    // ── UI: solo en pantalla primaria ────
    Item {
        visible: w.isPrimary
        anchors.fill: parent

        // ── Extractor de color de portada (SIEMPRE VISIBLE) ────
        // Vive fuera de los Loaders de menú (que pueden estar invisibles y
        // entonces no pintan). Escribe MediaColors.accentColor que los menús
        // consumen vía singleton.
        Item {
            id: mediaColorSource
            // Visible pero offscreen + opacity 0 → Qt lo rendereá (Canvas pinta),
            // user no lo ve. visible: false lo cullearía y Canvas no pintaría.
            x: -1000
            y: -1000
            width: 50
            height: 50
            opacity: 0

            property MprisPlayer player: MediaPrefs.pick(Mpris.players.values)
            readonly property bool hasCover: player !== null && (player.trackArtUrl || "") !== ""

            property string stableArtUrl: ""
            // Inicializar stableArtUrl con player ya activo al crear overlay.
            // onPlayerChanged NO dispara con valor inicial, así que sin esto
            // refresh() lee stableArtUrl="" y bailea — Canvas nunca pinta.
            Component.onCompleted: {
                var u = hasCover ? (player.trackArtUrl || "") : ""
                if (u) stableArtUrl = u
                Qt.callLater(extractorCanvas.refresh)
            }
            onPlayerChanged: {
                var u = hasCover ? (player.trackArtUrl || "") : ""
                if (u && u !== stableArtUrl) stableArtUrl = u
            }

            Connections {
                target:  mediaColorSource.player
                enabled: mediaColorSource.player !== null
                function onTrackArtUrlChanged() {
                    var u = mediaColorSource.player.trackArtUrl || ""
                    if (u && u !== mediaColorSource.stableArtUrl)
                        mediaColorSource.stableArtUrl = u
                }
            }

            // Image element como loader confiable. Carga async aunque sea
            // visible:false y dispara statusChanged consistentemente — el
            // path Canvas.loadImage/onImageLoaded falla intermitentemente al
            // arranque del proceso (primer open antes de cualquier song change).
            Image {
                id: coverProbe
                anchors.fill: parent
                source:       mediaColorSource.stableArtUrl
                sourceSize:   Qt.size(50, 50)
                fillMode:     Image.PreserveAspectCrop
                asynchronous: true
                cache:        true
                visible:      false
                onStatusChanged: if (status === Image.Ready) extractorCanvas.requestPaint()
            }

            Canvas {
                id: extractorCanvas
                anchors.fill: parent
                width: 50
                height: 50
                renderTarget: Canvas.Image

                function refresh() {
                    Qt.callLater(function() {
                        if (!mediaColorSource.hasCover) return
                        if (coverProbe.status === Image.Ready) requestPaint()
                    })
                }

                onAvailableChanged: if (available) refresh()

                onPaint: {
                    if (!mediaColorSource.hasCover) return
                    if (coverProbe.status !== Image.Ready) return

                    var ctx = getContext("2d")
                    ctx.clearRect(0, 0, 50, 50)
                    ctx.drawImage(coverProbe, 0, 0, 50, 50)
                    var data
                    try { data = ctx.getImageData(0, 0, 50, 50) } catch(e) { return }
                    if (!data || !data.data || data.data.length === 0) return

                    var px = data.data, count = px.length / 4
                    var r = 0, g = 0, b = 0
                    for (var i = 0; i < px.length; i += 4) {
                        r += px[i]; g += px[i + 1]; b += px[i + 2]
                    }
                    r = r / count / 255
                    g = g / count / 255
                    b = b / count / 255

                    var max = Math.max(r, g, b), min = Math.min(r, g, b)
                    var h = 0, s = 0, v = max, d = max - min
                    s = (max === 0) ? 0 : d / max
                    if (max !== min) {
                        if      (max === r) h = (g - b) / d + (g < b ? 6 : 0)
                        else if (max === g) h = (b - r) / d + 2
                        else                h = (r - g) / d + 4
                        h /= 6
                    }

                    MediaColors.accentColor = Qt.hsva(
                        h,
                        Math.min(1, Math.max(0.5, s * 1.5)),
                        Math.min(1, Math.max(0.65, v + 0.3)),
                        1
                    )
                }
            }

            Connections {
                target: mediaColorSource
                function onHasCoverChanged()     { extractorCanvas.refresh() }
                function onStableArtUrlChanged() { extractorCanvas.refresh() }
            }

            // Refresca colores al abrir cualquier panel (primer open sin cambio de canción).
            Connections {
                target: w
                function onDisplayedMenuChanged() {
                    if (w.displayedMenu >= 0) Qt.callLater(extractorCanvas.refresh)
                }
            }

            Timer {
                running: mediaColorSource.player !== null
                interval: 2000
                repeat: true
                onTriggered: extractorCanvas.refresh()
            }
        }

        // ── Reloj (pegado al lado opuesto al sidebar, arriba) ────
        Item {
            id: clockBox
            anchors.top: parent.top
            anchors.topMargin: 24
            // side=="left"  → reloj pegado a la derecha.
            // side=="right" → reloj pegado a la izquierda.
            // Mismo margen lateral que el margen superior.
            anchors.right: w.side === "left"  ? parent.right : undefined
            anchors.left:  w.side === "right" ? parent.left  : undefined
            anchors.rightMargin: 24
            anchors.leftMargin:  24
            width: clockText.implicitWidth
            height: clockText.implicitHeight

            property string timeStr: "--:--"
            property var dateObj: new Date()

            function updateTime() {
                var d = new Date()
                clockBox.dateObj = d
                function pad(n) { return (n < 10 ? "0" : "") + n }
                clockBox.timeStr = pad(d.getHours()) + ":" + pad(d.getMinutes())
            }

            Component.onCompleted: updateTime()

            Timer {
                interval: 1000
                repeat: true
                running: true
                triggeredOnStart: true
                onTriggered: clockBox.updateTime()
            }

            Text {
                id: clockText
                text: clockBox.timeStr
                color: Theme.text
                font.family: Theme.fontFamilyDisplay
                font.pointSize: 128
                font.weight: Font.Medium
            }
        }

        // ── Fecha (pegada debajo del reloj, centrada al reloj) ────
        Text {
            id: dateText
            anchors.top: clockBox.bottom
            anchors.topMargin: -12
            anchors.horizontalCenter: clockBox.horizontalCenter
            font.pointSize: 26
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
                if (I18n.currentLanguage === "en") {
                    var monthsTitle = I18n.tArr("common.calendar.months_title")
                    if (monthsTitle.length > 0) monthName = monthsTitle[d.getMonth()]
                    return dayName + ", " + monthName + " " + d.getDate()
                } else {
                    var ofStr = I18n.t("common.calendar.of", "de")
                    return dayName + " " + d.getDate() + " " + ofStr + " " + monthName
                }
            }
        }

        // ── Título de la ventana activa (abajo, mismo lado que el reloj, marquee) ────
        Item {
            id: windowTitleClip
            anchors.bottom: parent.bottom
            anchors.bottomMargin: 24
            anchors.right: w.side === "left"  ? parent.right : undefined
            anchors.left:  w.side === "right" ? parent.left  : undefined
            anchors.rightMargin: 24
            anchors.leftMargin:  24
            width: Math.min(windowTitleA.implicitWidth, parent.width / 2)
            height: windowTitleA.implicitHeight
            clip: true
            visible: w.windowTitle !== ""

            readonly property bool overflows: windowTitleA.implicitWidth > (parent.width / 2)
            readonly property real gap:    64
            readonly property real stride: windowTitleA.implicitWidth + gap
            property real offset: 0

            SequentialAnimation on offset {
                running: windowTitleClip.overflows
                loops: Animation.Infinite
                PauseAnimation  { duration: 2000 }
                NumberAnimation {
                    from: 0; to: -windowTitleClip.stride
                    duration: windowTitleClip.stride * 10
                    easing.type: Easing.Linear
                }
            }

            Text {
                id: windowTitleA
                x: windowTitleClip.offset
                text: w.windowTitle
                color: Theme.text
                opacity: 0.75
                font.family: Theme.fontFamily
                font.pointSize: 18
            }
            Text {
                x: windowTitleClip.offset + windowTitleClip.stride
                visible: windowTitleClip.overflows
                text: windowTitleA.text
                color: windowTitleA.color
                opacity: windowTitleA.opacity
                font: windowTitleA.font
            }
        }

        // ── Sidebar (barra de íconos) ────
        Rectangle {
            id: sidebar
            anchors {
                top:    parent.top
                bottom: parent.bottom
                left:   w.side === "left"  ? parent.left  : undefined
                right:  w.side === "right" ? parent.right : undefined
            }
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
                        enabled: !btnItem.isDragged
                        NumberAnimation { duration: 180; easing.type: Easing.OutCubic }
                    }
                    // Animación sólo en el snap final (no durante drag)
                    Behavior on dragY {
                        enabled: btnItem.snapping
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
                    Behavior on scale { NumberAnimation { duration: 140; easing.type: Easing.OutCubic } }

                    property bool _selected: w.activeMenu >= 0
                    ? (!w.inputInChild && w.activeMenu === index)
                    : (w.sidebarCursor === index)
                    color: _selected
                    ? Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.18)
                    : (iconHover.containsMouse
                    ? Qt.rgba(1, 1, 1, 0.18)
                    : Qt.rgba(1, 1, 1, 0.08))
                    Behavior on color { ColorAnimation { duration: 150 } }

                    // Borde: accent normal, foreground en modo reorden para el cursor
                    border.color: (w.reorderMode && w.sidebarCursor === index)
                        ? Theme.foreground
                        : (_selected ? Theme.accent : "transparent")
                    border.width: (w.reorderMode && w.sidebarCursor === index) ? 2 : 1.5
                    Behavior on border.color { ColorAnimation { duration: 130 } }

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

        // ── Panel de menú (slide desde el sidebar) ────
        // Item exterior con clip para que el slide no se "derrame" sobre el overlay
        Item {
            anchors {
                top:    parent.top
                bottom: parent.bottom
                left:   w.side === "left"  ? sidebar.right : undefined
                right:  w.side === "right" ? sidebar.left  : undefined
            }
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

                // Precarga todos los .qml de menú; solo cambia visibilidad al navegar
                Repeater {
                    id: menuPreloader
                    model: w.menuItems
                    delegate: Loader {
                        anchors.fill: parent
                        source: modelData.source
                        visible: index === w.displayedMenu
                        onLoaded: {
                            if (item && item.hasOwnProperty("inputFocused"))
                                item.inputFocused = Qt.binding(() => w.inputInChild && w.activeMenu === index)
                        }
                    }
                }
            }
        }
    }
}