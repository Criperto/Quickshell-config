// SchemaForm.qml — render dinámico del schema de un módulo.
// Lee module.schema (lista de { key, type, label, help, default, ... }) y
// genera el control adecuado por tipo. Cambios se propagan vía
// ConfigRegistry.setValue → (fase backend) singleton.property → saveConfig().
// Tipos soportados: bool · int · real · enum · string · list.

import "."
import ".."
import QtQuick
import QtQuick.Controls
import QtQuick.Effects
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Widgets
import Quickshell.Wayland

Item {
    // ════════════════════════════════════════════════════════════════════
    // Componentes por tipo
    // ════════════════════════════════════════════════════════════════════

    id: root

    property string moduleId
    readonly property var module: ConfigRegistry.findModule(moduleId)
    readonly property var schema: {
        if (!module)
            return [];

        if (module.singleton && module.singleton.schema)
            return module.singleton.schema;

        return module.schema || [];
    }
    property bool isDragging: false
    readonly property var xdgDirs: {
        var dirs = {
        };
        var home = Quickshell.env("HOME") || "";
        if (xdgDirsFile.text() !== "") {
            var lines = xdgDirsFile.text().split("\n");
            for (var i = 0; i < lines.length; i++) {
                var line = lines[i].trim();
                var match = line.match(/^XDG_([A-Z_]+)_DIR\s*=\s*"([^"]+)"/);
                if (match) {
                    var val = match[2].replace("$HOME", home).replace("${HOME}", home);
                    dirs[match[1]] = val;
                }
            }
        }
        return dirs;
    }

    function resolvePath(path) {
        if (!path)
            return "";

        var p = path.trim();
        var home = Quickshell.env("HOME") || "";
        if (p === "~")
            return home;

        if (p.startsWith("~/"))
            p = home + p.substring(1);

        p = p.replace(/\$HOME/g, home).replace(/\$\{HOME\}/g, home);
        for (var key in root.xdgDirs) {
            var val = root.xdgDirs[key];
            var regex = new RegExp("\\$XDG_" + key + "_DIR", "g");
            var regexCurly = new RegExp("\\$\\{XDG_" + key + "_DIR\\}", "g");
            p = p.replace(regex, val).replace(regexCurly, val);
        }
        return p;
    }

    function formatFieldLabel(entry) {
        if (!entry)
            return "";

        var label = entry.label || entry.key;
        if (root.moduleId === "test") {
            var details = entry.type;
            if (entry.widget)
                details += ":" + entry.widget;

            return label + " (" + details + ")";
        }
        return label;
    }

    // ── XDG User Dirs Parser ─────────────────────────────────────────────
    FileView {
        id: xdgDirsFile

        path: (Quickshell.env("HOME") || "") + "/.config/user-dirs.dirs"
    }

    Process {
        id: pickerProc

        property string activeKey: ""
        property string activeModuleId: ""
        property bool isDirectoryMode: false
        property string activeFilter: ""

        command: {
            var cmd = ["python3", "/home/tomas/.config/quickshell/scripts/portal-filepicker.py"];
            if (isDirectoryMode)
                cmd.push("--directory");

            if (activeFilter)
                cmd.push("--filter", activeFilter);

            return cmd;
        }

        stdout: StdioCollector {
            onStreamFinished: {
                var rawPath = text.trim();
                if (rawPath === "")
                    return ;

                var home = Quickshell.env("HOME") || "";
                var savedPath = rawPath;
                if (rawPath.startsWith(home))
                    savedPath = "~" + rawPath.substring(home.length);

                ConfigRegistry.setValue(pickerProc.activeModuleId, pickerProc.activeKey, savedPath);
            }
        }

    }

    Flickable {
        id: scroll

        anchors.fill: parent
        contentHeight: col.implicitHeight
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        interactive: !root.isDragging

        ColumnLayout {
            id: col

            x: 10
            width: scroll.width - 22
            spacing: 14

            // ── Título del módulo ────────────────────────────────────────
            ColumnLayout {
                Layout.fillWidth: true
                Layout.topMargin: 2
                Layout.bottomMargin: 6
                spacing: 4

                Text {
                    text: root.module ? root.module.title : ""
                    color: Theme.text

                    font {
                        pixelSize: 22
                        bold: true
                        family: Theme.fontFamilyDisplay
                    }

                }

                Text {
                    visible: root.module && root.module.id !== ""
                    text: I18n.t("config.schema.preferences_of", "Preferencias de") + " " + (root.module ? root.module.title.toLowerCase() : "")
                    color: Theme.muted

                    font {
                        pixelSize: 11
                        family: Theme.fontFamily
                    }

                }

            }

            // ── Campos generados ────────────────────────────────────────
            Repeater {
                model: root.schema

                delegate: ColumnLayout {
                    id: fieldDelegateWrapper

                    required property var modelData
                    readonly property bool hasHeader: !!modelData.header

                    Layout.fillWidth: true
                    spacing: 0

                    Loader {
                        id: headerLoader

                        visible: fieldDelegateWrapper.hasHeader
                        Layout.fillWidth: true
                        sourceComponent: headerField
                        onLoaded: {
                            if (item) {
                                item.entry = {
                                    "header": fieldDelegateWrapper.modelData.header
                                };
                                item.moduleId = root.moduleId;
                            }
                        }
                    }

                    Loader {
                        id: fieldLoader

                        Layout.fillWidth: true
                        sourceComponent: {
                            if (fieldDelegateWrapper.modelData.internal)
                                return null;

                            if (fieldDelegateWrapper.modelData.header && !fieldDelegateWrapper.modelData.type)
                                return null;

                            switch (fieldDelegateWrapper.modelData.type) {
                            case "bool":
                                return boolField;
                            case "int":
                            case "real":
                                return (fieldDelegateWrapper.modelData.widget === "spinbox" || fieldDelegateWrapper.modelData.widget === "input") ? numSpinBoxField : numField;
                            case "enum":
                                return (fieldDelegateWrapper.modelData.widget === "combobox" || fieldDelegateWrapper.modelData.widget === "dropdown") ? comboboxField : enumField;
                            case "string":
                                return stringField;
                            case "list":
                                return listField;
                            case "color":
                                return colorPickerField;
                            case "file":
                            case "directory":
                                return fileField;
                            case "range":
                                return rangeField;
                            case "password":
                                return passwordField;
                            default:
                                return unknownField;
                            }
                        }
                        onLoaded: {
                            if (item) {
                                item.entry = fieldDelegateWrapper.modelData;
                                item.moduleId = root.moduleId;
                            }
                        }
                    }

                }

            }

            // ── Footer: Restaurar defaults ──────────────────────────────
            Item {
                Layout.fillWidth: true
                height: 8
            }

            RowLayout {
                Layout.fillWidth: true
                Layout.topMargin: 6
                spacing: 8

                Item {
                    Layout.fillWidth: true
                }

                Rectangle {
                    implicitWidth: resetLbl.implicitWidth + 24
                    implicitHeight: 32
                    radius: 8
                    color: resetMa.pressed ? Qt.hsva(Theme.warning.hsvHue, Theme.warning.hsvSaturation, Math.min(1, Theme.warning.hsvValue + 0.15), 0.6) : resetHov.containsMouse ? Qt.hsva(Theme.warning.hsvHue, Theme.warning.hsvSaturation, Theme.warning.hsvValue, 0.42) : Qt.hsva(Theme.warning.hsvHue, Theme.warning.hsvSaturation, Theme.warning.hsvValue, 0.28)
                    scale: resetMa.pressed ? 0.94 : 1

                    HoverHandler {
                        id: resetHov
                    }

                    Text {
                        id: resetLbl

                        anchors.centerIn: parent
                        text: I18n.t("config.schema.restore_defaults", "Restaurar valores por defecto")
                        color: Theme.warning

                        font {
                            pixelSize: 12
                            bold: true
                            family: Theme.fontFamily
                        }

                    }

                    MouseArea {
                        id: resetMa

                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: ConfigRegistry.resetModule(root.moduleId)
                    }

                    Behavior on color {
                        ColorAnimation {
                            duration: 80
                        }

                    }

                    Behavior on scale {
                        NumberAnimation {
                            duration: 80
                            easing.type: Easing.OutCubic
                        }

                    }

                }

            }

        }

        ScrollBar.vertical: ScrollBar {
            policy: ScrollBar.AsNeeded
            visible: size < 1

            contentItem: Rectangle {
                implicitWidth: 4
                radius: 2
                color: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.45)
            }

        }

    }

    // ── FILE/DIRECTORY SELECTOR: Campo selector de archivos y carpetas ──
    Component {
        id: fileField

        ColumnLayout {
            id: ff

            property var entry
            property string moduleId
            readonly property string val: {
                if (!ff.entry)
                    return "";

                var v = ConfigRegistry.getValue(ff.moduleId, ff.entry.key);
                return v === undefined ? (ff.entry.default ?? "") : v;
            }
            readonly property string resolvedVal: root.resolvePath(ff.val)
            readonly property bool hasVariables: ff.val.indexOf("~") >= 0 || ff.val.indexOf("$") >= 0

            width: parent ? parent.width : 0
            spacing: 4

            Text {
                text: ff.entry ? root.formatFieldLabel(ff.entry) : ""
                color: Theme.muted

                font {
                    pixelSize: 11
                    family: Theme.fontFamily
                    capitalization: Font.AllUppercase
                    letterSpacing: 0.8
                }

            }

            RowLayout {
                Layout.fillWidth: true
                height: 38
                spacing: 6

                // Input de texto para la ruta
                Rectangle {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    radius: 10
                    color: Qt.hsva(Theme.surface.hsvHue, Math.min(1, Theme.surface.hsvSaturation), Math.min(1, Theme.surface.hsvValue + 0.04), 1)
                    border.color: pathInput.activeFocus ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.65) : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.12)
                    border.width: 1

                    TextInput {
                        id: pathInput

                        verticalAlignment: TextInput.AlignVCenter
                        color: Theme.text
                        clip: true
                        selectionColor: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.35)
                        selectedTextColor: Theme.text
                        text: ff.val
                        onTextEdited: {
                            ConfigRegistry.setValue(ff.moduleId, ff.entry.key, text);
                        }

                        anchors {
                            fill: parent
                            leftMargin: 10
                            rightMargin: 10
                        }

                        font {
                            pixelSize: 12
                            family: Theme.fontFamily
                        }

                        Connections {
                            function onValChanged() {
                                pathInput.text = ff.val;
                            }

                            target: ff
                        }

                        cursorDelegate: Component {
                            Rectangle {
                                width: 2.5
                                radius: 1.25
                                color: Theme.accent
                            }

                        }

                    }

                    Text {
                        text: ff.entry && ff.entry.type === "directory" ? I18n.t("config.schema.enter_folder_path", "Escribe la ruta de la carpeta...") : I18n.t("config.schema.enter_file_path", "Escribe la ruta del archivo...")
                        color: Theme.muted
                        verticalAlignment: Text.AlignVCenter
                        visible: pathInput.text === "" && !pathInput.activeFocus

                        font {
                            pixelSize: 12
                            family: Theme.fontFamily
                            italic: true
                        }

                        anchors {
                            fill: parent
                            leftMargin: 10
                            rightMargin: 10
                        }

                    }

                    Behavior on border.color {
                        ColorAnimation {
                            duration: 150
                        }

                    }

                }

                // Botón abrir selector
                Rectangle {
                    Layout.preferredWidth: 34
                    Layout.fillHeight: true
                    radius: 8
                    color: folderMa.pressed ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.15) : (folderHov.hovered ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.08) : Qt.hsva(Theme.surface.hsvHue, Math.min(1, Theme.surface.hsvSaturation), Math.min(1, Theme.surface.hsvValue + 0.03), 1))
                    border.color: folderHov.hovered ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.35) : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.1)
                    border.width: 1

                    HoverHandler {
                        id: folderHov
                    }

                    Image {
                        anchors.centerIn: parent
                        source: Theme.iconsPath + (ff.entry && ff.entry.type === "directory" ? "folder.svg" : "attach-file.svg")
                        sourceSize: Qt.size(16, 16)
                        layer.enabled: true

                        layer.effect: MultiEffect {
                            colorization: 1
                            colorizationColor: folderHov.hovered ? Theme.accent : Theme.muted
                        }

                    }

                    MouseArea {
                        id: folderMa

                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            pickerProc.activeModuleId = ff.moduleId;
                            pickerProc.activeKey = ff.entry.key;
                            pickerProc.isDirectoryMode = (ff.entry.type === "directory");
                            pickerProc.activeFilter = ff.entry.filter || "";
                            pickerProc.running = false;
                            pickerProc.running = true;
                        }
                    }

                    Behavior on color {
                        ColorAnimation {
                            duration: 100
                        }

                    }

                    Behavior on border.color {
                        ColorAnimation {
                            duration: 100
                        }

                    }

                }

            }

            // Sub-etiqueta con la ruta absoluta resuelta si tiene variables
            Text {
                text: "→ " + ff.resolvedVal
                color: Theme.muted
                visible: ff.hasVariables && ff.resolvedVal !== ""
                Layout.leftMargin: 4

                font {
                    pixelSize: 11
                    family: Theme.fontFamily
                    italic: true
                }

            }

        }

    }

    // ── COLOR: campo de disparo de selector de color ────────────────────
    Component {
        id: colorPickerField

        ColumnLayout {
            id: cf

            property var entry
            property string moduleId
            readonly property string val: {
                if (!cf.entry)
                    return "#ffffff";

                var v = ConfigRegistry.getValue(cf.moduleId, cf.entry.key);
                return v === undefined ? (cf.entry.default ?? "#ffffff") : v;
            }

            width: parent ? parent.width : 0
            spacing: 4

            Text {
                text: cf.entry ? root.formatFieldLabel(cf.entry) : ""
                color: Theme.text

                font {
                    pixelSize: 11
                    family: Theme.fontFamily
                    capitalization: Font.AllUppercase
                    letterSpacing: 0.8
                }

            }

            Rectangle {
                Layout.fillWidth: true
                implicitHeight: 40
                radius: 8
                color: Qt.hsva(Theme.surface.hsvHue, Theme.surface.hsvSaturation, Theme.surface.hsvValue + 0.06, 1)
                border.color: mouseArea.hovered ? Theme.accent : Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.1)
                border.width: 1

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 10
                    anchors.rightMargin: 10
                    spacing: 10

                    Rectangle {
                        width: 20
                        height: 20
                        radius: 10
                        color: cf.val
                        border.color: Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.2)
                        border.width: 1
                    }

                    Text {
                        text: cf.val
                        color: Theme.text
                        Layout.fillWidth: true

                        font {
                            pixelSize: 12
                            family: "Monospace"
                        }

                    }

                }

                MouseArea {
                    id: mouseArea

                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        colorPickerPopup.open(cf.moduleId, cf.entry.key, cf.entry.label || cf.entry.key);
                    }
                }

                Behavior on border.color {
                    ColorAnimation {
                        duration: 100
                    }

                }

            }

        }

    }

    // ── BOOL: row con label + switch a la derecha ──────────────────────
    Component {
        id: boolField

        Rectangle {
            id: bf

            property var entry
            property string moduleId
            readonly property bool val: bf.entry ? ConfigRegistry.getValue(bf.moduleId, bf.entry.key) === true : false

            width: parent ? parent.width : 0
            implicitHeight: 48
            radius: 8
            color: "transparent"
            border.color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.06)
            border.width: 1

            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 12
                anchors.rightMargin: 12
                spacing: 10

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 2

                    Text {
                        text: bf.entry ? root.formatFieldLabel(bf.entry) : ""
                        color: Theme.text

                        font {
                            pixelSize: 13
                            family: Theme.fontFamily
                        }

                    }

                    Text {
                        visible: text !== ""
                        text: bf.entry ? (bf.entry.help || "") : ""
                        color: Theme.muted
                        elide: Text.ElideRight
                        Layout.fillWidth: true

                        font {
                            pixelSize: 11
                            family: Theme.fontFamily
                        }

                    }

                }

                // Switch líquido y elástico (kitchen-sink V2 style)
                Rectangle {
                    id: swRect

                    width: 40
                    height: 22
                    radius: 11
                    Layout.alignment: Qt.AlignRight | Qt.AlignVCenter
                    color: bf.val ? Qt.hsva(Theme.success.hsvHue, Theme.success.hsvSaturation, Theme.success.hsvValue, 0.7) : Qt.hsva(Theme.muted.hsvHue, Theme.muted.hsvSaturation, Theme.muted.hsvValue, 0.35)

                    Rectangle {
                        id: swThumb

                        width: swMouse.pressed ? 19 : 14
                        height: 14
                        radius: 7
                        color: Theme.text
                        anchors.verticalCenter: parent.verticalCenter
                        x: bf.val ? parent.width - width - 4 : 4

                        // Movimiento elástico y squash
                        Behavior on x {
                            NumberAnimation {
                                duration: 250
                                easing.type: Easing.OutBack
                            }

                        }

                        Behavior on width {
                            NumberAnimation {
                                duration: 150
                                easing.type: Easing.OutCubic
                            }

                        }

                    }

                    MouseArea {
                        id: swMouse

                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            if (bf.entry)
                                ConfigRegistry.setValue(bf.moduleId, bf.entry.key, !bf.val);

                        }
                    }

                    Behavior on color {
                        ColorAnimation {
                            duration: 220
                        }

                    }

                }

            }

        }

    }

    // ── HEADER: separador visual con título de sección ─────────────────
    Component {
        id: headerField

        ColumnLayout {
            id: hf

            property var entry
            property string moduleId

            width: parent ? parent.width : implicitWidth
            spacing: 0

            Item {
                Layout.fillWidth: true
                height: 8
            }

            Text {
                text: hf.entry ? (hf.entry.header || "") : ""
                color: Theme.accent

                font {
                    pixelSize: 11
                    bold: true
                    family: Theme.fontFamily
                    capitalization: Font.AllUppercase
                    letterSpacing: 1.2
                }

            }

            Rectangle {
                Layout.fillWidth: true
                height: 1
                color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.08)
            }

            Item {
                Layout.fillWidth: true
                height: 4
            }

        }

    }

    // ─ INT/REAL: label + valor + slider ────────────────────────────────
    Component {
        id: numField

        ColumnLayout {
            id: nf

            property var entry
            property string moduleId
            readonly property real val: {
                if (!nf.entry)
                    return 0;

                var v = ConfigRegistry.getValue(nf.moduleId, nf.entry.key);
                return v === undefined ? (nf.entry.default ?? 0) : v;
            }
            readonly property real minV: {
                if (!nf.entry)
                    return 0;

                // Soporte para mínimo dinámico (ej. magnificationSize min = iconSize)
                if (nf.entry.dynamicMinKey) {
                    var dynVal = ConfigRegistry.getValue(nf.moduleId, nf.entry.dynamicMinKey);
                    if (dynVal !== undefined)
                        return dynVal;

                }
                return nf.entry.min !== undefined ? nf.entry.min : 0;
            }
            readonly property real maxV: nf.entry && nf.entry.max !== undefined ? nf.entry.max : 100
            readonly property bool isInt: nf.entry && nf.entry.type === "int"

            width: parent ? parent.width : implicitWidth
            spacing: 6

            RowLayout {
                Layout.fillWidth: true

                Text {
                    Layout.fillWidth: true
                    text: nf.entry ? root.formatFieldLabel(nf.entry) : ""
                    color: Theme.text

                    font {
                        pixelSize: 13
                        family: Theme.fontFamily
                    }

                }

                Text {
                    text: nf.isInt ? Math.round(nf.val).toString() : nf.val.toFixed(2)
                    color: Theme.accent

                    font {
                        pixelSize: 12
                        bold: true
                        family: Theme.fontFamily
                    }

                }

            }

            Item {
                id: track

                readonly property real frac: (nf.val - nf.minV) / Math.max(0.0001, (nf.maxV - nf.minV))

                Layout.fillWidth: true
                Layout.preferredHeight: 6
                Layout.topMargin: 4
                Layout.leftMargin: 3
                Layout.rightMargin: 3

                Rectangle {
                    anchors.fill: parent
                    radius: 3
                    color: Qt.hsva(Theme.muted.hsvHue, Theme.muted.hsvSaturation, Theme.muted.hsvValue, 0.16)
                }

                Rectangle {
                    width: Math.max(height, track.frac * track.width)
                    height: parent.height
                    radius: 3
                    color: Theme.accent
                }

                Rectangle {
                    id: knob

                    z: 1
                    width: 8
                    height: 18
                    radius: 4
                    anchors.verticalCenter: parent.verticalCenter
                    x: track.frac * track.width - 4
                    color: Theme.color2
                    scale: kDrag.active ? 1.3 : (hKnob.hovered ? 1.15 : 1)

                    HoverHandler {
                        id: hKnob
                    }

                    DragHandler {
                        id: kDrag

                        target: null
                        xAxis.enabled: true
                        yAxis.enabled: false
                        onCentroidChanged: {
                            if (active && nf.entry) {
                                var nx = Math.max(0, Math.min(track.width, centroid.position.x + knob.x + 4));
                                var frac = nx / track.width;
                                var newVal = nf.minV + frac * (nf.maxV - nf.minV);
                                if (nf.isInt)
                                    newVal = Math.round(newVal);

                                ConfigRegistry.setValue(nf.moduleId, nf.entry.key, newVal);
                            }
                        }
                    }

                    MouseArea {
                        anchors.fill: parent
                        acceptedButtons: Qt.NoButton
                        cursorShape: Qt.SizeHorCursor
                    }

                    Behavior on scale {
                        NumberAnimation {
                            duration: 120
                            easing.type: Easing.OutBack
                        }

                    }

                }

                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: (mouse) => {
                        if (!nf.entry)
                            return ;

                        var frac = Math.max(0, Math.min(1, mouse.x / track.width));
                        var newVal = nf.minV + frac * (nf.maxV - nf.minV);
                        if (nf.isInt)
                            newVal = Math.round(newVal);

                        ConfigRegistry.setValue(nf.moduleId, nf.entry.key, newVal);
                    }
                }

            }

            Text {
                visible: text !== ""
                text: nf.entry ? (nf.entry.help || "") : ""
                color: Theme.muted
                Layout.fillWidth: true
                wrapMode: Text.WordWrap

                font {
                    pixelSize: 11
                    family: Theme.fontFamily
                }

            }

        }

    }

    // ── INT/REAL con widget:"spinbox": spinbox numérico con botones e incremento rápido ──
    Component {
        id: numSpinBoxField

        ColumnLayout {
            id: nsf

            property var entry
            property string moduleId
            readonly property real val: {
                if (!nsf.entry)
                    return 0;

                var v = ConfigRegistry.getValue(nsf.moduleId, nsf.entry.key);
                return v === undefined ? (nsf.entry.default ?? 0) : v;
            }
            readonly property real minV: nsf.entry && nsf.entry.min !== undefined ? nsf.entry.min : -Number.MAX_VALUE
            readonly property real maxV: nsf.entry && nsf.entry.max !== undefined ? nsf.entry.max : Number.MAX_VALUE
            readonly property bool isInt: nsf.entry && nsf.entry.type === "int"
            readonly property real stepV: nsf.entry && nsf.entry.step !== undefined ? nsf.entry.step : 1
            readonly property int decimals: nsf.entry && nsf.entry.decimals !== undefined ? nsf.entry.decimals : (nsf.isInt ? 0 : 2)
            readonly property bool isDisabled: {
                if (!nsf.entry || !nsf.entry.disabledWhen)
                    return false;

                var dw = nsf.entry.disabledWhen;
                var otherVal = ConfigRegistry.getValue(nsf.moduleId, dw.key);
                return otherVal === dw.equals;
            }

            function adjustValue(delta) {
                if (isDisabled)
                    return ;

                var currentVal = isInt ? Math.round(val) : val;
                var newVal = currentVal + delta * stepV;
                var clamped = Math.max(nsf.minV, Math.min(nsf.maxV, newVal));
                if (nsf.isInt)
                    clamped = Math.round(clamped);

                ConfigRegistry.setValue(nsf.moduleId, nsf.entry.key, clamped);
            }

            width: parent ? parent.width : implicitWidth
            spacing: 4
            onValChanged: {
                var t = val.toFixed(decimals);
                if (input.text !== t)
                    input.text = t;

            }

            Timer {
                id: delayTimer

                interval: 400
                repeat: false
                onTriggered: repeatTimer.start()
            }

            Timer {
                id: repeatTimer

                property bool isIncrement: true

                interval: 50
                repeat: true
                onTriggered: nsf.adjustValue(isIncrement ? 1 : -1)
            }

            Text {
                text: nsf.entry ? root.formatFieldLabel(nsf.entry) : ""
                color: nsf.isDisabled ? Theme.muted : Theme.text
                opacity: nsf.isDisabled ? 0.5 : 1

                font {
                    pixelSize: 11
                    family: Theme.fontFamily
                    capitalization: Font.AllUppercase
                    letterSpacing: 0.8
                }

            }

            RowLayout {
                width: parent ? parent.width : implicitWidth
                height: 38
                spacing: 6
                opacity: nsf.isDisabled ? 0.4 : 1

                Rectangle {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    radius: 10
                    color: Qt.hsva(Theme.surface.hsvHue, Math.min(1, Theme.surface.hsvSaturation), Math.min(1, Theme.surface.hsvValue + 0.04), 1)
                    border.color: input.activeFocus ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.65) : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.12)
                    border.width: 1

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 10
                        anchors.rightMargin: 10
                        spacing: 6

                        TextInput {
                            id: input

                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            verticalAlignment: TextInput.AlignVCenter
                            color: nsf.isDisabled ? Theme.muted : Theme.text
                            text: nsf.val.toFixed(nsf.decimals)
                            inputMethodHints: nsf.isInt ? Qt.ImhDigitsOnly : Qt.ImhFormattedNumbersOnly
                            validator: nsf.isInt ? intVal : doubleVal
                            clip: true
                            readOnly: nsf.isDisabled
                            selectionColor: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.35)
                            selectedTextColor: Theme.text
                            onEditingFinished: {
                                if (!nsf.entry || nsf.isDisabled)
                                    return ;

                                var cleanText = text.replace(",", ".");
                                var parsed = nsf.isInt ? parseInt(cleanText, 10) : parseFloat(cleanText);
                                if (isNaN(parsed)) {
                                    text = nsf.val.toFixed(nsf.decimals);
                                    return ;
                                }
                                var clamped = Math.max(nsf.minV, Math.min(nsf.maxV, parsed));
                                ConfigRegistry.setValue(nsf.moduleId, nsf.entry.key, clamped);
                                text = clamped.toFixed(nsf.decimals);
                            }

                            font {
                                pixelSize: 12
                                family: "Monospace"
                            }

                            IntValidator {
                                id: intVal

                                bottom: nsf.minV
                                top: nsf.maxV
                            }

                            DoubleValidator {
                                id: doubleVal

                                bottom: nsf.minV
                                top: nsf.maxV
                                decimals: nsf.decimals
                                locale: "C"
                            }

                            cursorDelegate: Component {
                                Rectangle {
                                    width: 2.5
                                    radius: 1.25
                                    color: Theme.accent
                                }

                            }

                        }

                        Text {
                            visible: nsf.entry && nsf.entry.suffix !== undefined
                            text: nsf.entry ? (nsf.entry.suffix || "") : ""
                            color: Theme.muted

                            font {
                                pixelSize: 11
                                family: Theme.fontFamily
                            }

                        }

                    }

                    Behavior on border.color {
                        ColorAnimation {
                            duration: 150
                        }

                    }

                }

                Rectangle {
                    Layout.preferredWidth: 34
                    Layout.fillHeight: true
                    radius: 6
                    color: nsf.isDisabled ? "transparent" : (upMa.pressed ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.15) : Qt.hsva(Theme.surface.hsvHue, Math.min(1, Theme.surface.hsvSaturation), Math.min(1, Theme.surface.hsvValue + 0.06), 1))
                    border.color: nsf.isDisabled ? "transparent" : (upMa.containsMouse ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.35) : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.1))
                    border.width: 1

                    Image {
                        anchors.centerIn: parent
                        source: Theme.iconsPath + "chevron-down.svg"
                        sourceSize: Qt.size(16, 16)
                        rotation: 180
                        layer.enabled: true

                        layer.effect: MultiEffect {
                            colorization: 1
                            colorizationColor: nsf.isDisabled ? Theme.muted : Theme.text
                        }

                    }

                    MouseArea {
                        id: upMa

                        anchors.fill: parent
                        enabled: !nsf.isDisabled
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onPressed: {
                            repeatTimer.isIncrement = true;
                            nsf.adjustValue(1);
                            delayTimer.start();
                        }
                        onReleased: {
                            delayTimer.stop();
                            repeatTimer.stop();
                        }
                    }

                }

                Rectangle {
                    Layout.preferredWidth: 34
                    Layout.fillHeight: true
                    radius: 6
                    color: nsf.isDisabled ? "transparent" : (downMa.pressed ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.15) : Qt.hsva(Theme.surface.hsvHue, Math.min(1, Theme.surface.hsvSaturation), Math.min(1, Theme.surface.hsvValue + 0.06), 1))
                    border.color: nsf.isDisabled ? "transparent" : (downMa.containsMouse ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.35) : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.1))
                    border.width: 1

                    Image {
                        anchors.centerIn: parent
                        source: Theme.iconsPath + "chevron-down.svg"
                        sourceSize: Qt.size(16, 16)
                        rotation: 0
                        layer.enabled: true

                        layer.effect: MultiEffect {
                            colorization: 1
                            colorizationColor: nsf.isDisabled ? Theme.muted : Theme.text
                        }

                    }

                    MouseArea {
                        id: downMa

                        anchors.fill: parent
                        enabled: !nsf.isDisabled
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onPressed: {
                            repeatTimer.isIncrement = false;
                            nsf.adjustValue(-1);
                            delayTimer.start();
                        }
                        onReleased: {
                            delayTimer.stop();
                            repeatTimer.stop();
                        }
                    }

                }

            }

            Text {
                visible: text !== ""
                text: nsf.entry ? (nsf.entry.help || nsf.entry.comment || "") : ""
                color: Theme.muted
                Layout.fillWidth: true
                wrapMode: Text.WordWrap

                font {
                    pixelSize: 11
                    family: Theme.fontFamily
                }

            }

        }

    }

    // ── ENUM: label arriba, fila de pills clicables ────────────────────
    Component {
        id: enumField

        ColumnLayout {
            id: ef

            property var entry
            property string moduleId
            readonly property bool isAutoLocked: ef.moduleId === "wallpaper" && ef.entry && ef.entry.key === "direction" && WallpaperConfig.autoVertical
            readonly property string val: {
                if (!ef.entry)
                    return "";

                if (isAutoLocked)
                    return WallpaperConfig.effectiveAxis;

                var v = ConfigRegistry.getValue(ef.moduleId, ef.entry.key);
                return v === undefined ? (ef.entry.default ?? "") : v;
            }

            width: parent ? parent.width : implicitWidth
            spacing: 6

            Text {
                text: {
                    if (!ef.entry)
                        return "";

                    if (ef.isAutoLocked)
                        return I18n.t("config.wallpaper.direction_auto", "Dirección automática");

                    return root.formatFieldLabel(ef.entry);
                }
                color: Theme.text

                font {
                    pixelSize: 13
                    family: Theme.fontFamily
                }

            }

            Rectangle {
                id: enumContainer

                // Array para guardar las referencias de coordenadas de cada segmento
                property var segmentRefs: []
                readonly property int activeIndex: {
                    var vals = ef.entry ? (ef.entry.values || []) : [];
                    return vals.indexOf(ef.val);
                }
                property bool isLoaded: false
                property bool enableAnimation: false

                Layout.fillWidth: true
                implicitHeight: 32
                radius: 10
                color: Qt.hsva(Theme.surface.hsvHue, Theme.surface.hsvSaturation, Theme.surface.hsvValue + 0.04, 1)
                border.color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.08)
                border.width: 1
                clip: true
                onActiveIndexChanged: {
                    if (isLoaded) {
                        enableAnimation = true;
                        animTimer.restart();
                    }
                }
                Component.onCompleted: {
                    Qt.callLater(function() {
                        enumContainer.isLoaded = true;
                    });
                }

                Timer {
                    id: animTimer

                    interval: 350
                    repeat: false
                    onTriggered: enumContainer.enableAnimation = false
                }

                // Cápsula activa flotante con transiciones OutBack elásticas y efecto squash en bordes
                Rectangle {
                    id: activeIndicator

                    readonly property var activeRef: enumContainer.segmentRefs[enumContainer.activeIndex] ?? null
                    // Coordenadas ideales animadas con Easing.OutBack (que permiten rebote)
                    property real idealX: activeRef ? activeRef.x + enumRow.x : 2
                    property real idealWidth: activeRef ? activeRef.width : 0
                    // Clamping para simular aplastamiento (squash) contra las paredes laterales
                    readonly property real leftBound: 2
                    readonly property real rightBound: Math.max(leftBound, parent ? parent.width - 2 : 2)
                    readonly property real visualLeft: Math.max(leftBound, idealX)
                    readonly property real visualRight: Math.min(rightBound, idealX + idealWidth)

                    z: 1
                    height: parent.height - 4
                    radius: 8
                    anchors.verticalCenter: parent.verticalCenter
                    color: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.14)
                    border.color: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.25)
                    border.width: 1
                    x: visualLeft
                    width: Math.max(0, visualRight - visualLeft)

                    Behavior on idealX {
                        enabled: enumContainer.enableAnimation

                        NumberAnimation {
                            duration: 240
                            easing.type: Easing.OutBack
                        }

                    }

                    Behavior on idealWidth {
                        enabled: enumContainer.enableAnimation

                        NumberAnimation {
                            duration: 180
                            easing.type: Easing.OutBack
                        }

                    }

                }

                RowLayout {
                    id: enumRow

                    anchors.fill: parent
                    anchors.margins: 2
                    spacing: 4

                    Repeater {
                        model: ef.entry ? (ef.entry.values || []) : []

                        delegate: Rectangle {
                            id: segmentBtn

                            required property var modelData
                            required property int index
                            readonly property bool selected: modelData === ef.val
                            readonly property bool disabled: {
                                var dv = ef.entry ? (ef.entry.disabledValues || []) : [];
                                return dv.indexOf(modelData) !== -1;
                            }

                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            color: "transparent"
                            Component.onCompleted: {
                                var refs = enumContainer.segmentRefs.slice();
                                refs[index] = segmentBtn;
                                enumContainer.segmentRefs = refs;
                            }

                            Item {
                                id: segmentTextClip

                                readonly property bool overflows: segmentLbl.implicitWidth > width
                                readonly property real gap: 24
                                readonly property real stride: segmentLbl.implicitWidth + gap
                                property real offset: 0

                                height: parent.height
                                clip: true

                                anchors {
                                    left: parent.left
                                    right: parent.right
                                    verticalCenter: parent.verticalCenter
                                    leftMargin: 6
                                    rightMargin: 6
                                }

                                Text {
                                    id: segmentLbl

                                    x: segmentTextClip.overflows ? segmentTextClip.offset : (parent.width - implicitWidth) / 2
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: {
                                        var lbls = ef.entry ? (ef.entry.labels || []) : [];
                                        return (index < lbls.length) ? lbls[index] : modelData;
                                    }
                                    color: segmentBtn.selected ? Theme.accent : (segmentBtn.disabled ? Qt.hsva(Theme.muted.hsvHue, Theme.muted.hsvSaturation, Theme.muted.hsvValue, 0.45) : Theme.muted)
                                    onTextChanged: segmentTextClip.offset = 0

                                    font {
                                        pixelSize: 11
                                        bold: segmentBtn.selected
                                        family: Theme.fontFamily
                                    }

                                    Behavior on color {
                                        ColorAnimation {
                                            duration: 120
                                        }

                                    }

                                }

                                Text {
                                    x: segmentTextClip.offset + segmentTextClip.stride
                                    anchors.verticalCenter: parent.verticalCenter
                                    visible: segmentTextClip.overflows
                                    text: segmentLbl.text
                                    color: segmentLbl.color
                                    font: segmentLbl.font
                                }

                                SequentialAnimation on offset {
                                    running: segmentTextClip.overflows
                                    loops: GamemodeService.gamemodeActive ? 0 : Animation.Infinite

                                    PauseAnimation {
                                        duration: 1500
                                    }

                                    NumberAnimation {
                                        from: 0
                                        to: -segmentTextClip.stride
                                        duration: segmentTextClip.stride * 16
                                        easing.type: Easing.Linear
                                    }

                                }

                            }

                            MouseArea {
                                anchors.fill: parent
                                cursorShape: ef.isAutoLocked ? Qt.ArrowCursor : (segmentBtn.disabled ? Qt.ForbiddenCursor : Qt.PointingHandCursor)
                                enabled: !ef.isAutoLocked && !segmentBtn.disabled
                                onClicked: {
                                    if (ef.entry)
                                        ConfigRegistry.setValue(ef.moduleId, ef.entry.key, modelData);

                                }
                            }

                        }

                    }

                }

            }

            Text {
                visible: text !== ""
                text: ef.entry ? (ef.entry.help || "") : ""
                color: Theme.muted
                Layout.fillWidth: true
                wrapMode: Text.WordWrap

                font {
                    pixelSize: 11
                    family: Theme.fontFamily
                }

            }

        }

    }

    // ── COMBOBOX: menú desplegable para enums grandes ──────────────────
    Component {
        id: comboboxField

        ColumnLayout {
            id: cbf

            property var entry
            property string moduleId
            property bool menuOpen: false
            readonly property string val: {
                if (!cbf.entry)
                    return "";

                var v = ConfigRegistry.getValue(cbf.moduleId, cbf.entry.key);
                return v === undefined ? (cbf.entry.default ?? "") : v;
            }
            readonly property var values: cbf.entry ? (cbf.entry.values || []) : []
            readonly property var labels: cbf.entry ? (cbf.entry.labels || []) : []

            function getActiveLabel() {
                var idx = values.indexOf(val);
                if (idx !== -1 && idx < labels.length)
                    return labels[idx];

                return val;
            }

            width: parent ? parent.width : implicitWidth
            spacing: 4

            Text {
                text: cbf.entry ? root.formatFieldLabel(cbf.entry) : ""
                color: Theme.muted

                font {
                    pixelSize: 11
                    family: Theme.fontFamily
                    capitalization: Font.AllUppercase
                    letterSpacing: 0.8
                }

            }

            Rectangle {
                id: mainBtn

                Layout.fillWidth: true
                implicitHeight: 38
                radius: 8
                color: hov.hovered ? Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.08) : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.04)
                border.color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.1)
                border.width: 1

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 12
                    anchors.rightMargin: 12

                    Text {
                        Layout.fillWidth: true
                        text: cbf.getActiveLabel()
                        color: Theme.text
                        elide: Text.ElideRight

                        font {
                            family: Theme.fontFamily
                            pixelSize: 13
                        }

                    }

                    Image {
                        width: 14
                        height: 14
                        sourceSize: Qt.size(14, 14)
                        source: Theme.iconsPath + "chevron-down.svg"
                        rotation: cbf.menuOpen ? 180 : 0
                        layer.enabled: true

                        Behavior on rotation {
                            NumberAnimation {
                                duration: 150
                                easing.type: Easing.InOutQuad
                            }

                        }

                        layer.effect: MultiEffect {
                            colorization: 1
                            colorizationColor: Theme.muted
                        }

                    }

                }

                HoverHandler {
                    id: hov
                }

                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: cbf.menuOpen = !cbf.menuOpen
                }

                Behavior on color {
                    ColorAnimation {
                        duration: 100
                    }

                }

            }

            Rectangle {
                Layout.fillWidth: true
                clip: true
                Layout.preferredHeight: cbf.menuOpen ? Math.min(180, listContent.implicitHeight) : 0
                radius: 8
                color: Qt.hsva(Theme.surface.hsvHue, Theme.surface.hsvSaturation, Math.min(1, Theme.surface.hsvValue + 0.05), 1)
                border.color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.1)
                border.width: cbf.menuOpen ? 1 : 0
                z: 10

                Flickable {
                    anchors.fill: parent
                    clip: true
                    contentHeight: listContent.implicitHeight
                    boundsBehavior: Flickable.StopAtBounds

                    ColumnLayout {
                        id: listContent

                        x: 10
                        width: parent.width - 22
                        spacing: 0

                        Repeater {
                            model: cbf.values

                            delegate: Item {
                                Layout.preferredHeight: 34
                                Layout.fillWidth: true

                                // GTK4 Adwaita-style hover: accent pill con margen horizontal y borde
                                Rectangle {
                                    radius: 6
                                    color: itemMA.containsMouse ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.12) : "transparent"
                                    border.color: itemMA.containsMouse ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.4) : "transparent"
                                    border.width: 1

                                    anchors {
                                        fill: parent
                                        leftMargin: 4
                                        rightMargin: 4
                                        topMargin: 2
                                        bottomMargin: 2
                                    }

                                    Behavior on color {
                                        ColorAnimation {
                                            duration: 80
                                        }

                                    }

                                    Behavior on border.color {
                                        ColorAnimation {
                                            duration: 80
                                        }

                                    }

                                }

                                Text {
                                    anchors.fill: parent
                                    anchors.leftMargin: 16
                                    verticalAlignment: Text.AlignVCenter
                                    text: {
                                        var idx = index;
                                        if (idx < cbf.labels.length)
                                            return cbf.labels[idx];

                                        return modelData;
                                    }
                                    color: itemMA.containsMouse ? Theme.accent : Theme.text
                                    elide: Text.ElideRight

                                    font {
                                        family: Theme.fontFamily
                                        pixelSize: 13
                                    }

                                }

                                Rectangle {
                                    anchors.right: parent.right
                                    anchors.rightMargin: 16
                                    anchors.verticalCenter: parent.verticalCenter
                                    width: 8
                                    height: 8
                                    radius: 4
                                    color: Theme.accent
                                    visible: cbf.val === modelData
                                }

                                MouseArea {
                                    id: itemMA

                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        ConfigRegistry.setValue(cbf.moduleId, cbf.entry.key, modelData);
                                        cbf.menuOpen = false;
                                    }
                                }

                            }

                        }

                    }

                    ScrollBar.vertical: ScrollBar {
                        policy: ScrollBar.AlwaysOn
                        visible: size < 1

                        contentItem: Rectangle {
                            implicitWidth: 6
                            radius: 3
                            color: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.6)
                        }

                    }

                }

                Behavior on Layout.preferredHeight {
                    NumberAnimation {
                        duration: 180
                        easing.type: Easing.OutCubic
                    }

                }

            }

            Text {
                visible: text !== ""
                text: cbf.entry ? (cbf.entry.help || cbf.entry.comment || "") : ""
                color: Theme.muted
                Layout.fillWidth: true
                wrapMode: Text.WordWrap

                font {
                    pixelSize: 11
                    family: Theme.fontFamily
                }

            }

        }

    }

    // ── STRING: label + input ───────────────────────────────────────────
    Component {
        id: stringField

        ColumnLayout {
            id: sf

            property var entry
            property string moduleId
            readonly property string val: {
                if (!sf.entry)
                    return "";

                var v = ConfigRegistry.getValue(sf.moduleId, sf.entry.key);
                return v === undefined ? (sf.entry.default ?? "") : v;
            }

            width: parent ? parent.width : implicitWidth
            spacing: 4
            // Sincroniza el TextInput cuando el valor externo cambia
            // (ej. editor externo modificó el .conf).
            onValChanged: {
                if (input.text !== val)
                    input.text = val;

            }

            Text {
                text: sf.entry ? root.formatFieldLabel(sf.entry) : ""
                color: Theme.muted

                font {
                    pixelSize: 11
                    family: Theme.fontFamily
                    capitalization: Font.AllUppercase
                    letterSpacing: 0.8
                }

            }

            Rectangle {
                id: inputWrapper

                Layout.fillWidth: true
                implicitHeight: 36
                radius: 10
                color: Qt.hsva(Theme.surface.hsvHue, Math.min(1, Theme.surface.hsvSaturation), Math.min(1, Theme.surface.hsvValue + 0.04), 1)
                border.color: input.activeFocus ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.65) : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.12)
                border.width: 1

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 10
                    anchors.rightMargin: 8
                    spacing: 8

                    TextInput {
                        id: input

                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        verticalAlignment: TextInput.AlignVCenter
                        color: Theme.text
                        text: sf.val
                        clip: true
                        selectByMouse: true
                        selectionColor: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.35)
                        selectedTextColor: Theme.text
                        onEditingFinished: {
                            if (sf.entry)
                                ConfigRegistry.setValue(sf.moduleId, sf.entry.key, text);

                        }

                        font {
                            pixelSize: 12
                            family: Theme.fontFamily
                        }

                        cursorDelegate: Component {
                            Rectangle {
                                width: 2.5
                                radius: 1.25
                                color: Theme.accent
                            }

                        }

                        MouseArea {
                            anchors.fill: parent
                            acceptedButtons: Qt.RightButton
                            enabled: sf.moduleId === "test" && sf.entry.key === "testString"
                            onClicked: (mouse) => {
                                if (mouse.button === Qt.RightButton) {
                                    cursorposProc.running = false
                                    cursorposProc.running = true
                                }
                            }
                        }

                        Process {
                            id: cursorposProc
                            command: ["hyprctl", "cursorpos"]
                            running: false
                            stdout: StdioCollector {
                                onStreamFinished: {
                                    var output = text.trim()
                                    var parts = output.split(",")
                                    if (parts.length === 2) {
                                        var cx = parseInt(parts[0].trim())
                                        var cy = parseInt(parts[1].trim())
                                        
                                        var screenWidth = 1920
                                        var screenHeight = 1080
                                        if (input.Window.window && input.Window.window.screen) {
                                            screenWidth = input.Window.window.screen.geometry.width
                                            screenHeight = input.Window.window.screen.geometry.height
                                        }
                                        
                                        var px = cx
                                        var py = cy
                                        var menuWidth = 230
                                        var menuHeight = 268
                                        
                                        if (px + menuWidth > screenWidth) {
                                            px = cx - menuWidth
                                        }
                                        if (py + menuHeight > screenHeight) {
                                            py = cy - menuHeight
                                        }
                                        
                                        px = Math.max(6, Math.min(screenWidth - menuWidth - 6, px))
                                        py = Math.max(6, Math.min(screenHeight - menuHeight - 6, py))
                                        
                                        menuWindow.menuX = px
                                        menuWindow.menuY = py
                                        menuWindow.open()
                                    }
                                }
                            }
                        }

                        PanelWindow {
                            id: menuWindow
                            visible: false
                            screen: input.Window.window ? input.Window.window.screen : null
                            color: "transparent"
                            
                            property real menuX: 0
                            property real menuY: 0
                            
                            function open() {
                                visible = true
                            }
                            
                            function close() {
                                visible = false
                            }

                            Connections {
                                target: input.Window.window ? input.Window.window : null
                                enabled: input.Window.window !== null
                                ignoreUnknownSignals: true
                                
                                function onActiveChanged() {
                                    if (input.Window.window && !input.Window.window.active) {
                                        menuWindow.close()
                                    }
                                }
                                function onXChanged() {
                                    menuWindow.close()
                                }
                                function onYChanged() {
                                    menuWindow.close()
                                }
                            }

                            WlrLayershell.layer: WlrLayer.Overlay
                            WlrLayershell.keyboardFocus: WlrKeyboardFocus.OnDemand

                            WlrLayershell.namespace: {
                                var isTransparent = false
                                if (input.Window.window && typeof input.Window.window.exclusionMode !== 'undefined') {
                                    isTransparent = AppService.effectiveBgOpacity < 0.49
                                }
                                return isTransparent ? "qsf-contextmenu" : "qs-contextmenu"
                            }

                            anchors.top: true
                            anchors.bottom: true
                            anchors.left: true
                            anchors.right: true

                            MouseArea {
                                anchors.fill: parent
                                acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
                                onClicked: menuWindow.close()
                            }

                            Rectangle {
                                x: menuWindow.menuX
                                y: menuWindow.menuY
                                width: 230
                                height: 268
                                radius: 12
                                color: {
                                    var opacityVal = 0.90
                                    if (input.Window.window && typeof input.Window.window.exclusionMode !== 'undefined') {
                                        opacityVal = AppService.effectiveBgOpacity
                                    }
                                    if (GamemodeService.gamemodeActive) {
                                        opacityVal = 1.0
                                    }
                                    var hue = Theme.surface ? Theme.surface.hsvHue : 0
                                    var sat = Theme.surface ? Theme.surface.hsvSaturation : 0
                                    var val = Theme.surface ? Math.min(1, Theme.surface.hsvValue + 0.05) : 0.2
                                    return Qt.hsva(hue, sat, val, opacityVal)
                                }
                                border.color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.1)
                                border.width: 1

                                layer.enabled: true
                                layer.effect: MultiEffect {
                                    shadowEnabled: {
                                        var shadow = true
                                        if (input.Window.window && typeof input.Window.window.exclusionMode !== 'undefined') {
                                            shadow = AppService.effectiveBgOpacity > 0.49
                                        }
                                        return shadow
                                    }
                                    shadowColor: "#C0000000"
                                    shadowBlur: 0.75
                                    shadowVerticalOffset: 10
                                    shadowHorizontalOffset: 0
                                }

                                ColumnLayout {
                                    anchors.fill: parent
                                    anchors.margins: 6
                                    spacing: 0

                                    // Deshacer
                                    Item {
                                        id: undoItem
                                        visible: !input.readOnly
                                        enabled: input.canUndo
                                        opacity: enabled ? 1.0 : 0.4
                                        Layout.fillWidth: true
                                        Layout.preferredHeight: 34

                                        Rectangle {
                                            radius: 6
                                            color: undoMA.containsMouse && undoItem.enabled ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.12) : "transparent"
                                            border.color: undoMA.containsMouse && undoItem.enabled ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.4) : "transparent"
                                            border.width: 1

                                            anchors {
                                                fill: parent
                                                leftMargin: 4
                                                rightMargin: 4
                                                topMargin: 2
                                                bottomMargin: 2
                                            }

                                            Behavior on color { ColorAnimation { duration: 80 } }
                                            Behavior on border.color { ColorAnimation { duration: 80 } }
                                        }

                                        RowLayout {
                                            anchors.fill: parent
                                            anchors.leftMargin: 16
                                            anchors.rightMargin: 16
                                            spacing: 12

                                            Image {
                                                source: Theme.iconsPath + "undo.svg"
                                                sourceSize: Qt.size(16, 16)
                                                Layout.preferredWidth: 16
                                                Layout.preferredHeight: 16
                                                fillMode: Image.PreserveAspectFit
                                                layer.enabled: true
                                                layer.effect: MultiEffect {
                                                    colorization: 1.0
                                                    colorizationColor: undoMA.containsMouse && undoItem.enabled ? Theme.accent : Theme.text
                                                }
                                            }

                                            Item {
                                                id: undoTextClip
                                                Layout.fillWidth: true
                                                Layout.fillHeight: true
                                                clip: true

                                                readonly property bool overflows: undoTextA.implicitWidth > undoTextClip.width
                                                readonly property real gap: 24
                                                readonly property real stride: undoTextA.implicitWidth + gap
                                                property real offset: 0

                                                SequentialAnimation on offset {
                                                    running: undoTextClip.overflows && undoMA.containsMouse
                                                    loops: GamemodeService.gamemodeActive ? 0 : Animation.Infinite
                                                    PauseAnimation { duration: 1000 }
                                                    NumberAnimation {
                                                        from: 0; to: -undoTextClip.stride
                                                        duration: undoTextClip.stride * 18
                                                        easing.type: Easing.Linear
                                                    }
                                                }

                                                Connections {
                                                    target: undoMA
                                                    function onContainsMouseChanged() {
                                                        if (!undoMA.containsMouse)
                                                            undoTextClip.offset = 0
                                                    }
                                                }

                                                Text {
                                                    id: undoTextA
                                                    x: undoTextClip.offset
                                                    anchors.verticalCenter: parent.verticalCenter
                                                    text: I18n.t("common.actions.undo", "Deshacer")
                                                    color: undoMA.containsMouse && undoItem.enabled ? Theme.accent : Theme.text
                                                    font { family: Theme.fontFamily; pixelSize: 13 }
                                                }

                                                Text {
                                                    x: undoTextClip.offset + undoTextClip.stride
                                                    anchors.verticalCenter: parent.verticalCenter
                                                    visible: undoTextClip.overflows
                                                    text: undoTextA.text
                                                    color: undoTextA.color
                                                    font: undoTextA.font
                                                }
                                            }

                                            Text {
                                                text: "Ctrl+Z"
                                                color: undoMA.containsMouse && undoItem.enabled ? Theme.accent : Theme.muted
                                                font { family: Theme.fontFamily; pixelSize: 11 }
                                            }
                                        }

                                        MouseArea {
                                            id: undoMA
                                            anchors.fill: parent
                                            hoverEnabled: parent.enabled
                                            cursorShape: parent.enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                                            onClicked: {
                                                input.undo()
                                                menuWindow.close()
                                            }
                                        }
                                    }

                                    // Rehacer
                                    Item {
                                        id: redoItem
                                        visible: !input.readOnly
                                        enabled: input.canRedo
                                        opacity: enabled ? 1.0 : 0.4
                                        Layout.fillWidth: true
                                        Layout.preferredHeight: 34

                                        Rectangle {
                                            radius: 6
                                            color: redoMA.containsMouse && redoItem.enabled ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.12) : "transparent"
                                            border.color: redoMA.containsMouse && redoItem.enabled ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.4) : "transparent"
                                            border.width: 1

                                            anchors {
                                                fill: parent
                                                leftMargin: 4
                                                rightMargin: 4
                                                topMargin: 2
                                                bottomMargin: 2
                                            }

                                            Behavior on color { ColorAnimation { duration: 80 } }
                                            Behavior on border.color { ColorAnimation { duration: 80 } }
                                        }

                                        RowLayout {
                                            anchors.fill: parent
                                            anchors.leftMargin: 16
                                            anchors.rightMargin: 16
                                            spacing: 12

                                            Image {
                                                source: Theme.iconsPath + "redo.svg"
                                                sourceSize: Qt.size(16, 16)
                                                Layout.preferredWidth: 16
                                                Layout.preferredHeight: 16
                                                fillMode: Image.PreserveAspectFit
                                                layer.enabled: true
                                                layer.effect: MultiEffect {
                                                    colorization: 1.0
                                                    colorizationColor: redoMA.containsMouse && redoItem.enabled ? Theme.accent : Theme.text
                                                }
                                            }

                                            Item {
                                                id: redoTextClip
                                                Layout.fillWidth: true
                                                Layout.fillHeight: true
                                                clip: true

                                                readonly property bool overflows: redoTextA.implicitWidth > redoTextClip.width
                                                readonly property real gap: 24
                                                readonly property real stride: redoTextA.implicitWidth + gap
                                                property real offset: 0

                                                SequentialAnimation on offset {
                                                    running: redoTextClip.overflows && redoMA.containsMouse
                                                    loops: GamemodeService.gamemodeActive ? 0 : Animation.Infinite
                                                    PauseAnimation { duration: 1000 }
                                                    NumberAnimation {
                                                        from: 0; to: -redoTextClip.stride
                                                        duration: redoTextClip.stride * 18
                                                        easing.type: Easing.Linear
                                                    }
                                                }

                                                Connections {
                                                    target: redoMA
                                                    function onContainsMouseChanged() {
                                                        if (!redoMA.containsMouse)
                                                            redoTextClip.offset = 0
                                                    }
                                                }

                                                Text {
                                                    id: redoTextA
                                                    x: redoTextClip.offset
                                                    anchors.verticalCenter: parent.verticalCenter
                                                    text: I18n.t("common.actions.redo", "Rehacer")
                                                    color: redoMA.containsMouse && redoItem.enabled ? Theme.accent : Theme.text
                                                    font { family: Theme.fontFamily; pixelSize: 13 }
                                                }

                                                Text {
                                                    x: redoTextClip.offset + redoTextClip.stride
                                                    anchors.verticalCenter: parent.verticalCenter
                                                    visible: redoTextClip.overflows
                                                    text: redoTextA.text
                                                    color: redoTextA.color
                                                    font: redoTextA.font
                                                }
                                            }

                                            Text {
                                                text: "Ctrl+Shift+Z"
                                                color: redoMA.containsMouse && redoItem.enabled ? Theme.accent : Theme.muted
                                                font { family: Theme.fontFamily; pixelSize: 11 }
                                            }
                                        }

                                        MouseArea {
                                            id: redoMA
                                            anchors.fill: parent
                                            hoverEnabled: parent.enabled
                                            cursorShape: parent.enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                                            onClicked: {
                                                input.redo()
                                                menuWindow.close()
                                            }
                                        }
                                    }

                                    // Separador 1
                                    Rectangle {
                                        Layout.fillWidth: true
                                        height: 1
                                        color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.08)
                                        visible: undoItem.visible || redoItem.visible
                                        Layout.topMargin: 4
                                        Layout.bottomMargin: 4
                                        Layout.leftMargin: 12
                                        Layout.rightMargin: 12
                                    }

                                    // Cortar
                                    Item {
                                        id: cutItem
                                        visible: !input.readOnly
                                        enabled: input.selectedText !== ""
                                        opacity: enabled ? 1.0 : 0.4
                                        Layout.fillWidth: true
                                        Layout.preferredHeight: 34

                                        Rectangle {
                                            radius: 6
                                            color: cutMA.containsMouse && cutItem.enabled ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.12) : "transparent"
                                            border.color: cutMA.containsMouse && cutItem.enabled ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.4) : "transparent"
                                            border.width: 1

                                            anchors {
                                                fill: parent
                                                leftMargin: 4
                                                rightMargin: 4
                                                topMargin: 2
                                                bottomMargin: 2
                                            }

                                            Behavior on color { ColorAnimation { duration: 80 } }
                                            Behavior on border.color { ColorAnimation { duration: 80 } }
                                        }

                                        RowLayout {
                                            anchors.fill: parent
                                            anchors.leftMargin: 16
                                            anchors.rightMargin: 16
                                            spacing: 12

                                            Image {
                                                source: Theme.iconsPath + "content-cut.svg"
                                                sourceSize: Qt.size(16, 16)
                                                Layout.preferredWidth: 16
                                                Layout.preferredHeight: 16
                                                fillMode: Image.PreserveAspectFit
                                                layer.enabled: true
                                                layer.effect: MultiEffect {
                                                    colorization: 1.0
                                                    colorizationColor: cutMA.containsMouse && cutItem.enabled ? Theme.accent : Theme.text
                                                }
                                            }

                                            Item {
                                                id: cutTextClip
                                                Layout.fillWidth: true
                                                Layout.fillHeight: true
                                                clip: true

                                                readonly property bool overflows: cutTextA.implicitWidth > cutTextClip.width
                                                readonly property real gap: 24
                                                readonly property real stride: cutTextA.implicitWidth + gap
                                                property real offset: 0

                                                SequentialAnimation on offset {
                                                    running: cutTextClip.overflows && cutMA.containsMouse
                                                    loops: GamemodeService.gamemodeActive ? 0 : Animation.Infinite
                                                    PauseAnimation { duration: 1000 }
                                                    NumberAnimation {
                                                        from: 0; to: -cutTextClip.stride
                                                        duration: cutTextClip.stride * 18
                                                        easing.type: Easing.Linear
                                                    }
                                                }

                                                Connections {
                                                    target: cutMA
                                                    function onContainsMouseChanged() {
                                                        if (!cutMA.containsMouse)
                                                            cutTextClip.offset = 0
                                                    }
                                                }

                                                Text {
                                                    id: cutTextA
                                                    x: cutTextClip.offset
                                                    anchors.verticalCenter: parent.verticalCenter
                                                    text: I18n.t("common.actions.cut", "Cortar")
                                                    color: cutMA.containsMouse && cutItem.enabled ? Theme.accent : Theme.text
                                                    font { family: Theme.fontFamily; pixelSize: 13 }
                                                }

                                                Text {
                                                    x: cutTextClip.offset + cutTextClip.stride
                                                    anchors.verticalCenter: parent.verticalCenter
                                                    visible: cutTextClip.overflows
                                                    text: cutTextA.text
                                                    color: cutTextA.color
                                                    font: cutTextA.font
                                                }
                                            }

                                            Text {
                                                text: "Ctrl+X"
                                                color: cutMA.containsMouse && cutItem.enabled ? Theme.accent : Theme.muted
                                                font { family: Theme.fontFamily; pixelSize: 11 }
                                            }
                                        }

                                        MouseArea {
                                            id: cutMA
                                            anchors.fill: parent
                                            hoverEnabled: parent.enabled
                                            cursorShape: parent.enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                                            onClicked: {
                                                input.cut()
                                                menuWindow.close()
                                            }
                                        }
                                    }

                                    // Copiar
                                    Item {
                                        id: copyItem
                                        enabled: input.selectedText !== ""
                                        opacity: enabled ? 1.0 : 0.4
                                        Layout.fillWidth: true
                                        Layout.preferredHeight: 34

                                        Rectangle {
                                            radius: 6
                                            color: copyMA.containsMouse && copyItem.enabled ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.12) : "transparent"
                                            border.color: copyMA.containsMouse && copyItem.enabled ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.4) : "transparent"
                                            border.width: 1

                                            anchors {
                                                fill: parent
                                                leftMargin: 4
                                                rightMargin: 4
                                                topMargin: 2
                                                bottomMargin: 2
                                            }

                                            Behavior on color { ColorAnimation { duration: 80 } }
                                            Behavior on border.color { ColorAnimation { duration: 80 } }
                                        }

                                        RowLayout {
                                            anchors.fill: parent
                                            anchors.leftMargin: 16
                                            anchors.rightMargin: 16
                                            spacing: 12

                                            Image {
                                                source: Theme.iconsPath + "content-copy.svg"
                                                sourceSize: Qt.size(16, 16)
                                                Layout.preferredWidth: 16
                                                Layout.preferredHeight: 16
                                                fillMode: Image.PreserveAspectFit
                                                layer.enabled: true
                                                layer.effect: MultiEffect {
                                                    colorization: 1.0
                                                    colorizationColor: copyMA.containsMouse && copyItem.enabled ? Theme.accent : Theme.text
                                                }
                                            }

                                            Item {
                                                id: copyTextClip
                                                Layout.fillWidth: true
                                                Layout.fillHeight: true
                                                clip: true

                                                readonly property bool overflows: copyTextA.implicitWidth > copyTextClip.width
                                                readonly property real gap: 24
                                                readonly property real stride: copyTextA.implicitWidth + gap
                                                property real offset: 0

                                                SequentialAnimation on offset {
                                                    running: copyTextClip.overflows && copyMA.containsMouse
                                                    loops: GamemodeService.gamemodeActive ? 0 : Animation.Infinite
                                                    PauseAnimation { duration: 1000 }
                                                    NumberAnimation {
                                                        from: 0; to: -copyTextClip.stride
                                                        duration: copyTextClip.stride * 18
                                                        easing.type: Easing.Linear
                                                    }
                                                }

                                                Connections {
                                                    target: copyMA
                                                    function onContainsMouseChanged() {
                                                        if (!copyMA.containsMouse)
                                                            copyTextClip.offset = 0
                                                    }
                                                }

                                                Text {
                                                    id: copyTextA
                                                    x: copyTextClip.offset
                                                    anchors.verticalCenter: parent.verticalCenter
                                                    text: I18n.t("common.actions.copy", "Copiar")
                                                    color: copyMA.containsMouse && copyItem.enabled ? Theme.accent : Theme.text
                                                    font { family: Theme.fontFamily; pixelSize: 13 }
                                                }

                                                Text {
                                                    x: copyTextClip.offset + copyTextClip.stride
                                                    anchors.verticalCenter: parent.verticalCenter
                                                    visible: copyTextClip.overflows
                                                    text: copyTextA.text
                                                    color: copyTextA.color
                                                    font: copyTextA.font
                                                }
                                            }

                                            Text {
                                                text: "Ctrl+C"
                                                color: copyMA.containsMouse && copyItem.enabled ? Theme.accent : Theme.muted
                                                font { family: Theme.fontFamily; pixelSize: 11 }
                                            }
                                        }

                                        MouseArea {
                                            id: copyMA
                                            anchors.fill: parent
                                            hoverEnabled: parent.enabled
                                            cursorShape: parent.enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                                            onClicked: {
                                                input.copy()
                                                menuWindow.close()
                                            }
                                        }
                                    }

                                    // Pegar
                                    Item {
                                        id: pasteItem
                                        visible: !input.readOnly
                                        enabled: input.canPaste
                                        opacity: enabled ? 1.0 : 0.4
                                        Layout.fillWidth: true
                                        Layout.preferredHeight: 34

                                        Rectangle {
                                            radius: 6
                                            color: pasteMA.containsMouse && pasteItem.enabled ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.12) : "transparent"
                                            border.color: pasteMA.containsMouse && pasteItem.enabled ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.4) : "transparent"
                                            border.width: 1

                                            anchors {
                                                fill: parent
                                                leftMargin: 4
                                                rightMargin: 4
                                                topMargin: 2
                                                bottomMargin: 2
                                            }

                                            Behavior on color { ColorAnimation { duration: 80 } }
                                            Behavior on border.color { ColorAnimation { duration: 80 } }
                                        }

                                        RowLayout {
                                            anchors.fill: parent
                                            anchors.leftMargin: 16
                                            anchors.rightMargin: 16
                                            spacing: 12

                                            Image {
                                                source: Theme.iconsPath + "content-paste.svg"
                                                sourceSize: Qt.size(16, 16)
                                                Layout.preferredWidth: 16
                                                Layout.preferredHeight: 16
                                                fillMode: Image.PreserveAspectFit
                                                layer.enabled: true
                                                layer.effect: MultiEffect {
                                                    colorization: 1.0
                                                    colorizationColor: pasteMA.containsMouse && pasteItem.enabled ? Theme.accent : Theme.text
                                                }
                                            }

                                            Item {
                                                id: pasteTextClip
                                                Layout.fillWidth: true
                                                Layout.fillHeight: true
                                                clip: true

                                                readonly property bool overflows: pasteTextA.implicitWidth > pasteTextClip.width
                                                readonly property real gap: 24
                                                readonly property real stride: pasteTextA.implicitWidth + gap
                                                property real offset: 0

                                                SequentialAnimation on offset {
                                                    running: pasteTextClip.overflows && pasteMA.containsMouse
                                                    loops: GamemodeService.gamemodeActive ? 0 : Animation.Infinite
                                                    PauseAnimation { duration: 1000 }
                                                    NumberAnimation {
                                                        from: 0; to: -pasteTextClip.stride
                                                        duration: pasteTextClip.stride * 18
                                                        easing.type: Easing.Linear
                                                    }
                                                }

                                                Connections {
                                                    target: pasteMA
                                                    function onContainsMouseChanged() {
                                                        if (!pasteMA.containsMouse)
                                                            pasteTextClip.offset = 0
                                                    }
                                                }

                                                Text {
                                                    id: pasteTextA
                                                    x: pasteTextClip.offset
                                                    anchors.verticalCenter: parent.verticalCenter
                                                    text: I18n.t("common.actions.paste", "Pegar")
                                                    color: pasteMA.containsMouse && pasteItem.enabled ? Theme.accent : Theme.text
                                                    font { family: Theme.fontFamily; pixelSize: 13 }
                                                }

                                                Text {
                                                    x: pasteTextClip.offset + pasteTextClip.stride
                                                    anchors.verticalCenter: parent.verticalCenter
                                                    visible: pasteTextClip.overflows
                                                    text: pasteTextA.text
                                                    color: pasteTextA.color
                                                    font: pasteTextA.font
                                                }
                                            }

                                            Text {
                                                text: "Ctrl+V"
                                                color: pasteMA.containsMouse && pasteItem.enabled ? Theme.accent : Theme.muted
                                                font { family: Theme.fontFamily; pixelSize: 11 }
                                            }
                                        }

                                        MouseArea {
                                            id: pasteMA
                                            anchors.fill: parent
                                            hoverEnabled: parent.enabled
                                            cursorShape: parent.enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                                            onClicked: {
                                                input.paste()
                                                menuWindow.close()
                                            }
                                        }
                                    }

                                    // Borrar (Delete)
                                    Item {
                                        id: deleteItem
                                        visible: !input.readOnly
                                        enabled: input.selectedText !== ""
                                        opacity: enabled ? 1.0 : 0.4
                                        Layout.fillWidth: true
                                        Layout.preferredHeight: 34

                                        Rectangle {
                                            radius: 6
                                            color: deleteMA.containsMouse && deleteItem.enabled ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.12) : "transparent"
                                            border.color: deleteMA.containsMouse && deleteItem.enabled ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.4) : "transparent"
                                            border.width: 1

                                            anchors {
                                                fill: parent
                                                leftMargin: 4
                                                rightMargin: 4
                                                topMargin: 2
                                                bottomMargin: 2
                                            }

                                            Behavior on color { ColorAnimation { duration: 80 } }
                                            Behavior on border.color { ColorAnimation { duration: 80 } }
                                        }

                                        RowLayout {
                                            anchors.fill: parent
                                            anchors.leftMargin: 16
                                            anchors.rightMargin: 16
                                            spacing: 12

                                            Image {
                                                source: Theme.iconsPath + "delete-red.svg"
                                                sourceSize: Qt.size(16, 16)
                                                Layout.preferredWidth: 16
                                                Layout.preferredHeight: 16
                                                fillMode: Image.PreserveAspectFit
                                                layer.enabled: true
                                                layer.effect: MultiEffect {
                                                    colorization: 1.0
                                                    colorizationColor: deleteMA.containsMouse && deleteItem.enabled ? Theme.accent : "#ff6b6b"
                                                }
                                            }

                                            Item {
                                                id: deleteTextClip
                                                Layout.fillWidth: true
                                                Layout.fillHeight: true
                                                clip: true

                                                readonly property bool overflows: deleteTextA.implicitWidth > deleteTextClip.width
                                                readonly property real gap: 24
                                                readonly property real stride: deleteTextA.implicitWidth + gap
                                                property real offset: 0

                                                SequentialAnimation on offset {
                                                    running: deleteTextClip.overflows && deleteMA.containsMouse
                                                    loops: GamemodeService.gamemodeActive ? 0 : Animation.Infinite
                                                    PauseAnimation { duration: 1000 }
                                                    NumberAnimation {
                                                        from: 0; to: -deleteTextClip.stride
                                                        duration: deleteTextClip.stride * 18
                                                        easing.type: Easing.Linear
                                                    }
                                                }

                                                Connections {
                                                    target: deleteMA
                                                    function onContainsMouseChanged() {
                                                        if (!deleteMA.containsMouse)
                                                            deleteTextClip.offset = 0
                                                    }
                                                }

                                                Text {
                                                    id: deleteTextA
                                                    x: deleteTextClip.offset
                                                    anchors.verticalCenter: parent.verticalCenter
                                                    text: I18n.t("common.actions.delete", "Borrar")
                                                    color: deleteMA.containsMouse && deleteItem.enabled ? Theme.accent : Theme.text
                                                    font { family: Theme.fontFamily; pixelSize: 13 }
                                                }

                                                Text {
                                                    x: deleteTextClip.offset + deleteTextClip.stride
                                                    anchors.verticalCenter: parent.verticalCenter
                                                    visible: deleteTextClip.overflows
                                                    text: deleteTextA.text
                                                    color: deleteTextA.color
                                                    font: deleteTextA.font
                                                }
                                            }

                                            Text {
                                                text: "Supr"
                                                color: deleteMA.containsMouse && deleteItem.enabled ? Theme.accent : Theme.muted
                                                font { family: Theme.fontFamily; pixelSize: 11 }
                                            }
                                        }

                                        MouseArea {
                                            id: deleteMA
                                            anchors.fill: parent
                                            hoverEnabled: parent.enabled
                                            cursorShape: parent.enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                                            onClicked: {
                                                input.remove(input.selectionStart, input.selectionEnd)
                                                menuWindow.close()
                                            }
                                        }
                                    }

                                    // Separador 2
                                    Rectangle {
                                        Layout.fillWidth: true
                                        height: 1
                                        color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.08)
                                        visible: selectAllItem.visible
                                        Layout.topMargin: 4
                                        Layout.bottomMargin: 4
                                        Layout.leftMargin: 12
                                        Layout.rightMargin: 12
                                    }

                                    // Seleccionar todo
                                    Item {
                                        id: selectAllItem
                                        enabled: input.text !== ""
                                        opacity: enabled ? 1.0 : 0.4
                                        Layout.fillWidth: true
                                        Layout.preferredHeight: 34

                                        Rectangle {
                                            radius: 6
                                            color: selectAllMA.containsMouse && selectAllItem.enabled ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.12) : "transparent"
                                            border.color: selectAllMA.containsMouse && selectAllItem.enabled ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.4) : "transparent"
                                            border.width: 1

                                            anchors {
                                                fill: parent
                                                leftMargin: 4
                                                rightMargin: 4
                                                topMargin: 2
                                                bottomMargin: 2
                                            }

                                            Behavior on color { ColorAnimation { duration: 80 } }
                                            Behavior on border.color { ColorAnimation { duration: 80 } }
                                        }

                                        RowLayout {
                                            anchors.fill: parent
                                            anchors.leftMargin: 16
                                            anchors.rightMargin: 16
                                            spacing: 12

                                            Image {
                                                source: Theme.iconsPath + "select-all.svg"
                                                sourceSize: Qt.size(16, 16)
                                                Layout.preferredWidth: 16
                                                Layout.preferredHeight: 16
                                                fillMode: Image.PreserveAspectFit
                                                layer.enabled: true
                                                layer.effect: MultiEffect {
                                                    colorization: 1.0
                                                    colorizationColor: selectAllMA.containsMouse && selectAllItem.enabled ? Theme.accent : Theme.text
                                                }
                                            }

                                            Item {
                                                id: selectAllTextClip
                                                Layout.fillWidth: true
                                                Layout.fillHeight: true
                                                clip: true

                                                readonly property bool overflows: selectAllTextA.implicitWidth > selectAllTextClip.width
                                                readonly property real gap: 24
                                                readonly property real stride: selectAllTextA.implicitWidth + gap
                                                property real offset: 0

                                                SequentialAnimation on offset {
                                                    running: selectAllTextClip.overflows && selectAllMA.containsMouse
                                                    loops: GamemodeService.gamemodeActive ? 0 : Animation.Infinite
                                                    PauseAnimation { duration: 1000 }
                                                    NumberAnimation {
                                                        from: 0; to: -selectAllTextClip.stride
                                                        duration: selectAllTextClip.stride * 18
                                                        easing.type: Easing.Linear
                                                    }
                                                }

                                                Connections {
                                                    target: selectAllMA
                                                    function onContainsMouseChanged() {
                                                        if (!selectAllMA.containsMouse)
                                                            selectAllTextClip.offset = 0
                                                    }
                                                }

                                                Text {
                                                    id: selectAllTextA
                                                    x: selectAllTextClip.offset
                                                    anchors.verticalCenter: parent.verticalCenter
                                                    text: I18n.t("common.actions.select_all", "Seleccionar todo")
                                                    color: selectAllMA.containsMouse && selectAllItem.enabled ? Theme.accent : Theme.text
                                                    font { family: Theme.fontFamily; pixelSize: 13 }
                                                }

                                                Text {
                                                    x: selectAllTextClip.offset + selectAllTextClip.stride
                                                    anchors.verticalCenter: parent.verticalCenter
                                                    visible: selectAllTextClip.overflows
                                                    text: selectAllTextA.text
                                                    color: selectAllTextA.color
                                                    font: selectAllTextA.font
                                                }
                                            }

                                            Text {
                                                text: "Ctrl+A"
                                                color: selectAllMA.containsMouse && selectAllItem.enabled ? Theme.accent : Theme.muted
                                                font { family: Theme.fontFamily; pixelSize: 11 }
                                            }
                                        }

                                        MouseArea {
                                            id: selectAllMA
                                            anchors.fill: parent
                                            hoverEnabled: parent.enabled
                                            cursorShape: parent.enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                                            onClicked: {
                                                input.selectAll()
                                                menuWindow.close()
                                            }
                                        }
                                    }
                                }
                            }
                        }

                    }

                    // Botón borrar (✕)
                    Rectangle {
                        visible: input.text !== ""
                        width: 18
                        height: 18
                        radius: 9
                        color: xHov.containsMouse ? Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.15) : "transparent"

                        HoverHandler {
                            id: xHov
                        }

                        Text {
                            font.family: Theme.fontFamily
                            anchors.centerIn: parent
                            text: "✕"
                            color: Theme.muted
                            font.pixelSize: 10
                        }

                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                input.text = "";
                                if (sf.entry)
                                    ConfigRegistry.setValue(sf.moduleId, sf.entry.key, "");

                            }
                        }

                        Behavior on color {
                            ColorAnimation {
                                duration: 100
                            }

                        }

                    }

                }

                Behavior on border.color {
                    ColorAnimation {
                        duration: 150
                    }

                }

            }

            Text {
                visible: text !== ""
                text: sf.entry ? (sf.entry.help || "") : ""
                color: Theme.muted
                Layout.fillWidth: true
                wrapMode: Text.WordWrap

                font {
                    pixelSize: 11
                    family: Theme.fontFamily
                }

            }

        }

    }

    // ── LIST: constructor visual interactivo de elementos ──────────────────
    Component {
        id: listField

        ColumnLayout {
            id: lf

            property var entry
            property string moduleId
            property int draggingIndex: -1
            property real draggedYOffset: 0
            readonly property int rowHeight: 34
            readonly property int rowSpacing: 4
            readonly property int rowTotalHeight: rowHeight + rowSpacing
            readonly property var val: {
                if (!lf.entry)
                    return [];

                var v = ConfigRegistry.getValue(lf.moduleId, lf.entry.key);
                return v === undefined ? (lf.entry.default ?? []) : v;
            }

            // Función auxiliar para añadir un elemento
            function addItem() {
                var txt = input.text.trim();
                if (txt === "")
                    return ;

                var currentVal = Array.from(lf.val);
                currentVal.push(txt);
                ConfigRegistry.setValue(lf.moduleId, lf.entry.key, currentVal);
                input.text = "";
            }

            width: parent ? parent.width : implicitWidth
            spacing: 6

            // Etiqueta del título
            Text {
                text: lf.entry ? root.formatFieldLabel(lf.entry) : ""
                color: Theme.muted

                font {
                    pixelSize: 11
                    family: Theme.fontFamily
                    capitalization: Font.AllUppercase
                    letterSpacing: 0.8
                }

            }

            // Entrada y botón de añadir
            RowLayout {
                Layout.fillWidth: true
                height: 38
                spacing: 6

                Rectangle {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    radius: 8
                    color: Qt.hsva(Theme.surface.hsvHue, Math.min(1, Theme.surface.hsvSaturation), Math.min(1, Theme.surface.hsvValue + 0.06), 1)
                    border.color: input.activeFocus ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.55) : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.1)
                    border.width: 1

                    TextInput {
                        id: input

                        verticalAlignment: TextInput.AlignVCenter
                        color: Theme.text
                        clip: true
                        selectionColor: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.38)
                        selectedTextColor: Theme.text
                        onAccepted: lf.addItem()

                        anchors {
                            fill: parent
                            leftMargin: 10
                            rightMargin: 10
                        }

                        font {
                            pixelSize: 12
                            family: Theme.fontFamily
                        }

                        cursorDelegate: Component {
                            Rectangle {
                                width: 3
                                radius: 1.5
                                color: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.65)
                            }

                        }

                    }

                    Text {
                        text: I18n.t("config.schema.enter_list_item", "Escribe un elemento y presiona +...")
                        color: Theme.muted
                        verticalAlignment: Text.AlignVCenter
                        visible: input.text === "" && !input.activeFocus

                        font {
                            pixelSize: 12
                            family: Theme.fontFamily
                            italic: true
                        }

                        anchors {
                            fill: parent
                            leftMargin: 10
                            rightMargin: 10
                        }

                    }

                    Behavior on border.color {
                        ColorAnimation {
                            duration: 120
                        }

                    }

                }

                // Botón + (Añadir)
                Rectangle {
                    Layout.preferredWidth: 34
                    Layout.fillHeight: true
                    radius: 8
                    color: addMa.pressed ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.15) : (addHov.hovered ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.08) : Qt.hsva(Theme.surface.hsvHue, Math.min(1, Theme.surface.hsvSaturation), Math.min(1, Theme.surface.hsvValue + 0.03), 1))
                    border.color: addHov.hovered ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.35) : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.1)
                    border.width: 1

                    HoverHandler {
                        id: addHov
                    }

                    Image {
                        anchors.centerIn: parent
                        source: Theme.iconsPath + "add.svg"
                        sourceSize: Qt.size(16, 16)
                        layer.enabled: true

                        layer.effect: MultiEffect {
                            colorization: 1
                            colorizationColor: addHov.hovered ? Theme.accent : Theme.muted
                        }

                    }

                    MouseArea {
                        id: addMa

                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: lf.addItem()
                    }

                    Behavior on color {
                        ColorAnimation {
                            duration: 100
                        }

                    }

                    Behavior on border.color {
                        ColorAnimation {
                            duration: 100
                        }

                    }

                }

            }

            // Lista de elementos agregados
            ColumnLayout {
                id: listContainer

                Layout.fillWidth: true
                spacing: lf.rowSpacing

                Repeater {
                    model: lf.val

                    RowLayout {
                        Layout.fillWidth: true
                        height: lf.rowHeight
                        spacing: 6
                        z: lf.draggingIndex === index ? 100 : 1
                        opacity: lf.draggingIndex === index ? 0.85 : 1
                        Component.onDestruction: {
                            if (lf.draggingIndex === index) {
                                lf.draggingIndex = -1;
                                root.isDragging = false;
                            }
                        }

                        // Contenedor de la celda del elemento
                        Rectangle {
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            radius: 8
                            color: Qt.hsva(Theme.surface.hsvHue, Math.min(1, Theme.surface.hsvSaturation), Math.min(1, Theme.surface.hsvValue + 0.03), 1)
                            border.color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.08)
                            border.width: 1

                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: 10
                                anchors.rightMargin: 10
                                spacing: 8

                                // Indicador de arrastre (drag-indicator) a la izquierda
                                Image {
                                    source: Theme.iconsPath + "drag-indicator.svg"
                                    sourceSize: Qt.size(16, 16)
                                    Layout.alignment: Qt.AlignVCenter
                                    layer.enabled: true

                                    MouseArea {
                                        id: dragMa

                                        property real pressYInContainer: 0

                                        anchors.centerIn: parent
                                        width: 30
                                        height: 30
                                        cursorShape: Qt.SizeAllCursor
                                        onPressed: (mouse) => {
                                            pressYInContainer = mapToItem(listContainer, mouse.x, mouse.y).y;
                                            lf.draggingIndex = index;
                                            lf.draggedYOffset = 0;
                                            root.isDragging = true;
                                        }
                                        onPositionChanged: (mouse) => {
                                            if (lf.draggingIndex === index) {
                                                var currentY = mapToItem(listContainer, mouse.x, mouse.y).y;
                                                lf.draggedYOffset = currentY - pressYInContainer;
                                            }
                                        }
                                        onReleased: {
                                            if (lf.draggingIndex === index) {
                                                var targetIdx = lf.draggingIndex + Math.round(lf.draggedYOffset / lf.rowTotalHeight);
                                                targetIdx = Math.max(0, Math.min(lf.val.length - 1, targetIdx));
                                                if (targetIdx !== lf.draggingIndex) {
                                                    var currentVal = Array.from(lf.val);
                                                    var element = currentVal.splice(lf.draggingIndex, 1)[0];
                                                    currentVal.splice(targetIdx, 0, element);
                                                    ConfigRegistry.setValue(lf.moduleId, lf.entry.key, currentVal);
                                                }
                                                lf.draggingIndex = -1;
                                                lf.draggedYOffset = 0;
                                                root.isDragging = false;
                                            }
                                        }
                                        onCanceled: {
                                            if (lf.draggingIndex === index) {
                                                lf.draggingIndex = -1;
                                                lf.draggedYOffset = 0;
                                                root.isDragging = false;
                                            }
                                        }
                                    }

                                    layer.effect: MultiEffect {
                                        colorization: 1
                                        colorizationColor: dragMa.pressed ? Theme.accent : Theme.muted
                                    }

                                }

                                // Nombre del elemento
                                Text {
                                    text: modelData
                                    color: Theme.text
                                    Layout.fillWidth: true
                                    verticalAlignment: Text.AlignVCenter
                                    elide: Text.ElideRight

                                    font {
                                        pixelSize: 12
                                        family: Theme.fontFamily
                                    }

                                }

                            }

                        }

                        // Botón de eliminar (X) separado
                        Rectangle {
                            Layout.preferredWidth: 34
                            Layout.fillHeight: true
                            radius: 8
                            color: delMa.pressed ? Qt.hsva(Theme.error.hsvHue, Theme.error.hsvSaturation, Theme.error.hsvValue, 0.15) : (delHov.hovered ? Qt.hsva(Theme.error.hsvHue, Theme.error.hsvSaturation, Theme.error.hsvValue, 0.08) : Qt.hsva(Theme.surface.hsvHue, Math.min(1, Theme.surface.hsvSaturation), Math.min(1, Theme.surface.hsvValue + 0.03), 1))
                            border.color: delHov.hovered ? Qt.hsva(Theme.error.hsvHue, Theme.error.hsvSaturation, Theme.error.hsvValue, 0.35) : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.1)
                            border.width: 1

                            HoverHandler {
                                id: delHov
                            }

                            Image {
                                anchors.centerIn: parent
                                source: Theme.iconsPath + "close.svg"
                                sourceSize: Qt.size(16, 16)
                                layer.enabled: true

                                layer.effect: MultiEffect {
                                    colorization: 1
                                    colorizationColor: delHov.hovered ? Theme.error : Theme.muted
                                }

                            }

                            MouseArea {
                                id: delMa

                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    var currentVal = Array.from(lf.val);
                                    currentVal.splice(index, 1); // Remueve el elemento de la lista por índice
                                    ConfigRegistry.setValue(lf.moduleId, lf.entry.key, currentVal);
                                }
                            }

                            Behavior on color {
                                ColorAnimation {
                                    duration: 100
                                }

                            }

                            Behavior on border.color {
                                ColorAnimation {
                                    duration: 100
                                }

                            }

                        }

                        transform: Translate {
                            y: {
                                if (lf.draggingIndex === -1)
                                    return 0;

                                if (index === lf.draggingIndex)
                                    return lf.draggedYOffset;

                                var targetIdx = lf.draggingIndex + Math.round(lf.draggedYOffset / lf.rowTotalHeight);
                                targetIdx = Math.max(0, Math.min(lf.val.length - 1, targetIdx));
                                if (lf.draggedYOffset > 0) {
                                    if (index > lf.draggingIndex && index <= targetIdx)
                                        return -lf.rowTotalHeight;

                                } else if (lf.draggedYOffset < 0) {
                                    if (index < lf.draggingIndex && index >= targetIdx)
                                        return lf.rowTotalHeight;

                                }
                                return 0;
                            }

                            Behavior on y {
                                enabled: lf.draggingIndex !== -1 && index !== lf.draggingIndex

                                NumberAnimation {
                                    duration: 150
                                    easing.type: Easing.OutQuad
                                }

                            }

                        }

                    }

                }

            }

            // Mensaje de ayuda descriptivo
            Text {
                visible: text !== ""
                text: lf.entry && lf.entry.help ? lf.entry.help : ""
                color: Theme.muted
                Layout.fillWidth: true
                wrapMode: Text.WordWrap

                font {
                    pixelSize: 11
                    family: Theme.fontFamily
                }

            }

        }

    }

    // ── Fallback ────────────────────────────────────────────────────────
    Component {
        id: unknownField

        Text {
            property var entry
            property string moduleId

            text: "Tipo no soportado: " + (entry ? entry.type : "?")
            color: Theme.warning

            font {
                pixelSize: 12
                family: "Monospace"
            }

        }

    }

    // ── Selector de Color Reutilizable (Popup Global) ────────────────────
    Item {
        id: colorPickerPopup

        property string activeModuleId: ""
        property string activeKey: ""
        property string activeLabel: ""
        property real currentHue: 0
        property real currentSaturation: 0
        property real currentValue: 0
        property bool _syncing: false

        function open(moduleId, key, label) {
            activeModuleId = moduleId;
            activeKey = key;
            activeLabel = label;
            var hex = ConfigRegistry.getValue(moduleId, key) || "#ffffff";
            var c = Qt.color(hex);
            _syncing = true;
            currentHue = c.hsvHue !== -1 ? c.hsvHue : 0;
            currentSaturation = c.hsvSaturation;
            currentValue = c.hsvValue;
            hexInputText.text = hex;
            _syncing = false;
            visible = true;
        }

        function close() {
            visible = false;
            activeModuleId = "";
            activeKey = "";
        }

        function updateFromHSV() {
            if (_syncing)
                return ;

            _syncing = true;
            var c = Qt.hsva(currentHue, currentSaturation, currentValue, 1);
            var hex = c.toString();
            ConfigRegistry.setValue(activeModuleId, activeKey, hex);
            hexInputText.text = hex;
            _syncing = false;
        }

        function updateFromHex(hex) {
            if (_syncing)
                return ;

            var clean = hex.trim();
            if (clean.match(/^#[0-9A-Fa-f]{6}$/) || clean.match(/^#[0-9A-Fa-f]{8}$/)) {
                _syncing = true;
                var c = Qt.color(clean);
                currentHue = c.hsvHue !== -1 ? c.hsvHue : 0;
                currentSaturation = c.hsvSaturation;
                currentValue = c.hsvValue;
                ConfigRegistry.setValue(activeModuleId, activeKey, clean);
                _syncing = false;
            }
        }

        anchors.fill: parent
        visible: false
        z: 9999

        // Overlay semi-transparente
        Rectangle {
            anchors.fill: parent
            color: "#E0000000"

            MouseArea {
                anchors.fill: parent
                onClicked: colorPickerPopup.close()
            }

        }

        // Tarjeta flotante (Centrada)
        Rectangle {
            id: pickerCard

            anchors.centerIn: parent
            width: 320
            height: 380
            radius: 16
            color: Qt.hsva(Theme.surface.hsvHue, Theme.surface.hsvSaturation, Theme.surface.hsvValue + 0.02, 1)
            border.color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.12)
            border.width: 1
            layer.enabled: true

            // Consumir clics dentro de la tarjeta
            MouseArea {
                anchors.fill: parent
            }

            ColumnLayout {
                anchors.fill: parent
                anchors.margins: 18
                spacing: 16

                // Cabecera: Título + Botón de Cerrar
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 8

                    Text {
                        text: I18n.t("config.theme.edit_color_label", "Editar %1").arg(colorPickerPopup.activeLabel)
                        color: Theme.text
                        Layout.fillWidth: true

                        font {
                            pixelSize: 14
                            bold: true
                            family: Theme.fontFamily
                        }

                    }

                    Rectangle {
                        width: 32
                        height: 32
                        radius: 16
                        color: closeHover.hovered ? Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.1) : "transparent"

                        HoverHandler {
                            id: closeHover
                        }

                        Image {
                            anchors.centerIn: parent
                            source: Theme.iconsPath + "close.svg"
                            sourceSize: Qt.size(16, 16)
                            layer.enabled: true

                            layer.effect: MultiEffect {
                                colorization: 1
                                colorizationColor: Theme.muted
                            }

                        }

                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: colorPickerPopup.close()
                        }

                        Behavior on color {
                            ColorAnimation {
                                duration: 100
                            }

                        }

                    }

                }

                // Vista previa + Input Hex
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 16

                    Rectangle {
                        width: 54
                        height: 54
                        radius: 27
                        color: Qt.hsva(colorPickerPopup.currentHue, colorPickerPopup.currentSaturation, colorPickerPopup.currentValue, 1)
                        border.color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.15)
                        border.width: 1
                    }

                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 4

                        Text {
                            text: I18n.t("config.theme.hex_code", "Código Hex")
                            color: Theme.muted

                            font {
                                pixelSize: 10
                                bold: true
                                family: Theme.fontFamily
                            }

                        }

                        Rectangle {
                            Layout.fillWidth: true
                            height: 32
                            radius: 6
                            color: Qt.hsva(Theme.surface.hsvHue, Theme.surface.hsvSaturation, Theme.surface.hsvValue - 0.04, 1)
                            border.color: hexInputHover.hovered ? Theme.accent : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.1)
                            border.width: 1

                            HoverHandler {
                                id: hexInputHover
                            }

                            TextInput {
                                id: hexInputText

                                anchors.fill: parent
                                anchors.leftMargin: 10
                                anchors.rightMargin: 10
                                color: Theme.text
                                verticalAlignment: TextInput.AlignVCenter
                                selectByMouse: true
                                selectionColor: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.38)
                                selectedTextColor: Theme.text
                                onTextChanged: colorPickerPopup.updateFromHex(text)

                                font {
                                    pixelSize: 12
                                    family: "Monospace"
                                }

                                cursorDelegate: Component {
                                    Rectangle {
                                        width: 3
                                        radius: 1.5
                                        color: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.65)
                                    }

                                }

                            }

                        }

                    }

                }

                // Divisor
                Rectangle {
                    Layout.fillWidth: true
                    height: 1
                    color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.08)
                }

                // Sliders de control (Tono, Saturación, Brillo)
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 12

                    // 1. Tono (Hue)
                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 4

                        Text {
                            text: I18n.t("config.theme.hue", "Tono (Hue)")
                            color: Theme.muted

                            font {
                                pixelSize: 11
                                family: Theme.fontFamily
                            }

                        }

                        Item {
                            height: 12
                            Layout.fillWidth: true

                            Rectangle {
                                anchors.fill: parent
                                radius: 6

                                gradient: Gradient {
                                    orientation: Gradient.Horizontal

                                    GradientStop {
                                        position: 0
                                        color: "#FF0000"
                                    }

                                    GradientStop {
                                        position: 0.17
                                        color: "#FFFF00"
                                    }

                                    GradientStop {
                                        position: 0.33
                                        color: "#00FF00"
                                    }

                                    GradientStop {
                                        position: 0.5
                                        color: "#00FFFF"
                                    }

                                    GradientStop {
                                        position: 0.67
                                        color: "#0000FF"
                                    }

                                    GradientStop {
                                        position: 0.83
                                        color: "#FF00FF"
                                    }

                                    GradientStop {
                                        position: 1
                                        color: "#FF0000"
                                    }

                                }

                            }

                            Rectangle {
                                x: colorPickerPopup.currentHue * (parent.width - width)
                                y: (parent.height - height) / 2
                                width: 18
                                height: 18
                                radius: 9
                                color: Qt.hsva(colorPickerPopup.currentHue, 1, 1, 1)
                                border.color: "#FFFFFF"
                                border.width: 2
                                layer.enabled: true

                                layer.effect: MultiEffect {
                                    shadowEnabled: true
                                    shadowBlur: 0.3
                                }

                            }

                            MouseArea {
                                function updateValue(mouse) {
                                    colorPickerPopup.currentHue = Math.max(0, Math.min(1, mouse.x / width));
                                    colorPickerPopup.updateFromHSV();
                                }

                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onPressed: updateValue(mouse)
                                onPositionChanged: {
                                    if (pressed)
                                        updateValue(mouse);

                                }
                            }

                        }

                    }

                    // 2. Saturación
                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 4

                        Text {
                            text: I18n.t("config.theme.saturation", "Saturación")
                            color: Theme.muted

                            font {
                                pixelSize: 11
                                family: Theme.fontFamily
                            }

                        }

                        Item {
                            height: 12
                            Layout.fillWidth: true

                            Rectangle {
                                anchors.fill: parent
                                radius: 6

                                gradient: Gradient {
                                    orientation: Gradient.Horizontal

                                    GradientStop {
                                        position: 0
                                        color: "#FFFFFF"
                                    }

                                    GradientStop {
                                        position: 1
                                        color: Qt.hsva(colorPickerPopup.currentHue, 1, 1, 1)
                                    }

                                }

                            }

                            Rectangle {
                                x: colorPickerPopup.currentSaturation * (parent.width - width)
                                y: (parent.height - height) / 2
                                width: 18
                                height: 18
                                radius: 9
                                color: Qt.hsva(colorPickerPopup.currentHue, colorPickerPopup.currentSaturation, 1, 1)
                                border.color: "#FFFFFF"
                                border.width: 2
                                layer.enabled: true

                                layer.effect: MultiEffect {
                                    shadowEnabled: true
                                    shadowBlur: 0.3
                                }

                            }

                            MouseArea {
                                function updateValue(mouse) {
                                    colorPickerPopup.currentSaturation = Math.max(0, Math.min(1, mouse.x / width));
                                    colorPickerPopup.updateFromHSV();
                                }

                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onPressed: updateValue(mouse)
                                onPositionChanged: {
                                    if (pressed)
                                        updateValue(mouse);

                                }
                            }

                        }

                    }

                    // 3. Brillo (Value)
                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 4

                        Text {
                            text: I18n.t("config.theme.brightness", "Brillo")
                            color: Theme.muted

                            font {
                                pixelSize: 11
                                family: Theme.fontFamily
                            }

                        }

                        Item {
                            height: 12
                            Layout.fillWidth: true

                            Rectangle {
                                anchors.fill: parent
                                radius: 6

                                gradient: Gradient {
                                    orientation: Gradient.Horizontal

                                    GradientStop {
                                        position: 0
                                        color: "#000000"
                                    }

                                    GradientStop {
                                        position: 1
                                        color: Qt.hsva(colorPickerPopup.currentHue, colorPickerPopup.currentSaturation, 1, 1)
                                    }

                                }

                            }

                            Rectangle {
                                x: colorPickerPopup.currentValue * (parent.width - width)
                                y: (parent.height - height) / 2
                                width: 18
                                height: 18
                                radius: 9
                                color: Qt.hsva(colorPickerPopup.currentHue, colorPickerPopup.currentSaturation, colorPickerPopup.currentValue, 1)
                                border.color: "#FFFFFF"
                                border.width: 2
                                layer.enabled: true

                                layer.effect: MultiEffect {
                                    shadowEnabled: true
                                    shadowBlur: 0.3
                                }

                            }

                            MouseArea {
                                function updateValue(mouse) {
                                    colorPickerPopup.currentValue = Math.max(0, Math.min(1, mouse.x / width));
                                    colorPickerPopup.updateFromHSV();
                                }

                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onPressed: updateValue(mouse)
                                onPositionChanged: {
                                    if (pressed)
                                        updateValue(mouse);

                                }
                            }

                        }

                    }

                }

                Item {
                    Layout.fillWidth: true
                    height: 2
                }

                // Footer: Botón de Aceptar
                Rectangle {
                    Layout.fillWidth: true
                    height: 34
                    radius: 8
                    color: acceptHover.hovered ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue + 0.05, 1) : Theme.accent

                    HoverHandler {
                        id: acceptHover
                    }

                    Text {
                        anchors.centerIn: parent
                        text: I18n.t("config.theme.accept", "Aceptar")
                        color: "#FFFFFF"

                        font {
                            pixelSize: 12
                            bold: true
                            family: Theme.fontFamily
                        }

                    }

                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: colorPickerPopup.close()
                    }

                }

            }

            layer.effect: MultiEffect {
                shadowEnabled: true
                shadowColor: "#80000000"
                shadowBlur: 0.6
                shadowVerticalOffset: 6
            }

        }

    }

    // ── RANGE: double slider ────────────────────────────────────────────
    Component {
        id: rangeField

        ColumnLayout {
            id: rf

            property var entry
            property string moduleId
            readonly property var val: {
                if (!rf.entry)
                    return [0, 100];

                var v = ConfigRegistry.getValue(rf.moduleId, rf.entry.key);
                if (v === undefined)
                    return rf.entry.default ?? [20, 80];

                if (Array.isArray(v))
                    return v;

                if (typeof v === "string") {
                    var parts = v.split(";");
                    if (parts.length >= 2)
                        return [parseFloat(parts[0]), parseFloat(parts[1])];

                }
                return rf.entry.default ?? [20, 80];
            }
            readonly property real minV: rf.entry && rf.entry.min !== undefined ? rf.entry.min : 0
            readonly property real maxV: rf.entry && rf.entry.max !== undefined ? rf.entry.max : 100
            readonly property bool isInt: rf.entry && rf.entry.type === "int"
            readonly property real stepV: rf.entry && rf.entry.step !== undefined ? rf.entry.step : 1

            function snap(v) {
                if (rf.entry && rf.entry.step !== undefined)
                    return Math.round(v / stepV) * stepV;

                return v;
            }

            width: parent ? parent.width : implicitWidth
            spacing: 6

            RowLayout {
                Layout.fillWidth: true

                Text {
                    Layout.fillWidth: true
                    text: rf.entry ? root.formatFieldLabel(rf.entry) : ""
                    color: Theme.text

                    font {
                        pixelSize: 13
                        family: Theme.fontFamily
                    }

                }

                Text {
                    text: {
                        var minShow = rf.isInt ? Math.round(rf.val[0]) : rf.val[0].toFixed(2);
                        var maxShow = rf.isInt ? Math.round(rf.val[1]) : rf.val[1].toFixed(2);
                        return minShow + " - " + maxShow + (rf.entry.suffix || "");
                    }
                    color: Theme.accent

                    font {
                        pixelSize: 12
                        bold: true
                        family: Theme.fontFamily
                    }

                }

            }

            Item {
                id: track

                readonly property real minFrac: (rf.val[0] - rf.minV) / Math.max(0.0001, (rf.maxV - rf.minV))
                readonly property real maxFrac: (rf.val[1] - rf.minV) / Math.max(0.0001, (rf.maxV - rf.minV))

                Layout.fillWidth: true
                Layout.preferredHeight: 6
                Layout.topMargin: 4
                Layout.leftMargin: 3
                Layout.rightMargin: 3

                Rectangle {
                    anchors.fill: parent
                    radius: 3
                    color: Qt.hsva(Theme.muted.hsvHue, Theme.muted.hsvSaturation, Theme.muted.hsvValue, 0.16)
                }

                Rectangle {
                    x: track.minFrac * track.width
                    width: Math.max(height, (track.maxFrac - track.minFrac) * track.width)
                    height: parent.height
                    radius: 3
                    color: Theme.accent
                }

                Rectangle {
                    id: knobMin

                    z: 1
                    width: 8
                    height: 18
                    radius: 4
                    anchors.verticalCenter: parent.verticalCenter
                    x: track.minFrac * track.width - 4
                    color: Theme.color2
                    scale: minMa.pressed ? 1.3 : (minHov.hovered ? 1.15 : 1)

                    HoverHandler {
                        id: minHov
                    }

                    MouseArea {
                        id: minMa

                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.SizeHorCursor
                        onPositionChanged: (mouse) => {
                            if (pressed) {
                                var mapPos = mapToItem(track, mouse.x, mouse.y);
                                var frac = Math.max(0, Math.min(track.maxFrac, mapPos.x / track.width));
                                var newVal = rf.minV + frac * (rf.maxV - rf.minV);
                                newVal = rf.snap(newVal);
                                if (rf.isInt)
                                    newVal = Math.round(newVal);

                                ConfigRegistry.setValue(rf.moduleId, rf.entry.key, [newVal, rf.val[1]]);
                            }
                        }
                    }

                    Rectangle {
                        visible: minMa.pressed
                        anchors.horizontalCenter: parent.horizontalCenter
                        y: -24
                        implicitWidth: minTooltipText.implicitWidth + 10
                        implicitHeight: 18
                        radius: 4
                        color: Qt.hsva(Theme.surface.hsvHue, Theme.surface.hsvSaturation, Theme.surface.hsvValue + 0.1, 0.9)
                        border.color: Theme.accent
                        border.width: 1

                        Text {
                            id: minTooltipText

                            anchors.centerIn: parent
                            text: rf.isInt ? Math.round(rf.val[0]).toString() : rf.val[0].toFixed(1)
                            color: Theme.text

                            font {
                                pixelSize: 9
                                bold: true
                                family: Theme.fontFamily
                            }

                        }

                    }

                    Behavior on scale {
                        NumberAnimation {
                            duration: 120
                            easing.type: Easing.OutBack
                        }

                    }

                }

                Rectangle {
                    id: knobMax

                    z: 1
                    width: 8
                    height: 18
                    radius: 4
                    anchors.verticalCenter: parent.verticalCenter
                    x: track.maxFrac * track.width - 4
                    color: Theme.color2
                    scale: maxMa.pressed ? 1.3 : (maxHov.hovered ? 1.15 : 1)

                    HoverHandler {
                        id: maxHov
                    }

                    MouseArea {
                        id: maxMa

                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.SizeHorCursor
                        onPositionChanged: (mouse) => {
                            if (pressed) {
                                var mapPos = mapToItem(track, mouse.x, mouse.y);
                                var frac = Math.max(track.minFrac, Math.min(1, mapPos.x / track.width));
                                var newVal = rf.minV + frac * (rf.maxV - rf.minV);
                                newVal = rf.snap(newVal);
                                if (rf.isInt)
                                    newVal = Math.round(newVal);

                                ConfigRegistry.setValue(rf.moduleId, rf.entry.key, [rf.val[0], newVal]);
                            }
                        }
                    }

                    Rectangle {
                        visible: maxMa.pressed
                        anchors.horizontalCenter: parent.horizontalCenter
                        y: -24
                        implicitWidth: maxTooltipText.implicitWidth + 10
                        implicitHeight: 18
                        radius: 4
                        color: Qt.hsva(Theme.surface.hsvHue, Theme.surface.hsvSaturation, Theme.surface.hsvValue + 0.1, 0.9)
                        border.color: Theme.accent
                        border.width: 1

                        Text {
                            id: maxTooltipText

                            anchors.centerIn: parent
                            text: rf.isInt ? Math.round(rf.val[1]).toString() : rf.val[1].toFixed(1)
                            color: Theme.text

                            font {
                                pixelSize: 9
                                bold: true
                                family: Theme.fontFamily
                            }

                        }

                    }

                    Behavior on scale {
                        NumberAnimation {
                            duration: 120
                            easing.type: Easing.OutBack
                        }

                    }

                }

            }

            Text {
                visible: text !== ""
                text: rf.entry ? (rf.entry.help || "") : ""
                color: Theme.muted
                Layout.fillWidth: true
                wrapMode: Text.WordWrap

                font {
                    pixelSize: 11
                    family: Theme.fontFamily
                }

            }

        }

    }

    // ── PASSWORD: secure input with toggle and keyring option ───────────
    Component {
        id: passwordField

        ColumnLayout {
            id: pf

            property var entry
            property string moduleId
            property bool showPassword: false
            readonly property string val: {
                if (!pf.entry)
                    return "";

                var v = ConfigRegistry.getValue(pf.moduleId, pf.entry.key);
                return v === undefined ? (pf.entry.default ?? "") : v;
            }

            width: parent ? parent.width : implicitWidth
            spacing: 4
            onValChanged: {
                if (input.text !== val)
                    input.text = val;

            }

            Text {
                text: pf.entry ? root.formatFieldLabel(pf.entry) : ""
                color: Theme.muted

                font {
                    pixelSize: 11
                    family: Theme.fontFamily
                    capitalization: Font.AllUppercase
                    letterSpacing: 0.8
                }

            }

            Rectangle {
                id: inputWrapper

                Layout.fillWidth: true
                implicitHeight: 36
                radius: 10
                color: Qt.hsva(Theme.surface.hsvHue, Math.min(1, Theme.surface.hsvSaturation), Math.min(1, Theme.surface.hsvValue + 0.04), 1)
                border.color: input.activeFocus ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.65) : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.12)
                border.width: 1

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 10
                    anchors.rightMargin: 8
                    spacing: 8

                    TextInput {
                        id: input

                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        verticalAlignment: TextInput.AlignVCenter
                        color: Theme.text
                        text: pf.val
                        echoMode: pf.showPassword ? TextInput.Normal : TextInput.Password
                        clip: true
                        selectionColor: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.35)
                        selectedTextColor: Theme.text
                        onEditingFinished: {
                            if (pf.entry)
                                ConfigRegistry.setValue(pf.moduleId, pf.entry.key, text);

                        }

                        font {
                            pixelSize: 12
                            family: pf.showPassword ? Theme.fontFamily : "Monospace"
                        }

                        cursorDelegate: Component {
                            Rectangle {
                                width: 2.5
                                radius: 1.25
                                color: Theme.accent
                            }

                        }

                    }

                    Rectangle {
                        implicitWidth: tglLbl.implicitWidth + 14
                        implicitHeight: 22
                        radius: 6
                        color: tglHov.containsMouse ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.25) : Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.12)

                        HoverHandler {
                            id: tglHov
                        }

                        Text {
                            id: tglLbl

                            anchors.centerIn: parent
                            text: pf.showPassword ? I18n.t("config.wifi.hide", "Ocultar") : I18n.t("config.wifi.show", "Mostrar")
                            color: Theme.accent

                            font {
                                pixelSize: 10
                                bold: true
                                family: Theme.fontFamily
                            }

                        }

                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: pf.showPassword = !pf.showPassword
                        }

                        Behavior on color {
                            ColorAnimation {
                                duration: 100
                            }

                        }

                    }

                }

                Behavior on border.color {
                    ColorAnimation {
                        duration: 150
                    }

                }

            }

            // Indicador de seguridad: keyring vs cifrado local
            RowLayout {
                Layout.fillWidth: true
                Layout.leftMargin: 2
                spacing: 4

                Image {
                    source: Theme.iconsPath + (ConfigIO.secretToolAvailable ? "shield-lock.svg" : "alert.svg")
                    sourceSize: Qt.size(12, 12)
                    Layout.alignment: Qt.AlignVCenter
                    layer.enabled: true

                    layer.effect: MultiEffect {
                        colorization: 1
                        colorizationColor: ConfigIO.secretToolAvailable ? Theme.success : Theme.warning
                    }

                }

                Text {
                    text: ConfigIO.secretToolAvailable ? I18n.t("config.password.stored_in_keyring", "Almacenada en el llavero del sistema") : I18n.t("config.password.stored_encrypted", "Cifrado local (instalar libsecret para mayor seguridad)")
                    color: ConfigIO.secretToolAvailable ? Theme.success : Theme.warning
                    Layout.fillWidth: true
                    wrapMode: Text.WordWrap

                    font {
                        pixelSize: 10
                        family: Theme.fontFamily
                        italic: true
                    }

                }

            }

            Text {
                visible: pf.entry ? (pf.entry.help || "") !== "" : false
                text: pf.entry ? (pf.entry.help || "") : ""
                color: Theme.muted
                Layout.fillWidth: true
                wrapMode: Text.WordWrap

                font {
                    pixelSize: 11
                    family: Theme.fontFamily
                }

            }

        }

    }

}
