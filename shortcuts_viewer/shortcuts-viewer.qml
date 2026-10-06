import "."
import quickshell 1.0
import QtQuick
import QtQuick.Layouts
import QtQuick.Controls
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland
import QtQuick.Effects
import Quickshell.Widgets

ShellRoot {
    id: shellRoot

    readonly property string widgetName: "shortcuts-viewer"
    readonly property string winTitle: "qs-" + widgetName
    
    readonly property string lockFile: {
        var runtimeDir = Quickshell.env("XDG_RUNTIME_DIR");
        if (runtimeDir) return runtimeDir + "/qs-" + widgetName + ".lock";
        var user = Quickshell.env("USER") || "user";
        return "/dev/shm/qs-" + widgetName + "-" + user + ".lock";
    }

    readonly property string shellRootPath: Quickshell.env("HOME") + "/.config/quickshell"

    // Monitor activo y dimensiones lógicas escaladas
    readonly property var  activeMonitor:    Hyprland.focusedMonitor ?? null
    readonly property real monScale:         (activeMonitor && activeMonitor.scale > 0) ? activeMonitor.scale : 1.0
    readonly property real monLogicalWidth:  activeMonitor ? (activeMonitor.width / monScale) : 1280
    readonly property real monLogicalHeight: activeMonitor ? (activeMonitor.height / monScale) : 720

    // LÓGICA DE INSTANCIA ÚNICA (Copiada idéntica de emoji-picker)
    Process {
        id: lockCheck
        command: ["/bin/sh", "-c",
            "L='" + lockFile + "'; " +
            "if [ -f \"$L\" ] && PID=$(cat \"$L\" 2>/dev/null) && [ -n \"$PID\" ] " +
            "&& kill -0 \"$PID\" 2>/dev/null && grep -q '" + widgetName + "' \"/proc/$PID/cmdline\" 2>/dev/null; then " +
            "  WIN=$(hyprctl clients -j 2>/dev/null | jq -r --arg P \"$PID\" " +
            "    '.[] | select(.pid == ($P|tonumber)) | \"\\(.address) \\(.workspace.id)\"' | head -1); " +
            "  if [ -z \"$WIN\" ]; then " +
            "    kill -TERM \"$PID\" 2>/dev/null; sleep 0.1; " +
            "    echo \"$PPID\" > \"$L\"; echo new; " +
            "  else " +
            "    WA=$(echo \"$WIN\" | awk '{print $1}'); " +
            "    WW=$(echo \"$WIN\" | awk '{print $2}'); " +
            "    AW=$(hyprctl activeworkspace -j 2>/dev/null | jq -r '.id'); " +
            "    if [ \"$WW\" = \"$AW\" ]; then kill -TERM \"$PID\"; " +
            "    else hyprctl dispatch \"hl.dsp.window.move({workspace=$AW,window=\\\"address:$WA\\\"})\" >/dev/null; " +
            "      hyprctl dispatch \"hl.dsp.focus({window=\\\"address:$WA\\\"})\" >/dev/null; fi; " +
            "    echo exists; " +
            "  fi; " +
            "else echo \"$PPID\" > \"$L\"; echo new; fi"]
        running: true
        stdout: SplitParser {
            onRead: line => {
                var t = line.trim();
                if (t === "exists") {
                    Qt.quit();
                } else if (t === "new") {
                    win.visible = true;
                }
            }
        }
    }

    Process {
        id: lockRemove
        command: ["/bin/sh", "-c", "rm -f '" + lockFile + "'"]
        running: false
        onRunningChanged: if (!running) Qt.quit()
    }

    Connections {
        target: Quickshell
        function onLastWindowClosed() {
            lockRemove.running = true
        }
    }

    Component.onDestruction: {
        Quickshell.execDetached(["rm", "-f", lockFile])
    }

    // Centrado dinámico de la ventana flotante en el monitor activo
    Timer {
        id: centerTimer
        interval: 80
        repeat: true
        running: false
        property int tries: 0
        onTriggered: {
            tries++
            var tl = (Hyprland.toplevels?.values ?? []).find(t => t.title === shellRoot.winTitle)
            if (tl) {
                var addr = "address:" + tl.address
                
                var mon = shellRoot.activeMonitor
                if (mon) {
                    var cx = Math.round((shellRoot.monLogicalWidth  - win.width) / 2) + mon.x
                    var cy = Math.round((shellRoot.monLogicalHeight - win.height) / 2) + mon.y
                    Hyprland.dispatch("hl.dsp.window.move({x=" + cx + ",y=" + cy + ",window=\"" + addr + "\"})")
                }
                running = false
            } else if (tries >= 15) {
                running = false
            }
        }
    }

    // VENTANA FLOTANTE DEL VISOR (Dimensiones proporcionales con 10%-20% de margen)
    FloatingWindow {
        id: win
        title:          shellRoot.winTitle
        color:          "transparent"
        visible:        false

        // Proporciones dinámicas: 80% de la pantalla por defecto, mínimo 60%
        implicitWidth:  Math.round(shellRoot.monLogicalWidth * 0.80)
        implicitHeight: Math.round(shellRoot.monLogicalHeight * 0.80)
        
        minimumSize:    Qt.size(
                            Math.min(750, Math.round(shellRoot.monLogicalWidth * 0.60)),
                            Math.min(550, Math.round(shellRoot.monLogicalHeight * 0.60))
                        )

        property bool _wasShown: false

        onVisibleChanged: {
            if (visible) {
                _wasShown = true;
                centerTimer.tries = 0;
                centerTimer.running = true;
                parserProcess.running = true; // Forzamos escaneo dinámico al abrir
                mainContainer.focus = true;   // Enfocamos el contenedor para recibir atajos de teclado
            } else if (_wasShown) {
                mainContainer.clearAllPhysicalKeys();
                lockRemove.running = true;
            }
        }

        onClosed: {
            if (_wasShown) lockRemove.running = true;
        }

        Component.onDestruction: {
            if (_wasShown) lockRemove.running = true;
        }

        Item {
            id: mainContainer
            anchors.fill: parent
            focus: true
            onActiveFocusChanged: if (!activeFocus) clearAllPhysicalKeys()
            Keys.onEscapePressed: lockRemove.running = true

            // Espías globales de clics de mouse de alto rendimiento (Monitoreo pasivo de HandlerPoint)
            PointHandler {
                id: leftClickTracker
                acceptedButtons: Qt.LeftButton
                onPointChanged: {
                    var scrollPressed = (typeof hScrollBar !== "undefined" && hScrollBar && hScrollBar.pressed);
                    var listDragging = (typeof categoriesListView !== "undefined" && categoriesListView && (categoriesListView.dragging || categoriesListView.flicking));
                    mainContainer.keyPhysicalStateChanged("CLICK L", point.pressed || scrollPressed || listDragging);

                    // Si se hace click y es fuera del buscador, quitarle el foco. Si es dentro, asegurar que tiene el foco.
                    if (point.pressed && typeof searchContainer !== "undefined" && searchContainer) {
                        var localPos = mainContainer.mapToItem(searchContainer, point.position.x, point.position.y);
                        if (!searchContainer.contains(localPos)) {
                            if (typeof searchField !== "undefined" && searchField) {
                                if (searchField.focus) {
                                    searchField.focus = false;
                                    mainContainer.forceActiveFocus();
                                } else {
                                    lockRemove.running = true;
                                }
                            } else {
                                lockRemove.running = true;
                            }
                        } else {
                            if (typeof searchField !== "undefined" && searchField) {
                                searchField.focus = true;
                                searchField.forceActiveFocus();
                            }
                        }
                    }
                }
            }

            PointHandler {
                id: rightClickTracker
                acceptedButtons: Qt.RightButton
                onPointChanged: mainContainer.keyPhysicalStateChanged("CLICK R", point.pressed)
            }

            // Señales de broadcast de teclado físico de alto rendimiento
            signal keyPhysicalStateChanged(string keyName, bool isPressed)
            signal clearAllPhysicalKeys()

            onClearAllPhysicalKeys: {
                physicalSuper = false;
                physicalShift = false;
                physicalAlt = false;
                physicalCtrl = false;
                keyPhysicalStateChanged("CLICK L", false);
                keyPhysicalStateChanged("CLICK R", false);
            }

            // Atrapamos eventos de teclado globales y modificadores
            Keys.onPressed: event => {
                updateKeyPhysicalState(event, true);
            }
            Keys.onReleased: event => {
                updateKeyPhysicalState(event, false);
            }

            // Modificadores activos
            property bool physicalSuper: false
            property bool physicalShift: false
            property bool physicalAlt: false
            property bool physicalCtrl: false

            function updateKeyPhysicalState(keyEvent, isPressed) {
                var key = keyEvent.key;
                
                // Sincronizar modificadores lógicos locales y emitir señales según la máscara del evento
                var mods = keyEvent.modifiers;
                
                physicalSuper = (mods & Qt.MetaModifier) !== 0;
                keyPhysicalStateChanged("SUPER", physicalSuper);
                keyPhysicalStateChanged("WIN", physicalSuper);
                
                physicalShift = (mods & Qt.ShiftModifier) !== 0;
                keyPhysicalStateChanged("SHIFT", physicalShift);
                
                physicalAlt   = (mods & Qt.AltModifier) !== 0;
                keyPhysicalStateChanged("ALT", physicalAlt);
                
                physicalCtrl  = (mods & Qt.ControlModifier) !== 0;
                keyPhysicalStateChanged("CTRL", physicalCtrl);

                // Si la tecla física es un modificador, ya lo manejamos arriba, no emitir doble
                if (key === Qt.Key_Super_L || key === Qt.Key_Super_R || 
                    key === Qt.Key_Shift || 
                    key === Qt.Key_Alt || 
                    key === Qt.Key_Control) {
                    return;
                }

                // Emitir señales para las demás teclas individuales
                if (key === Qt.Key_Space) {
                    keyPhysicalStateChanged("SPACE", isPressed);
                    keyPhysicalStateChanged("ESPACIO", isPressed);
                } else if (key === Qt.Key_Return || key === Qt.Key_Enter) {
                    keyPhysicalStateChanged("ENTER", isPressed);
                } else if (key === Qt.Key_Tab) {
                    keyPhysicalStateChanged("TAB", isPressed);
                } else if (key === Qt.Key_Escape) {
                    keyPhysicalStateChanged("ESCAPE", isPressed);
                    keyPhysicalStateChanged("ESC", isPressed);
                } else if (key === Qt.Key_Up) {
                    keyPhysicalStateChanged("UP", isPressed);
                } else if (key === Qt.Key_Down) {
                    keyPhysicalStateChanged("DOWN", isPressed);
                } else if (key === Qt.Key_Left) {
                    keyPhysicalStateChanged("LEFT", isPressed);
                } else if (key === Qt.Key_Right) {
                    keyPhysicalStateChanged("RIGHT", isPressed);
                } else if (key === Qt.Key_Slash) {
                    keyPhysicalStateChanged("/", isPressed);
                    keyPhysicalStateChanged("SLASH", isPressed);
                } else if (key === Qt.Key_Comma) {
                    keyPhysicalStateChanged(",", isPressed);
                } else if (key === Qt.Key_Period) {
                    keyPhysicalStateChanged(".", isPressed);
                } else if (key === Qt.Key_Minus) {
                    keyPhysicalStateChanged("-", isPressed);
                } else if (key === Qt.Key_Equal) {
                    keyPhysicalStateChanged("=", isPressed);
                } else if (key >= Qt.Key_A && key <= Qt.Key_Z) {
                    var ch = String.fromCharCode(key);
                    keyPhysicalStateChanged(ch, isPressed);
                } else if (key >= Qt.Key_0 && key <= Qt.Key_9) {
                    var num = (key - Qt.Key_0).toString();
                    keyPhysicalStateChanged(num, isPressed);
                } else if (key >= Qt.Key_F1 && key <= Qt.Key_F12) {
                    var fNum = "F" + (key - Qt.Key_F1 + 1);
                    keyPhysicalStateChanged(fNum, isPressed);
                } else {
                    if (keyEvent.text) {
                        keyPhysicalStateChanged(keyEvent.text.toUpperCase(), isPressed);
                    }
                }
            }

            // Estado de datos (Usamos arrays puros de JS para evitar mutación de ListModel)
            property var rawShortcutsList: []
            property var categoriesList: []
            property var shortcutsByCategory: ({})
            
            // Función de filtrado interactivo
            function filterModel(searchTxt) {
                var query = searchTxt.toLowerCase().trim();
                var tempMap = {};

                // 1. Obtener la lista estática completa de categorías únicas presentes en la base de datos
                var allCats = [];
                for (var i = 0; i < rawShortcutsList.length; i++) {
                    var cat = rawShortcutsList[i].category;
                    if (allCats.indexOf(cat) === -1) {
                        allCats.push(cat);
                    }
                }

                var categoryPriority = [
                    "common.categories.system",
                    "common.categories.window_management",
                    "common.categories.focus_management",
                    "common.categories.workspace_management",
                    "common.categories.media",
                    "common.categories.apps"
                ];

                allCats.sort(function(a, b) {
                    var idxA = categoryPriority.indexOf(a);
                    var idxB = categoryPriority.indexOf(b);
                    if (idxA === -1) idxA = 999;
                    if (idxB === -1) idxB = 999;
                    return idxA - idxB;
                });

                // 2. Inicializar el mapa para todas las categorías encontradas
                for (var i = 0; i < allCats.length; i++) {
                    tempMap[allCats[i]] = [];
                }

                // 3. Rellenar el mapa sólo con los atajos que coinciden con la búsqueda
                for (var i = 0; i < rawShortcutsList.length; i++) {
                    var item = rawShortcutsList[i];
                    
                    var matchSearch = (query === "") 
                        || I18n.t(item.action, item.action).toLowerCase().indexOf(query) !== -1 
                        || item.command.toLowerCase().indexOf(query) !== -1
                        || item.keys.join(" ").toLowerCase().indexOf(query) !== -1
                        || I18n.t(item.category).toLowerCase().indexOf(query) !== -1;

                    if (matchSearch) {
                        tempMap[item.category].push(item);
                    }
                }

                categoriesList = allCats;
                shortcutsByCategory = tempMap;
            }

            // Función de cálculo de ancho de tarjeta estable para evitar recursión de layout y fugas de memoria
            function calculateCardWidth(categoryKey, cardHeight) {
                var items = shortcutsByCategory[categoryKey] ?? [];
                var totalItems = items.length;
                if (totalItems === 0) return 380 + 32;

                var availableHeight = cardHeight - 32 - 25 - 12; // margins (32) + header (~25) + spacing (12)
                var itemsPerCol = Math.floor((availableHeight + 10) / 58); // (avail + spacing) / (itemHeight + spacing)
                if (itemsPerCol < 1) itemsPerCol = 1;

                var cols = Math.ceil(totalItems / itemsPerCol);
                if (cols < 1) cols = 1;

                return cols * 380 + (cols - 1) * 10 + 32;
            }

            // LECTURA DE CACHÉ INSTANTÁNEA (0ms startup latency)
            FileView {
                id: cacheView
                path: Quickshell.env("HOME") + "/.cache/qs_shortcuts_" + (I18n.currentLanguage || "es_ar") + ".json"
                onFileChanged: mainContainer.loadCache()
            }

            function loadCache() {
                try {
                    var txt = cacheView.text()
                    if (txt && txt.trim() !== "") {
                        var data = JSON.parse(txt)
                        mainContainer.rawShortcutsList = data
                        mainContainer.filterModel(searchField.text)
                        return true
                    }
                } catch(e) {
                    console.log("[Shortcuts Viewer] Cache miss/parse error: " + e)
                }
                return false
            }

            Component.onCompleted: {
                if (!mainContainer.loadCache()) {
                    parserProcess.running = true
                }
            }

            // PROCESO PARSER (Fallback si el caché no existe)
            property string parserAccumulator: ""
            Process {
                id: parserProcess
                command: [shellRoot.shellRootPath + "/shortcuts_viewer/parse_shortcuts.py", I18n.currentLanguage]
                running: false
                stdout: SplitParser {
                    onRead: line => {
                        mainContainer.parserAccumulator += line + "\n";
                    }
                }
                onRunningChanged: {
                    if (!running) {
                        try {
                            var data = JSON.parse(mainContainer.parserAccumulator);
                            mainContainer.rawShortcutsList = data;
                            mainContainer.filterModel(searchField.text);
                        } catch (e) {
                            console.log("[Shortcuts Viewer] Error parseando salida del script: " + e);
                        }
                        mainContainer.parserAccumulator = "";
                    }
                }
            }

            Connections {
                target: I18n
                function onCurrentLanguageChanged() {
                    if (!mainContainer.loadCache()) {
                        parserProcess.running = true;
                    }
                }
            }

            // Fondo translúcido con MultiEffect (Sombra premium y esquinas)
            Rectangle {
                id: cardBg
                anchors.fill: parent
                radius: 16
                color: Qt.hsva(Theme.surface.hsvHue,
                               Math.min(1, Theme.surface.hsvSaturation),
                               Math.min(1, Theme.surface.hsvValue + 0.03),
                               GamemodeService.gamemodeActive ? 1.0 : Theme.panelOpacity)
                
                border.color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.08)
                border.width: 1

                layer.enabled: true
                layer.effect: MultiEffect {
                    shadowEnabled: true
                    shadowColor: "#E0000000"
                    shadowBlur: 0.9
                    shadowVerticalOffset: 16
                }

                // Círculo de glow interactivo (Mouse Tracker Glow)
                MouseArea {
                    id: mouseTracker
                    anchors.fill: parent
                    hoverEnabled: true
                    propagateComposedEvents: true
                    acceptedButtons: Qt.NoButton
                }

                Rectangle {
                    z: -1
                    width: 380; height: 380; radius: 190
                    x: mouseTracker.mouseX - 190
                    y: mouseTracker.mouseY - 190
                    color: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.04)
                    opacity: mouseTracker.containsMouse ? 1 : 0
                    Behavior on opacity { NumberAnimation { duration: 250 } }
                    layer.enabled: Theme.animationsEnabled
                    layer.effect: MultiEffect {
                        blurEnabled: HyprlandConfig.blurEnabled && Theme.animationsEnabled
                        blurMax: HyprlandConfig.quickshellBlurMax
                        blur: 0.85
                    }
                }
            }

            // CONTENIDO PRINCIPAL
            ColumnLayout {
                anchors.fill: parent
                anchors.margins: 24
                spacing: 16

                // ── Cabecera y Buscador ───────────────────────────────────
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 16

                    Image {
                        width: 28; height: 28
                        source: Theme.iconsPath + "keyboard.svg"
                        sourceSize: Qt.size(28, 28)
                        layer.enabled: true
                        layer.effect: MultiEffect {
                            colorization: 1.0
                            colorizationColor: Theme.accent
                        }
                    }

                    ColumnLayout {
                        spacing: 0
                        Text {
                            text: I18n.t("config.shortcuts", "Atajos de Teclado")
                            color: Theme.text
                            font { pixelSize: 18; bold: true; family: Theme.fontFamilyDisplay }
                        }
                        Text {
                            text: I18n.t("bar.widgets.recording.recording", "Listado dinámico y buscador en tiempo real")
                            color: Theme.muted
                            font { pixelSize: 11; family: Theme.fontFamily }
                        }
                    }

                    Item { Layout.fillWidth: true }

                    // Barra de búsqueda Premium
                    Rectangle {
                        id: searchContainer
                        Layout.preferredWidth: 320
                        Layout.preferredHeight: 38
                        radius: 10
                        color: searchField.activeFocus 
                            ? Qt.hsva(Theme.surface.hsvHue, Theme.surface.hsvSaturation, Theme.surface.hsvValue - 0.05, 0.5)
                            : Qt.hsva(Theme.surface.hsvHue, Theme.surface.hsvSaturation, Theme.surface.hsvValue - 0.02, 0.3)
                        
                        border.color: searchField.activeFocus 
                            ? Theme.accent 
                            : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.1)
                        border.width: 1.5

                        Behavior on border.color { ColorAnimation { duration: 150 } }

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 12
                            anchors.rightMargin: 12
                            spacing: 8

                            Image {
                                width: 14; height: 14
                                source: Theme.iconsPath + "search.svg"
                                sourceSize: Qt.size(14, 14)
                                layer.enabled: true
                                layer.effect: MultiEffect {
                                    colorization: 1.0
                                    colorizationColor: searchField.activeFocus ? Theme.accent : Theme.muted
                                }
                            }

                            TextField {
                                MouseArea {
                                    anchors.fill: parent
                                    acceptedButtons: Qt.RightButton
                                    onClicked: (mouse) => {
                                        if (mouse.button === Qt.RightButton) {
                                            sharedContextMenu.open(parent)
                                        }
                                    }
                                }
                                id: searchField
                                Layout.fillWidth: true
                                placeholderText: I18n.t("common.actions.search", "Buscar...")
                                color: Theme.text
                                selectionColor: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.3)
                                selectedTextColor: Theme.color15
                                font { pixelSize: 13; family: Theme.fontFamily }
                                background: Item {} // Remove default background
                                cursorDelegate: Component {
                                    Rectangle {
                                        width: 3
                                        radius: 1.5
                                        color: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.65)
                                    }
                                }
                                selectByMouse: true
                                activeFocusOnTab: true
                                focus: true

                                // Bloquear menú de click derecho nativo
                                MouseArea {
                                    anchors.fill: parent
                                    acceptedButtons: Qt.RightButton
                                }

                                Keys.onPressed: event => {
                                     if (event.key === Qt.Key_Escape) {
                                         searchField.focus = false;
                                         mainContainer.forceActiveFocus();
                                         event.accepted = true;
                                     } else {
                                         mainContainer.updateKeyPhysicalState(event, true);
                                         event.accepted = false; // Permitir que la búsqueda escriba
                                     }
                                 }
                                 Keys.onReleased: event => {
                                     if (event.key === Qt.Key_Escape) {
                                         event.accepted = true;
                                     } else {
                                         mainContainer.updateKeyPhysicalState(event, false);
                                         event.accepted = false;
                                     }
                                 }

                                onTextChanged: mainContainer.filterModel(text)
                            }
                        }
                    }
                }

                // Separador sutil
                Rectangle {
                    Layout.fillWidth: true; height: 1
                    color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.06)
                }

                // ── VISTA HORIZONTAL DE CATEGORÍAS (KANBAN STYLE) ─────────
                ListView {
                    id: categoriesListView
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    orientation: ListView.Horizontal
                    spacing: 20
                    clip: true
                    model: mainContainer.categoriesList
                    boundsBehavior: Flickable.StopAtBounds

                    // ScrollBar horizontal premium
                    ScrollBar.horizontal: ScrollBar {
                        id: hScrollBar
                        policy: ScrollBar.AsNeeded
                        visible: !Theme.hideScrollbars && (size < 1.0)
                        contentItem: Rectangle {
                            implicitHeight: 4; radius: 2
                            color: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.45)
                        }
                    }

                    delegate: categoryCardDelegate
                }
            }
        }
    }

    // ── DELEGADOS DE LA LISTA ───────────────────────────────────────────────

    // 1. Delegado para cada columna/tarjeta de categoría
    Component {
        id: categoryCardDelegate
        Rectangle {
            id: cardCol
            
            // El ancho se calcula de manera estática y matemática para evitar bucles de renderizado y OOM
            width: mainContainer.calculateCardWidth(categoryKey, height)
            height: categoriesListView.height - 12
            radius: 12
            color: Qt.hsva(Theme.surface.hsvHue, Theme.surface.hsvSaturation, Theme.surface.hsvValue - 0.01, 0.25)
            border.color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.05)
            border.width: 1

            readonly property string categoryKey: modelData

            ColumnLayout {
                anchors.fill: parent
                anchors.margins: 16
                spacing: 12

                RowLayout {
                    id: headerLayout
                    Layout.fillWidth: true
                    spacing: 8
                    
                    Text {
                        text: I18n.t(categoryKey).toUpperCase()
                        color: Theme.accent
                        font { pixelSize: 12; bold: true; family: Theme.fontFamilyDisplay; letterSpacing: 1.5 }
                    }

                    Rectangle {
                        Layout.fillWidth: true; height: 1
                        color: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.15)
                    }
                }

                // Contenedor que permite al Flow crecer a lo ancho libremente
                Item {
                    Layout.fillWidth: true
                    Layout.fillHeight: true

                    Flow {
                        id: shortcutsFlow
                        height: parent.height
                        flow: Flow.TopToBottom
                        spacing: 10 // Separación de filas y columnas

                        Repeater {
                            model: mainContainer.shortcutsByCategory[categoryKey] ?? []
                            delegate: shortcutItemDelegate
                        }
                    }
                }
            }
        }
    }

    // 2. Delegado para cada fila de atajo dentro de la columna
    Component {
        id: shortcutItemDelegate
        Rectangle {
            id: rowWrapper
            width: 380 // Ancho de columna fijo para evitar bucles de binding en el Flow
            height: 48 // Altura fija y estable para evitar que re-ajuste el Flow al hacer hover
            radius: 8
            color: hoverHandler.hovered
                ? Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.03)
                : "transparent"

            border.color: hoverHandler.hovered
                ? Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.05)
                : "transparent"
            border.width: 1

            Behavior on color { ColorAnimation { duration: 100 } }

            HoverHandler {
                id: hoverHandler
            }

            readonly property var shortcutData: modelData

            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 10
                anchors.rightMargin: 10
                spacing: 12

                // Columna izquierda: Combinación de Teclas (Keycaps con BorderImage SVG de altura 32)
                Row {
                    spacing: 4
                    Layout.alignment: Qt.AlignVCenter

                    Repeater {
                        model: shortcutData.keys
                        delegate: Row {
                            spacing: 4
                            anchors.verticalCenter: parent ? parent.verticalCenter : undefined

                            Item {
                                id: kcp
                                width: Math.max(36, keyContent.width + 20)
                                height: 36
                                 
                                property bool isKeyPhysicalPressed: false
                                readonly property bool isKeycapPressed: keyPressArea.pressed || isKeyPhysicalPressed

                                Connections {
                                    target: mainContainer
                                    function onKeyPhysicalStateChanged(keyName, isPressed) {
                                        if (keyName === modelData.toString().toUpperCase()) {
                                            // No activar el click físico global si el cursor está sobre este keycap
                                            if (keyName === "CLICK L" || keyName === "CLICK R") {
                                                if (keyPressArea.containsMouse) return;
                                            }
                                            kcp.isKeyPhysicalPressed = isPressed;
                                        }
                                    }
                                    function onClearAllPhysicalKeys() {
                                        kcp.isKeyPhysicalPressed = false;
                                    }
                                }

                                MouseArea {
                                    id: keyPressArea
                                    anchors.fill: parent
                                    hoverEnabled: true
                                }

                                BorderImage {
                                    id: shadowLayer
                                    anchors.fill: parent
                                    source: shellRoot.shellRootPath + "/shortcuts_viewer/assets/keycap_shadow.svg"
                                    border { left: 5; top: 5; right: 5; bottom: 8 }
                                    horizontalTileMode: BorderImage.Stretch
                                    verticalTileMode: BorderImage.Stretch
                                    visible: !kcp.isKeycapPressed
                                    
                                    layer.enabled: true
                                    layer.effect: MultiEffect {
                                        colorization: 1.0
                                        colorizationColor: Qt.darker(Theme.color15, 1.45)
                                    }
                                }

                                BorderImage {
                                    id: bodyLayer
                                    anchors.fill: parent
                                    anchors.topMargin: kcp.isKeycapPressed ? 3 : 0
                                    anchors.bottomMargin: kcp.isKeycapPressed ? -3 : 0
                                    source: shellRoot.shellRootPath + "/shortcuts_viewer/assets/keycap_body.svg"
                                    border { left: 5; top: 5; right: 5; bottom: 8 }
                                    horizontalTileMode: BorderImage.Stretch
                                    verticalTileMode: BorderImage.Stretch
                                    
                                    layer.enabled: true
                                    layer.effect: MultiEffect {
                                        colorization: 1.0
                                        colorizationColor: Theme.color15
                                    }
                                }

                                Rectangle {
                                    anchors.fill: parent
                                    anchors.leftMargin: 5
                                    anchors.rightMargin: 5
                                    anchors.topMargin: kcp.isKeycapPressed ? 8 : 5
                                    anchors.bottomMargin: kcp.isKeycapPressed ? 8 : 11
                                    radius: 2.5
                                    color: Theme.surface
                                }

                                Row {
                                    id: keyContent
                                    z: 2
                                    anchors.centerIn: parent
                                    anchors.verticalCenterOffset: kcp.isKeycapPressed ? 0 : -3
                                    spacing: 4

                                    Image {
                                        id: iconPlaceholder
                                        source: {
                                            if (!modelData) return "";
                                            var k = modelData.toString().toLowerCase();
                                            if (k === "super" || k === "win") {
                                                return DistroInfo.logoPath !== "" ? DistroInfo.logoPath : (shellRoot.shellRootPath + "/shortcuts_viewer/assets/win_logo.svg");
                                            }
                                            if (k === "up" || k === "down" || k === "left" || k === "right") {
                                                return Theme.iconsPath + "chevron-down.svg";
                                            }
                                            if (k === "click l") {
                                                return shellRoot.shellRootPath + "/shortcuts_viewer/assets/mouse_l.svg";
                                            }
                                            if (k === "click r") {
                                                return shellRoot.shellRootPath + "/shortcuts_viewer/assets/mouse_r.svg";
                                            }
                                            
                                            // Mapeo de teclas de hardware XF86 a íconos vectoriales
                                            var xf86Map = {
                                                "xf86audioraisevolume": "audio-volume-high.svg",
                                                "xf86audiolowervolume": "audio-volume-low.svg",
                                                "xf86audiomute": "audio-volume-muted.svg",
                                                "xf86audiostop": "stop.svg",
                                                "xf86audionext": "skip-forward.svg",
                                                "xf86audiopause": "pause.svg",
                                                "xf86audioplay": "play.svg",
                                                "xf86audioprev": "skip-back.svg",
                                                "xf86calculator": "calculate.svg",
                                                "xf86explorer": "folder.svg",
                                                "xf86mail": "mail.svg",
                                                "xf86tools": "tools.svg"
                                            };
                                            if (xf86Map[k] !== undefined) {
                                                return shellRoot.shellRootPath + "/shortcuts_viewer/assets/" + xf86Map[k];
                                            }
                                            return "";
                                        }
                                        visible: source !== ""
                                        sourceSize.width: 12
                                        sourceSize.height: 12
                                        fillMode: Image.PreserveAspectFit
                                        rotation: {
                                            if (!modelData) return 0;
                                            var k = modelData.toString().toLowerCase();
                                            if (k === "up") return 180;
                                            if (k === "left") return 90;
                                            if (k === "right") return 270;
                                            return 0; // down, super, win, click l, click r, xf86, etc.
                                        }
                                        layer.enabled: true
                                        layer.effect: MultiEffect {
                                            colorization: 1.0
                                            colorizationColor: Theme.color15
                                        }
                                    }

                                    Text {
                                        text: {
                                            if (!modelData) return "";
                                            var k = modelData.toString().toLowerCase();
                                            if (k === "super" || k === "win" || k === "up" || k === "down" || 
                                                k === "left" || k === "right" || k === "click l" || k === "click r" || 
                                                k.indexOf("xf86") === 0) {
                                                return "";
                                            }
                                            return modelData.toString();
                                        }
                                        color: Theme.color15
                                        font { pixelSize: 10; bold: true; family: Theme.fontFamilyMonospace }
                                    }
                                }
                            }

                            Text {
                                text: "+"
                                color: Theme.muted
                                font { pixelSize: 13; bold: true; family: Theme.fontFamilyDisplay }
                                anchors.verticalCenter: parent.verticalCenter
                                anchors.verticalCenterOffset: -2
                                visible: index < (shortcutData.keys.length - 1)
                            }
                        }
                    }
                }

                // Columna derecha: Acción / Descripción e Ipc Comando al hover
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 2
                    Layout.alignment: Qt.AlignVCenter

                    Text {
                        id: actionText
                        Layout.fillWidth: true
                        text: I18n.t(shortcutData.action, shortcutData.action)
                        color: Theme.text
                        elide: Text.ElideRight
                        wrapMode: Text.WordWrap
                        maximumLineCount: 2
                        font { pixelSize: 13; family: Theme.fontFamily }
                    }

                    Text {
                        id: cmdText
                        text: shortcutData.command
                        color: Theme.muted
                        elide: Text.ElideRight
                        Layout.fillWidth: true
                        font { pixelSize: 10; family: Theme.fontFamilyMonospace }
                        opacity: hoverHandler.hovered ? 0.8 : 0.0
                        visible: opacity > 0.0

                        Behavior on opacity {
                            enabled: Theme.animationsEnabled
                            NumberAnimation { duration: 150 }
                        }
                    }
                }
            }
        }
    }

    ContextMenu {
        id: sharedContextMenu
    }
}
