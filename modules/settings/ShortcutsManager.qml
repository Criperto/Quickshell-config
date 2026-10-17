import "."

import QtQuick
import QtQuick.Layouts
import QtQuick.Controls
import QtQuick.Effects
import Quickshell
import Quickshell.Io
import Quickshell.Widgets
import quickshell 1.0

Item {
    id: root
    width: parent ? parent.width : 0
    height: parent ? parent.height : 0

    // ── Estado del componente ──────────────────────────────────────────────────
    property var shortcutsList: []
    property string searchText: ""
    
    // Estado de Edición de Atajo
    property bool isEditingShortcut: false
    property string editShortcutId: ""
    property string editShortcutInputText: ""
    property bool isEditingAppShortcut: false
    property string editAppName: ""
    property string editAppCommand: ""

    // Estado para añadir App Personalizada
    property bool isAddingApp: false
    property string newAppName: ""
    property string newAppCommand: ""
    property string newAppShortcutText: ""

    // Mapeo de teclas de entrada (incluyendo español y coloquial) a los nombres estandarizados
    readonly property var keyAliases: ({
        "WIN": "WIN",
        "SUPER": "WIN",
        "META": "WIN",
        
        "CTRL": "CTRL",
        "CONTROL": "CTRL",
        
        "ALT": "ALT",
        
        "SHIFT": "SHIFT",
        "MAYUS": "SHIFT",
        "MAYUSCULAS": "SHIFT",
        
        "ESPACIO": "SPACE",
        "SPACE": "SPACE",
        
        "INTRO": "RETURN",
        "ENTER": "RETURN",
        "RETURN": "RETURN",
        "RETORNO": "RETURN",
        
        "ESC": "ESCAPE",
        "ESCAPE": "ESCAPE",
        
        "TAB": "TAB",
        "TABULADOR": "TAB",
        
        "BACKSPACE": "BACKSPACE",
        "RETROCESO": "BACKSPACE",
        "BORRAR": "BACKSPACE",
        
        "SUPR": "DELETE",
        "SUPRIMIR": "DELETE",
        "DELETE": "DELETE",
        "DEL": "DELETE",
        
        "INS": "INSERT",
        "INSERT": "INSERT",
        
        "INICIO": "HOME",
        "HOME": "HOME",
        
        "FIN": "END",
        "END": "END",
        
        "RE_PAG": "PAGE_UP",
        "REPAG": "PAGE_UP",
        "PAGUP": "PAGE_UP",
        "PAGEUP": "PAGE_UP",
        
        "AV_PAG": "PAGE_DOWN",
        "AVPAG": "PAGE_DOWN",
        "PAGDOWN": "PAGE_DOWN",
        "PAGEDOWN": "PAGE_DOWN",
        
        "ARRIBA": "UP",
        "UP": "UP",
        
        "ABAJO": "DOWN",
        "DOWN": "DOWN",
        
        "IZQUIERDA": "LEFT",
        "LEFT": "LEFT",
        
        "DERECHA": "RIGHT",
        "RIGHT": "RIGHT"
    })

    // Señales para sincronizar el estado físico de los keycaps
    signal keyPhysicalStateChanged(string keyName, bool isPressed)
    signal clearAllPhysicalKeys()

    // Hook de reset en cambios de estado para evitar teclas atascadas
    onIsEditingShortcutChanged: {
        root.clearAllPhysicalKeys();
        if (!isEditingShortcut) {
            root.isEditingAppShortcut = false;
            root.editAppName = "";
            root.editAppCommand = "";
        }
    }
    onIsAddingAppChanged: root.clearAllPhysicalKeys()
    onEditShortcutInputTextChanged: root.clearAllPhysicalKeys()
    onNewAppShortcutTextChanged: root.clearAllPhysicalKeys()

    // ── Reusable Premium Components ────────────────────────────────────────────
    
    // Componente reutilizable de Keycap 3D con animación al presionar
    component Keycap: Item {
        id: kcp
        property string keyName: ""
        property var rootItem: null
        
        width: Math.max(36, keyContent.width + 20)
        height: 36
        
        property bool isKeyPhysicalPressed: false
        readonly property bool isKeycapPressed: keyPressArea.pressed || isKeyPhysicalPressed

        Connections {
            target: kcp.rootItem
            enabled: kcp.rootItem !== null
            ignoreUnknownSignals: true
            
            function onKeyPhysicalStateChanged(keyName, isPressed) {
                if (keyName === kcp.keyName.toUpperCase()) {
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
            source: "../../shortcuts_viewer/assets/keycap_shadow.svg"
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
            source: "../../shortcuts_viewer/assets/keycap_body.svg"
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
                    if (!kcp.keyName) return "";
                    var k = kcp.keyName.toLowerCase();
                    if (k === "super" || k === "win") {
                        return DistroInfo.logoPath !== "" ? DistroInfo.logoPath : "../../shortcuts_viewer/assets/win_logo.svg";
                    }
                    if (k === "up" || k === "down" || k === "left" || k === "right") {
                        return Theme.iconsPath + "chevron-down.svg";
                    }
                    if (k === "click l") {
                        return "../../shortcuts_viewer/assets/mouse_l.svg";
                    }
                    if (k === "click r") {
                        return "../../shortcuts_viewer/assets/mouse_r.svg";
                    }
                    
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
                        return "../../shortcuts_viewer/assets/" + xf86Map[k];
                    }
                    return "";
                }
                visible: source !== ""
                sourceSize.width: 12
                sourceSize.height: 12
                fillMode: Image.PreserveAspectFit
                rotation: {
                    if (!kcp.keyName) return 0;
                    var k = kcp.keyName.toLowerCase();
                    if (k === "up") return 180;
                    if (k === "left") return 90;
                    if (k === "right") return 270;
                    return 0;
                }
                layer.enabled: true
                layer.effect: MultiEffect {
                    colorization: 1.0
                    colorizationColor: Theme.color15
                }
            }

            Text {
                text: {
                    if (!kcp.keyName) return "";
                    var k = kcp.keyName.toLowerCase();
                    if (k === "super" || k === "win" || k === "up" || k === "down" || 
                        k === "left" || k === "right" || k === "click l" || k === "click r" || 
                        k.indexOf("xf86") === 0) {
                        return "";
                    }
                    return kcp.keyName;
                }
                color: Theme.color15
                font { pixelSize: 10; bold: true; family: Theme.fontFamilyMonospace }
            }
        }
    }

    // Botón reutilizable con el diseño del sistema
    component FormButton: Rectangle {
        id: btn
        property string text: ""
        property bool active: true
        
        // Estilo moderno traslúcido como los botones inferiores (por defecto estilo accent)
        property color bgNormal: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.28)
        property color bgHover: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.42)
        property color bgPressed: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Math.min(1, Theme.accent.hsvValue + 0.15), 0.6)
        property color bgDisabled: Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.06)
        property color textColor: Theme.accent
        property color textDisabledColor: Theme.muted

        signal clicked()

        implicitWidth: btnText.implicitWidth + 24
        implicitHeight: 32
        radius: 8
        
        color: !btn.active ? btn.bgDisabled : (ma.pressed ? btn.bgPressed : (hov.hovered ? btn.bgHover : btn.bgNormal))
        scale: btn.active && ma.pressed ? 0.94 : (btn.active && hov.hovered ? 1.02 : 1.0)

        Behavior on color {
            enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
            ColorAnimation { duration: 80 }
        }
        Behavior on scale {
            enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
            NumberAnimation { duration: 80; easing.type: Easing.OutCubic }
        }

        Text {
            id: btnText
            anchors.centerIn: parent
            text: btn.text
            color: !btn.active ? btn.textDisabledColor : btn.textColor
            font { pixelSize: 12; bold: true; family: Theme.fontFamily }
        }

        HoverHandler { id: hov; enabled: btn.active }

        MouseArea {
            id: ma
            anchors.fill: parent
            cursorShape: btn.active ? Qt.PointingHandCursor : Qt.ArrowCursor
            enabled: btn.active
            onClicked: btn.clicked()
        }
    }

    // ── Procesos para interactuar con manage_shortcuts.py ──────────────────────
    Process {
        id: listShortcutsProc
        command: ["python3", "-B", Quickshell.shellDir.toString().replace("file://", "") + "/modules/settings/manage_shortcuts.py", "list"]
        running: false
        property string outputText: ""
        stdout: StdioCollector {
            onStreamFinished: {
                listShortcutsProc.outputText = text;
                try {
                    root.shortcutsList = JSON.parse(text);
                } catch(e) {
                    console.warn("[ShortcutsManager] Error parseando JSON de shortcuts:", e);
                }
            }
        }
    }

    Process {
        id: setShortcutProc
        property string targetId: ""
        property string keysStr: ""
        command: ["python3", "-B", Quickshell.shellDir.toString().replace("file://", "") + "/modules/settings/manage_shortcuts.py", "set", targetId, keysStr]
        running: false
        onExited: (exitCode) => { refreshShortcuts(); }
    }

    Process {
        id: editAppShortcutProc
        property string targetId: ""
        property string nameStr: ""
        property string cmdStr: ""
        property string keysStr: ""
        command: ["python3", "-B", Quickshell.shellDir.toString().replace("file://", "") + "/modules/settings/manage_shortcuts.py", "edit_app", targetId, nameStr, cmdStr, keysStr]
        running: false
        onExited: (exitCode) => { refreshShortcuts(); }
    }

    Process {
        id: unassignShortcutProc
        property string targetId: ""
        command: ["python3", "-B", Quickshell.shellDir.toString().replace("file://", "") + "/modules/settings/manage_shortcuts.py", "unassign", targetId]
        running: false
        onExited: (exitCode) => { refreshShortcuts(); }
    }

    // Proceso para añadir aplicación
    Process {
        id: addCustomAppProc
        property string nameStr: ""
        property string cmdStr: ""
        property string keysStr: ""
        command: ["python3", "-B", Quickshell.shellDir.toString().replace("file://", "") + "/modules/settings/manage_shortcuts.py", "add", nameStr, cmdStr, keysStr]
        running: false
        onExited: (exitCode) => { refreshShortcuts(); }
    }

    // Proceso para eliminar aplicación
    Process {
        id: deleteCustomAppProc
        property string targetId: ""
        property string varname: ""
        command: ["python3", "-B", Quickshell.shellDir.toString().replace("file://", "") + "/modules/settings/manage_shortcuts.py", "delete", targetId, varname]
        running: false
        onExited: (exitCode) => { refreshShortcuts(); }
    }

    // ── Funciones de Control y Parsing ──────────────────────────────────────────
    function refreshShortcuts() {
        listShortcutsProc.running = false;
        listShortcutsProc.running = true;
    }

    function startEditingShortcut(shortcutId, currentKeysList) {
        root.editShortcutId = shortcutId;
        var keysText = currentKeysList ? currentKeysList.join(" + ") : "";
        root.editShortcutInputText = keysText;
        shortcutInput.text = keysText;
        
        var isApp = !isEditingSystemShortcut();
        root.isEditingAppShortcut = isApp;
        if (isApp) {
            var appName = "";
            var appCmd = "";
            for (var i = 0; i < root.shortcutsList.length; i++) {
                var s = root.shortcutsList[i];
                if (s.id === shortcutId) {
                    appName = getShortcutDisplayText(s.id, s.action_expr, s.custom_name);
                    appCmd = s.app_command || "";
                    break;
                }
            }
            root.editAppName = appName;
            root.editAppCommand = appCmd;
            editAppNameInput.text = appName;
            editAppCmdInput.text = appCmd;
        }
        
        root.isEditingShortcut = true;
        focusTimer.restart();
    }

    function saveEditedShortcut() {
        var keysList = parseInputKeys(root.editShortcutInputText);
        var keysStr = keysList.join("+");
        if (root.isEditingAppShortcut) {
            editAppShortcutProc.targetId = root.editShortcutId;
            editAppShortcutProc.nameStr = root.editAppName;
            editAppShortcutProc.cmdStr = root.editAppCommand;
            editAppShortcutProc.keysStr = keysStr;
            editAppShortcutProc.running = false;
            editAppShortcutProc.running = true;
        } else {
            if (keysList.length === 0) {
                unassignShortcut(root.editShortcutId);
            } else {
                setShortcutProc.targetId = root.editShortcutId;
                setShortcutProc.keysStr = keysStr;
                setShortcutProc.running = false;
                setShortcutProc.running = true;
            }
        }
        root.isEditingShortcut = false;
    }

    function unassignShortcut(shortcutId) {
        unassignShortcutProc.targetId = shortcutId;
        unassignShortcutProc.running = false;
        unassignShortcutProc.running = true;
    }

    function addCustomApp(name, cmd, keysList) {
        var keysStr = keysList.join("+");
        addCustomAppProc.nameStr = name;
        addCustomAppProc.cmdStr = cmd;
        addCustomAppProc.keysStr = keysStr;
        addCustomAppProc.running = false;
        addCustomAppProc.running = true;
        root.isAddingApp = false;
    }

    function deleteCustomApp(shortcutId, varname) {
        deleteCustomAppProc.targetId = shortcutId;
        deleteCustomAppProc.varname = varname;
        deleteCustomAppProc.running = false;
        deleteCustomAppProc.running = true;
    }

    // Parsea texto ingresado a una lista de teclas normalizadas resolviendo alias
    function parseInputKeys(inputStr) {
        if (!inputStr) return [];
        var parts = inputStr.split("+");
        var keys = [];
        for (var i = 0; i < parts.length; i++) {
            var p = parts[i].trim();
            if (p === "") continue;
            
            var pUpper = p.toUpperCase();
            var stdKey = root.keyAliases[pUpper];
            if (stdKey) {
                keys.push(stdKey);
            } else {
                keys.push(pUpper);
            }
        }
        return keys;
    }

    // Validador de teclas para avisar si el usuario ingresó algo que Hyprland no reconoce
    function isValidKey(k) {
        var upper = k.toUpperCase();
        
        // Coincide con alguna de las teclas standard conocidas
        var knownKeys = [
            "WIN", "CTRL", "ALT", "SHIFT", "SPACE", "RETURN", "ESCAPE", "TAB", 
            "BACKSPACE", "DELETE", "INSERT", "HOME", "END", "PAGE_UP", "PAGE_DOWN",
            "UP", "DOWN", "LEFT", "RIGHT", "PRINT"
        ];
        if (knownKeys.indexOf(upper) !== -1) return true;
        
        // Si es una sola letra o dígito
        if (/^[A-Z0-9]$/.test(upper)) return true;
        
        // Si es una tecla F (F1-F12)
        if (/^F\d+$/.test(upper)) return true;
        
        // Si es una tecla multimedia de hardware XF86
        if (upper.startsWith("XF86")) return true;
        
        // Si es un caracter especial válido
        var symbols = [
            ",", ".", "/", "-", "=", "[", "]", ";", "'", "`", "\\", "+", "*", "_", "!", "@", "#", "$", "%", "^", "&", "(", ")"
        ];
        if (symbols.indexOf(upper) !== -1) return true;
        
        return false;
    }

    function getFirstInvalidKey(inputStr) {
        var keysList = parseInputKeys(inputStr);
        for (var i = 0; i < keysList.length; i++) {
            var k = keysList[i];
            if (!isValidKey(k)) {
                return k;
            }
        }
        return "";
    }

    // Normaliza una lista de teclas para comparación de duplicados (orden alfabético)
    function normalizeKeysForComparison(keysList) {
        var sorted = [];
        for (var i = 0; i < keysList.length; i++) {
            sorted.push(keysList[i].toUpperCase());
        }
        sorted.sort();
        return sorted.join("+");
    }

    // Comprueba si la combinación ya existe en la lista de atajos asignados
    function checkDuplicateShortcut(inputStr, editingShortcutId) {
        var inputKeys = parseInputKeys(inputStr);
        if (inputKeys.length === 0) return null;
        
        var inputNorm = normalizeKeysForComparison(inputKeys);
        
        for (var i = 0; i < root.shortcutsList.length; i++) {
            var s = root.shortcutsList[i];
            if (s.id === editingShortcutId) continue; // ignorar el que estamos editando
            if (!s.is_assigned || !s.keys || s.keys.length === 0) continue;
            
            var existingNorm = normalizeKeysForComparison(s.keys);
            if (inputNorm === existingNorm) {
                return s; // retorna el objeto duplicado
            }
        }
        return null;
    }

    // Determina si el atajo seleccionado es del sistema
    function isEditingSystemShortcut() {
        for (var i = 0; i < root.shortcutsList.length; i++) {
            if (root.shortcutsList[i].id === root.editShortcutId) {
                return root.shortcutsList[i].is_system;
            }
        }
        return false;
    }

    function getShortcutDisplayText(shortcutId, fallbackText, customName) {
        if (customName) return customName;
        if (shortcutId && shortcutId.startsWith("config.shortcuts.")) {
            var label = I18n.t(shortcutId);
            if (label !== shortcutId) return label;
        }
        if (shortcutId && !shortcutId.startsWith("config.shortcuts.") && !shortcutId.startsWith("custom_shortcut_")) {
            return shortcutId;
        }
        return fallbackText || shortcutId;
    }

    function getCategoryTitle(catId) {
        var t = I18n.t(catId);
        if (t !== catId) return t;
        
        if (catId.indexOf("system") !== -1) return "Sistema";
        if (catId.indexOf("apps") !== -1) return "Aplicaciones";
        if (catId.indexOf("focus") !== -1) return "Foco";
        if (catId.indexOf("window") !== -1) return "Gestión de Ventanas";
        if (catId.indexOf("workspace") !== -1) return "Escritorios";
        if (catId.indexOf("media") !== -1) return "Multimedia";
        return catId;
    }

    // Transforma eventos de teclado físicos y los propaga a los keycaps
    function updateKeyPhysicalState(keyEvent, isPressed) {
        var key = keyEvent.key;
        var mods = keyEvent.modifiers;
        
        var physicalSuper = (mods & Qt.MetaModifier) !== 0;
        keyPhysicalStateChanged("SUPER", physicalSuper);
        keyPhysicalStateChanged("WIN", physicalSuper);
        
        var physicalShift = (mods & Qt.ShiftModifier) !== 0;
        keyPhysicalStateChanged("SHIFT", physicalShift);
        
        var physicalAlt   = (mods & Qt.AltModifier) !== 0;
        keyPhysicalStateChanged("ALT", physicalAlt);
        
        var physicalCtrl  = (mods & Qt.ControlModifier) !== 0;
        keyPhysicalStateChanged("CTRL", physicalCtrl);

        if (key === Qt.Key_Super_L || key === Qt.Key_Super_R || 
            key === Qt.Key_Shift || 
            key === Qt.Key_Alt || 
            key === Qt.Key_Control) {
            return;
        }

        if (key === Qt.Key_Space) {
            keyPhysicalStateChanged("SPACE", isPressed);
        } else if (key === Qt.Key_Return || key === Qt.Key_Enter) {
            keyPhysicalStateChanged("RETURN", isPressed);
        } else if (key === Qt.Key_Tab) {
            keyPhysicalStateChanged("TAB", isPressed);
        } else if (key === Qt.Key_Escape) {
            keyPhysicalStateChanged("ESCAPE", isPressed);
        } else if (key === Qt.Key_Up) {
            keyPhysicalStateChanged("UP", isPressed);
        } else if (key === Qt.Key_Down) {
            keyPhysicalStateChanged("DOWN", isPressed);
        } else if (key === Qt.Key_Left) {
            keyPhysicalStateChanged("LEFT", isPressed);
        } else if (key === Qt.Key_Right) {
            keyPhysicalStateChanged("RIGHT", isPressed);
        } else if (key === Qt.Key_Slash) {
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
        }
    }

    Timer {
        id: focusTimer
        interval: 50
        repeat: false
        onTriggered: {
            if (root.isEditingShortcut) {
                shortcutInput.forceActiveFocus();
                shortcutInput.selectAll();
            }
        }
    }

    Component.onCompleted: refreshShortcuts()

    // ── Diseño de UI Principal ──────────────────────────────────────────────────
    Flickable {
        anchors.fill: parent
        contentHeight: mainCol.implicitHeight + 40
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        ScrollBar.vertical: ScrollBar {
            policy: ScrollBar.AsNeeded
            visible: !Theme.hideScrollbars && (size < 1.0)
            contentItem: Rectangle {
                implicitWidth: 4; radius: 2
                color: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.45)
            }
        }

        ColumnLayout {
            id: mainCol
            x: 10
            width: parent.width - 22
            spacing: 16

            // ── Título del Módulo ─────────────────────────────────────────────
            ColumnLayout {
                Layout.fillWidth: true
                Layout.topMargin: 2
                Layout.bottomMargin: 8
                spacing: 4

                Text {
                    text: I18n.t("config.shortcuts_title") === "config.shortcuts_title" ? "Atajos de Teclado" : I18n.t("config.shortcuts_title")
                    color: Theme.text
                    font { pixelSize: 22; bold: true; family: Theme.fontFamilyDisplay }
                }
                Text {
                    text: I18n.t("config.shortcuts_subtitle") === "config.shortcuts_subtitle" ? "Administrar combinaciones de teclas del sistema y aplicaciones" : I18n.t("config.shortcuts_subtitle")
                    color: Theme.muted
                    font { pixelSize: 11; family: Theme.fontFamily }
                }
            }

            // ── Barra de Búsqueda ──────────────────────────────────────────────
            Rectangle {
                Layout.fillWidth: true
                height: 38
                radius: 10
                color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.05)
                border.color: searchInput.activeFocus ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.65) : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.10)
                border.width: 1

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 12
                    anchors.rightMargin: 12
                    spacing: 8

                    Image {
                        width: 14; height: 14
                        sourceSize: Qt.size(14, 14)
                        source: Theme.iconsPath + "search.svg"
                        layer.enabled: true
                        layer.effect: MultiEffect {
                            colorization: 1.0
                            colorizationColor: Theme.muted
                        }
                    }

                    TextInput {
                        MouseArea {
                            anchors.fill: parent
                            acceptedButtons: Qt.RightButton
                            onClicked: (mouse) => {
                                if (mouse.button === Qt.RightButton) {
                                    sharedContextMenu.open(parent)
                                }
                            }
                        }
                        id: searchInput
                        Layout.fillWidth: true
                        color: Theme.text
                        font { pixelSize: 12; family: Theme.fontFamily }
                        verticalAlignment: TextInput.AlignVCenter
                        selectByMouse: true
                        clip: true
                        selectionColor: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.35)
                        selectedTextColor: Theme.text
                        
                        onTextChanged: root.searchText = text.trim().toLowerCase()

                        Text {
                            text: "Buscar atajo..."
                            color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.4)
                            visible: parent.text === ""
                            font: parent.font
                            anchors.verticalCenter: parent.verticalCenter
                        }

                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.IBeamCursor
                            acceptedButtons: Qt.NoButton
                        }

                        cursorDelegate: Component {
                            Rectangle {
                                visible: parent.cursorVisible
                                width: 2.5
                                radius: 1.25
                                color: Theme.accent
                            }
                        }
                    }
                }
            }

            // ── Lista de Categorías y Atajos ──────────────────────────────────
            Repeater {
                model: ["common.categories.system", "common.categories.window_management", "common.categories.focus_management", "common.categories.workspace_management", "common.categories.media", "common.categories.apps"]

                delegate: ColumnLayout {
                    id: catLayout
                    required property string modelData
                    required property int index
                    Layout.fillWidth: true
                    spacing: 6
                    visible: filteredShortcuts.length > 0

                    property string catId: modelData
                    property var filteredShortcuts: {
                        var list = [];
                        for (var i = 0; i < root.shortcutsList.length; i++) {
                            var s = root.shortcutsList[i];
                            if (s.category !== catId) continue;
                            
                            if (root.searchText !== "") {
                                var nameText = getShortcutDisplayText(s.id, s.action_expr, s.custom_name).toLowerCase();
                                var cmdText = (s.app_command || s.action_expr || "").toLowerCase();
                                var keyText = (s.keys || []).join(" ").toLowerCase();
                                if (nameText.indexOf(root.searchText) === -1 && cmdText.indexOf(root.searchText) === -1 && keyText.indexOf(root.searchText) === -1) {
                                    continue;
                                }
                            }
                            list.push(s);
                        }
                        return list;
                    }

                    // Separador sutil entre categorías
                    Rectangle {
                        Layout.fillWidth: true
                        height: 1
                        color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.08)
                        Layout.topMargin: 8
                        Layout.bottomMargin: 4
                        visible: catLayout.index > 0
                    }

                    // Encabezado de Categoría
                    Text {
                        text: getCategoryTitle(catLayout.catId).toUpperCase()
                        color: Theme.accent
                        font { pixelSize: 11; bold: true; family: Theme.fontFamilyDisplay; letterSpacing: 0.8 }
                        Layout.topMargin: catLayout.index === 0 ? 8 : 4
                        Layout.bottomMargin: 2
                    }

                    // Contenedor de Atajos de la Categoría (suelto)
                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 2

                        Repeater {
                            model: catLayout.filteredShortcuts
                            delegate: Rectangle {
                                id: card
                                required property var modelData
                                required property int index
                                Layout.fillWidth: true
                                height: 56
                                radius: 8
                                color: cardHov.hovered
                                    ? Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.05)
                                    : "transparent"

                                Behavior on color {
                                    enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                                    ColorAnimation { duration: 100 }
                                }

                                property var shortcutKeys: modelData.keys

                                HoverHandler {
                                    id: cardHov
                                    onHoveredChanged: {
                                        if (!hovered) {
                                            nameClip.offset = 0;
                                            subClip.offset = 0;
                                        }
                                    }
                                }

                                RowLayout {
                                    anchors.fill: parent
                                    anchors.leftMargin: 12
                                    anchors.rightMargin: 12
                                    spacing: 12

                                    // Descripción / Acción (con animación de texto si es largo)
                                    ColumnLayout {
                                        id: descCol
                                        Layout.fillWidth: true
                                        Layout.preferredWidth: 260
                                        spacing: 2

                                        // Clip contenedor para el nombre del atajo
                                        Item {
                                            id: nameClip
                                            Layout.fillWidth: true
                                            height: nameTextA.implicitHeight
                                            clip: true
                                            
                                            readonly property bool overflows: nameTextA.implicitWidth > nameClip.width
                                            readonly property real gap: 48
                                            readonly property real stride: nameTextA.implicitWidth + gap
                                            property real offset: 0

                                            SequentialAnimation on offset {
                                                running: nameClip.overflows
                                                loops: Animation.Infinite
                                                PauseAnimation { duration: 1200 }
                                                NumberAnimation {
                                                    from: 0; to: -nameClip.stride
                                                    duration: nameClip.stride * 14
                                                    easing.type: Easing.Linear
                                                }
                                            }

                                            Text {
                                                id: nameTextA
                                                x: nameClip.overflows ? nameClip.offset : 0
                                                text: getShortcutDisplayText(modelData.id, modelData.action_expr, modelData.custom_name)
                                                color: Theme.text
                                                font { pixelSize: 13; bold: true; family: Theme.fontFamily }
                                                onTextChanged: nameClip.offset = 0
                                            }

                                            Text {
                                                x: nameClip.overflows ? nameClip.offset + nameClip.stride : 0
                                                visible: nameClip.overflows
                                                text: nameTextA.text
                                                color: nameTextA.color
                                                font: nameTextA.font
                                            }
                                        }

                                        // Clip contenedor para el comando/acción
                                        Item {
                                            id: subClip
                                            Layout.fillWidth: true
                                            height: subTextA.implicitHeight
                                            clip: true
                                            visible: modelData.app_command || modelData.is_system === false
                                            
                                            readonly property bool overflows: subTextA.implicitWidth > subClip.width
                                            readonly property real gap: 48
                                            readonly property real stride: subTextA.implicitWidth + gap
                                            property real offset: 0

                                            SequentialAnimation on offset {
                                                running: subClip.overflows
                                                loops: Animation.Infinite
                                                PauseAnimation { duration: 1200 }
                                                NumberAnimation {
                                                    from: 0; to: -subClip.stride
                                                    duration: subClip.stride * 14
                                                    easing.type: Easing.Linear
                                                }
                                            }

                                            Text {
                                                id: subTextA
                                                x: subClip.overflows ? subClip.offset : 0
                                                text: modelData.app_command ? modelData.app_command : modelData.action_expr
                                                color: Theme.muted
                                                font { pixelSize: 10; family: Theme.fontFamily }
                                                onTextChanged: subClip.offset = 0
                                            }

                                            Text {
                                                x: subClip.overflows ? subClip.offset + subClip.stride : 0
                                                visible: subClip.overflows
                                                text: subTextA.text
                                                color: subTextA.color
                                                font: subTextA.font
                                            }
                                        }
                                    }

                                    // Píldoras de las Teclas Asignadas (Renderizadas como Keycaps 3D)
                                    Row {
                                        Layout.fillWidth: false
                                        spacing: 4
                                        Layout.alignment: Qt.AlignVCenter
                                        visible: modelData.is_assigned && card.shortcutKeys.length > 0 && root.width > 500

                                        Repeater {
                                            model: card.shortcutKeys
                                            delegate: Row {
                                                spacing: 4
                                                anchors.verticalCenter: parent.verticalCenter
                                                
                                                Keycap {
                                                    keyName: modelData
                                                    rootItem: root
                                                }
                                                
                                                Text {
                                                    text: "+"
                                                    color: Theme.muted
                                                    font { pixelSize: 13; bold: true; family: Theme.fontFamilyDisplay }
                                                    anchors.verticalCenter: parent.verticalCenter
                                                    anchors.verticalCenterOffset: -2
                                                    visible: index < (card.shortcutKeys.length - 1)
                                                }
                                            }
                                        }
                                    }

                                    // Texto "Sin asignar"
                                    Text {
                                        Layout.fillWidth: false
                                        text: "Sin asignar"
                                        color: Theme.muted
                                        font { pixelSize: 11; italic: true; family: Theme.fontFamily }
                                        visible: !modelData.is_assigned || modelData.keys.length === 0
                                    }

                                    // Spacer para empujar los botones a la extrema derecha (removido para que descCol fillWidth haga el push)

                                    // Botones de Acción
                                    RowLayout {
                                        Layout.fillWidth: false
                                        Layout.alignment: Qt.AlignRight
                                        spacing: 6

                                        // Editar / Cambiar shortcut
                                        Button {
                                            id: editBtn
                                            flat: true
                                            implicitWidth: 32; implicitHeight: 32
                                            scale: pressed ? 0.90 : (hovered ? 1.08 : 1.0)
                                            Behavior on scale {
                                                enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                                                NumberAnimation { duration: 100; easing.type: Easing.OutQuad }
                                            }
                                            background: Rectangle {
                                                radius: 6
                                                color: parent.hovered ? Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.08) : "transparent"
                                                Behavior on color {
                                                    enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                                                    ColorAnimation { duration: 80 }
                                                }
                                            }
                                            contentItem: Image {
                                                source: Theme.iconsPath + "edit.svg"
                                                sourceSize: Qt.size(16, 16)
                                                anchors.centerIn: parent
                                                layer.enabled: true
                                                layer.effect: MultiEffect {
                                                    colorization: 1.0
                                                    colorizationColor: Theme.text
                                                }
                                            }
                                            ToolTip {
                                                id: editTip
                                                visible: editBtn.hovered
                                                text: "Cambiar atajo"
                                                delay: 350
                                                padding: 8
                                                leftPadding: 12
                                                rightPadding: 12
                                                background: Rectangle {
                                                    radius: 8
                                                    color: Qt.hsva(Theme.surface.hsvHue, Theme.surface.hsvSaturation, Theme.surface.hsvValue + 0.1, 1.0)
                                                    border.width: 1
                                                    border.color: Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.1)
                                                }
                                                contentItem: Text {
                                                    text: editTip.text
                                                    color: Theme.text
                                                    font { family: Theme.fontFamily; pixelSize: 12 }
                                                }
                                            }
                                            onClicked: startEditingShortcut(modelData.id, modelData.keys)
                                        }

                                        // Desasignar (solo usuario y si está asignado)
                                        Button {
                                            id: unassignBtn
                                            flat: true
                                            visible: !modelData.is_system && modelData.is_assigned
                                            implicitWidth: 32; implicitHeight: 32
                                            scale: pressed ? 0.90 : (hovered ? 1.08 : 1.0)
                                            Behavior on scale {
                                                enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                                                NumberAnimation { duration: 100; easing.type: Easing.OutQuad }
                                            }
                                            background: Rectangle {
                                                radius: 6
                                                color: parent.hovered ? Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.08) : "transparent"
                                                Behavior on color {
                                                    enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                                                    ColorAnimation { duration: 80 }
                                                }
                                            }
                                            contentItem: Image {
                                                source: Theme.iconsPath + "close.svg"
                                                sourceSize: Qt.size(16, 16)
                                                anchors.centerIn: parent
                                                layer.enabled: true
                                                layer.effect: MultiEffect {
                                                    colorization: 1.0
                                                    colorizationColor: Theme.muted
                                                }
                                            }
                                            ToolTip {
                                                id: unassignTip
                                                visible: unassignBtn.hovered
                                                text: "Desasignar atajo"
                                                delay: 350
                                                padding: 8
                                                leftPadding: 12
                                                rightPadding: 12
                                                background: Rectangle {
                                                    radius: 8
                                                    color: Qt.hsva(Theme.surface.hsvHue, Theme.surface.hsvSaturation, Theme.surface.hsvValue + 0.1, 1.0)
                                                    border.width: 1
                                                    border.color: Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.1)
                                                }
                                                contentItem: Text {
                                                    text: unassignTip.text
                                                    color: Theme.text
                                                    font { family: Theme.fontFamily; pixelSize: 12 }
                                                }
                                            }
                                            onClicked: unassignShortcut(modelData.id)
                                        }

                                        // Borrar (solo apps de usuario)
                                        Button {
                                            id: deleteBtn
                                            flat: true
                                            visible: !modelData.is_system
                                            implicitWidth: 32; implicitHeight: 32
                                            scale: pressed ? 0.90 : (hovered ? 1.08 : 1.0)
                                            Behavior on scale {
                                                enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                                                NumberAnimation { duration: 100; easing.type: Easing.OutQuad }
                                            }
                                            background: Rectangle {
                                                radius: 6
                                                color: parent.hovered ? Qt.rgba(Theme.danger.r, Theme.danger.g, Theme.danger.b, 0.12) : "transparent"
                                                Behavior on color {
                                                    enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                                                    ColorAnimation { duration: 80 }
                                                }
                                            }
                                            contentItem: Image {
                                                source: Theme.iconsPath + "delete.svg"
                                                sourceSize: Qt.size(16, 16)
                                                anchors.centerIn: parent
                                                layer.enabled: true
                                                layer.effect: MultiEffect {
                                                    colorization: 1.0
                                                    colorizationColor: Theme.danger
                                                }
                                            }
                                            ToolTip {
                                                id: deleteTip
                                                visible: deleteBtn.hovered
                                                text: "Eliminar aplicación"
                                                delay: 350
                                                padding: 8
                                                leftPadding: 12
                                                rightPadding: 12
                                                background: Rectangle {
                                                    radius: 8
                                                    color: Qt.hsva(Theme.surface.hsvHue, Theme.surface.hsvSaturation, Theme.surface.hsvValue + 0.1, 1.0)
                                                    border.width: 1
                                                    border.color: Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.1)
                                                }
                                                contentItem: Text {
                                                    text: deleteTip.text
                                                    color: Theme.text
                                                    font { family: Theme.fontFamily; pixelSize: 12 }
                                                }
                                            }
                                            onClicked: deleteCustomApp(modelData.id, modelData.app_variable)
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }

            // ── Botones del Pie de Página (Estilo Restablecer / Wiki) ───────────
            RowLayout {
                Layout.fillWidth: true
                Layout.topMargin: 12
                spacing: 12

                Item {
                    Layout.fillWidth: true
                }

                // Botón Wiki de Hyprland
                Rectangle {
                    id: wikiBtn
                    implicitWidth: wikiLbl.implicitWidth + 24
                    implicitHeight: 32
                    radius: 8
                    color: wikiMa.pressed ? Qt.hsva(Theme.warning.hsvHue, Theme.warning.hsvSaturation, Math.min(1, Theme.warning.hsvValue + 0.15), 0.6) : wikiHov.hovered ? Qt.hsva(Theme.warning.hsvHue, Theme.warning.hsvSaturation, Theme.warning.hsvValue, 0.42) : Qt.hsva(Theme.warning.hsvHue, Theme.warning.hsvSaturation, Theme.warning.hsvValue, 0.28)
                    scale: wikiMa.pressed ? 0.94 : (wikiHov.hovered ? 1.02 : 1.0)

                    Behavior on color {
                        enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                        ColorAnimation { duration: 80 }
                    }
                    Behavior on scale {
                        enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                        NumberAnimation { duration: 80; easing.type: Easing.OutCubic }
                    }

                    HoverHandler { id: wikiHov }

                    Text {
                        id: wikiLbl
                        anchors.centerIn: parent
                        text: "Wiki de Hyprland"
                        color: Theme.warning
                        font { pixelSize: 12; bold: true; family: Theme.fontFamily }
                    }

                    MouseArea {
                        id: wikiMa
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: Qt.openUrlExternally("https://wiki.hypr.land/Configuring/Binds/")
                    }
                }

                // Botón Añadir Atajo de Aplicación (Estilo Restablecer)
                Rectangle {
                    id: addAppBtn
                    implicitWidth: addAppLbl.implicitWidth + 24
                    implicitHeight: 32
                    radius: 8
                    color: addAppMa.pressed ? Qt.hsva(Theme.warning.hsvHue, Theme.warning.hsvSaturation, Math.min(1, Theme.warning.hsvValue + 0.15), 0.6) : addAppHov.hovered ? Qt.hsva(Theme.warning.hsvHue, Theme.warning.hsvSaturation, Theme.warning.hsvValue, 0.42) : Qt.hsva(Theme.warning.hsvHue, Theme.warning.hsvSaturation, Theme.warning.hsvValue, 0.28)
                    scale: addAppMa.pressed ? 0.94 : (addAppHov.hovered ? 1.02 : 1.0)

                    Behavior on color {
                        enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                        ColorAnimation { duration: 80 }
                    }
                    Behavior on scale {
                        enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                        NumberAnimation { duration: 80; easing.type: Easing.OutCubic }
                    }

                    HoverHandler { id: addAppHov }

                    Text {
                        id: addAppLbl
                        anchors.centerIn: parent
                        text: "Añadir atajo de aplicación"
                        color: Theme.warning
                        font { pixelSize: 12; bold: true; family: Theme.fontFamily }
                    }

                    MouseArea {
                        id: addAppMa
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            root.newAppName = "";
                            root.newAppCommand = "";
                            root.newAppShortcutText = "";
                            appNameInput.text = "";
                            appCmdInput.text = "";
                            appShortcutInput.text = "";
                            root.isAddingApp = true;
                        }
                    }
                }
            }
        }
    }

    // ── MODAL: Modificar Atajo de Teclado (Overlay) ───────────────────────────
    Rectangle {
        id: editOverlay
        anchors.fill: parent
        color: "#D9050508" // Backdrop oscuro premium
        visible: root.isEditingShortcut

        MouseArea {
            anchors.fill: parent
            onClicked: root.isEditingShortcut = false
        }

        Rectangle {
            id: editCard
            anchors.centerIn: parent
            width: 440; height: root.isEditingAppShortcut ? 360 : 280; radius: 16
            color: Qt.hsva(Theme.surface.hsvHue, Theme.surface.hsvSaturation, Theme.surface.hsvValue + 0.02, 1.0)
            border.color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.12)
            border.width: 1

            layer.enabled: true
            layer.effect: MultiEffect {
                shadowEnabled: true
                shadowColor: "#E0000000"
                shadowBlur: 0.8
                shadowVerticalOffset: 12
            }
            
            MouseArea { anchors.fill: parent }

            ColumnLayout {
                anchors.fill: parent
                anchors.margins: 26
                spacing: 12

                Text {
                    text: root.isEditingAppShortcut ? "MODIFICAR ATAJO DE APLICACIÓN" : "MODIFICAR ATAJO DE TECLADO"
                    color: Theme.accent
                    font { pixelSize: 11; bold: true; family: Theme.fontFamilyDisplay; letterSpacing: 1.0 }
                    Layout.alignment: Qt.AlignHCenter
                }
                Text {
                    text: {
                        var s = null;
                        for (var i = 0; i < root.shortcutsList.length; i++) {
                            if (root.shortcutsList[i].id === root.editShortcutId) {
                                s = root.shortcutsList[i];
                                break;
                            }
                        }
                        return getShortcutDisplayText(root.editShortcutId, "", s ? s.custom_name : null);
                    }
                    color: Theme.text
                    font { pixelSize: 14; bold: true; family: Theme.fontFamily }
                    Layout.alignment: Qt.AlignHCenter
                    elide: Text.ElideRight
                    visible: !root.isEditingAppShortcut
                }

                // Si es app, mostramos Nombre de la Aplicación y Comando a Ejecutar
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 4
                    visible: root.isEditingAppShortcut

                    ColumnLayout {
                        Layout.fillWidth: true; spacing: 2
                        Text { text: "Nombre de la Aplicación"; color: Theme.muted; font { pixelSize: 9; family: Theme.fontFamily } }
                        Rectangle {
                            Layout.fillWidth: true; height: 34; radius: 10
                            color: Qt.hsva(Theme.surface.hsvHue, Math.min(1, Theme.surface.hsvSaturation), Math.min(1, Theme.surface.hsvValue + 0.04), 0.35)
                            border.color: editAppNameInput.activeFocus ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.65) : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.12)
                            border.width: 1

                            TextInput {
                                MouseArea {
                                    anchors.fill: parent
                                    acceptedButtons: Qt.RightButton
                                    onClicked: (mouse) => {
                                        if (mouse.button === Qt.RightButton) {
                                            sharedContextMenu.open(parent)
                                        }
                                    }
                                }
                                id: editAppNameInput
                                anchors.fill: parent
                                anchors.leftMargin: 10
                                anchors.rightMargin: 10
                                color: Theme.text
                                font { pixelSize: 12; family: Theme.fontFamily }
                                verticalAlignment: TextInput.AlignVCenter
                                selectByMouse: true
                                clip: true
                                selectionColor: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.35)
                                selectedTextColor: Theme.text
                                onTextChanged: root.editAppName = text.trim()

                                MouseArea {
                                    anchors.fill: parent
                                    cursorShape: Qt.IBeamCursor
                                    acceptedButtons: Qt.NoButton
                                }

                                cursorDelegate: Component {
                                    Rectangle {
                                        visible: parent.cursorVisible
                                        width: 2.5
                                        radius: 1.25
                                        color: Theme.accent
                                    }
                                }
                            }
                        }
                    }

                    ColumnLayout {
                        Layout.fillWidth: true; spacing: 2
                        Text { text: "Comando a Ejecutar"; color: Theme.muted; font { pixelSize: 9; family: Theme.fontFamily } }
                        Rectangle {
                            Layout.fillWidth: true; height: 34; radius: 10
                            color: Qt.hsva(Theme.surface.hsvHue, Math.min(1, Theme.surface.hsvSaturation), Math.min(1, Theme.surface.hsvValue + 0.04), 0.35)
                            border.color: editAppCmdInput.activeFocus ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.65) : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.12)
                            border.width: 1

                            TextInput {
                                MouseArea {
                                    anchors.fill: parent
                                    acceptedButtons: Qt.RightButton
                                    onClicked: (mouse) => {
                                        if (mouse.button === Qt.RightButton) {
                                            sharedContextMenu.open(parent)
                                        }
                                    }
                                }
                                id: editAppCmdInput
                                anchors.fill: parent
                                anchors.leftMargin: 10
                                anchors.rightMargin: 10
                                color: Theme.text
                                font { pixelSize: 12; family: Theme.fontFamily }
                                verticalAlignment: TextInput.AlignVCenter
                                selectByMouse: true
                                clip: true
                                selectionColor: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.35)
                                selectedTextColor: Theme.text
                                onTextChanged: root.editAppCommand = text.trim()

                                MouseArea {
                                    anchors.fill: parent
                                    cursorShape: Qt.IBeamCursor
                                    acceptedButtons: Qt.NoButton
                                }

                                cursorDelegate: Component {
                                    Rectangle {
                                        visible: parent.cursorVisible
                                        width: 2.5
                                        radius: 1.25
                                        color: Theme.accent
                                    }
                                }
                            }
                        }
                    }
                }

                // Input de combinación
                ColumnLayout {
                    Layout.fillWidth: true; spacing: 4
                    Text { 
                        text: "Combinación de Teclas (separa con +)"; 
                        color: Theme.muted; 
                        font { pixelSize: 10; family: Theme.fontFamily } 
                    }
                    Rectangle {
                        Layout.fillWidth: true; height: 36; radius: 10
                        color: Qt.hsva(Theme.surface.hsvHue, Math.min(1, Theme.surface.hsvSaturation), Math.min(1, Theme.surface.hsvValue + 0.04), 0.35)
                        border.color: shortcutInput.activeFocus ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.65) : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.12)
                        border.width: 1

                        TextInput {
                            MouseArea {
                                anchors.fill: parent
                                acceptedButtons: Qt.RightButton
                                onClicked: (mouse) => {
                                    if (mouse.button === Qt.RightButton) {
                                        sharedContextMenu.open(parent)
                                    }
                                }
                            }
                            id: shortcutInput
                            anchors.fill: parent
                            anchors.leftMargin: 10
                            anchors.rightMargin: 10
                            color: Theme.text
                            font { pixelSize: 12; family: Theme.fontFamily }
                            verticalAlignment: TextInput.AlignVCenter
                            selectByMouse: true
                            clip: true
                            selectionColor: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.35)
                            selectedTextColor: Theme.text
                            
                            onTextChanged: root.editShortcutInputText = text

                            Keys.onPressed: (event) => {
                                root.updateKeyPhysicalState(event, true);
                                event.accepted = false;
                            }
                            Keys.onReleased: (event) => {
                                root.updateKeyPhysicalState(event, false);
                                event.accepted = false;
                            }

                            Text {
                                text: "Ej: WIN+SHIFT+E o CTRL+ALT+T"
                                color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.4)
                                visible: parent.text === ""
                                font: parent.font
                                anchors.verticalCenter: parent.verticalCenter
                            }

                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.IBeamCursor
                                acceptedButtons: Qt.NoButton
                            }

                            cursorDelegate: Component {
                                Rectangle {
                                    visible: parent.cursorVisible
                                    width: 2.5
                                    radius: 1.25
                                    color: Theme.accent
                                }
                            }
                        }
                    }
                }

                // Visualización dinámica estilo Keycaps 3D
                RowLayout {
                    id: editKeysRow
                    spacing: 6
                    Layout.alignment: Qt.AlignHCenter
                    Layout.fillHeight: true
                    Layout.topMargin: 4
                    Layout.bottomMargin: 4
                    
                    property var keysParsed: parseInputKeys(root.editShortcutInputText)

                    Text {
                        text: "Sin combinación (quedará desasignado)"
                        color: Theme.muted
                        font { pixelSize: 11; italic: true; family: Theme.fontFamily }
                        visible: editKeysRow.keysParsed.length === 0
                    }

                    Repeater {
                        model: editKeysRow.keysParsed
                        delegate: Row {
                            spacing: 6
                            
                            Keycap {
                                keyName: modelData
                                rootItem: root
                            }
                            
                            Text {
                                text: "+"
                                color: Theme.muted
                                font { pixelSize: 13; bold: true; family: Theme.fontFamilyDisplay }
                                anchors.verticalCenter: parent.verticalCenter
                                anchors.verticalCenterOffset: -2
                                visible: index < (editKeysRow.keysParsed.length - 1)
                            }
                        }
                    }
                }

                // Avisos y validaciones de duplicados
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 2
                    
                    property var duplicate: checkDuplicateShortcut(root.editShortcutInputText, root.editShortcutId)
                    property bool isSystem: isEditingSystemShortcut()
                    property bool isEmpty: parseInputKeys(root.editShortcutInputText).length === 0
                    property string invalidKeyName: getFirstInvalidKey(root.editShortcutInputText)

                    Text {
                        text: "⚠️ Ya asignado a: '" + getShortcutDisplayText(parent.duplicate ? parent.duplicate.id : "", parent.duplicate ? parent.duplicate.action_expr : "", parent.duplicate ? parent.duplicate.custom_name : null) + "'"
                        color: Theme.danger
                        font { pixelSize: 10; bold: true; family: Theme.fontFamily }
                        Layout.alignment: Qt.AlignHCenter
                        visible: parent.duplicate !== null
                    }

                    Text {
                        text: "⚠️ Tecla no reconocida: '" + parent.invalidKeyName + "' (podría fallar)"
                        color: Theme.warning
                        font { pixelSize: 10; bold: true; family: Theme.fontFamily }
                        Layout.alignment: Qt.AlignHCenter
                        visible: parent.duplicate === null && parent.invalidKeyName !== ""
                    }

                    Text {
                        text: "⚠️ Los atajos de sistema no pueden quedar vacíos."
                        color: Theme.danger
                        font { pixelSize: 10; bold: true; family: Theme.fontFamily }
                        Layout.alignment: Qt.AlignHCenter
                        visible: parent.duplicate === null && parent.invalidKeyName === "" && parent.isEmpty && parent.isSystem
                    }
                    
                    // Relleno invisible para mantener altura constante del modal
                    Item {
                        width: 1; height: 12
                        visible: parent.duplicate === null && parent.invalidKeyName === "" && !(parent.isEmpty && parent.isSystem)
                    }
                }

                // Botones Premium
                RowLayout {
                    spacing: 12
                    Layout.alignment: Qt.AlignHCenter
                    
                    property var duplicate: checkDuplicateShortcut(root.editShortcutInputText, root.editShortcutId)
                    property bool isSystem: isEditingSystemShortcut()
                    property bool isEmpty: parseInputKeys(root.editShortcutInputText).length === 0

                    FormButton {
                        text: "Guardar"
                        active: parent.duplicate === null && !(parent.isEmpty && parent.isSystem) && (!root.isEditingAppShortcut || (root.editAppName !== "" && root.editAppCommand !== ""))
                        onClicked: saveEditedShortcut()
                    }

                    FormButton {
                        text: "Cancelar"
                        bgNormal: "transparent"
                        bgHover: Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.08)
                        bgPressed: Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.12)
                        textColor: Theme.text
                        onClicked: root.isEditingShortcut = false
                    }
                }
            }
        }
    }

    // ── MODAL: Añadir App Personalizada (Overlay) ─────────────────────────────
    Rectangle {
        id: addAppOverlay
        anchors.fill: parent
        color: "#D9050508"
        visible: root.isAddingApp

        MouseArea {
            anchors.fill: parent
            onClicked: root.isAddingApp = false
        }

        Rectangle {
            anchors.centerIn: parent
            width: 400; height: 350; radius: 16
            color: Qt.hsva(Theme.surface.hsvHue, Theme.surface.hsvSaturation, Theme.surface.hsvValue + 0.02, 1.0)
            border.color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.12)
            border.width: 1

            layer.enabled: true
            layer.effect: MultiEffect {
                shadowEnabled: true
                shadowColor: "#E0000000"
                shadowBlur: 0.8
                shadowVerticalOffset: 12
            }
            
            MouseArea { anchors.fill: parent }

            ColumnLayout {
                anchors.fill: parent
                anchors.margins: 24
                spacing: 10

                Text {
                    text: "NUEVO ATAJO DE APLICACIÓN"
                    color: Theme.accent
                    font { pixelSize: 11; bold: true; family: Theme.fontFamilyDisplay; letterSpacing: 0.8 }
                    Layout.alignment: Qt.AlignHCenter
                }

                // Nombre
                ColumnLayout {
                    Layout.fillWidth: true; spacing: 2
                    Text { text: "Nombre de la Aplicación"; color: Theme.muted; font { pixelSize: 9; family: Theme.fontFamily } }
                    Rectangle {
                        Layout.fillWidth: true; height: 34; radius: 10
                        color: Qt.hsva(Theme.surface.hsvHue, Math.min(1, Theme.surface.hsvSaturation), Math.min(1, Theme.surface.hsvValue + 0.04), 0.35)
                        border.color: appNameInput.activeFocus ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.65) : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.12)
                        border.width: 1

                        TextInput {
                            MouseArea {
                                anchors.fill: parent
                                acceptedButtons: Qt.RightButton
                                onClicked: (mouse) => {
                                    if (mouse.button === Qt.RightButton) {
                                        sharedContextMenu.open(parent)
                                    }
                                }
                            }
                            id: appNameInput
                            anchors.fill: parent
                            anchors.leftMargin: 10
                            anchors.rightMargin: 10
                            color: Theme.text
                            font { pixelSize: 12; family: Theme.fontFamily }
                            verticalAlignment: TextInput.AlignVCenter
                            selectByMouse: true
                            clip: true
                            selectionColor: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.35)
                            selectedTextColor: Theme.text
                            onTextChanged: root.newAppName = text.trim()

                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.IBeamCursor
                                acceptedButtons: Qt.NoButton
                            }

                            cursorDelegate: Component {
                                Rectangle {
                                    visible: parent.cursorVisible
                                    width: 2.5
                                    radius: 1.25
                                    color: Theme.accent
                                }
                            }
                        }
                    }
                }

                // Comando
                ColumnLayout {
                    Layout.fillWidth: true; spacing: 2
                    Text { text: "Comando a Ejecutar"; color: Theme.muted; font { pixelSize: 9; family: Theme.fontFamily } }
                    Rectangle {
                        Layout.fillWidth: true; height: 34; radius: 10
                        color: Qt.hsva(Theme.surface.hsvHue, Math.min(1, Theme.surface.hsvSaturation), Math.min(1, Theme.surface.hsvValue + 0.04), 0.35)
                        border.color: appCmdInput.activeFocus ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.65) : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.12)
                        border.width: 1

                        TextInput {
                            MouseArea {
                                anchors.fill: parent
                                acceptedButtons: Qt.RightButton
                                onClicked: (mouse) => {
                                    if (mouse.button === Qt.RightButton) {
                                        sharedContextMenu.open(parent)
                                    }
                                }
                            }
                            id: appCmdInput
                            anchors.fill: parent
                            anchors.leftMargin: 10
                            anchors.rightMargin: 10
                            color: Theme.text
                            font { pixelSize: 12; family: Theme.fontFamily }
                            verticalAlignment: TextInput.AlignVCenter
                            selectByMouse: true
                            clip: true
                            selectionColor: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.35)
                            selectedTextColor: Theme.text
                            onTextChanged: root.newAppCommand = text.trim()

                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.IBeamCursor
                                acceptedButtons: Qt.NoButton
                            }

                            cursorDelegate: Component {
                                Rectangle {
                                    visible: parent.cursorVisible
                                    width: 2.5
                                    radius: 1.25
                                    color: Theme.accent
                                }
                            }
                        }
                    }
                }

                // Atajo (Opcional)
                ColumnLayout {
                    Layout.fillWidth: true; spacing: 2
                    Text { text: "Atajo de Teclado (Opcional, separa con +)"; color: Theme.muted; font { pixelSize: 9; family: Theme.fontFamily } }
                    Rectangle {
                        Layout.fillWidth: true; height: 34; radius: 10
                        color: Qt.hsva(Theme.surface.hsvHue, Math.min(1, Theme.surface.hsvSaturation), Math.min(1, Theme.surface.hsvValue + 0.04), 0.35)
                        border.color: appShortcutInput.activeFocus ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.65) : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.12)
                        border.width: 1

                        TextInput {
                            MouseArea {
                                anchors.fill: parent
                                acceptedButtons: Qt.RightButton
                                onClicked: (mouse) => {
                                    if (mouse.button === Qt.RightButton) {
                                        sharedContextMenu.open(parent)
                                    }
                                }
                            }
                            id: appShortcutInput
                            anchors.fill: parent
                            anchors.leftMargin: 10
                            anchors.rightMargin: 10
                            color: Theme.text
                            font { pixelSize: 12; family: Theme.fontFamily }
                            verticalAlignment: TextInput.AlignVCenter
                            selectByMouse: true
                            clip: true
                            selectionColor: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.35)
                            selectedTextColor: Theme.text
                            onTextChanged: root.newAppShortcutText = text

                            Keys.onPressed: (event) => {
                                root.updateKeyPhysicalState(event, true);
                                event.accepted = false;
                            }
                            Keys.onReleased: (event) => {
                                root.updateKeyPhysicalState(event, false);
                                event.accepted = false;
                            }

                            Text {
                                text: "Ej: WIN+Y, CTRL+SHIFT+P..."
                                color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.4)
                                visible: parent.text === ""
                                font: parent.font
                                anchors.verticalCenter: parent.verticalCenter
                            }

                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.IBeamCursor
                                acceptedButtons: Qt.NoButton
                            }

                            cursorDelegate: Component {
                                Rectangle {
                                    visible: parent.cursorVisible
                                    width: 2.5
                                    radius: 1.25
                                    color: Theme.accent
                                }
                            }
                        }
                    }
                }

                // Aviso de duplicado y preview en modal añadir app
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 2
                    
                    property var duplicate: checkDuplicateShortcut(root.newAppShortcutText, "")
                    property string invalidKeyName: getFirstInvalidKey(root.newAppShortcutText)

                    Text {
                        text: "⚠️ Atajo ya asignado a: '" + getShortcutDisplayText(parent.duplicate ? parent.duplicate.id : "", parent.duplicate ? parent.duplicate.action_expr : "", parent.duplicate ? parent.duplicate.custom_name : null) + "'"
                        color: Theme.danger
                        font { pixelSize: 9; bold: true; family: Theme.fontFamily }
                        Layout.alignment: Qt.AlignHCenter
                        visible: parent.duplicate !== null
                    }

                    Text {
                        text: "⚠️ Tecla no reconocida: '" + parent.invalidKeyName + "' (podría fallar)"
                        color: Theme.warning
                        font { pixelSize: 9; bold: true; family: Theme.fontFamily }
                        Layout.alignment: Qt.AlignHCenter
                        visible: parent.duplicate === null && parent.invalidKeyName !== ""
                    }
                    
                    // Vista previa de teclas (Renderizadas como Keycaps 3D)
                    RowLayout {
                        id: addAppKeysRow
                        spacing: 4
                        Layout.alignment: Qt.AlignHCenter
                        visible: parent.duplicate === null && parent.invalidKeyName === "" && addAppKeysRow.keysParsed && addAppKeysRow.keysParsed.length > 0
                        
                        property var keysParsed: parseInputKeys(root.newAppShortcutText)

                        Repeater {
                            model: addAppKeysRow.keysParsed
                            delegate: Row {
                                spacing: 4
                                Keycap {
                                    keyName: modelData
                                    rootItem: root
                                }
                                Text {
                                    text: "+"
                                    color: Theme.muted
                                    font { pixelSize: 13; bold: true; family: Theme.fontFamilyDisplay }
                                    anchors.verticalCenter: parent.verticalCenter
                                    anchors.verticalCenterOffset: -2
                                    visible: index < (addAppKeysRow.keysParsed.length - 1)
                                }
                            }
                        }
                    }
                }

                Item { Layout.fillHeight: true }

                // Botones Premium
                RowLayout {
                    spacing: 8
                    Layout.alignment: Qt.AlignRight
                    Layout.fillWidth: true
                    
                    property var duplicate: checkDuplicateShortcut(root.newAppShortcutText, "")

                    FormButton {
                        text: "Cancelar"
                        bgNormal: "transparent"
                        bgHover: Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.08)
                        bgPressed: Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.12)
                        textColor: Theme.text
                        onClicked: root.isAddingApp = false
                    }

                    FormButton {
                        text: "Guardar"
                        active: root.newAppName !== "" && root.newAppCommand !== "" && parent.duplicate === null
                        onClicked: {
                            var keysList = parseInputKeys(root.newAppShortcutText);
                            addCustomApp(root.newAppName, root.newAppCommand, keysList);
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
