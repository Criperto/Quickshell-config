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

    // Monitor activo
    readonly property var activeMonitor: Hyprland.focusedMonitor ?? null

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
                    var cx = Math.round((mon.width  - win.width) / 2) + mon.x
                    var cy = Math.round((mon.height - win.height) / 2) + mon.y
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
        implicitWidth:  shellRoot.activeMonitor ? Math.round(shellRoot.activeMonitor.width * 0.80) : 1000
        implicitHeight: shellRoot.activeMonitor ? Math.round(shellRoot.activeMonitor.height * 0.80) : 750
        
        minimumSize:    shellRoot.activeMonitor 
                        ? Qt.size(Math.round(shellRoot.activeMonitor.width * 0.60), Math.round(shellRoot.activeMonitor.height * 0.60)) 
                        : Qt.size(750, 550)

        onVisibleChanged: if (visible) {
            centerTimer.tries = 0;
            centerTimer.running = true;
            parserProcess.running = true; // Forzamos escaneo dinámico al abrir
        }

        Item {
            id: mainContainer
            anchors.fill: parent
            focus: true
            Keys.onEscapePressed: shellRoot.lockRemove.running = true

            // Estado de datos (Usamos arrays puros de JS para evitar mutación de ListModel)
            property var rawShortcutsList: []
            property var filteredShortcutsList: []
            
            // Función de filtrado interactivo
            function filterModel(searchTxt) {
                var query = searchTxt.toLowerCase().trim();
                var tempFiltered = [];
                var currentCatHeader = "";

                for (var i = 0; i < rawShortcutsList.length; i++) {
                    var item = rawShortcutsList[i];
                    
                    var matchSearch = (query === "") 
                        || item.action.toLowerCase().indexOf(query) !== -1 
                        || item.command.toLowerCase().indexOf(query) !== -1
                        || item.keys.join(" ").toLowerCase().indexOf(query) !== -1
                        || I18n.t(item.category).toLowerCase().indexOf(query) !== -1;

                    if (matchSearch) {
                        // Insertamos cabecera si cambia de categoría
                        if (item.category !== currentCatHeader) {
                            currentCatHeader = item.category;
                            tempFiltered.push({
                                "isHeader": true,
                                "categoryKey": currentCatHeader,
                                "keys": [],
                                "action": "",
                                "command": "",
                                "category": ""
                            });
                        }
                        
                        tempFiltered.push({
                            "isHeader": false,
                            "categoryKey": "",
                            "keys": item.keys,
                            "action": item.action,
                            "command": item.command,
                            "category": item.category
                        });
                    }
                }
                filteredShortcutsList = tempFiltered;
            }

            // PROCESO PARSER (Llamada al script Python)
            property string parserAccumulator: ""
            Process {
                id: parserProcess
                command: [shellRoot.shellRootPath + "/shortcuts_viewer/parse_shortcuts.py"]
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

            // Fondo translúcido con MultiEffect (Sombra premium y esquinas)
            Rectangle {
                id: cardBg
                anchors.fill: parent
                radius: 16
                color: Qt.hsva(Theme.surface.hsvHue,
                               Math.min(1, Theme.surface.hsvSaturation),
                               Math.min(1, Theme.surface.hsvValue + 0.03), 0.94)
                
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
                    layer.enabled: true
                    layer.effect: MultiEffect {
                        blurEnabled: true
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
                                id: searchField
                                Layout.fillWidth: true
                                placeholderText: I18n.t("common.actions.search", "Buscar...")
                                color: Theme.text
                                font { pixelSize: 13; family: Theme.fontFamily }
                                background: Item {} // Remove default background
                                selectByMouse: true
                                activeFocusOnTab: true
                                focus: true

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

                // ── LISTA DE SHORTCUTS ────────────────────────────────────
                ListView {
                    id: shortcutsList
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    clip: true
                    model: mainContainer.filteredShortcutsList
                    spacing: 8
                    boundsBehavior: Flickable.StopAtBounds

                    // Estilo de ScrollBar idéntico a Config
                    ScrollBar.vertical: ScrollBar {
                        policy: ScrollBar.AsNeeded
                        visible: size < 1.0
                        contentItem: Rectangle {
                            implicitWidth: 4; radius: 2
                            color: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.45)
                        }
                    }

                    delegate: Loader {
                        id: delegateLoader
                        width: shortcutsList.width - 12
                        sourceComponent: modelData.isHeader ? categoryHeaderDelegate : shortcutItemDelegate
                        
                        // Propiedad del modelo de solo lectura accesible para componentes hijos
                        readonly property var itemData: modelData
                    }
                }
            }
        }
    }

    // ── DELEGADOS DE LA LISTA ───────────────────────────────────────────────

    // 1. Cabecera de Categorías
    Component {
        id: categoryHeaderDelegate
        ColumnLayout {
            width: parent.width
            spacing: 4
            
            // Margen superior para separar categorías
            Item { Layout.preferredHeight: 8 }

            RowLayout {
                Layout.fillWidth: true
                spacing: 8
                
                Text {
                    text: I18n.t(itemData.categoryKey).toUpperCase()
                    color: Theme.accent
                    font { pixelSize: 11; bold: true; family: Theme.fontFamilyDisplay; letterSpacing: 1.5 }
                }

                Rectangle {
                    Layout.fillWidth: true; height: 1
                    color: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.15)
                }
            }
            Item { Layout.preferredHeight: 4 }
        }
    }

    // 2. Fila del Atajo (Keycaps con BorderImage SVG y texto/iconos overlay forzados por encima con z: 2)
    Component {
        id: shortcutItemDelegate
        Rectangle {
            id: rowWrapper
            width: parent.width
            height: 48
            radius: 10
            color: hoverHandler.containsMouse
                ? Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.03)
                : "transparent"

            border.color: hoverHandler.containsMouse
                ? Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.05)
                : "transparent"
            border.width: 1

            Behavior on color { ColorAnimation { duration: 100 } }

            HoverHandler {
                id: hoverHandler
            }

            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 12
                anchors.rightMargin: 12
                spacing: 16

                // Sección izquierda: Combinación de Teclas (Keycaps en Row nativo para evitar estiramiento)
                Row {
                    spacing: 6
                    Layout.alignment: Qt.AlignVCenter
                    Repeater {
                        model: itemData.keys
                        delegate: Row {
                            spacing: 6
                            anchors.verticalCenter: parent ? parent.verticalCenter : undefined

                            Item {
                                id: kcp
                                
                                // Ancho adaptativo automático basado en el contenido real
                                width: Math.max(56, keyContent.width + 24)
                                height: 42

                                // 1. Capa inferior (Sombra/Base 3D de SVG) - Margen bottom mayor para 9-slice seguro
                                BorderImage {
                                    id: shadowLayer
                                    anchors.fill: parent
                                    source: shellRoot.shellRootPath + "/shortcuts_viewer/assets/keycap_shadow.svg"
                                    border { left: 6; top: 6; right: 6; bottom: 10 }
                                    horizontalTileMode: BorderImage.Stretch
                                    verticalTileMode: BorderImage.Stretch
                                    
                                    layer.enabled: true
                                    layer.effect: MultiEffect {
                                        colorization: 1.0
                                        colorizationColor: Qt.darker(Theme.color15, 1.45)
                                    }
                                }

                                // 2. Capa superior (Cuerpo del Keycap de SVG)
                                BorderImage {
                                    id: bodyLayer
                                    anchors.fill: parent
                                    source: shellRoot.shellRootPath + "/shortcuts_viewer/assets/keycap_body.svg"
                                    border { left: 6; top: 6; right: 6; bottom: 10 }
                                    horizontalTileMode: BorderImage.Stretch
                                    verticalTileMode: BorderImage.Stretch
                                    
                                    layer.enabled: true
                                    layer.effect: MultiEffect {
                                        colorization: 1.0
                                        colorizationColor: Theme.color15
                                    }
                                }

                                // 3. Plato de relleno oscuro del centro (opcional para ocultar capas traseras y contrastar)
                                Rectangle {
                                    anchors.fill: parent
                                    anchors.leftMargin: 6
                                    anchors.rightMargin: 6
                                    anchors.topMargin: 6
                                    anchors.bottomMargin: 14
                                    radius: 3
                                    color: Theme.surface
                                }

                                // Contenido de la tecla (Usa z: 2 para obligar a dibujarse POR ENCIMA de los FBO de las capas SVGs)
                                Row {
                                    id: keyContent
                                    z: 2
                                    anchors.centerIn: parent
                                    anchors.verticalCenterOffset: -4 // Eleva el texto para centrarlo visualmente en la cara superior
                                    spacing: 5

                                    // Icono SVG opcional para teclas específicas
                                    Image {
                                        id: iconPlaceholder
                                        source: (modelData && (modelData.toString().toLowerCase() === "super" || modelData.toString().toLowerCase() === "win"))
                                            ? shellRoot.shellRootPath + "/shortcuts_viewer/assets/win_logo.svg"
                                            : ""
                                        visible: source !== ""
                                        sourceSize.width: 14
                                        sourceSize.height: 14
                                        fillMode: Image.PreserveAspectFit
                                        layer.enabled: true
                                        layer.effect: MultiEffect {
                                            colorization: 1.0
                                            colorizationColor: Theme.color15
                                        }
                                    }

                                    Text {
                                        text: (modelData && iconPlaceholder.visible && (modelData.toString().toLowerCase() === "super" || modelData.toString().toLowerCase() === "win")) 
                                            ? "" 
                                            : (modelData ? modelData.toString() : "")
                                        color: Theme.color15
                                        font { pixelSize: 11; bold: true; family: "monospace" }
                                    }
                                }
                            }

                            Text {
                                text: "+"
                                color: Theme.muted
                                font { pixelSize: 16; bold: true; family: Theme.fontFamilyDisplay }
                                anchors.verticalCenter: parent.verticalCenter
                                anchors.verticalCenterOffset: -3 // Alineado con la elevación de las teclas
                                visible: index < (itemData.keys.length - 1)
                            }
                        }
                    }
                }

                // Sección central: Acción / Descripción
                Text {
                    id: actionText
                    Layout.fillWidth: true
                    text: I18n.t(itemData.action, itemData.action)
                    color: Theme.text
                    elide: Text.ElideRight
                    font { pixelSize: 14; family: Theme.fontFamily }
                }

                // Sección derecha: Comando real ejecutado (Código pill visible al pasar el mouse)
                Rectangle {
                    Layout.preferredHeight: 24
                    Layout.preferredWidth: cmdText.implicitWidth + 16
                    radius: 6
                    color: Qt.hsva(Theme.muted.hsvHue, Theme.muted.hsvSaturation, Theme.muted.hsvValue, 0.15)
                    border.color: Qt.hsva(Theme.muted.hsvHue, Theme.muted.hsvSaturation, Theme.muted.hsvValue, 0.25)
                    border.width: 1
                    opacity: hoverHandler.containsMouse ? 0.8 : 0.0
                    
                    Behavior on opacity { NumberAnimation { duration: 150 } }

                    Text {
                        id: cmdText
                        anchors.centerIn: parent
                        text: itemData.command
                        color: Theme.muted
                        font { pixelSize: 10; family: "monospace" }
                    }
                }
            }
        }
    }
}
