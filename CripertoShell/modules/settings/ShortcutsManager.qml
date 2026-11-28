import "."

import QtQuick
import QtQuick.Layouts
import QtQuick.Controls
import QtQuick.Effects
import Quickshell
import Quickshell.Io
import Quickshell.Widgets
import CripertoShell 1.0

Item {
    id: root
    width: parent ? parent.width : 0
    height: parent ? parent.height : 0

    // Estado del componente
    property var shortcutsList: []
    property var shortcutsByCategory: ({})
    property string searchText: ""

    function _rebuildShortcutsByCategory() {
        var grouped = {};
        var list = root.shortcutsList || [];
        for (var i = 0; i < list.length; i++) {
            var s = list[i];
            if (!s) continue;
            s._searchName = getShortcutDisplayText(s.id, s.action_expr, s.custom_name).toLowerCase();
            s._searchCmd = (s.app_command || s.action_expr || "").toLowerCase();
            s._searchKeys = (s.keys || []).join(" ").toLowerCase();
            var cat = s.category || "";
            if (!grouped[cat]) grouped[cat] = [];
            grouped[cat].push(s);
        }
        root.shortcutsByCategory = grouped;
    }

    onShortcutsListChanged: _rebuildShortcutsByCategory()

    Connections {
        target: I18n
        function onCurrentLanguageChanged() {
            root._rebuildShortcutsByCategory();
        }
    }
    
    // Estado de Edición de Atajo
    readonly property bool isEditingShortcut: editModalShell.isOpen
    property string editShortcutId: ""
    property string editShortcutInputText: ""
    property bool isEditingAppShortcut: false
    property string editAppName: ""
    property string editAppCommand: ""

    // Estado para añadir App Personalizada
    readonly property bool isAddingApp: addAppModalShell.isOpen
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

    // Reusable Premium Components
    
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
            source: "../shortcuts_viewer/assets/keycap_shadow.svg"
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
            source: "../shortcuts_viewer/assets/keycap_body.svg"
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
                        return DistroInfo.logoPath !== "" ? DistroInfo.logoPath : "../shortcuts_viewer/assets/win_logo.svg";
                    }
                    if (k === "up" || k === "down" || k === "left" || k === "right") {
                        return Theme.iconsPath + "chevron-down.svg";
                    }
                    if (k === "click l") {
                        return "../shortcuts_viewer/assets/mouse_l.svg";
                    }
                    if (k === "click r") {
                        return "../shortcuts_viewer/assets/mouse_r.svg";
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
                        return "../shortcuts_viewer/assets/" + xf86Map[k];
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

    // Procesos para interactuar con qs-helper shortcuts
    readonly property string qsHelperBin: ConfigIO.qsHelperBin

    Process {
        id: listShortcutsProc
        command: [root.qsHelperBin, "shortcuts", "list"]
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
        command: [root.qsHelperBin, "shortcuts", "set", targetId, keysStr]
        running: false
        onExited: (exitCode) => { refreshShortcuts(); }
    }

    Process {
        id: editAppShortcutProc
        property string targetId: ""
        property string nameStr: ""
        property string cmdStr: ""
        property string keysStr: ""
        command: [root.qsHelperBin, "shortcuts", "edit_app", targetId, nameStr, cmdStr, keysStr]
        running: false
        onExited: (exitCode) => { refreshShortcuts(); }
    }

    Process {
        id: unassignShortcutProc
        property string targetId: ""
        command: [root.qsHelperBin, "shortcuts", "unassign", targetId]
        running: false
        onExited: (exitCode) => { refreshShortcuts(); }
    }

    // Proceso para añadir aplicación
    Process {
        id: addCustomAppProc
        property string nameStr: ""
        property string cmdStr: ""
        property string keysStr: ""
        command: [root.qsHelperBin, "shortcuts", "add", nameStr, cmdStr, keysStr]
        running: false
        onExited: (exitCode) => { refreshShortcuts(); }
    }

    // Proceso para eliminar aplicación
    Process {
        id: deleteCustomAppProc
        property string targetId: ""
        property string varname: ""
        command: [root.qsHelperBin, "shortcuts", "delete", targetId, varname]
        running: false
        onExited: (exitCode) => { refreshShortcuts(); }
    }

    // Funciones de Control y Parsing
    function refreshShortcuts() {
        listShortcutsProc.running = false;
        listShortcutsProc.running = true;
    }

    function startEditingShortcut(shortcutId, currentKeysList, originItem) {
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

        editModalShell.openFrom(originItem || null);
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
        editModalShell.close();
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
        addAppModalShell.close();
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
        
        if (catId.indexOf("system") !== -1) return "System";
        if (catId.indexOf("apps") !== -1) return "Applications";
        if (catId.indexOf("focus") !== -1) return "Move Focus";
        if (catId.indexOf("window") !== -1) return "Window Management";
        if (catId.indexOf("workspace") !== -1) return "Workspace Management";
        if (catId.indexOf("media") !== -1) return "Media Controls";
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
        interval: 90
        repeat: false
        onTriggered: {
            if (editModalShell.isShowing) {
                shortcutInput.forceActiveFocus();
                shortcutInput.selectAll();
            } else if (addAppModalShell.isShowing) {
                appNameInput.forceActiveFocus();
            }
        }
    }

    readonly property bool _anyModalShowing: editModalShell.isShowing || addAppModalShell.isShowing
    property real _bgBlurAmount: _anyModalShowing ? 1.0 : 0.0

    Behavior on _bgBlurAmount {
        enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
        NumberAnimation {
            duration: 240
            easing.type: Easing.OutCubic
        }
    }

    Component.onCompleted: refreshShortcuts()
    Component.onDestruction: {
        searchDebounceTimer.stop();
        focusTimer.stop();
        listShortcutsProc.running = false;
        setShortcutProc.running = false;
        editAppShortcutProc.running = false;
        unassignShortcutProc.running = false;
        addCustomAppProc.running = false;
        deleteCustomAppProc.running = false;
    }

    // ── Diseño de UI Principal ──────────────────────────────────────────────────
    Flickable {
        id: bgContent
        anchors.fill: parent
        contentHeight: mainCol.implicitHeight + 40
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        enabled: !(editModalShell.modalActive || addAppModalShell.modalActive)
        opacity: 1.0 - (0.55 * root._bgBlurAmount)
        layer.enabled: root._bgBlurAmount > 0.005 && HyprlandConfig.blurEnabled && !GamemodeService.gamemodeActive
        ScrollBar.vertical: CustomScrollBar { id: vbar }

        ColumnLayout {
            id: mainCol
            x: 10
            width: parent.width - 20 - vbar.reservedSpace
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
                        CustomTextCursor {}

                        Timer {
                            id: searchDebounceTimer
                            interval: 120
                            repeat: false
                            onTriggered: {
                                var q = searchInput.text.trim().toLowerCase();
                                if (root.searchText !== q) root.searchText = q;
                            }
                        }

                        onTextChanged: {
                            var q = text.trim().toLowerCase();
                            if (q === "") {
                                searchDebounceTimer.stop();
                                if (root.searchText !== "") root.searchText = "";
                            } else {
                                searchDebounceTimer.restart();
                            }
                        }

                        Text {
                            text: I18n.t("config.shortcuts_ui.search_placeholder", "Search shortcut...")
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
                        var catItems = root.shortcutsByCategory[catId] || [];
                        if (root.searchText === "") return catItems;
                        var list = [];
                        for (var i = 0; i < catItems.length; i++) {
                            var s = catItems[i];
                            if (s._searchName.indexOf(root.searchText) !== -1
                                || s._searchCmd.indexOf(root.searchText) !== -1
                                || s._searchKeys.indexOf(root.searchText) !== -1) {
                                list.push(s);
                            }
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
                                                running: nameClip.overflows && cardHov.hovered && root.visible && (root.Window.window ? root.Window.window.visible : false) && Theme.animationsEnabled && !GamemodeService.gamemodeActive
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
                                                running: subClip.overflows && cardHov.hovered && root.visible && (root.Window.window ? root.Window.window.visible : false) && Theme.animationsEnabled && !GamemodeService.gamemodeActive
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
                                        text: I18n.t("config.shortcuts_ui.unassigned", "Unassigned")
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
                                        SettingsActionButton {
                                            id: editBtn
                                            implicitWidth: 30
                                            implicitHeight: 30
                                            iconSize: 15
                                            iconSource: Theme.iconsPath + "edit.svg"
                                            btnColor: Theme.accent
                                            tooltipText: I18n.t("config.shortcuts_ui.edit_shortcut", "Change shortcut")
                                            morphLocked: editModalShell.modalActive && root.editShortcutId === modelData.id
                                            onClicked: root.startEditingShortcut(modelData.id, modelData.keys, editBtn)
                                        }

                                        // Desasignar (solo usuario y si está asignado)
                                        SettingsActionButton {
                                            id: unassignBtn
                                            visible: !modelData.is_system && modelData.is_assigned
                                            implicitWidth: 30
                                            implicitHeight: 30
                                            iconSize: 15
                                            iconSource: Theme.iconsPath + "close.svg"
                                            btnColor: Theme.color2
                                            tooltipText: I18n.t("config.shortcuts_ui.unassign_shortcut", "Unassign shortcut")
                                            onClicked: root.unassignShortcut(modelData.id)
                                        }

                                        // Borrar (solo apps de usuario)
                                        SettingsActionButton {
                                            id: deleteBtn
                                            visible: !modelData.is_system
                                            implicitWidth: 30
                                            implicitHeight: 30
                                            iconSize: 15
                                            iconSource: Theme.iconsPath + "delete.svg"
                                            btnColor: Theme.danger
                                            tooltipText: I18n.t("config.shortcuts_ui.delete_app", "Delete application")
                                            onClicked: root.deleteCustomApp(modelData.id, modelData.app_variable)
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
                SettingsActionButton {
                    id: wikiBtn
                    text: I18n.t("config.hyprland.wiki", "Hyprland Wiki")
                    btnColor: Theme.warning
                    implicitHeight: 32
                    fontSize: 12
                    onClicked: Qt.openUrlExternally("https://wiki.hypr.land/Configuring/Binds/")
                }

                // Botón Añadir Atajo de Aplicación (morphing origen)
                SettingsActionButton {
                    id: addAppBtn
                    text: I18n.t("config.shortcuts_ui.add_app", "Add application shortcut")
                    btnColor: Theme.warning
                    implicitHeight: 32
                    fontSize: 12
                    onClicked: {
                        root.newAppName = "";
                        root.newAppCommand = "";
                        root.newAppShortcutText = "";
                        appNameInput.text = "";
                        appCmdInput.text = "";
                        appShortcutInput.text = "";
                        addAppModalShell.openFrom(addAppBtn);
                        focusTimer.restart();
                    }
                }
            }
        }

        layer.effect: MultiEffect {
            autoPaddingEnabled: false
            blurEnabled: HyprlandConfig.blurEnabled && !GamemodeService.gamemodeActive
            blur: 0.78 * root._bgBlurAmount
            blurMax: Math.min(36, Math.max(16, HyprlandConfig.quickshellBlurMax))
        }
    }

    // ── MODAL: Modificar Atajo de Teclado (MorphModalShell estilo Wi-Fi) ────
    MorphModalShell {
        id: editModalShell
        contextMenu: sharedContextMenu
        maxModalWidth: 460
        maxModalHeight: root.isEditingAppShortcut ? 410 : 310
        originIconName: "edit.svg"
        onClosed: {
            root.clearAllPhysicalKeys();
            root.isEditingAppShortcut = false;
            root.editAppName = "";
            root.editAppCommand = "";
        }

        ColumnLayout {
            anchors.fill: parent
            anchors.margins: 24
            spacing: 12

                Text {
                    text: root.isEditingAppShortcut
                        ? I18n.t("config.shortcuts_ui.edit_app_title", "EDIT APPLICATION SHORTCUT")
                        : I18n.t("config.shortcuts_ui.edit_key_title", "EDIT KEYBOARD SHORTCUT")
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
                        Text { text: I18n.t("config.shortcuts_ui.app_name", "Application Name"); color: Theme.muted; font { pixelSize: 9; family: Theme.fontFamily } }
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
                                CustomTextCursor {}
                                onTextChanged: root.editAppName = text.trim()

                                MouseArea {
                                    anchors.fill: parent
                                    cursorShape: Qt.IBeamCursor
                                    acceptedButtons: Qt.NoButton
                                }
                            }
                        }
                    }

                    ColumnLayout {
                        Layout.fillWidth: true; spacing: 2
                        Text { text: I18n.t("config.shortcuts_ui.app_command", "Command to Run"); color: Theme.muted; font { pixelSize: 9; family: Theme.fontFamily } }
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
                                CustomTextCursor {}
                                onTextChanged: root.editAppCommand = text.trim()

                                MouseArea {
                                    anchors.fill: parent
                                    cursorShape: Qt.IBeamCursor
                                    acceptedButtons: Qt.NoButton
                                }
                            }
                        }
                    }
                }

                // Input de combinación
                ColumnLayout {
                    Layout.fillWidth: true; spacing: 4
                    Text { 
                        text: I18n.t("config.shortcuts_ui.key_combo_hint", "Key Combination (separate with +)"); 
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
                            CustomTextCursor {}
                            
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
                                text: I18n.t("config.shortcuts_ui.key_combo_example", "e.g. WIN+SHIFT+E or CTRL+ALT+T")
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
                        text: I18n.t("config.shortcuts_ui.empty_unassigned", "No combination (will be unassigned)")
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
                        text: "⚠️ " + I18n.t("config.shortcuts_ui.warn_duplicate", "Already assigned to: '%1'").replace("%1", getShortcutDisplayText(parent.duplicate ? parent.duplicate.id : "", parent.duplicate ? parent.duplicate.action_expr : "", parent.duplicate ? parent.duplicate.custom_name : null))
                        color: Theme.danger
                        font { pixelSize: 10; bold: true; family: Theme.fontFamily }
                        Layout.alignment: Qt.AlignHCenter
                        visible: parent.duplicate !== null
                    }

                    Text {
                        text: "⚠️ " + I18n.t("config.shortcuts_ui.warn_unknown_key", "Unrecognized key: '%1' (might fail)").replace("%1", parent.invalidKeyName)
                        color: Theme.warning
                        font { pixelSize: 10; bold: true; family: Theme.fontFamily }
                        Layout.alignment: Qt.AlignHCenter
                        visible: parent.duplicate === null && parent.invalidKeyName !== ""
                    }

                    Text {
                        text: "⚠️ " + I18n.t("config.shortcuts_ui.warn_system_empty", "System shortcuts cannot be left empty.")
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

                    SettingsActionButton {
                        text: I18n.t("common.actions.save", "Save")
                        btnColor: Theme.accent
                        implicitHeight: 32
                        fontSize: 12
                        active: parent.duplicate === null && !(parent.isEmpty && parent.isSystem) && (!root.isEditingAppShortcut || (root.editAppName !== "" && root.editAppCommand !== ""))
                        onClicked: saveEditedShortcut()
                    }

                    SettingsActionButton {
                        text: I18n.t("common.actions.cancel", "Cancel")
                        btnColor: Theme.color2
                        implicitHeight: 32
                        fontSize: 12
                        onClicked: editModalShell.close()
                    }
                }
            }
        }

    // ── MODAL: Añadir App Personalizada (MorphModalShell estilo Wi-Fi) ──────
    MorphModalShell {
        id: addAppModalShell
        contextMenu: sharedContextMenu
        maxModalWidth: 430
        maxModalHeight: 390
        originIconName: "add.svg"
        onClosed: root.clearAllPhysicalKeys()

        ColumnLayout {
            anchors.fill: parent
            anchors.margins: 24
            spacing: 10

                Text {
                    text: I18n.t("config.shortcuts_ui.new_app_title", "NEW APPLICATION SHORTCUT")
                    color: Theme.accent
                    font { pixelSize: 11; bold: true; family: Theme.fontFamilyDisplay; letterSpacing: 0.8 }
                    Layout.alignment: Qt.AlignHCenter
                }

                // Nombre
                ColumnLayout {
                    Layout.fillWidth: true; spacing: 2
                    Text { text: I18n.t("config.shortcuts_ui.app_name", "Application Name"); color: Theme.muted; font { pixelSize: 9; family: Theme.fontFamily } }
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
                            CustomTextCursor {}
                            onTextChanged: root.newAppName = text.trim()

                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.IBeamCursor
                                acceptedButtons: Qt.NoButton
                            }
                        }
                    }
                }

                // Comando
                ColumnLayout {
                    Layout.fillWidth: true; spacing: 2
                    Text { text: I18n.t("config.shortcuts_ui.app_command", "Command to Run"); color: Theme.muted; font { pixelSize: 9; family: Theme.fontFamily } }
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
                            CustomTextCursor {}
                            onTextChanged: root.newAppCommand = text.trim()

                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.IBeamCursor
                                acceptedButtons: Qt.NoButton
                            }
                        }
                    }
                }

                // Atajo (Opcional)
                ColumnLayout {
                    Layout.fillWidth: true; spacing: 2
                    Text { text: I18n.t("config.shortcuts_ui.key_combo_optional_hint", "Keyboard Shortcut (Optional, separate with +)"); color: Theme.muted; font { pixelSize: 9; family: Theme.fontFamily } }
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
                            CustomTextCursor {}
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
                                text: I18n.t("config.shortcuts_ui.key_combo_example_short", "e.g. WIN+Y, CTRL+SHIFT+P...")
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
                        text: "⚠️ " + I18n.t("config.shortcuts_ui.warn_duplicate", "Already assigned to: '%1'").replace("%1", getShortcutDisplayText(parent.duplicate ? parent.duplicate.id : "", parent.duplicate ? parent.duplicate.action_expr : "", parent.duplicate ? parent.duplicate.custom_name : null))
                        color: Theme.danger
                        font { pixelSize: 9; bold: true; family: Theme.fontFamily }
                        Layout.alignment: Qt.AlignHCenter
                        visible: parent.duplicate !== null
                    }

                    Text {
                        text: "⚠️ " + I18n.t("config.shortcuts_ui.warn_unknown_key", "Unrecognized key: '%1' (might fail)").replace("%1", parent.invalidKeyName)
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

                    SettingsActionButton {
                        text: I18n.t("common.actions.cancel", "Cancel")
                        btnColor: Theme.color2
                        implicitHeight: 32
                        fontSize: 12
                        onClicked: addAppModalShell.close()
                    }

                    SettingsActionButton {
                        text: I18n.t("common.actions.save", "Save")
                        btnColor: Theme.accent
                        implicitHeight: 32
                        fontSize: 12
                        active: root.newAppName !== "" && root.newAppCommand !== "" && parent.duplicate === null
                        onClicked: {
                            var keysList = parseInputKeys(root.newAppShortcutText);
                            addCustomApp(root.newAppName, root.newAppCommand, keysList);
                        }
                    }
                }
            }
        }

    ContextMenu {
        id: sharedContextMenu
    }
}
