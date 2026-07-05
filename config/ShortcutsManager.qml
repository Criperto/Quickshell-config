import "."
import ".."
import QtQuick
import QtQuick.Layouts
import QtQuick.Controls
import QtQuick.Effects
import Quickshell
import Quickshell.Io
import Quickshell.Widgets

Item {
    id: root
    width: parent ? parent.width : 0
    height: parent ? parent.height : 0

    // ── Estado del componente ──────────────────────────────────────────────────
    property var shortcutsList: []
    property string searchText: ""
    
    // Estado de Grabación
    property bool isRecording: false
    property string recordShortcutId: ""
    property var recordedKeys: []
    property var tempModifiers: []
    property int failsafeCountdown: 15

    // Estado para añadir App Personalizada
    property bool isAddingApp: false
    property string newAppName: ""
    property string newAppCommand: ""

    // ── Reusable Premium Components ────────────────────────────────────────────
    
    // Botón reutilizable con el diseño del sistema
    component FormButton: Rectangle {
        id: btn
        property string text: ""
        property bool active: true
        property color bgNormal: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 1.0)
        property color bgHover: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue - 0.05, 1.0)
        property color bgDisabled: Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.08)
        property color textColor: "#ffffff"
        
        signal clicked()

        implicitWidth: btnText.implicitWidth + 24
        implicitHeight: 34
        radius: 6
        color: !btn.active ? btn.bgDisabled : (hov.hovered ? btn.bgHover : btn.bgNormal)
        Behavior on color { ColorAnimation { duration: 150 } }

        Text {
            id: btnText
            anchors.centerIn: parent
            text: btn.text
            color: !btn.active ? Theme.muted : btn.textColor
            font { pixelSize: 12; bold: true; family: Theme.fontFamily }
        }

        HoverHandler { id: hov; enabled: btn.active }

        MouseArea {
            anchors.fill: parent
            cursorShape: btn.active ? Qt.PointingHandCursor : Qt.ArrowCursor
            enabled: btn.active
            onClicked: btn.clicked()
        }
    }

    // ── Procesos para interactuar con manage_shortcuts.py ──────────────────────
    Process {
        id: listShortcutsProc
        command: ["python3", "/home/tomas/.config/quickshell/config/manage_shortcuts.py", "list"]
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
        command: ["python3", "/home/tomas/.config/quickshell/config/manage_shortcuts.py", "set", targetId, keysStr]
        running: false
        onExited: (exitCode) => { refreshShortcuts(); }
    }

    Process {
        id: unassignShortcutProc
        property string targetId: ""
        command: ["python3", "/home/tomas/.config/quickshell/config/manage_shortcuts.py", "unassign", targetId]
        running: false
        onExited: (exitCode) => { refreshShortcuts(); }
    }

    Process {
        id: addCustomAppProc
        property string nameStr: ""
        property string cmdStr: ""
        property string keysStr: ""
        command: ["python3", "/home/tomas/.config/quickshell/config/manage_shortcuts.py", "add", nameStr, cmdStr, keysStr]
        running: false
        onExited: (exitCode) => { refreshShortcuts(); }
    }

    Process {
        id: deleteCustomAppProc
        property string targetId: ""
        property string varname: ""
        command: ["python3", "/home/tomas/.config/quickshell/config/manage_shortcuts.py", "delete", targetId, varname]
        running: false
        onExited: (exitCode) => { refreshShortcuts(); }
    }

    // ── Procesos de Failsafe (Anti-Bloqueo de Binds) ───────────────────────────
    Process {
        id: enterSubmapProc
        command: ["hyprctl", "dispatch", "submap", "disabled_binds"]
        running: false
    }

    Process {
        id: exitSubmapProc
        command: ["hyprctl", "dispatch", "submap", "reset"]
        running: false
    }

    Process {
        id: failsafeProc
        command: ["/bin/bash", "-c", "(sleep 15 && hyprctl dispatch submap reset) & echo $!"]
        running: false
        property string pid: ""
        stdout: SplitParser {
            onRead: line => {
                var p = line.trim();
                if (p !== "") {
                    failsafeProc.pid = p;
                }
            }
        }
    }

    Process {
        id: killFailsafeProc
        property string targetPid: ""
        command: ["kill", targetPid]
        running: false
    }

    // ── Timers de Failsafe ──────────────────────────────────────────────────────
    Timer {
        id: countdownTimer
        interval: 1000
        repeat: true
        onTriggered: {
            root.failsafeCountdown--;
            if (root.failsafeCountdown <= 0) {
                cancelRecording();
            }
        }
    }

    // Asegurar foco y submap al grabar
    onIsRecordingChanged: {
        if (isRecording) {
            recordingOverlay.forceActiveFocus();
        }
    }

    // ── Funciones de Control ────────────────────────────────────────────────────
    function refreshShortcuts() {
        listShortcutsProc.running = false;
        listShortcutsProc.running = true;
    }

    function startRecording(shortcutId) {
        root.recordShortcutId = shortcutId;
        root.recordedKeys = [];
        root.tempModifiers = [];
        root.failsafeCountdown = 15;
        root.isRecording = true;

        // Iniciar Failsafe
        failsafeProc.running = false;
        failsafeProc.running = true;
        
        // Deshabilitar binds en Hyprland
        enterSubmapProc.running = false;
        enterSubmapProc.running = true;

        countdownTimer.restart();
    }

    function saveRecordedShortcut() {
        if (recordedKeys.length === 0) return;

        var keysStr = recordedKeys.join("+");
        setShortcutProc.targetId = root.recordShortcutId;
        setShortcutProc.keysStr = keysStr;
        setShortcutProc.running = false;
        setShortcutProc.running = true;

        stopRecordingState();
    }

    function cancelRecording() {
        stopRecordingState();
    }

    function stopRecordingState() {
        root.isRecording = false;
        countdownTimer.stop();

        // Salvar binds en Hyprland
        exitSubmapProc.running = false;
        exitSubmapProc.running = true;

        // Eliminar el sleep background del failsafe para que no resetee después
        if (failsafeProc.pid !== "") {
            killFailsafeProc.targetPid = failsafeProc.pid;
            killFailsafeProc.running = false;
            killFailsafeProc.running = true;
        }
    }

    function unassignShortcut(shortcutId) {
        unassignShortcutProc.targetId = shortcutId;
        unassignShortcutProc.running = false;
        unassignShortcutProc.running = true;
    }

    function addCustomApp(name, cmd, keysList) {
        addCustomAppProc.nameStr = name;
        addCustomAppProc.cmdStr = cmd;
        addCustomAppProc.keysStr = keysList.join("+");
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

    // Traduce códigos de tecla de Qt a texto de Hyprland
    function qtKeyToString(key) {
        switch(key) {
            case Qt.Key_Escape: return "ESCAPE";
            case Qt.Key_Tab: return "Tab";
            case Qt.Key_Backtab: return "Tab";
            case Qt.Key_Space: return "SPACE";
            case Qt.Key_Return: return "RETURN";
            case Qt.Key_Enter: return "RETURN";
            case Qt.Key_Backspace: return "BACKSPACE";
            case Qt.Key_Delete: return "DELETE";
            case Qt.Key_Insert: return "INSERT";
            case Qt.Key_Home: return "HOME";
            case Qt.Key_End: return "END";
            case Qt.Key_PageUp: return "PAGE_UP";
            case Qt.Key_PageDown: return "PAGE_DOWN";
            case Qt.Key_Left: return "left";
            case Qt.Key_Right: return "right";
            case Qt.Key_Up: return "up";
            case Qt.Key_Down: return "down";
            case Qt.Key_Period: return "period";
            case Qt.Key_Comma: return "comma";
            case Qt.Key_Slash: return "slash";
            case Qt.Key_Minus: return "minus";
            case Qt.Key_Equal: return "equal";
            case Qt.Key_Print: return "Print";
            case Qt.Key_VolumeDown: return "XF86AudioLowerVolume";
            case Qt.Key_VolumeUp: return "XF86AudioRaiseVolume";
            case Qt.Key_VolumeMute: return "XF86AudioMute";
            case Qt.Key_MediaPlay: return "XF86AudioPlay";
            case Qt.Key_MediaPause: return "XF86AudioPause";
            case Qt.Key_MediaNext: return "XF86AudioNext";
            case Qt.Key_MediaPrevious: return "XF86AudioPrev";
            case Qt.Key_MediaStop: return "XF86AudioStop";
            default:
                if (key >= Qt.Key_A && key <= Qt.Key_Z) {
                    return String.fromCharCode(key);
                }
                if (key >= Qt.Key_0 && key <= Qt.Key_9) {
                    return String.fromCharCode(key);
                }
                if (key >= Qt.Key_F1 && key <= Qt.Key_F12) {
                    return "F" + (key - Qt.Key_F1 + 1);
                }
                return "";
        }
    }

    function getShortcutDisplayText(shortcutId, fallbackText) {
        if (shortcutId && shortcutId.startsWith("config.shortcuts.")) {
            var label = I18n.t(shortcutId);
            if (label !== shortcutId) return label;
        }
        return fallbackText || shortcutId;
    }

    function getCategoryTitle(catId) {
        var t = I18n.t(catId);
        if (t !== catId) return t;
        
        // Fallback básico si no está en la traducción
        if (catId.indexOf("system") !== -1) return "Sistema";
        if (catId.indexOf("apps") !== -1) return "Aplicaciones";
        if (catId.indexOf("focus") !== -1) return "Foco";
        if (catId.indexOf("window") !== -1) return "Gestión de Ventanas";
        if (catId.indexOf("workspace") !== -1) return "Escritorios";
        if (catId.indexOf("media") !== -1) return "Multimedia";
        return catId;
    }

    Component.onCompleted: refreshShortcuts()

    // ── Diseño de UI ──────────────────────────────────────────────────────────
    Flickable {
        anchors.fill: parent
        contentHeight: mainCol.implicitHeight + 40
        clip: true
        boundsBehavior: Flickable.StopAtBounds

        ScrollBar.vertical: ScrollBar {
            policy: ScrollBar.AsNeeded
            visible: size < 1.0
            contentItem: Rectangle {
                implicitWidth: 4; radius: 2
                color: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.45)
            }
        }

        ColumnLayout {
            id: mainCol
            width: parent.width - 12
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

            // ── Barra de Búsqueda (Copiado de SchemaForm) ──────────────────────
            Rectangle {
                Layout.fillWidth: true
                height: 38
                radius: 10
                color: Qt.hsva(Theme.surface.hsvHue, Math.min(1, Theme.surface.hsvSaturation), Math.min(1, Theme.surface.hsvValue + 0.04), 1.0)
                border.color: searchInput.activeFocus ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.65) : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.12)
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
                    }
                }
            }

            // ── Lista de Categorías y Atajos ──────────────────────────────────
            Repeater {
                model: ["common.categories.system", "common.categories.window_management", "common.categories.focus_management", "common.categories.workspace_management", "common.categories.media", "common.categories.apps"]

                delegate: ColumnLayout {
                    id: catLayout
                    Layout.fillWidth: true
                    spacing: 8
                    visible: filteredShortcuts.length > 0

                    property string catId: modelData
                    property var filteredShortcuts: {
                        var list = [];
                        for (var i = 0; i < root.shortcutsList.length; i++) {
                            var s = root.shortcutsList[i];
                            if (s.category !== catId) continue;
                            
                            // Aplicar búsqueda
                            if (root.searchText !== "") {
                                var nameText = getShortcutDisplayText(s.id, s.action_expr).toLowerCase();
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

                    // Encabezado de Categoría
                    Text {
                        text: getCategoryTitle(catId).toUpperCase()
                        color: Theme.accent
                        font { pixelSize: 11; bold: true; family: Theme.fontFamilyDisplay; letterSpacing: 0.8 }
                        Layout.topMargin: 12
                        Layout.bottomMargin: 4
                    }

                    // Contenedor de Tarjetas de la Categoría
                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 6

                        Repeater {
                            model: catLayout.filteredShortcuts
                            delegate: Rectangle {
                                id: card
                                Layout.fillWidth: true
                                height: 50
                                radius: 8
                                color: Qt.hsva(Theme.surface.hsvHue, Theme.surface.hsvSaturation, Theme.surface.hsvValue + 0.02, 1.0)
                                border.color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.08)
                                border.width: 1

                                RowLayout {
                                    anchors.fill: parent
                                    anchors.leftMargin: 12
                                    anchors.rightMargin: 12
                                    spacing: 12

                                    // Descripción / Acción
                                    ColumnLayout {
                                        Layout.preferredWidth: 260
                                        spacing: 2
                                        Text {
                                            text: getShortcutDisplayText(modelData.id, modelData.action_expr)
                                            color: Theme.text
                                            font { pixelSize: 13; bold: true; family: Theme.fontFamily }
                                            elide: Text.ElideRight
                                        }
                                        Text {
                                            text: modelData.app_command ? modelData.app_command : modelData.action_expr
                                            color: Theme.muted
                                            font { pixelSize: 10; family: Theme.fontFamily }
                                            elide: Text.ElideRight
                                            visible: modelData.app_command || modelData.is_system === false
                                        }
                                    }

                                    // Píldoras de las Teclas Asignadas
                                    RowLayout {
                                        spacing: 4
                                        visible: modelData.is_assigned && modelData.keys.length > 0

                                        Repeater {
                                            model: modelData.keys
                                            delegate: Rectangle {
                                                height: 22
                                                width: keyText.implicitWidth + 14
                                                radius: 4
                                                color: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.15)
                                                border.color: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.3)
                                                border.width: 1

                                                Text {
                                                    id: keyText
                                                    text: modelData
                                                    color: Theme.accent
                                                    font { pixelSize: 10; bold: true; family: Theme.fontFamilyDisplay }
                                                    anchors.centerIn: parent
                                                }
                                            }
                                        }
                                    }

                                    // Texto "Sin asignar"
                                    Text {
                                        text: "Sin asignar"
                                        color: Theme.muted
                                        font { pixelSize: 11; italic: true; family: Theme.fontFamily }
                                        visible: !modelData.is_assigned || modelData.keys.length === 0
                                    }

                                    // Spacer para empujar los botones a la extrema derecha
                                    Item {
                                        Layout.fillWidth: true
                                    }

                                    // Botones de Acción
                                    RowLayout {
                                        spacing: 6

                                        // Editar / Cambiar shortcut
                                        Button {
                                            id: editBtn
                                            flat: true
                                            implicitWidth: 32; implicitHeight: 32
                                            background: Rectangle {
                                                radius: 6
                                                color: parent.hovered ? Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.08) : "transparent"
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
                                                visible: editBtn.hovered
                                                text: "Cambiar atajo"
                                                delay: 350
                                                background: Rectangle {
                                                    radius: 8
                                                    color: Qt.hsva(Theme.surface.hsvHue, Theme.surface.hsvSaturation, Theme.surface.hsvValue + 0.1, 1.0)
                                                    border.width: 1
                                                    border.color: Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.1)
                                                }
                                                contentItem: Text {
                                                    text: parent.text
                                                    color: Theme.text
                                                    font { family: Theme.fontFamily; pixelSize: 11 }
                                                }
                                            }
                                            onClicked: startRecording(modelData.id)
                                        }

                                        // Desasignar (solo usuario y si está asignado)
                                        Button {
                                            id: unassignBtn
                                            flat: true
                                            visible: !modelData.is_system && modelData.is_assigned
                                            implicitWidth: 32; implicitHeight: 32
                                            background: Rectangle {
                                                radius: 6
                                                color: parent.hovered ? Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.08) : "transparent"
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
                                                visible: unassignBtn.hovered
                                                text: "Desasignar atajo"
                                                delay: 350
                                                background: Rectangle {
                                                    radius: 8
                                                    color: Qt.hsva(Theme.surface.hsvHue, Theme.surface.hsvSaturation, Theme.surface.hsvValue + 0.1, 1.0)
                                                    border.width: 1
                                                    border.color: Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.1)
                                                }
                                                contentItem: Text {
                                                    text: parent.text
                                                    color: Theme.text
                                                    font { family: Theme.fontFamily; pixelSize: 11 }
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
                                            background: Rectangle {
                                                radius: 6
                                                color: parent.hovered ? Qt.rgba(Theme.danger.r, Theme.danger.g, Theme.danger.b, 0.12) : "transparent"
                                            }
                                            contentItem: Image {
                                                source: Theme.iconsPath + "trash.svg"
                                                sourceSize: Qt.size(16, 16)
                                                anchors.centerIn: parent
                                                layer.enabled: true
                                                layer.effect: MultiEffect {
                                                    colorization: 1.0
                                                    colorizationColor: Theme.danger
                                                }
                                            }
                                            ToolTip {
                                                visible: deleteBtn.hovered
                                                text: "Eliminar aplicación"
                                                delay: 350
                                                background: Rectangle {
                                                    radius: 8
                                                    color: Qt.hsva(Theme.surface.hsvHue, Theme.surface.hsvSaturation, Theme.surface.hsvValue + 0.1, 1.0)
                                                    border.width: 1
                                                    border.color: Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.1)
                                                }
                                                contentItem: Text {
                                                    text: parent.text
                                                    color: Theme.text
                                                    font { family: Theme.fontFamily; pixelSize: 11 }
                                                }
                                            }
                                            onClicked: deleteCustomApp(modelData.id, modelData.app_variable)
                                        }
                                    }
                                }
                            }
                        }
                    }

                    // Botón para Añadir Custom App (solo en la categoría Apps)
                    Button {
                        Layout.fillWidth: true
                        Layout.topMargin: 4
                        visible: catLayout.catId === "common.categories.apps"
                        height: 38
                        flat: true
                        background: Rectangle {
                            radius: 8
                            color: parent.hovered ? Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.08) : "transparent"
                            border.color: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.3)
                            border.width: 1
                        }
                        contentItem: RowLayout {
                            anchors.centerIn: parent
                            spacing: 8
                            Image {
                                source: Theme.iconsPath + "plus.svg"
                                sourceSize: Qt.size(14, 14)
                                layer.enabled: true
                                layer.effect: MultiEffect {
                                    colorization: 1.0
                                    colorizationColor: Theme.accent
                                }
                            }
                            Text {
                                text: "Añadir atajo de aplicación"
                                color: Theme.accent
                                font { pixelSize: 12; bold: true; family: Theme.fontFamily }
                            }
                        }
                        onClicked: {
                            root.newAppName = "";
                            root.newAppCommand = "";
                            root.isAddingApp = true;
                        }
                    }
                }
            }
        }
    }

    // ── MODAL: Grabador de Atajo de Teclado (Overlay) ─────────────────────────
    Rectangle {
        id: recordingOverlay
        anchors.fill: parent
        color: "#D9050508" // Backdrop oscuro premium
        visible: root.isRecording
        focus: true

        // Forzar foco activo cuando se hace visible
        onVisibleChanged: {
            if (visible) {
                recordingOverlay.forceActiveFocus();
            }
        }

        Keys.onEscapePressed: cancelRecording()

        Keys.onPressed: (event) => {
            var modifiersList = [];
            if (event.modifiers & Qt.MetaModifier) modifiersList.push("WIN");
            if (event.modifiers & Qt.ControlModifier) modifiersList.push("CTRL");
            if (event.modifiers & Qt.AltModifier) modifiersList.push("ALT");
            if (event.modifiers & Qt.ShiftModifier) modifiersList.push("SHIFT");

            var isModifierOnly = (
                event.key === Qt.Key_Control ||
                event.key === Qt.Key_Alt ||
                event.key === Qt.Key_Shift ||
                event.key === Qt.Key_Meta ||
                event.key === Qt.Key_Super_L ||
                event.key === Qt.Key_Super_R
            );

            if (!isModifierOnly) {
                var mainKey = qtKeyToString(event.key);
                if (mainKey !== "") {
                    modifiersList.push(mainKey);
                    root.recordedKeys = modifiersList;
                }
                event.accepted = true;
            } else {
                root.tempModifiers = modifiersList;
                event.accepted = true;
            }
        }

        Keys.onReleased: (event) => {
            event.accepted = true;
        }

        MouseArea {
            anchors.fill: parent
            hoverEnabled: true
            onClicked: cancelRecording()
        }

        Rectangle {
            id: recordCard
            anchors.centerIn: parent
            width: 440; height: 270; radius: 16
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
            
            // Absorber clicks
            MouseArea { anchors.fill: parent }

            ColumnLayout {
                anchors.fill: parent
                anchors.margins: 28
                spacing: 14

                Text {
                    text: "GRABAR COMBINACIÓN"
                    color: Theme.accent
                    font { pixelSize: 11; bold: true; family: Theme.fontFamilyDisplay; letterSpacing: 1.0 }
                    Layout.alignment: Qt.AlignHCenter
                }

                Text {
                    text: getShortcutDisplayText(root.recordShortcutId, "")
                    color: Theme.text
                    font { pixelSize: 15; bold: true; family: Theme.fontFamily }
                    Layout.alignment: Qt.AlignHCenter
                    elide: Text.ElideRight
                }

                // Visualización de la combinación pulsada (Diseño Teclas Premium)
                RowLayout {
                    spacing: 8
                    Layout.alignment: Qt.AlignHCenter
                    Layout.fillHeight: true

                    // Si no hay nada pulsado
                    Text {
                        text: "Pulsá una combinación de teclas..."
                        color: Theme.muted
                        font { pixelSize: 13; family: Theme.fontFamily }
                        visible: root.recordedKeys.length === 0 && root.tempModifiers.length === 0
                    }

                    // Teclas visuales estilo Keyboard Caps
                    Repeater {
                        model: root.recordedKeys.length > 0 ? root.recordedKeys : root.tempModifiers
                        delegate: Rectangle {
                            height: 36
                            width: keyCapText.implicitWidth + 24
                            radius: 8
                            
                            // Efecto 3D Keycap
                            color: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue + 0.04, 1.0)
                            border.color: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.4)
                            border.width: 1

                            // Borde inferior sutil para volumen 3D
                            Rectangle {
                                anchors.left: parent.left; anchors.right: parent.right; anchors.bottom: parent.bottom
                                height: 3; radius: 4
                                color: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue - 0.2, 0.8)
                            }

                            Text {
                                id: keyCapText
                                text: modelData
                                color: "#ffffff"
                                font { pixelSize: 13; bold: true; family: Theme.fontFamilyDisplay }
                                anchors.centerIn: parent
                                anchors.verticalCenterOffset: -1 // compensar el relieve 3D
                            }
                        }
                    }
                }

                // Barra de progreso y Failsafe
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 6
                    Layout.alignment: Qt.AlignHCenter

                    Rectangle {
                        Layout.fillWidth: true
                        height: 6; radius: 3
                        color: Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.06)

                        Rectangle {
                            height: parent.height; radius: parent.radius
                            color: root.failsafeCountdown > 5 ? Theme.accent : Theme.danger
                            width: parent.width * (root.failsafeCountdown / 15.0)
                            Behavior on width { NumberAnimation { duration: 950 } }
                        }
                    }

                    Text {
                        text: "Binds de emergencia en: " + root.failsafeCountdown + "s"
                        color: root.failsafeCountdown > 5 ? Theme.muted : Theme.danger
                        font { pixelSize: 10; family: Theme.fontFamily }
                        Layout.alignment: Qt.AlignHCenter
                    }
                }

                // Botones Premium
                RowLayout {
                    spacing: 12
                    Layout.alignment: Qt.AlignHCenter

                    FormButton {
                        text: "Guardar"
                        active: root.recordedKeys.length > 0
                        onClicked: saveRecordedShortcut()
                    }

                    FormButton {
                        text: "Cancelar"
                        bgNormal: "transparent"
                        bgHover: Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.08)
                        textColor: Theme.text
                        onClicked: cancelRecording()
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
            width: 400; height: 280; radius: 16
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
                spacing: 14

                Text {
                    text: "NUEVO ATAJO DE APLICACIÓN"
                    color: Theme.accent
                    font { pixelSize: 11; bold: true; family: Theme.fontFamilyDisplay; letterSpacing: 0.8 }
                    Layout.alignment: Qt.AlignHCenter
                }

                // Nombre (Copiado de SchemaForm)
                ColumnLayout {
                    Layout.fillWidth: true; spacing: 4
                    Text { text: "Nombre de la Aplicación"; color: Theme.muted; font { pixelSize: 10; family: Theme.fontFamily } }
                    Rectangle {
                        Layout.fillWidth: true; height: 36; radius: 10
                        color: Qt.hsva(Theme.surface.hsvHue, Math.min(1, Theme.surface.hsvSaturation), Math.min(1, Theme.surface.hsvValue + 0.04), 1.0)
                        border.color: appNameInput.activeFocus ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.65) : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.12)
                        border.width: 1

                        TextInput {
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
                        }
                    }
                }

                // Comando (Copiado de SchemaForm)
                ColumnLayout {
                    Layout.fillWidth: true; spacing: 4
                    Text { text: "Comando a Ejecutar"; color: Theme.muted; font { pixelSize: 10; family: Theme.fontFamily } }
                    Rectangle {
                        Layout.fillWidth: true; height: 36; radius: 10
                        color: Qt.hsva(Theme.surface.hsvHue, Math.min(1, Theme.surface.hsvSaturation), Math.min(1, Theme.surface.hsvValue + 0.04), 1.0)
                        border.color: appCmdInput.activeFocus ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.65) : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.12)
                        border.width: 1

                        TextInput {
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
                        }
                    }
                }

                Item { Layout.fillHeight: true }

                // Botones Premium
                RowLayout {
                    spacing: 8
                    Layout.alignment: Qt.AlignRight
                    Layout.fillWidth: true

                    FormButton {
                        text: "Cancelar"
                        bgNormal: "transparent"
                        bgHover: Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.08)
                        textColor: Theme.text
                        onClicked: root.isAddingApp = false
                    }

                    FormButton {
                        text: "Guardar sin atajo"
                        active: root.newAppName !== "" && root.newAppCommand !== ""
                        bgNormal: Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.04)
                        bgHover: Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.08)
                        textColor: Theme.text
                        onClicked: addCustomApp(root.newAppName, root.newAppCommand, [])
                    }

                    FormButton {
                        text: "Grabar y Guardar"
                        active: root.newAppName !== "" && root.newAppCommand !== ""
                        onClicked: {
                            var varname = root.newAppName.replace(/\W+/g, "").toLowerCase();
                            var tempId = "config.shortcuts." + varname;
                            addCustomApp(root.newAppName, root.newAppCommand, []);
                            
                            recordTimer.targetId = tempId;
                            recordTimer.restart();
                        }
                    }
                }
            }
        }
    }

    Timer {
        id: recordTimer
        property string targetId: ""
        interval: 350
        repeat: false
        onTriggered: {
            startRecording(targetId);
        }
    }
}
