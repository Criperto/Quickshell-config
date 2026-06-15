// SchemaForm.qml — render dinámico del schema de un módulo.
//
// Lee module.schema (lista de { key, type, label, help, default, ... }) y
// genera el control adecuado por tipo. Cambios se propagan vía
// ConfigRegistry.setValue → (fase backend) singleton.property → saveConfig().
//
// Tipos soportados: bool · int · real · enum · string · list.

import "."
import ".."
import QtQuick
import QtQuick.Layouts
import QtQuick.Controls
import QtQuick.Effects
import Quickshell
import Quickshell.Widgets
import Quickshell.Io

Item {
    id: root

    property string moduleId
    readonly property var module: ConfigRegistry.findModule(moduleId)
    readonly property var schema: {
        if (!module) return []
        if (module.singleton && module.singleton.schema) return module.singleton.schema
        return module.schema || []
    }
    property bool isDragging: false

    // ── XDG User Dirs Parser ─────────────────────────────────────────────
    FileView {
        id: xdgDirsFile
        path: (Quickshell.env("HOME") || "") + "/.config/user-dirs.dirs"
    }

    readonly property var xdgDirs: {
        var dirs = {}
        var home = Quickshell.env("HOME") || ""
        if (xdgDirsFile.text() !== "") {
            var lines = xdgDirsFile.text().split("\n")
            for (var i = 0; i < lines.length; i++) {
                var line = lines[i].trim()
                var match = line.match(/^XDG_([A-Z_]+)_DIR\s*=\s*"([^"]+)"/)
                if (match) {
                    var val = match[2].replace("$HOME", home).replace("${HOME}", home)
                    dirs[match[1]] = val
                }
            }
        }
        return dirs
    }

    function resolvePath(path) {
        if (!path) return ""
        var p = path.trim()
        var home = Quickshell.env("HOME") || ""
        
        if (p === "~") return home
        if (p.startsWith("~/")) {
            p = home + p.substring(1)
        }
        p = p.replace(/\$HOME/g, home).replace(/\$\{HOME\}/g, home)
        
        for (var key in root.xdgDirs) {
            var val = root.xdgDirs[key]
            var regex = new RegExp("\\$XDG_" + key + "_DIR", "g")
            var regexCurly = new RegExp("\\$\\{XDG_" + key + "_DIR\\}", "g")
            p = p.replace(regex, val).replace(regexCurly, val)
        }
        return p
    }

    function formatFieldLabel(entry) {
        if (!entry) return ""
        var label = entry.label || entry.key
        if (root.moduleId === "test") {
            var details = entry.type
            if (entry.widget) {
                details += ":" + entry.widget
            }
            return label + " (" + details + ")"
        }
        return label
    }

    Process {
        id: pickerProc
        property string activeKey: ""
        property string activeModuleId: ""
        property bool isDirectoryMode: false
        property string activeFilter: ""

        command: {
            var cmd = ["python3", "/home/tomas/.config/quickshell/scripts/portal-filepicker.py"]
            if (isDirectoryMode) {
                cmd.push("--directory")
            }
            if (activeFilter) {
                cmd.push("--filter", activeFilter)
            }
            return cmd
        }

        stdout: StdioCollector {
            onStreamFinished: {
                var rawPath = text.trim()
                if (rawPath === "") return
                
                var home = Quickshell.env("HOME") || ""
                var savedPath = rawPath
                if (rawPath.startsWith(home)) {
                    savedPath = "~" + rawPath.substring(home.length)
                }
                
                ConfigRegistry.setValue(pickerProc.activeModuleId, pickerProc.activeKey, savedPath)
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

        ScrollBar.vertical: ScrollBar {
            policy: ScrollBar.AsNeeded
            visible: size < 1.0
            contentItem: Rectangle {
                implicitWidth: 4; radius: 2
                color: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.45)
            }
        }

        ColumnLayout {
            id: col
            width: scroll.width - 12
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
                    font { pixelSize: 22; bold: true; family: Theme.fontFamilyDisplay }
                }
                Text {
                    visible: root.module && root.module.id !== ""
                    text: I18n.t("config.schema.preferences_of", "Preferencias de") + " " + (root.module ? root.module.title.toLowerCase() : "")
                    color: Theme.muted
                    font { pixelSize: 11; family: Theme.fontFamily }
                }
            }

            // ── Campos generados ────────────────────────────────────────
            Repeater {
                model: root.schema

                delegate: ColumnLayout {
                    id: fieldDelegateWrapper
                    required property var modelData
                    Layout.fillWidth: true
                    spacing: 0

                    readonly property bool hasHeader: !!modelData.header

                    Loader {
                        id: headerLoader
                        visible: fieldDelegateWrapper.hasHeader
                        Layout.fillWidth: true
                        sourceComponent: headerField
                        onLoaded: {
                            if (item) {
                                item.entry = { header: fieldDelegateWrapper.modelData.header }
                                item.moduleId = root.moduleId
                            }
                        }
                    }

                    Loader {
                        id: fieldLoader
                        Layout.fillWidth: true

                        sourceComponent: {
                            if (fieldDelegateWrapper.modelData.internal) return null
                            if (fieldDelegateWrapper.modelData.header && !fieldDelegateWrapper.modelData.type) return null

                            switch (fieldDelegateWrapper.modelData.type) {
                                case "bool":   return boolField
                                case "int":
                                case "real":   return (fieldDelegateWrapper.modelData.widget === "spinbox" || fieldDelegateWrapper.modelData.widget === "input") ? numSpinBoxField : numField
                                case "enum":   return (fieldDelegateWrapper.modelData.widget === "combobox" || fieldDelegateWrapper.modelData.widget === "dropdown") ? comboboxField : enumField
                                case "string": return stringField
                                case "list":   return listField
                                case "color":  return colorPickerField
                                case "file":
                                case "directory": return fileField
                                default:       return unknownField
                            }
                        }
                        onLoaded: {
                            if (item) {
                                item.entry = fieldDelegateWrapper.modelData
                                item.moduleId = root.moduleId
                            }
                        }
                    }
                }
            }

            // ── Footer: Restaurar defaults ──────────────────────────────
            Item { Layout.fillWidth: true; height: 8 }

            RowLayout {
                Layout.fillWidth: true
                Layout.topMargin: 6
                spacing: 8

                Item { Layout.fillWidth: true }

                Rectangle {
                    implicitWidth: resetLbl.implicitWidth + 24
                    implicitHeight: 32
                    radius: 8
                    color: resetMa.pressed
                        ? Qt.hsva(Theme.warning.hsvHue, Theme.warning.hsvSaturation, Math.min(1, Theme.warning.hsvValue + 0.15), 0.60)
                        : resetHov.containsMouse
                          ? Qt.hsva(Theme.warning.hsvHue, Theme.warning.hsvSaturation, Theme.warning.hsvValue, 0.42)
                          : Qt.hsva(Theme.warning.hsvHue, Theme.warning.hsvSaturation, Theme.warning.hsvValue, 0.28)
                    scale: resetMa.pressed ? 0.94 : 1
                    Behavior on color { ColorAnimation { duration: 80 } }
                    Behavior on scale { NumberAnimation { duration: 80; easing.type: Easing.OutCubic } }
                    HoverHandler { id: resetHov }
                    Text {
                        id: resetLbl
                        anchors.centerIn: parent
                        text: I18n.t("config.schema.restore_defaults", "Restaurar valores por defecto")
                        color: Theme.warning
                        font { pixelSize: 12; bold: true; family: Theme.fontFamily }
                    }
                    MouseArea {
                        id: resetMa
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: ConfigRegistry.resetModule(root.moduleId)
                    }
                }
            }
        }
    }

    // ════════════════════════════════════════════════════════════════════
    // Componentes por tipo
    // ════════════════════════════════════════════════════════════════════

    // ── FILE/DIRECTORY SELECTOR: Campo selector de archivos y carpetas ──
    Component {
        id: fileField
        ColumnLayout {
            id: ff
            property var entry
            property string moduleId

            width: parent ? parent.width : 0
            spacing: 4

            readonly property string val: {
                if (!ff.entry) return ""
                var v = ConfigRegistry.getValue(ff.moduleId, ff.entry.key)
                return v === undefined ? (ff.entry.default ?? "") : v
            }

            readonly property string resolvedVal: root.resolvePath(ff.val)
            readonly property bool hasVariables: ff.val.indexOf("~") >= 0 || ff.val.indexOf("$") >= 0

            Text {
                text: ff.entry ? root.formatFieldLabel(ff.entry) : ""
                color: Theme.muted
                font { pixelSize: 11; family: Theme.fontFamily; capitalization: Font.AllUppercase; letterSpacing: 0.8 }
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
                    color: Qt.hsva(Theme.surface.hsvHue,
                                   Math.min(1, Theme.surface.hsvSaturation),
                                   Math.min(1, Theme.surface.hsvValue + 0.04), 1)
                    border.color: pathInput.activeFocus
                        ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.65)
                        : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.12)
                    border.width: 1
                    Behavior on border.color { ColorAnimation { duration: 150 } }

                    TextInput {
                        id: pathInput
                        anchors { fill: parent; leftMargin: 10; rightMargin: 10 }
                        verticalAlignment: TextInput.AlignVCenter
                        color: Theme.text
                        font { pixelSize: 12; family: Theme.fontFamily }
                        clip: true
                        selectionColor: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.35)
                        selectedTextColor: Theme.text
                        text: ff.val
                        onTextEdited: {
                            ConfigRegistry.setValue(ff.moduleId, ff.entry.key, text)
                        }

                        Connections {
                            target: ff
                            function onValChanged() {
                                pathInput.text = ff.val
                            }
                        }

                        cursorDelegate: Component {
                            Rectangle {
                                width: 2.5; radius: 1.25
                                color: Theme.accent
                            }
                        }
                    }

                    Text {
                        text: ff.entry && ff.entry.type === "directory"
                            ? I18n.t("config.schema.enter_folder_path", "Escribe la ruta de la carpeta...")
                            : I18n.t("config.schema.enter_file_path", "Escribe la ruta del archivo...")
                        color: Theme.muted
                        font { pixelSize: 12; family: Theme.fontFamily; italic: true }
                        anchors { fill: parent; leftMargin: 10; rightMargin: 10 }
                        verticalAlignment: Text.AlignVCenter
                        visible: pathInput.text === "" && !pathInput.activeFocus
                    }
                }

                // Botón abrir selector
                Rectangle {
                    Layout.preferredWidth: 34
                    Layout.fillHeight: true
                    radius: 8
                    color: folderMa.pressed
                        ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.15)
                        : (folderHov.hovered
                           ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.08)
                           : Qt.hsva(Theme.surface.hsvHue, Math.min(1, Theme.surface.hsvSaturation), Math.min(1, Theme.surface.hsvValue + 0.03), 1))
                    border.color: folderHov.hovered
                        ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.35)
                        : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.10)
                    border.width: 1
                    Behavior on color { ColorAnimation { duration: 100 } }
                    Behavior on border.color { ColorAnimation { duration: 100 } }

                    HoverHandler { id: folderHov }

                    Image {
                        anchors.centerIn: parent
                        source: Theme.iconsPath + "folder.svg"
                        sourceSize: Qt.size(16, 16)
                        layer.enabled: true
                        layer.effect: MultiEffect {
                            colorization: 1.0
                            colorizationColor: folderHov.hovered ? Theme.accent : Theme.muted
                        }
                    }

                    MouseArea {
                        id: folderMa
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            pickerProc.activeModuleId = ff.moduleId
                            pickerProc.activeKey = ff.entry.key
                            pickerProc.isDirectoryMode = (ff.entry.type === "directory")
                            pickerProc.activeFilter = ff.entry.filter || ""
                            pickerProc.running = false
                            pickerProc.running = true
                        }
                    }
                }
            }

            // Sub-etiqueta con la ruta absoluta resuelta si tiene variables
            Text {
                text: "→ " + ff.resolvedVal
                color: Theme.muted
                font { pixelSize: 11; family: Theme.fontFamily; italic: true }
                visible: ff.hasVariables && ff.resolvedVal !== ""
                Layout.leftMargin: 4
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

            width: parent ? parent.width : 0
            spacing: 4

            readonly property string val: {
                if (!cf.entry) return "#ffffff"
                var v = ConfigRegistry.getValue(cf.moduleId, cf.entry.key)
                return v === undefined ? (cf.entry.default ?? "#ffffff") : v
            }

            Text {
                text: cf.entry ? root.formatFieldLabel(cf.entry) : ""
                color: Theme.text
                font { pixelSize: 11; family: Theme.fontFamily; capitalization: Font.AllUppercase; letterSpacing: 0.8 }
            }

            Rectangle {
                Layout.fillWidth: true
                implicitHeight: 40
                radius: 8
                color: Qt.hsva(Theme.surface.hsvHue, Theme.surface.hsvSaturation, Theme.surface.hsvValue + 0.06, 1)
                border.color: mouseArea.hovered ? Theme.accent : Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.1)
                border.width: 1
                Behavior on border.color { ColorAnimation { duration: 100 } }

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 10
                    anchors.rightMargin: 10
                    spacing: 10

                    Rectangle {
                        width: 20; height: 20; radius: 10
                        color: cf.val
                        border.color: Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.2)
                        border.width: 1
                    }

                    Text {
                        text: cf.val
                        color: Theme.text
                        font { pixelSize: 12; family: "Monospace" }
                        Layout.fillWidth: true
                    }
                }

                MouseArea {
                    id: mouseArea
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        colorPickerPopup.open(cf.moduleId, cf.entry.key, cf.entry.label || cf.entry.key)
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

            width: parent ? parent.width : 0
            implicitHeight: 48
            radius: 8
            color: "transparent"
            border.color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.06)
            border.width: 1

            readonly property bool val: bf.entry ? ConfigRegistry.getValue(bf.moduleId, bf.entry.key) === true : false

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
                        font { pixelSize: 13; family: Theme.fontFamily }
                    }
                    Text {
                        visible: text !== ""
                        text: bf.entry ? (bf.entry.help || "") : ""
                        color: Theme.muted
                        elide: Text.ElideRight
                        Layout.fillWidth: true
                        font { pixelSize: 11; family: Theme.fontFamily }
                    }
                }

                // Switch líquido y elástico (kitchen-sink V2 style)
                Rectangle {
                    id: swRect
                    width: 40; height: 22; radius: 11
                    Layout.alignment: Qt.AlignRight | Qt.AlignVCenter
                    color: bf.val
                        ? Qt.hsva(Theme.success.hsvHue, Theme.success.hsvSaturation, Theme.success.hsvValue, 0.70)
                        : Qt.hsva(Theme.muted.hsvHue, Theme.muted.hsvSaturation, Theme.muted.hsvValue, 0.35)
                    Behavior on color { ColorAnimation { duration: 220 } }

                    Rectangle {
                        id: swThumb
                        width: swMouse.pressed ? 19 : 14
                        height: 14; radius: 7; color: Theme.text
                        anchors.verticalCenter: parent.verticalCenter
                        x: bf.val ? parent.width - width - 4 : 4
                        
                        // Movimiento elástico y squash
                        Behavior on x { NumberAnimation { duration: 250; easing.type: Easing.OutBack } }
                        Behavior on width { NumberAnimation { duration: 150; easing.type: Easing.OutCubic } }
                    }

                    MouseArea {
                        id: swMouse
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            if (bf.entry) {
                                ConfigRegistry.setValue(bf.moduleId, bf.entry.key, !bf.val)
                            }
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

            Item { Layout.fillWidth: true; height: 8 }

            Text {
                text: hf.entry ? (hf.entry.header || "") : ""
                color: Theme.accent
                font { pixelSize: 11; bold: true; family: Theme.fontFamily; capitalization: Font.AllUppercase; letterSpacing: 1.2 }
            }

            Rectangle {
                Layout.fillWidth: true; height: 1
                color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.08)
            }

            Item { Layout.fillWidth: true; height: 4 }
        }
    }

    // ─ INT/REAL: label + valor + slider ────────────────────────────────
    Component {
        id: numField
        ColumnLayout {
            id: nf
            property var entry
            property string moduleId

            width: parent ? parent.width : implicitWidth
            spacing: 6

            readonly property real val: {
                if (!nf.entry) return 0
                var v = ConfigRegistry.getValue(nf.moduleId, nf.entry.key)
                return v === undefined ? (nf.entry.default ?? 0) : v
            }
            readonly property real minV: {
                if (!nf.entry) return 0
                // Soporte para mínimo dinámico (ej. magnificationSize min = iconSize)
                if (nf.entry.dynamicMinKey) {
                    var dynVal = ConfigRegistry.getValue(nf.moduleId, nf.entry.dynamicMinKey)
                    if (dynVal !== undefined) return dynVal
                }
                return nf.entry.min !== undefined ? nf.entry.min : 0
            }
            readonly property real maxV: nf.entry && nf.entry.max !== undefined ? nf.entry.max : 100
            readonly property bool isInt: nf.entry && nf.entry.type === "int"

            RowLayout {
                Layout.fillWidth: true
                Text {
                    Layout.fillWidth: true
                    text: nf.entry ? root.formatFieldLabel(nf.entry) : ""
                    color: Theme.text
                    font { pixelSize: 13; family: Theme.fontFamily }
                }
                Text {
                    text: nf.isInt ? Math.round(nf.val).toString() : nf.val.toFixed(2)
                    color: Theme.accent
                    font { pixelSize: 12; bold: true; family: Theme.fontFamily }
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
                    anchors.fill: parent; radius: 3
                    color: Qt.hsva(Theme.muted.hsvHue, Theme.muted.hsvSaturation, Theme.muted.hsvValue, 0.16)
                }
                Rectangle {
                    width: Math.max(height, track.frac * track.width)
                    height: parent.height; radius: 3
                    color: Theme.accent
                }
                Rectangle {
                    id: knob
                    z: 1
                    width: 8; height: 18; radius: 4
                    anchors.verticalCenter: parent.verticalCenter
                    x: track.frac * track.width - 4
                    color: Theme.color2
                    scale: kDrag.active ? 1.3 : (hKnob.hovered ? 1.15 : 1.0)
                    Behavior on scale { NumberAnimation { duration: 120; easing.type: Easing.OutBack } }

                    HoverHandler { id: hKnob }
                    DragHandler {
                        id: kDrag
                        target: null
                        xAxis.enabled: true
                        yAxis.enabled: false
                        onCentroidChanged: {
                            if (active && nf.entry) {
                                var nx = Math.max(0, Math.min(track.width, centroid.position.x + knob.x + 4))
                                var frac = nx / track.width
                                var newVal = nf.minV + frac * (nf.maxV - nf.minV)
                                if (nf.isInt) newVal = Math.round(newVal)
                                ConfigRegistry.setValue(nf.moduleId, nf.entry.key, newVal)
                            }
                        }
                    }
                    MouseArea {
                        anchors.fill: parent
                        acceptedButtons: Qt.NoButton
                        cursorShape: Qt.SizeHorCursor
                    }
                }

                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: mouse => {
                        if (!nf.entry) return
                        var frac = Math.max(0, Math.min(1, mouse.x / track.width))
                        var newVal = nf.minV + frac * (nf.maxV - nf.minV)
                        if (nf.isInt) newVal = Math.round(newVal)
                        ConfigRegistry.setValue(nf.moduleId, nf.entry.key, newVal)
                    }
                }
            }

            Text {
                visible: text !== ""
                text: nf.entry ? (nf.entry.help || "") : ""
                color: Theme.muted
                Layout.fillWidth: true
                wrapMode: Text.WordWrap
                font { pixelSize: 11; family: Theme.fontFamily }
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

            width: parent ? parent.width : implicitWidth
            spacing: 4

            readonly property real val: {
                if (!nsf.entry) return 0
                var v = ConfigRegistry.getValue(nsf.moduleId, nsf.entry.key)
                return v === undefined ? (nsf.entry.default ?? 0) : v
            }
            readonly property real minV: nsf.entry && nsf.entry.min !== undefined ? nsf.entry.min : -Number.MAX_VALUE
            readonly property real maxV: nsf.entry && nsf.entry.max !== undefined ? nsf.entry.max : Number.MAX_VALUE
            readonly property bool isInt: nsf.entry && nsf.entry.type === "int"
            readonly property real stepV: nsf.entry && nsf.entry.step !== undefined ? nsf.entry.step : 1
            readonly property int decimals: nsf.entry && nsf.entry.decimals !== undefined ? nsf.entry.decimals : (nsf.isInt ? 0 : 2)

            readonly property bool isDisabled: {
                if (!nsf.entry || !nsf.entry.disabledWhen) return false
                var dw = nsf.entry.disabledWhen
                var otherVal = ConfigRegistry.getValue(nsf.moduleId, dw.key)
                return otherVal === dw.equals
            }

            onValChanged: {
                var t = val.toFixed(decimals)
                if (input.text !== t) input.text = t
            }

            Timer {
                id: delayTimer
                interval: 400
                repeat: false
                onTriggered: repeatTimer.start()
            }

            Timer {
                id: repeatTimer
                interval: 50
                repeat: true
                property bool isIncrement: true
                onTriggered: nsf.adjustValue(isIncrement ? 1 : -1)
            }

            function adjustValue(delta) {
                if (isDisabled) return
                var currentVal = isInt ? Math.round(val) : val
                var newVal = currentVal + delta * stepV
                var clamped = Math.max(nsf.minV, Math.min(nsf.maxV, newVal))
                if (nsf.isInt) clamped = Math.round(clamped)
                ConfigRegistry.setValue(nsf.moduleId, nsf.entry.key, clamped)
            }

            Text {
                text: nsf.entry ? root.formatFieldLabel(nsf.entry) : ""
                color: nsf.isDisabled ? Theme.muted : Theme.text
                opacity: nsf.isDisabled ? 0.5 : 1.0
                font { pixelSize: 11; family: Theme.fontFamily; capitalization: Font.AllUppercase; letterSpacing: 0.8 }
            }

            RowLayout {
                width: parent ? parent.width : implicitWidth
                height: 38
                spacing: 6
                opacity: nsf.isDisabled ? 0.4 : 1.0

                Rectangle {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    radius: 10
                    color: Qt.hsva(Theme.surface.hsvHue,
                                   Math.min(1, Theme.surface.hsvSaturation),
                                   Math.min(1, Theme.surface.hsvValue + 0.04), 1)
                    border.color: input.activeFocus
                        ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.65)
                        : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.12)
                    border.width: 1
                    Behavior on border.color { ColorAnimation { duration: 150 } }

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
                            font { pixelSize: 12; family: "Monospace" }
                            clip: true
                            readOnly: nsf.isDisabled
                            selectionColor: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.35)
                            selectedTextColor: Theme.text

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

                            onEditingFinished: {
                                if (!nsf.entry || nsf.isDisabled) return
                                var cleanText = text.replace(",", ".")
                                var parsed = nsf.isInt ? parseInt(cleanText, 10) : parseFloat(cleanText)
                                if (isNaN(parsed)) {
                                    text = nsf.val.toFixed(nsf.decimals)
                                    return
                                }
                                var clamped = Math.max(nsf.minV, Math.min(nsf.maxV, parsed))
                                ConfigRegistry.setValue(nsf.moduleId, nsf.entry.key, clamped)
                                text = clamped.toFixed(nsf.decimals)
                            }
                            cursorDelegate: Component {
                                Rectangle {
                                    width: 2.5; radius: 1.25
                                    color: Theme.accent
                                }
                            }
                        }

                        Text {
                            visible: nsf.entry && nsf.entry.suffix !== undefined
                            text: nsf.entry ? (nsf.entry.suffix || "") : ""
                            color: Theme.muted
                            font { pixelSize: 11; family: Theme.fontFamily }
                        }
                    }
                }

                Rectangle {
                    Layout.preferredWidth: 34
                    Layout.fillHeight: true
                    radius: 6
                    color: nsf.isDisabled ? "transparent" : (upMa.pressed ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.15) : Qt.hsva(Theme.surface.hsvHue, Math.min(1, Theme.surface.hsvSaturation), Math.min(1, Theme.surface.hsvValue + 0.06), 1))
                    border.color: nsf.isDisabled ? "transparent" : (upMa.containsMouse ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.35) : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.10))
                    border.width: 1

                    Image {
                        anchors.centerIn: parent
                        source: Theme.iconsPath + "chevron-down.svg"
                        sourceSize: Qt.size(16, 16)
                        rotation: 180
                        layer.enabled: true
                        layer.effect: MultiEffect {
                            colorization: 1.0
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
                            repeatTimer.isIncrement = true
                            nsf.adjustValue(1)
                            delayTimer.start()
                        }
                        onReleased: {
                            delayTimer.stop()
                            repeatTimer.stop()
                        }
                    }
                }

                Rectangle {
                    Layout.preferredWidth: 34
                    Layout.fillHeight: true
                    radius: 6
                    color: nsf.isDisabled ? "transparent" : (downMa.pressed ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.15) : Qt.hsva(Theme.surface.hsvHue, Math.min(1, Theme.surface.hsvSaturation), Math.min(1, Theme.surface.hsvValue + 0.06), 1))
                    border.color: nsf.isDisabled ? "transparent" : (downMa.containsMouse ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.35) : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.10))
                    border.width: 1

                    Image {
                        anchors.centerIn: parent
                        source: Theme.iconsPath + "chevron-down.svg"
                        sourceSize: Qt.size(16, 16)
                        rotation: 0
                        layer.enabled: true
                        layer.effect: MultiEffect {
                            colorization: 1.0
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
                            repeatTimer.isIncrement = false
                            nsf.adjustValue(-1)
                            delayTimer.start()
                        }
                        onReleased: {
                            delayTimer.stop()
                            repeatTimer.stop()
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
                font { pixelSize: 11; family: Theme.fontFamily }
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

            width: parent ? parent.width : implicitWidth
            spacing: 6

            readonly property bool isAutoLocked: ef.moduleId === "wallpaper" && ef.entry && ef.entry.key === "direction" && WallpaperConfig.autoVertical

            readonly property string val: {
                if (!ef.entry) return ""
                if (isAutoLocked) return WallpaperConfig.effectiveAxis
                var v = ConfigRegistry.getValue(ef.moduleId, ef.entry.key)
                return v === undefined ? (ef.entry.default ?? "") : v
            }

            Text {
                text: {
                    if (!ef.entry) return ""
                    if (ef.isAutoLocked) {
                        return I18n.t("config.wallpaper.direction_auto", "Dirección automática")
                    }
                    return root.formatFieldLabel(ef.entry)
                }
                color: Theme.text
                font { pixelSize: 13; family: Theme.fontFamily }
            }

            Rectangle {
                id: enumContainer
                Layout.fillWidth: true
                implicitHeight: 32
                radius: 10
                color: Qt.hsva(Theme.surface.hsvHue, Theme.surface.hsvSaturation, Theme.surface.hsvValue + 0.04, 1.0)
                border.color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.08)
                border.width: 1

                // Array para guardar las referencias de coordenadas de cada segmento
                property var segmentRefs: []

                readonly property int activeIndex: {
                    var vals = ef.entry ? (ef.entry.values || []) : []
                    return vals.indexOf(ef.val)
                }

                property bool isLoaded: false
                property bool enableAnimation: false

                onActiveIndexChanged: {
                    if (isLoaded) {
                        enableAnimation = true
                        animTimer.restart()
                    }
                }

                Timer {
                    id: animTimer
                    interval: 350
                    repeat: false
                    onTriggered: enumContainer.enableAnimation = false
                }

                Component.onCompleted: {
                    Qt.callLater(function() {
                        enumContainer.isLoaded = true
                    })
                }

                // Cápsula activa flotante con transiciones OutBack elásticas
                Rectangle {
                    id: activeIndicator
                    z: 1
                    height: parent.height - 4
                    radius: 8
                    anchors.verticalCenter: parent.verticalCenter
                    color: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.14)
                    border.color: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.25)
                    border.width: 1

                    readonly property var activeRef: enumContainer.segmentRefs[enumContainer.activeIndex] ?? null

                    // Coordenadas locales reactivas mapeadas (enumRow.x es 2 por los márgenes)
                    x: activeRef ? activeRef.x + enumRow.x : 2
                    width: activeRef ? activeRef.width : 0

                    Behavior on x {
                        enabled: enumContainer.enableAnimation
                        NumberAnimation { duration: 240; easing.type: Easing.OutBack }
                    }
                    Behavior on width {
                        enabled: enumContainer.enableAnimation
                        NumberAnimation { duration: 180; easing.type: Easing.OutBack }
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
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            color: "transparent"

                            readonly property bool selected: modelData === ef.val
                            readonly property bool disabled: {
                                var dv = ef.entry ? (ef.entry.disabledValues || []) : []
                                return dv.indexOf(modelData) !== -1
                            }

                            Component.onCompleted: {
                                var refs = enumContainer.segmentRefs.slice()
                                refs[index] = segmentBtn
                                enumContainer.segmentRefs = refs
                            }

                            Item {
                                id: segmentTextClip
                                anchors {
                                    left: parent.left
                                    right: parent.right
                                    verticalCenter: parent.verticalCenter
                                    leftMargin: 6
                                    rightMargin: 6
                                }
                                height: parent.height
                                clip: true

                                readonly property bool overflows: segmentLbl.implicitWidth > width
                                readonly property real gap: 24
                                readonly property real stride: segmentLbl.implicitWidth + gap
                                property real offset: 0

                                SequentialAnimation on offset {
                                    running: segmentTextClip.overflows
                                    loops: Animation.Infinite
                                    PauseAnimation { duration: 1500 }
                                    NumberAnimation {
                                        from: 0; to: -segmentTextClip.stride
                                        duration: segmentTextClip.stride * 16
                                        easing.type: Easing.Linear
                                    }
                                }

                                Text {
                                    id: segmentLbl
                                    x: segmentTextClip.overflows ? segmentTextClip.offset : (parent.width - implicitWidth) / 2
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: {
                                        var lbls = ef.entry ? (ef.entry.labels || []) : []
                                        return (index < lbls.length) ? lbls[index] : modelData
                                    }
                                    color: segmentBtn.selected
                                        ? Theme.accent
                                        : (segmentBtn.disabled ? Qt.hsva(Theme.muted.hsvHue, Theme.muted.hsvSaturation, Theme.muted.hsvValue, 0.45) : Theme.muted)
                                    font { pixelSize: 11; bold: segmentBtn.selected; family: Theme.fontFamily }
                                    Behavior on color { ColorAnimation { duration: 120 } }
                                    onTextChanged: segmentTextClip.offset = 0
                                }

                                Text {
                                    x: segmentTextClip.offset + segmentTextClip.stride
                                    anchors.verticalCenter: parent.verticalCenter
                                    visible: segmentTextClip.overflows
                                    text: segmentLbl.text
                                    color: segmentLbl.color
                                    font: segmentLbl.font
                                }
                            }

                            MouseArea {
                                anchors.fill: parent
                                cursorShape: ef.isAutoLocked ? Qt.ArrowCursor : (segmentBtn.disabled ? Qt.ForbiddenCursor : Qt.PointingHandCursor)
                                enabled: !ef.isAutoLocked && !segmentBtn.disabled
                                onClicked: {
                                    if (ef.entry) {
                                        ConfigRegistry.setValue(ef.moduleId, ef.entry.key, modelData)
                                    }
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
                font { pixelSize: 11; family: Theme.fontFamily }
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

            width: parent ? parent.width : implicitWidth
            spacing: 4

            readonly property string val: {
                if (!cbf.entry) return ""
                var v = ConfigRegistry.getValue(cbf.moduleId, cbf.entry.key)
                return v === undefined ? (cbf.entry.default ?? "") : v
            }

            readonly property var values: cbf.entry ? (cbf.entry.values || []) : []
            readonly property var labels: cbf.entry ? (cbf.entry.labels || []) : []

            function getActiveLabel() {
                var idx = values.indexOf(val)
                if (idx !== -1 && idx < labels.length) {
                    return labels[idx]
                }
                return val
            }

            Text {
                text: cbf.entry ? root.formatFieldLabel(cbf.entry) : ""
                color: Theme.muted
                font { pixelSize: 11; family: Theme.fontFamily; capitalization: Font.AllUppercase; letterSpacing: 0.8 }
            }

            Rectangle {
                id: mainBtn
                Layout.fillWidth: true
                implicitHeight: 38
                radius: 8
                color: hov.hovered
                    ? Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.08)
                    : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.04)
                border.color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.1)
                border.width: 1
                Behavior on color { ColorAnimation { duration: 100 } }

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 12
                    anchors.rightMargin: 12
                    
                    Text {
                        Layout.fillWidth: true
                        text: cbf.getActiveLabel()
                        color: Theme.text
                        font { family: Theme.fontFamily; pixelSize: 13 }
                        elide: Text.ElideRight
                    }

                    Image {
                        width: 14; height: 14
                        sourceSize: Qt.size(14, 14)
                        source: Theme.iconsPath + "chevron-down.svg"
                        rotation: cbf.menuOpen ? 180 : 0
                        Behavior on rotation { NumberAnimation { duration: 150; easing.type: Easing.InOutQuad } }
                        layer.enabled: true
                        layer.effect: MultiEffect { colorization: 1.0; colorizationColor: Theme.muted }
                    }
                }

                HoverHandler { id: hov }
                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: cbf.menuOpen = !cbf.menuOpen
                }
            }

            Rectangle {
                Layout.fillWidth: true
                clip: true
                Layout.preferredHeight: cbf.menuOpen ? Math.min(180, listContent.implicitHeight) : 0
                Behavior on Layout.preferredHeight { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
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

                    ScrollBar.vertical: ScrollBar {
                        policy: ScrollBar.AlwaysOn
                        visible: size < 1.0
                        contentItem: Rectangle {
                            implicitWidth: 6; radius: 3
                            color: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.6)
                        }
                    }

                    ColumnLayout {
                        id: listContent
                        width: parent.width - 12
                        spacing: 0

                        Repeater {
                            model: cbf.values
                            delegate: Rectangle {
                                Layout.preferredHeight: 34
                                Layout.fillWidth: true
                                color: itemMA.containsMouse
                                    ? Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.08)
                                    : "transparent"

                                Text {
                                    anchors.fill: parent
                                    anchors.leftMargin: 12
                                    verticalAlignment: Text.AlignVCenter
                                    text: {
                                        var idx = index
                                        if (idx < cbf.labels.length) return cbf.labels[idx]
                                        return modelData
                                    }
                                    color: Theme.text
                                    font { family: Theme.fontFamily; pixelSize: 13 }
                                    elide: Text.ElideRight
                                }

                                Rectangle {
                                    anchors.right: parent.right
                                    anchors.rightMargin: 12
                                    anchors.verticalCenter: parent.verticalCenter
                                    width: 8; height: 8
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
                                        ConfigRegistry.setValue(cbf.moduleId, cbf.entry.key, modelData)
                                        cbf.menuOpen = false
                                    }
                                }
                            }
                        }
                    }
                }
            }

            Text {
                visible: text !== ""
                text: cbf.entry ? (cbf.entry.help || cbf.entry.comment || "") : ""
                color: Theme.muted
                Layout.fillWidth: true
                wrapMode: Text.WordWrap
                font { pixelSize: 11; family: Theme.fontFamily }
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

            width: parent ? parent.width : implicitWidth
            spacing: 4

            readonly property string val: {
                if (!sf.entry) return ""
                var v = ConfigRegistry.getValue(sf.moduleId, sf.entry.key)
                return v === undefined ? (sf.entry.default ?? "") : v
            }

            // Sincroniza el TextInput cuando el valor externo cambia
            // (ej. editor externo modificó el .conf).
            onValChanged: if (input.text !== val) input.text = val

            Text {
                text: sf.entry ? root.formatFieldLabel(sf.entry) : ""
                color: Theme.muted
                font { pixelSize: 11; family: Theme.fontFamily; capitalization: Font.AllUppercase; letterSpacing: 0.8 }
            }

            Rectangle {
                id: inputWrapper
                Layout.fillWidth: true; implicitHeight: 36; radius: 10
                color: Qt.hsva(Theme.surface.hsvHue,
                               Math.min(1, Theme.surface.hsvSaturation),
                               Math.min(1, Theme.surface.hsvValue + 0.04), 1)
                border.color: input.activeFocus
                    ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.65)
                    : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.12)
                border.width: 1
                Behavior on border.color { ColorAnimation { duration: 150 } }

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
                        font { pixelSize: 12; family: Theme.fontFamily }
                        clip: true
                        selectionColor: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.35)
                        selectedTextColor: Theme.text
                        onEditingFinished: {
                            if (sf.entry) {
                                ConfigRegistry.setValue(sf.moduleId, sf.entry.key, text)
                            }
                        }
                        cursorDelegate: Component {
                            Rectangle {
                                width: 2.5; radius: 1.25
                                color: Theme.accent
                            }
                        }
                    }

                    // Botón borrar (✕)
                    Rectangle {
                        visible: input.text !== ""
                        width: 18; height: 18; radius: 9
                        color: xHov.containsMouse
                            ? Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.15)
                            : "transparent"
                        Behavior on color { ColorAnimation { duration: 100 } }
                        HoverHandler { id: xHov }
                        Text {
                            anchors.centerIn: parent
                            text: "✕"
                            color: Theme.muted
                            font.pixelSize: 10
                        }
                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                input.text = ""
                                if (sf.entry) {
                                    ConfigRegistry.setValue(sf.moduleId, sf.entry.key, "")
                                }
                            }
                        }
                    }
                }
            }

            Text {
                visible: text !== ""
                text: sf.entry ? (sf.entry.help || "") : ""
                color: Theme.muted
                Layout.fillWidth: true
                wrapMode: Text.WordWrap
                font { pixelSize: 11; family: Theme.fontFamily }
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

            width: parent ? parent.width : implicitWidth
            spacing: 6

            readonly property var val: {
                if (!lf.entry) return []
                var v = ConfigRegistry.getValue(lf.moduleId, lf.entry.key)
                return v === undefined ? (lf.entry.default ?? []) : v
            }

            // Función auxiliar para añadir un elemento
            function addItem() {
                var txt = input.text.trim()
                if (txt === "") return
                var currentVal = Array.from(lf.val)
                currentVal.push(txt)
                ConfigRegistry.setValue(lf.moduleId, lf.entry.key, currentVal)
                input.text = ""
            }

            // Etiqueta del título
            Text {
                text: lf.entry ? root.formatFieldLabel(lf.entry) : ""
                color: Theme.muted
                font { pixelSize: 11; family: Theme.fontFamily; capitalization: Font.AllUppercase; letterSpacing: 0.8 }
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
                    color: Qt.hsva(Theme.surface.hsvHue,
                                   Math.min(1, Theme.surface.hsvSaturation),
                                   Math.min(1, Theme.surface.hsvValue + 0.06), 1)
                    border.color: input.activeFocus
                        ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.55)
                        : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.10)
                    border.width: 1
                    Behavior on border.color { ColorAnimation { duration: 120 } }

                    TextInput {
                        id: input
                        anchors { fill: parent; leftMargin: 10; rightMargin: 10 }
                        verticalAlignment: TextInput.AlignVCenter
                        color: Theme.text
                        font { pixelSize: 12; family: Theme.fontFamily }
                        clip: true
                        selectionColor: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.38)
                        selectedTextColor: Theme.text
                        onAccepted: lf.addItem()
                    }

                    Text {
                        text: I18n.t("config.schema.enter_list_item", "Escribe un elemento y presiona +...")
                        color: Theme.muted
                        font { pixelSize: 12; family: Theme.fontFamily; italic: true }
                        anchors { fill: parent; leftMargin: 10; rightMargin: 10 }
                        verticalAlignment: Text.AlignVCenter
                        visible: input.text === "" && !input.activeFocus
                    }
                }

                // Botón + (Añadir)
                Rectangle {
                    Layout.preferredWidth: 34
                    Layout.fillHeight: true
                    radius: 8
                    color: addMa.pressed
                        ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.15)
                        : (addHov.hovered
                           ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.08)
                           : Qt.hsva(Theme.surface.hsvHue, Math.min(1, Theme.surface.hsvSaturation), Math.min(1, Theme.surface.hsvValue + 0.03), 1))
                    border.color: addHov.hovered
                        ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.35)
                        : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.10)
                    border.width: 1
                    Behavior on color { ColorAnimation { duration: 100 } }
                    Behavior on border.color { ColorAnimation { duration: 100 } }

                    HoverHandler { id: addHov }

                    Image {
                        anchors.centerIn: parent
                        source: Theme.iconsPath + "add.svg"
                        sourceSize: Qt.size(16, 16)
                        layer.enabled: true
                        layer.effect: MultiEffect {
                            colorization: 1.0
                            colorizationColor: addHov.hovered ? Theme.accent : Theme.muted
                        }
                    }

                    MouseArea {
                        id: addMa
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: lf.addItem()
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
                        opacity: lf.draggingIndex === index ? 0.85 : 1.0

                        Component.onDestruction: {
                            if (lf.draggingIndex === index) {
                                lf.draggingIndex = -1
                                root.isDragging = false
                            }
                        }

                        transform: Translate {
                            y: {
                                if (lf.draggingIndex === -1) return 0
                                if (index === lf.draggingIndex) return lf.draggedYOffset
                                var targetIdx = lf.draggingIndex + Math.round(lf.draggedYOffset / lf.rowTotalHeight)
                                targetIdx = Math.max(0, Math.min(lf.val.length - 1, targetIdx))
                                if (lf.draggedYOffset > 0) {
                                    if (index > lf.draggingIndex && index <= targetIdx) return -lf.rowTotalHeight
                                } else if (lf.draggedYOffset < 0) {
                                    if (index < lf.draggingIndex && index >= targetIdx) return lf.rowTotalHeight
                                }
                                return 0
                            }
                            Behavior on y {
                                enabled: lf.draggingIndex !== -1 && index !== lf.draggingIndex
                                NumberAnimation { duration: 150; easing.type: Easing.OutQuad }
                            }
                        }

                        // Contenedor de la celda del elemento
                        Rectangle {
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            radius: 8
                            color: Qt.hsva(Theme.surface.hsvHue,
                                           Math.min(1, Theme.surface.hsvSaturation),
                                           Math.min(1, Theme.surface.hsvValue + 0.03), 1)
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
                                    layer.effect: MultiEffect {
                                        colorization: 1.0
                                        colorizationColor: dragMa.pressed ? Theme.accent : Theme.muted
                                    }

                                    MouseArea {
                                        id: dragMa
                                        anchors.centerIn: parent
                                        width: 30
                                        height: 30
                                        cursorShape: Qt.SizeAllCursor
                                        
                                        property real pressYInContainer: 0
                                        
                                        onPressed: (mouse) => {
                                            pressYInContainer = mapToItem(listContainer, mouse.x, mouse.y).y
                                            lf.draggingIndex = index
                                            lf.draggedYOffset = 0
                                            root.isDragging = true
                                        }
                                        
                                        onPositionChanged: (mouse) => {
                                            if (lf.draggingIndex === index) {
                                                var currentY = mapToItem(listContainer, mouse.x, mouse.y).y
                                                lf.draggedYOffset = currentY - pressYInContainer
                                            }
                                        }
                                        
                                        onReleased: {
                                            if (lf.draggingIndex === index) {
                                                var targetIdx = lf.draggingIndex + Math.round(lf.draggedYOffset / lf.rowTotalHeight)
                                                targetIdx = Math.max(0, Math.min(lf.val.length - 1, targetIdx))
                                                if (targetIdx !== lf.draggingIndex) {
                                                    var currentVal = Array.from(lf.val)
                                                    var element = currentVal.splice(lf.draggingIndex, 1)[0]
                                                    currentVal.splice(targetIdx, 0, element)
                                                    ConfigRegistry.setValue(lf.moduleId, lf.entry.key, currentVal)
                                                }
                                                lf.draggingIndex = -1
                                                lf.draggedYOffset = 0
                                                root.isDragging = false
                                            }
                                        }

                                        onCanceled: {
                                            if (lf.draggingIndex === index) {
                                                lf.draggingIndex = -1
                                                lf.draggedYOffset = 0
                                                root.isDragging = false
                                            }
                                        }
                                    }
                                }

                                // Nombre del elemento
                                Text {
                                    text: modelData
                                    color: Theme.text
                                    font { pixelSize: 12; family: Theme.fontFamily }
                                    Layout.fillWidth: true
                                    verticalAlignment: Text.AlignVCenter
                                    elide: Text.ElideRight
                                }
                            }
                        }

                        // Botón de eliminar (X) separado
                        Rectangle {
                            Layout.preferredWidth: 34
                            Layout.fillHeight: true
                            radius: 8
                            color: delMa.pressed
                                ? Qt.hsva(Theme.error.hsvHue, Theme.error.hsvSaturation, Theme.error.hsvValue, 0.15)
                                : (delHov.hovered
                                   ? Qt.hsva(Theme.error.hsvHue, Theme.error.hsvSaturation, Theme.error.hsvValue, 0.08)
                                   : Qt.hsva(Theme.surface.hsvHue, Math.min(1, Theme.surface.hsvSaturation), Math.min(1, Theme.surface.hsvValue + 0.03), 1))
                            border.color: delHov.hovered
                                ? Qt.hsva(Theme.error.hsvHue, Theme.error.hsvSaturation, Theme.error.hsvValue, 0.35)
                                : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.10)
                            border.width: 1
                            Behavior on color { ColorAnimation { duration: 100 } }
                            Behavior on border.color { ColorAnimation { duration: 100 } }

                            HoverHandler { id: delHov }

                            Image {
                                anchors.centerIn: parent
                                source: Theme.iconsPath + "close.svg"
                                sourceSize: Qt.size(16, 16)
                                layer.enabled: true
                                layer.effect: MultiEffect {
                                    colorization: 1.0
                                    colorizationColor: delHov.hovered ? Theme.error : Theme.muted
                                }
                            }

                            MouseArea {
                                id: delMa
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    var currentVal = Array.from(lf.val)
                                    currentVal.splice(index, 1) // Remueve el elemento de la lista por índice
                                    ConfigRegistry.setValue(lf.moduleId, lf.entry.key, currentVal)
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
                font { pixelSize: 11; family: Theme.fontFamily }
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
            font { pixelSize: 12; family: "Monospace" }
        }
    }

    // ── Selector de Color Reutilizable (Popup Global) ────────────────────
    Item {
        id: colorPickerPopup
        anchors.fill: parent
        visible: false
        z: 9999

        property string activeModuleId: ""
        property string activeKey: ""
        property string activeLabel: ""
        property real currentHue: 0.0
        property real currentSaturation: 0.0
        property real currentValue: 0.0
        property bool _syncing: false

        function open(moduleId, key, label) {
            activeModuleId = moduleId;
            activeKey = key;
            activeLabel = label;
            
            var hex = ConfigRegistry.getValue(moduleId, key) || "#ffffff";
            var c = Qt.color(hex);
            _syncing = true;
            currentHue = c.hsvHue !== -1 ? c.hsvHue : 0.0;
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
            if (_syncing) return;
            _syncing = true;
            var c = Qt.hsva(currentHue, currentSaturation, currentValue, 1.0);
            var hex = c.toString();
            ConfigRegistry.setValue(activeModuleId, activeKey, hex);
            hexInputText.text = hex;
            _syncing = false;
        }

        function updateFromHex(hex) {
            if (_syncing) return;
            var clean = hex.trim();
            if (clean.match(/^#[0-9A-Fa-f]{6}$/) || clean.match(/^#[0-9A-Fa-f]{8}$/)) {
                _syncing = true;
                var c = Qt.color(clean);
                currentHue = c.hsvHue !== -1 ? c.hsvHue : 0.0;
                currentSaturation = c.hsvSaturation;
                currentValue = c.hsvValue;
                ConfigRegistry.setValue(activeModuleId, activeKey, clean);
                _syncing = false;
            }
        }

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
            color: Qt.hsva(Theme.surface.hsvHue, Theme.surface.hsvSaturation, Theme.surface.hsvValue + 0.02, 1.0)
            border.color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.12)
            border.width: 1

            layer.enabled: true
            layer.effect: MultiEffect {
                shadowEnabled: true
                shadowColor: "#80000000"
                shadowBlur: 0.6
                shadowVerticalOffset: 6
            }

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
                        font { pixelSize: 14; bold: true; family: Theme.fontFamily }
                        Layout.fillWidth: true
                    }

                    Rectangle {
                        width: 32; height: 32; radius: 16
                        color: closeHover.hovered ? Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.1) : "transparent"
                        Behavior on color { ColorAnimation { duration: 100 } }
                        HoverHandler { id: closeHover }
                        Image {
                            anchors.centerIn: parent
                            source: Theme.iconsPath + "close.svg"
                            sourceSize: Qt.size(16, 16)
                            layer.enabled: true
                            layer.effect: MultiEffect {
                                colorization: 1.0
                                colorizationColor: Theme.muted
                            }
                        }
                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: colorPickerPopup.close()
                        }
                    }
                }

                // Vista previa + Input Hex
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 16

                    Rectangle {
                        width: 54; height: 54; radius: 27
                        color: Qt.hsva(colorPickerPopup.currentHue, colorPickerPopup.currentSaturation, colorPickerPopup.currentValue, 1.0)
                        border.color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.15)
                        border.width: 1
                    }

                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 4

                        Text {
                            text: I18n.t("config.theme.hex_code", "Código Hex")
                            color: Theme.muted
                            font { pixelSize: 10; bold: true; family: Theme.fontFamily }
                        }

                        Rectangle {
                            Layout.fillWidth: true; height: 32; radius: 6
                            color: Qt.hsva(Theme.surface.hsvHue, Theme.surface.hsvSaturation, Theme.surface.hsvValue - 0.04, 1.0)
                            border.color: hexInputHover.hovered ? Theme.accent : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.1)
                            border.width: 1
                            HoverHandler { id: hexInputHover }
                            TextInput {
                                id: hexInputText
                                anchors.fill: parent
                                anchors.leftMargin: 10; anchors.rightMargin: 10
                                color: Theme.text
                                font { pixelSize: 12; family: "Monospace" }
                                verticalAlignment: TextInput.AlignVCenter
                                selectByMouse: true
                                selectionColor: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.38)
                                selectedTextColor: Theme.text
                                onTextChanged: colorPickerPopup.updateFromHex(text)
                                cursorDelegate: Component {
                                    Rectangle {
                                        width: 3; radius: 1.5
                                        color: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.65)
                                    }
                                }
                            }
                        }
                    }
                }

                // Divisor
                Rectangle {
                    Layout.fillWidth: true; height: 1
                    color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.08)
                }

                // Sliders de control (Tono, Saturación, Brillo)
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 12

                    // 1. Tono (Hue)
                    ColumnLayout {
                        Layout.fillWidth: true; spacing: 4
                        Text { text: I18n.t("config.theme.hue", "Tono (Hue)"); color: Theme.muted; font { pixelSize: 11; family: Theme.fontFamily } }
                        Item {
                            height: 12; Layout.fillWidth: true
                            Rectangle {
                                anchors.fill: parent; radius: 6
                                gradient: Gradient {
                                    orientation: Gradient.Horizontal
                                    GradientStop { position: 0.0; color: "#FF0000" }
                                    GradientStop { position: 0.17; color: "#FFFF00" }
                                    GradientStop { position: 0.33; color: "#00FF00" }
                                    GradientStop { position: 0.5; color: "#00FFFF" }
                                    GradientStop { position: 0.67; color: "#0000FF" }
                                    GradientStop { position: 0.83; color: "#FF00FF" }
                                    GradientStop { position: 1.0; color: "#FF0000" }
                                }
                            }
                            Rectangle {
                                x: colorPickerPopup.currentHue * (parent.width - width)
                                y: (parent.height - height) / 2
                                width: 18; height: 18; radius: 9
                                color: Qt.hsva(colorPickerPopup.currentHue, 1.0, 1.0, 1.0)
                                border.color: "#FFFFFF"; border.width: 2
                                layer.enabled: true; layer.effect: MultiEffect { shadowEnabled: true; shadowBlur: 0.3 }
                            }
                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                function updateValue(mouse) {
                                    colorPickerPopup.currentHue = Math.max(0, Math.min(1.0, mouse.x / width));
                                    colorPickerPopup.updateFromHSV();
                                }
                                onPressed: updateValue(mouse)
                                onPositionChanged: if (pressed) updateValue(mouse)
                            }
                        }
                    }

                    // 2. Saturación
                    ColumnLayout {
                        Layout.fillWidth: true; spacing: 4
                        Text { text: I18n.t("config.theme.saturation", "Saturación"); color: Theme.muted; font { pixelSize: 11; family: Theme.fontFamily } }
                        Item {
                            height: 12; Layout.fillWidth: true
                            Rectangle {
                                anchors.fill: parent; radius: 6
                                gradient: Gradient {
                                    orientation: Gradient.Horizontal
                                    GradientStop { position: 0.0; color: "#FFFFFF" }
                                    GradientStop { position: 1.0; color: Qt.hsva(colorPickerPopup.currentHue, 1.0, 1.0, 1.0) }
                                }
                            }
                            Rectangle {
                                x: colorPickerPopup.currentSaturation * (parent.width - width)
                                y: (parent.height - height) / 2
                                width: 18; height: 18; radius: 9
                                color: Qt.hsva(colorPickerPopup.currentHue, colorPickerPopup.currentSaturation, 1.0, 1.0)
                                border.color: "#FFFFFF"; border.width: 2
                                layer.enabled: true; layer.effect: MultiEffect { shadowEnabled: true; shadowBlur: 0.3 }
                            }
                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                function updateValue(mouse) {
                                    colorPickerPopup.currentSaturation = Math.max(0, Math.min(1.0, mouse.x / width));
                                    colorPickerPopup.updateFromHSV();
                                }
                                onPressed: updateValue(mouse)
                                onPositionChanged: if (pressed) updateValue(mouse)
                            }
                        }
                    }

                    // 3. Brillo (Value)
                    ColumnLayout {
                        Layout.fillWidth: true; spacing: 4
                        Text { text: I18n.t("config.theme.brightness", "Brillo"); color: Theme.muted; font { pixelSize: 11; family: Theme.fontFamily } }
                        Item {
                            height: 12; Layout.fillWidth: true
                            Rectangle {
                                anchors.fill: parent; radius: 6
                                gradient: Gradient {
                                    orientation: Gradient.Horizontal
                                    GradientStop { position: 0.0; color: "#000000" }
                                    GradientStop { position: 1.0; color: Qt.hsva(colorPickerPopup.currentHue, colorPickerPopup.currentSaturation, 1.0, 1.0) }
                                }
                            }
                            Rectangle {
                                x: colorPickerPopup.currentValue * (parent.width - width)
                                y: (parent.height - height) / 2
                                width: 18; height: 18; radius: 9
                                color: Qt.hsva(colorPickerPopup.currentHue, colorPickerPopup.currentSaturation, colorPickerPopup.currentValue, 1.0)
                                border.color: "#FFFFFF"; border.width: 2
                                layer.enabled: true; layer.effect: MultiEffect { shadowEnabled: true; shadowBlur: 0.3 }
                            }
                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                function updateValue(mouse) {
                                    colorPickerPopup.currentValue = Math.max(0, Math.min(1.0, mouse.x / width));
                                    colorPickerPopup.updateFromHSV();
                                }
                                onPressed: updateValue(mouse)
                                onPositionChanged: if (pressed) updateValue(mouse)
                            }
                        }
                    }
                }

                Item { Layout.fillWidth: true; height: 2 }

                // Footer: Botón de Aceptar
                Rectangle {
                    Layout.fillWidth: true; height: 34; radius: 8
                    color: acceptHover.hovered ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue + 0.05, 1.0) : Theme.accent
                    HoverHandler { id: acceptHover }
                    Text {
                        anchors.centerIn: parent
                        text: I18n.t("config.theme.accept", "Aceptar")
                        color: "#FFFFFF"
                        font { pixelSize: 12; bold: true; family: Theme.fontFamily }
                    }
                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: colorPickerPopup.close()
                    }
                }
            }
        }
    }
}
