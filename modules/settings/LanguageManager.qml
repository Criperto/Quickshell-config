// LanguageManager.qml — vista del módulo "Idioma" (Sistema).
//
// Lista y cambia:
// 1. Idioma de la interfaz de Quickshell (availableLanguages desde meta.json)
// 2. Idioma del sistema (descomenta en /etc/locale.gen y actualiza /etc/locale.conf)
// 3. Distribución del teclado de Hyprland (en input.lua)
//
// Usa sudo -A para cambiar archivos de sistema de forma segura.

import "."

import QtQuick
import QtQuick.Controls
import QtQuick.Effects
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Widgets
import quickshell 1.0

Item {
    id: root
    width: parent ? parent.width : 0
    height: parent ? parent.height : 0

    // ── Estado ──────────────────────────────────────────────────────────
    property string pendingLanguage: I18n.currentLanguage
    property string activeSystemLocale: ""
    property string pendingSystemLocale: ""
    property var activeKeyboardLayouts: []
    property var pendingKeyboardLayouts: []
    property string activeKeyboardModel: ""
    property string pendingKeyboardModel: ""
    property var activeKeyboardVariants: []
    property var pendingKeyboardVariants: []

    property bool uiLangMenuOpen: false
    property bool sysLangMenuOpen: false
    property string sysLangSearchText: ""
    property bool commonKbdMenuOpen: false
    property string selectedCommonKbdCode: ""
    property bool modelMenuOpen: false
    property string modelSearchText: ""
    property int activeVariantMenuIndex: -1
    property Item activeVariantBtn: null

    property string statusMessage: ""
    property bool statusIsError: false

    readonly property string baseConfigDir: {
        var p = Quickshell.shellDir ? Quickshell.shellDir.toString().replace("file://", "") : "";
        while (p.endsWith("/Singletons") || p.endsWith("/notes") || p.endsWith("/modules/settings") || p.endsWith("/modules")) {
            p = p.substring(0, p.lastIndexOf("/"));
        }
        return p || (Quickshell.env("HOME") + "/.config/quickshell");
    }
    readonly property string spellDictScriptPath: baseConfigDir + "/scripts/spell-dict.py"
    readonly property string portalFilePickerScriptPath: baseConfigDir + "/scripts/portal-filepicker.py"

    property string spellInstallingCode: ""
    property int spellInstallProgress: 0
    property string spellInstallStage: ""
    property string spellDictSearchText: ""

    Process {
        id: spellInstallProc
        running: false
        stdout: SplitParser {
            splitMarker: "\n"
            onRead: (line) => {
                var cleaned = line.trim();
                if (!cleaned) return;
                try {
                    var data = JSON.parse(cleaned);
                    if (data.status === "progress" && data.progress !== undefined) {
                        root.spellInstallProgress = data.progress;
                        root.spellInstallStage = data.stage || "";
                    } else if (data.status === "installed") {
                        root.spellInstallProgress = 100;
                    } else if (data.status === "error") {
                        root.statusMessage = data.message || "Error al instalar diccionario";
                        root.statusIsError = true;
                    }
                } catch (e) {}
            }
        }
        stderr: SplitParser {
            splitMarker: "\n"
            onRead: (line) => {
                console.warn("[SpellInstall stderr]", line);
            }
        }
        onExited: (code) => {
            var target = root.spellInstallingCode;
            root.spellInstallingCode = "";
            root.spellInstallProgress = 0;
            root.spellInstallStage = "";
            if (code === 0) {
                if (typeof SpellService !== "undefined") {
                    SpellService.refreshDicts();
                }
                root.statusMessage = I18n.t("config.language.spell_installed", "Diccionario instalado");
                root.statusIsError = false;
            } else if (!root.statusIsError) {
                root.statusMessage = "Fallo al instalar diccionario (" + target + ")";
                root.statusIsError = true;
            }
        }
    }

    Process {
        id: spellRemoveProc
        running: false
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    var data = JSON.parse(text);
                    if (data.reason === "system_dict") {
                        root.statusMessage = data.message;
                        root.statusIsError = true;
                    }
                } catch (e) {}
            }
        }
        onExited: (code) => {
            if (code === 0 && !root.statusIsError) {
                if (typeof SpellService !== "undefined") {
                    SpellService.refreshDicts();
                }
                root.statusMessage = "Diccionario quitado";
                root.statusIsError = false;
            }
        }
    }

    Process {
        id: spellImportProc
        running: false
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    var data = JSON.parse(text);
                    if (data.status === "imported") {
                        if (typeof SpellService !== "undefined") {
                            SpellService.refreshDicts();
                        }
                        root.statusMessage = "Diccionario importado: " + (data.codes ? data.codes.join(", ") : "");
                        root.statusIsError = false;
                    } else if (data.status === "error") {
                        root.statusMessage = data.message || "Error al importar diccionario";
                        root.statusIsError = true;
                    }
                } catch (e) {
                    console.warn("[SpellImport] Parse error:", e);
                }
            }
        }
        onExited: (code) => {
            if (code !== 0 && !root.statusIsError) {
                root.statusMessage = "Error al procesar archivo de diccionario";
                root.statusIsError = true;
            }
        }
    }

    Process {
        id: dictPickerProc
        command: [
            "python3", "-B", root.portalFilePickerScriptPath,
            "--title", "Importar diccionario (.dic, .aff, .oxt, .zip)",
            "--filter", "Diccionarios Hunspell (*.dic, *.aff, *.oxt, *.zip):*.dic:*.aff:*.oxt:*.zip"
        ]
        running: false
        stdout: SplitParser {
            splitMarker: "\n"
            onRead: (line) => {
                var p = line.trim();
                if (p) {
                    spellImportProc.command = ["python3", "-B", root.spellDictScriptPath, "import", p];
                    spellImportProc.running = true;
                }
            }
        }
    }

    onStatusMessageChanged: {
        if (statusMessage !== "") {
            statusText.opacity = 1
            statusTimer.stop()
            if (!isApplying) {
                statusTimer.restart()
            }
        } else {
            statusText.opacity = 0
        }
    }

    Timer {
        id: statusTimer
        interval: 3000
        repeat: false
        onTriggered: {
            statusText.opacity = 0
        }
    }

    readonly property bool hasKbdChanges: {
        if (activeKeyboardLayouts.length !== pendingKeyboardLayouts.length) return true
        for (var i = 0; i < activeKeyboardLayouts.length; i++) {
            if (activeKeyboardLayouts[i] !== pendingKeyboardLayouts[i]) return true
        }
        if (activeKeyboardVariants.length !== pendingKeyboardVariants.length) return true
        for (var j = 0; j < activeKeyboardVariants.length; j++) {
            if (activeKeyboardVariants[j] !== pendingKeyboardVariants[j]) return true
        }
        if (activeKeyboardModel !== pendingKeyboardModel) return true
        return false
    }

    readonly property bool hasChanges: {
        var uiChanged = (pendingLanguage !== I18n.currentLanguage)
        var sysChanged = (pendingSystemLocale !== activeSystemLocale && pendingSystemLocale !== "")
        var kbdChanged = hasKbdChanges
        return uiChanged || sysChanged || kbdChanged
    }

    property bool uiLanguageChanging: false
    readonly property bool isApplying: sysLocaleApplyProcess.running || kbdLayoutApplyProcess.running || uiLanguageChanging

    Timer {
        id: uiLangApplyTimer
        interval: 800
        repeat: false
        onTriggered: {
            I18n.setLanguage(pendingLanguage)
            uiLanguageChanging = false
            statusMessage = I18n.t("config.language.ui_updated")
        }
    }

    function resetPending() {
        pendingLanguage = I18n.currentLanguage
        pendingSystemLocale = activeSystemLocale
        pendingKeyboardLayouts = activeKeyboardLayouts.slice()
        pendingKeyboardVariants = activeKeyboardVariants.slice()
        pendingKeyboardModel = activeKeyboardModel
        statusMessage = ""
        uiLanguageChanging = false
        uiLangApplyTimer.stop()
        activeVariantMenuIndex = -1
        modelMenuOpen = false
        activeVariantBtn = null
    }

    function applyPending() {
        statusMessage = I18n.t("config.language.applying_changes")
        statusIsError = false

        if (pendingLanguage !== I18n.currentLanguage) {
            uiLanguageChanging = true
            uiLangApplyTimer.start()
        }

        if (pendingSystemLocale !== activeSystemLocale && pendingSystemLocale !== "") {
            var charset = "UTF-8"
            for (var i = 0; i < systemLocalesModel.count; i++) {
                if (systemLocalesModel.get(i).locale === pendingSystemLocale) {
                    charset = systemLocalesModel.get(i).charset
                    break
                }
            }
            applySystemLocale(pendingSystemLocale, charset)
        }

        if (hasKbdChanges) {
            applyKbdLayouts(pendingKeyboardLayouts, pendingKeyboardVariants, pendingKeyboardModel)
        }
    }

    function getUiLangText(code) {
        for (var i = 0; i < I18n.availableLanguages.length; i++) {
            var lang = I18n.availableLanguages[i]
            if (lang.code === code) {
                return (lang.name || lang.code) + "  ·  " + (lang.nameEn || lang.code)
            }
        }
        return code
    }

    function addKbdLayout(code) {
        code = code.trim().toLowerCase()
        if (!code) return
        var newList = pendingKeyboardLayouts.slice()
        var newVars = pendingKeyboardVariants.slice()
        while (newVars.length < newList.length) newVars.push("")
        
        var idx = newList.indexOf(code)
        var existingVar = ""
        if (idx !== -1) {
            existingVar = newVars[idx]
            newList.splice(idx, 1)
            newVars.splice(idx, 1)
        }
        newList.unshift(code)
        newVars.unshift(existingVar)
        pendingKeyboardLayouts = newList
        pendingKeyboardVariants = newVars
    }

    function removeKbdLayout(index) {
        var newList = pendingKeyboardLayouts.slice()
        var newVars = pendingKeyboardVariants.slice()
        newList.splice(index, 1)
        newVars.splice(index, 1)
        pendingKeyboardLayouts = newList
        pendingKeyboardVariants = newVars
        if (activeVariantMenuIndex === index) {
            activeVariantMenuIndex = -1
        }
    }

    function reorderKbdLayout(fromIndex, toIndex) {
        var layouts = pendingKeyboardLayouts.slice()
        var variants = pendingKeyboardVariants.slice()
        while (variants.length < layouts.length) variants.push("")
        
        var layoutElement = layouts.splice(fromIndex, 1)[0]
        layouts.splice(toIndex, 0, layoutElement)
        
        var variantElement = variants.splice(fromIndex, 1)[0]
        variants.splice(toIndex, 0, variantElement)
        
        pendingKeyboardLayouts = layouts
        pendingKeyboardVariants = variants
    }

    function moveKbdLayout(index, direction) {
        var targetIndex = index + direction
        if (targetIndex >= 0 && targetIndex < pendingKeyboardLayouts.length) {
            reorderKbdLayout(index, targetIndex)
        }
    }

    // ── Backend / Procesos ──────────────────────────────────────────────
    ListModel {
        id: systemLocalesModel
    }

    property var commonKbdLayouts: [
        {"code": "us", "name": "Inglés (EE. UU.)"},
        {"code": "es", "name": "Español (España)"},
        {"code": "latam", "name": "Español (Latinoamérica)"},
        {"code": "br", "name": "Português (Brasil)"},
        {"code": "fr", "name": "Francés"},
        {"code": "de", "name": "Alemán"},
        {"code": "it", "name": "Italiano"},
        {"code": "pt", "name": "Português (Portugal)"},
        {"code": "ru", "name": "Ruso"},
        {"code": "gb", "name": "Inglés (Reino Unido)"}
    ]

    Process {
        id: localeGenLoader
        command: ["sh", "-c", "grep -E '^(#[a-z]|[a-z])' /etc/locale.gen | sed -E 's/^# *//' | sort -u"]
        running: true
        stdout: SplitParser {
            onRead: line => {
                var cleaned = line.trim()
                if (cleaned) {
                    var parts = cleaned.split(/\s+/)
                    var loc = parts[0]
                    var charset = parts[1] || "UTF-8"
                    var exists = false
                    for (var i = 0; i < systemLocalesModel.count; i++) {
                        if (systemLocalesModel.get(i).locale === loc) {
                            exists = true
                            break
                        }
                    }
                    if (!exists) {
                        systemLocalesModel.append({ "locale": loc, "charset": charset })
                    }
                }
            }
        }
    }

    Process {
        id: activeLocaleLoader
        command: ["sh", "-c", "grep '^LANG=' /etc/locale.conf | cut -d= -f2"]
        running: true
        stdout: SplitParser {
            onRead: line => {
                var lang = line.trim()
                if (lang) {
                    root.activeSystemLocale = lang
                    if (root.pendingSystemLocale === "") {
                        root.pendingSystemLocale = lang
                    }
                }
            }
        }
    }

    FileView {
        id: inputLuaFile
        path: Quickshell.env("HOME") + "/.config/hypr/input.lua"
        preload: true
        watchChanges: true
        onLoaded: parseKbdLayouts()
        onFileChanged: {
            reload()
            parseKbdLayouts()
        }
    }

    function parseKbdLayouts() {
        var content = inputLuaFile.text()
        
        // 1. Layouts
        var matchLayout = content.match(/kb_layout\s*=\s*\"([^\"]*)\"/)
        var layoutsList = []
        if (matchLayout) {
            var layoutsStr = matchLayout[1]
            layoutsList = layoutsStr ? layoutsStr.split(",").filter(function(x) { return x.trim() !== ""; }) : []
            activeKeyboardLayouts = layoutsList
        } else {
            activeKeyboardLayouts = []
        }

        // 2. Variants
        var matchVariant = content.match(/kb_variant\s*=\s*\"([^\"]*)\"/)
        var variantsList = []
        if (matchVariant) {
            var variantsStr = matchVariant[1]
            variantsList = variantsStr.split(",")
        }
        while (variantsList.length < layoutsList.length) {
            variantsList.push("")
        }
        if (variantsList.length > layoutsList.length) {
            variantsList = variantsList.slice(0, layoutsList.length)
        }
        activeKeyboardVariants = variantsList

        // 3. Model
        var matchModel = content.match(/kb_model\s*=\s*\"([^\"]*)\"/)
        var modelStr = matchModel ? matchModel[1].trim() : ""
        activeKeyboardModel = modelStr

        // Copy to pending if there are no pending changes
        if (pendingKeyboardLayouts.length === 0 || !hasKbdChanges) {
            pendingKeyboardLayouts = layoutsList.slice()
            pendingKeyboardVariants = variantsList.slice()
            pendingKeyboardModel = modelStr
        }
    }

    function applySystemLocale(locale, charset) {
        var cmd = "env SUDO_ASKPASS=\"" + Quickshell.env("HOME") + "/.config/quickshell/modules/polkit/asksudo\" sudo -A sh -c '"
                + "sed -i \"/^#\\s*" + locale + "\\s*" + charset + "/s/^#\\s*//\" /etc/locale.gen && "
                + "locale-gen && "
                + "echo \"LANG=" + locale + "\" > /etc/locale.conf"
                + "'"
        sysLocaleApplyProcess.command = ["sh", "-c", cmd]
        sysLocaleApplyProcess.running = true
    }

    Process {
        id: sysLocaleApplyProcess
        running: false
        onExited: (exitCode, exitStatus) => {
            if (exitCode === 0) {
                statusMessage = I18n.t("config.language.system_updated")
                statusIsError = false
                activeSystemLocale = pendingSystemLocale
                activeLocaleLoader.running = true
            } else {
                statusMessage = I18n.t("config.language.system_error")
                statusIsError = true
            }
        }
    }

    function applyKbdLayouts(layouts, variants, model) {
        var newLayoutsStr = layouts.join(",")
        var newVariantsStr = variants.slice(0, layouts.length).join(",")
        var newModelStr = model
        var cmd = "sed -i -E "
                + "-e 's/(kb_layout\\s*=\\s*\")[^\"]*(\")/\\1" + newLayoutsStr + "\\2/' "
                + "-e 's/(kb_variant\\s*=\\s*\")[^\"]*(\")/\\1" + newVariantsStr + "\\2/' "
                + "-e 's/(kb_model\\s*=\\s*\")[^\"]*(\")/\\1" + newModelStr + "\\2/' "
                + "\"" + Quickshell.env("HOME") + "/.config/hypr/input.lua\""
        kbdLayoutApplyProcess.command = ["sh", "-c", cmd]
        kbdLayoutApplyProcess.running = true
    }

    Process {
        id: kbdLayoutApplyProcess
        running: false
        onExited: (exitCode, exitStatus) => {
            if (exitCode === 0) {
                statusMessage = I18n.t("config.language.keyboard_updated")
                statusIsError = false
                activeKeyboardLayouts = pendingKeyboardLayouts.slice()
                activeKeyboardVariants = pendingKeyboardVariants.slice()
                activeKeyboardModel = pendingKeyboardModel
                inputLuaFile.reload()
            } else {
                statusMessage = I18n.t("config.language.keyboard_error")
                statusIsError = true
            }
        }
    }

    ListModel {
        id: kbdModelsModel
    }

    Process {
        id: kbdModelsLoader
        command: ["localectl", "list-x11-keymap-models"]
        running: true
        stdout: SplitParser {
            onRead: line => {
                var m = line.trim()
                if (m) {
                    var exists = false
                    for (var i = 0; i < kbdModelsModel.count; i++) {
                        if (kbdModelsModel.get(i).code === m) {
                            exists = true
                            break
                        }
                    }
                    if (!exists) {
                        kbdModelsModel.append({ "code": m })
                    }
                }
            }
        }
    }

    ListModel {
        id: kbdVariantsModel
    }

    Process {
        id: kbdVariantsLoader
        running: false
        
        property string targetLayout: ""
        onTargetLayoutChanged: {
            if (targetLayout !== "") {
                kbdVariantsModel.clear()
                kbdVariantsModel.append({ "code": "" }) // Opción por defecto
                command = ["localectl", "list-x11-keymap-variants", targetLayout]
                running = true
            }
        }
        stdout: SplitParser {
            onRead: line => {
                var v = line.trim()
                if (v) {
                    var exists = false
                    for (var i = 0; i < kbdVariantsModel.count; i++) {
                        if (kbdVariantsModel.get(i).code === v) {
                            exists = true
                            break
                        }
                    }
                    if (!exists) {
                        kbdVariantsModel.append({ "code": v })
                    }
                }
            }
        }
    }

    Component.onCompleted: resetPending()
    Connections {
        target: I18n
        function onCurrentLanguageChanged() {
            if (pendingLanguage === I18n.currentLanguage) return
            pendingLanguage = I18n.currentLanguage
        }
    }

    // ── Layout Visual ──────────────────────────────────────────────────
    Flickable {
        id: scroll
        anchors.fill: parent
        contentHeight: mainCol.implicitHeight + 24
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        interactive: !variantPopup.visible && kbdListContainer.draggingIndex === -1
        ScrollBar.vertical: CustomScrollBar { id: vbar }

        ColumnLayout {
            id: mainCol
            x: 10
            width: scroll.width - 20 - vbar.reservedSpace
            spacing: 14

            // Cabecera Principal
            ColumnLayout {
                Layout.fillWidth: true
                Layout.topMargin: 2
                Layout.bottomMargin: 6
                spacing: 4
                Text {
                    text: I18n.t("config.language.title")
                    color: Theme.text
                    font { pixelSize: 22; bold: true; family: Theme.fontFamilyDisplay }
                }
                Text {
                    text: I18n.t("config.language.subtitle")
                    color: Theme.muted
                    font { pixelSize: 11; family: Theme.fontFamily }
                    Layout.fillWidth: true
                    wrapMode: Text.WordWrap
                }
            }

            Separator {}

            // ── SECCIÓN 1: Idioma de la interfaz (Quickshell) ─────────────────
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 8

                // Header de sección
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 8

                    Image {
                        width: 14
                        height: 14
                        source: Theme.iconsPath + "language.svg"
                        sourceSize: Qt.size(14, 14)
                        layer.enabled: true
                        layer.effect: MultiEffect {
                            colorization: 1
                            colorizationColor: Theme.muted
                        }
                    }

                    Text {
                        text: I18n.t("config.language.ui_title", "Idioma de la interfaz").toUpperCase()
                        color: Theme.muted
                        font {
                            pixelSize: 10
                            bold: true
                            letterSpacing: 1.2
                            family: Theme.fontFamily
                        }
                    }
                }

                Text {
                    text: I18n.t("config.language.ui_subtitle")
                    color: Theme.muted
                    font { pixelSize: 11; family: Theme.fontFamily }
                    Layout.fillWidth: true
                    wrapMode: Text.WordWrap
                }

                        // Custom Dropdown Button
                        Rectangle {
                            id: uiLangBtn
                            Layout.fillWidth: true
                            Layout.preferredHeight: 38
                            radius: 8
                            color: uiLangHov.hovered
                                ? Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.08)
                                : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.04)
                            border.color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.1)
                            border.width: 1
                            Behavior on color {
                                enabled: Theme.animationsEnabled
                                 ColorAnimation { duration: 100 } }

                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: 12; anchors.rightMargin: 12
                                Text {
                                    Layout.fillWidth: true
                                    text: getUiLangText(root.pendingLanguage)
                                    color: Theme.text
                                    font { family: Theme.fontFamily; pixelSize: 13 }
                                }
                                Image {
                                    width: 14; height: 14
                                    sourceSize: Qt.size(14, 14)
                                    source: Theme.iconsPath + "chevron-down.svg"
                                    rotation: root.uiLangMenuOpen ? 180 : 0
                                    Behavior on rotation {
                                        enabled: Theme.animationsEnabled
                                         NumberAnimation { duration: 150; easing.type: Easing.InOutQuad } }
                                    layer.enabled: true
                                    layer.effect: MultiEffect { colorization: 1.0; colorizationColor: Theme.muted }
                                }
                            }
                            HoverHandler { id: uiLangHov }
                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    root.uiLangMenuOpen = !root.uiLangMenuOpen
                                    root.sysLangMenuOpen = false
                                    root.commonKbdMenuOpen = false
                                    variantPopup.close()
                                }
                            }
                        }

                        // Collapsible UI languages list
                        Rectangle {
                            Layout.fillWidth: true
                            clip: true
                            Layout.preferredHeight: root.uiLangMenuOpen ? Math.min(180, uiLangDropInner.implicitHeight) : 0
                            Behavior on Layout.preferredHeight {
                                enabled: Theme.animationsEnabled
                                 NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
                            radius: 8
                            color: Qt.hsva(Theme.surface.hsvHue < 0 ? 0 : Theme.surface.hsvHue, Theme.surface.hsvSaturation, Math.min(1, Theme.surface.hsvValue + 0.05), 1)
                            border.color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.1)
                            border.width: root.uiLangMenuOpen ? 1 : 0

                            Flickable {
                                anchors.fill: parent
                                clip: true
                                contentHeight: uiLangDropInner.implicitHeight
                                boundsBehavior: Flickable.StopAtBounds

                                ScrollBar.vertical: CustomScrollBar { id: uiDropSb; thickness: 6; alwaysOn: true; thumbOpacity: 0.6 }

                                ColumnLayout {
                                    id: uiLangDropInner
                                    x: 10
                                    width: parent.width - 16 - uiDropSb.reservedSpace
                                    spacing: 0

                                    Repeater {
                                        model: I18n.availableLanguages
                                        delegate: Item {
                                             Layout.preferredHeight: 34
                                             Layout.fillWidth: true

                                             // GTK4 Adwaita-style hover: accent pill con margen horizontal y borde
                                             Rectangle {
                                                 anchors {
                                                     fill: parent
                                                     leftMargin: 4
                                                     rightMargin: 4
                                                     topMargin: 2
                                                     bottomMargin: 2
                                                 }
                                                 radius: 6
                                                 color: uiItemMA.containsMouse
                                                     ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.12)
                                                     : "transparent"
                                                 border.color: uiItemMA.containsMouse
                                                     ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.4)
                                                     : "transparent"
                                                 border.width: 1

                                                 Behavior on color {
                                                     ColorAnimation { duration: 80 }
                                                 }
                                                 Behavior on border.color {
                                                     ColorAnimation { duration: 80 }
                                                 }
                                             }

                                             Text {
                                                 anchors.fill: parent
                                                 anchors.leftMargin: 16
                                                 verticalAlignment: Text.AlignVCenter
                                                 text: (modelData.name || modelData.code) + "  ·  " + (modelData.nameEn || modelData.code)
                                                 color: uiItemMA.containsMouse ? Theme.accent : Theme.text
                                                 font { family: Theme.fontFamily; pixelSize: 13 }
                                             }

                                             Rectangle {
                                                 anchors.right: parent.right
                                                 anchors.rightMargin: 16
                                                 anchors.verticalCenter: parent.verticalCenter
                                                 width: 8; height: 8
                                                 radius: 4
                                                 color: Theme.accent
                                                 visible: root.pendingLanguage === modelData.code
                                             }

                                             MouseArea {
                                                 id: uiItemMA
                                                 anchors.fill: parent
                                                 hoverEnabled: true
                                                 cursorShape: Qt.PointingHandCursor
                                                 onClicked: {
                                                     root.pendingLanguage = modelData.code
                                                     root.uiLangMenuOpen = false
                                                 }
                                             }
                                         }
                                    }
                                }
                            }
                        }
                    }

            Separator {}

            // ── SECCIÓN 2: Idioma del sistema (OS) ───────────────────────────
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 8

                // Header de sección
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 8

                    Image {
                        width: 14
                        height: 14
                        source: Theme.iconsPath + "terminal.svg"
                        sourceSize: Qt.size(14, 14)
                        layer.enabled: true
                        layer.effect: MultiEffect {
                            colorization: 1
                            colorizationColor: Theme.muted
                        }
                    }

                    Text {
                        text: I18n.t("config.language.system_title", "Idioma del sistema (OS)").toUpperCase()
                        color: Theme.muted
                        font {
                            pixelSize: 10
                            bold: true
                            letterSpacing: 1.2
                            family: Theme.fontFamily
                        }
                    }
                }

                Text {
                    text: I18n.t("config.language.system_subtitle")
                    color: Theme.muted
                    font { pixelSize: 11; family: Theme.fontFamily }
                    Layout.fillWidth: true
                    wrapMode: Text.WordWrap
                }

                        // Current active system language display
                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 8
                            Text {
                                text: I18n.t("config.language.system_active")
                                color: Theme.muted
                                font { family: Theme.fontFamily; pixelSize: 12 }
                            }
                            Text {
                                text: root.activeSystemLocale !== "" ? root.activeSystemLocale : I18n.t("common.actions.loading")
                                color: Theme.accent
                                font { family: Theme.fontFamily; pixelSize: 12; bold: true }
                            }
                        }

                        // Custom Dropdown Button
                        Rectangle {
                            id: sysLangBtn
                            Layout.fillWidth: true
                            Layout.preferredHeight: 38
                            radius: 8
                            color: sysLangHov.hovered
                                ? Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.08)
                                : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.04)
                            border.color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.1)
                            border.width: 1
                            Behavior on color {
                                enabled: Theme.animationsEnabled
                                 ColorAnimation { duration: 100 } }

                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: 12; anchors.rightMargin: 12
                                Text {
                                    Layout.fillWidth: true
                                    text: root.pendingSystemLocale !== "" ? root.pendingSystemLocale : I18n.t("config.language.system_select")
                                    color: Theme.text
                                    font { family: Theme.fontFamily; pixelSize: 13 }
                                }
                                Image {
                                    width: 14; height: 14
                                    sourceSize: Qt.size(14, 14)
                                    source: Theme.iconsPath + "chevron-down.svg"
                                    rotation: root.sysLangMenuOpen ? 180 : 0
                                    Behavior on rotation {
                                        enabled: Theme.animationsEnabled
                                         NumberAnimation { duration: 150; easing.type: Easing.InOutQuad } }
                                    layer.enabled: true
                                    layer.effect: MultiEffect { colorization: 1.0; colorizationColor: Theme.muted }
                                }
                            }
                            HoverHandler { id: sysLangHov }
                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    root.sysLangMenuOpen = !root.sysLangMenuOpen
                                    root.uiLangMenuOpen = false
                                    root.commonKbdMenuOpen = false
                                    variantPopup.close()
                                }
                            }
                        }

                        // Search box for locales (only visible if dropdown is open)
                        Rectangle {
                            id: sysLangSearchContainer
                            visible: root.sysLangMenuOpen
                            Layout.fillWidth: true
                            Layout.preferredHeight: 36
                            radius: 10
                            color: Qt.hsva(Theme.surface.hsvHue < 0 ? 0 : Theme.surface.hsvHue,
                                           Math.min(1, Theme.surface.hsvSaturation),
                                           Math.min(1, Theme.surface.hsvValue + 0.04), 0.35)
                            border.color: sysLangSearch.activeFocus
                                ? Qt.hsva(Theme.accent.hsvHue < 0 ? 0 : Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.65)
                                : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.12)
                            border.width: 1
                            Behavior on border.color {
                                enabled: Theme.animationsEnabled
                                 ColorAnimation { duration: 150 } }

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
                                id: sysLangSearch
                                anchors { fill: parent; leftMargin: 10; rightMargin: 10 }
                                verticalAlignment: TextInput.AlignVCenter
                                color: Theme.text
                                font { family: Theme.fontFamily; pixelSize: 13 }
                                clip: true
                                selectByMouse: true
                                CustomTextCursor {}
                                onTextChanged: root.sysLangSearchText = text
                            }

                            Text {
                                text: I18n.t("config.language.system_search")
                                color: Theme.muted
                                font { family: Theme.fontFamily; pixelSize: 13; italic: true }
                                anchors { fill: parent; leftMargin: 10; rightMargin: 10 }
                                verticalAlignment: Text.AlignVCenter
                                visible: sysLangSearch.text === "" && !sysLangSearch.activeFocus
                            }
                        }

                        // Collapsible system languages list
                        Rectangle {
                            Layout.fillWidth: true
                            clip: true
                            Layout.preferredHeight: root.sysLangMenuOpen ? Math.min(220, sysLangDropInner.implicitHeight) : 0
                            Behavior on Layout.preferredHeight {
                                enabled: Theme.animationsEnabled
                                 NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
                            radius: 8
                            color: Qt.hsva(Theme.surface.hsvHue < 0 ? 0 : Theme.surface.hsvHue, Theme.surface.hsvSaturation, Math.min(1, Theme.surface.hsvValue + 0.05), 1)
                            border.color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.1)
                            border.width: root.sysLangMenuOpen ? 1 : 0

                            Flickable {
                                anchors.fill: parent
                                clip: true
                                contentHeight: sysLangDropInner.implicitHeight
                                boundsBehavior: Flickable.StopAtBounds

                                ScrollBar.vertical: CustomScrollBar { id: sysDropSb; thickness: 6; alwaysOn: true; thumbOpacity: 0.6 }

                                ColumnLayout {
                                    id: sysLangDropInner
                                    x: 10
                                    width: parent.width - 16 - sysDropSb.reservedSpace
                                    spacing: 0

                                    Repeater {
                                        model: systemLocalesModel
                                        delegate: Item {
                                             // Simple javascript filter:
                                             visible: {
                                                 var s = root.sysLangSearchText.trim().toLowerCase()
                                                 return !s || locale.toLowerCase().indexOf(s) !== -1 || charset.toLowerCase().indexOf(s) !== -1
                                             }
                                             Layout.preferredHeight: visible ? 34 : 0
                                             Layout.fillWidth: true

                                             // GTK4 Adwaita-style hover: accent pill con margen horizontal y borde
                                             Rectangle {
                                                 anchors {
                                                     fill: parent
                                                     leftMargin: 4
                                                     rightMargin: 4
                                                     topMargin: 2
                                                     bottomMargin: 2
                                                 }
                                                 radius: 6
                                                 color: sysItemMA.containsMouse
                                                     ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.12)
                                                     : "transparent"
                                                 border.color: sysItemMA.containsMouse
                                                     ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.4)
                                                     : "transparent"
                                                 border.width: 1

                                                 Behavior on color {
                                                     ColorAnimation { duration: 80 }
                                                 }
                                                 Behavior on border.color {
                                                     ColorAnimation { duration: 80 }
                                                 }
                                             }

                                             Text {
                                                 anchors.fill: parent
                                                 anchors.leftMargin: 16
                                                 verticalAlignment: Text.AlignVCenter
                                                 text: locale + " (" + charset + ")"
                                                 color: sysItemMA.containsMouse ? Theme.accent : Theme.text
                                                 font { family: Theme.fontFamily; pixelSize: 13 }
                                             }

                                             Rectangle {
                                                 anchors.right: parent.right
                                                 anchors.rightMargin: 16
                                                 anchors.verticalCenter: parent.verticalCenter
                                                 width: 8; height: 8
                                                 radius: 4
                                                 color: Theme.accent
                                                 visible: root.pendingSystemLocale === locale
                                             }

                                             MouseArea {
                                                 id: sysItemMA
                                                 anchors.fill: parent
                                                 hoverEnabled: true
                                                 cursorShape: Qt.PointingHandCursor
                                                 onClicked: {
                                                     root.pendingSystemLocale = locale
                                                     root.sysLangMenuOpen = false
                                                 }
                                             }
                                         }
                                    }
                                }
                            }
                        }
                    }

            Separator {}

            // ── SECCIÓN 3: Distribución del teclado (Hyprland) ───────────────
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 8

                // Header de sección
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 8

                    Image {
                        width: 14
                        height: 14
                        source: Theme.iconsPath + "keyboard.svg"
                        sourceSize: Qt.size(14, 14)
                        layer.enabled: true
                        layer.effect: MultiEffect {
                            colorization: 1
                            colorizationColor: Theme.muted
                        }
                    }

                    Text {
                        text: I18n.t("config.language.keyboard_title", "Distribución del teclado").toUpperCase()
                        color: Theme.muted
                        font {
                            pixelSize: 10
                            bold: true
                            letterSpacing: 1.2
                            family: Theme.fontFamily
                        }
                    }
                }

                Text {
                    text: I18n.t("config.language.keyboard_subtitle")
                    color: Theme.muted
                    font { pixelSize: 11; family: Theme.fontFamily }
                    Layout.fillWidth: true
                    wrapMode: Text.WordWrap
                }

                        // List of current pending keyboard layouts
                        ColumnLayout {
                            id: kbdListContainer
                            Layout.fillWidth: true
                            spacing: 6

                            property int draggingIndex: -1
                            property real draggedYOffset: 0

                            readonly property int rowHeight: 42
                            readonly property int rowSpacing: 6
                            readonly property int rowTotalHeight: rowHeight + rowSpacing

                            Repeater {
                                model: root.pendingKeyboardLayouts
                                delegate: Item {
                                    id: delegateItem
                                    required property string modelData
                                    required property int index

                                    Layout.fillWidth: true
                                    implicitHeight: kbdListContainer.rowHeight

                                    z: kbdListContainer.draggingIndex === index ? 100 : 1
                                    opacity: kbdListContainer.draggingIndex === index ? 0.85 : 1.0

                                    Component.onDestruction: {
                                        if (kbdListContainer.draggingIndex === index) {
                                            kbdListContainer.draggingIndex = -1
                                        }
                                    }

                                    transform: Translate {
                                        y: {
                                            if (kbdListContainer.draggingIndex === -1) return 0
                                            if (index === kbdListContainer.draggingIndex) return kbdListContainer.draggedYOffset
                                            var targetIdx = kbdListContainer.draggingIndex + Math.round(kbdListContainer.draggedYOffset / kbdListContainer.rowTotalHeight)
                                            targetIdx = Math.max(0, Math.min(root.pendingKeyboardLayouts.length - 1, targetIdx))
                                            if (kbdListContainer.draggedYOffset > 0) {
                                                if (index > kbdListContainer.draggingIndex && index <= targetIdx) return -kbdListContainer.rowTotalHeight
                                            } else if (kbdListContainer.draggedYOffset < 0) {
                                                if (index < kbdListContainer.draggingIndex && index >= targetIdx) return kbdListContainer.rowTotalHeight
                                            }
                                            return 0
                                        }
                                        Behavior on y {
                                            enabled: Theme.animationsEnabled && (kbdListContainer.draggingIndex !== -1 && index !== kbdListContainer.draggingIndex)
                                            NumberAnimation { duration: 150; easing.type: Easing.OutQuad }
                                        }
                                    }

                                    Rectangle {
                                        anchors.fill: parent
                                        radius: 8
                                        color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.04)
                                        border.color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.08)
                                        border.width: 1

                                        RowLayout {
                                            anchors.fill: parent
                                            anchors.leftMargin: 12; anchors.rightMargin: 12
                                            spacing: 12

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
                                                    enabled: !variantPopup.visible

                                                    property real pressYInContainer: 0

                                                    onPressed: (mouse) => {
                                                        variantPopup.close()
                                                        pressYInContainer = mapToItem(kbdListContainer, mouse.x, mouse.y).y
                                                        kbdListContainer.draggingIndex = index
                                                        kbdListContainer.draggedYOffset = 0
                                                    }

                                                    onPositionChanged: (mouse) => {
                                                        if (kbdListContainer.draggingIndex === index) {
                                                            var currentY = mapToItem(kbdListContainer, mouse.x, mouse.y).y
                                                            kbdListContainer.draggedYOffset = currentY - pressYInContainer
                                                        }
                                                    }

                                                    onReleased: {
                                                        if (kbdListContainer.draggingIndex === index) {
                                                            var targetIdx = kbdListContainer.draggingIndex + Math.round(kbdListContainer.draggedYOffset / kbdListContainer.rowTotalHeight)
                                                            targetIdx = Math.max(0, Math.min(root.pendingKeyboardLayouts.length - 1, targetIdx))
                                                            if (targetIdx !== kbdListContainer.draggingIndex) {
                                                                root.reorderKbdLayout(kbdListContainer.draggingIndex, targetIdx)
                                                            }
                                                            kbdListContainer.draggingIndex = -1
                                                            kbdListContainer.draggedYOffset = 0
                                                        }
                                                    }

                                                    onCanceled: {
                                                        if (kbdListContainer.draggingIndex === index) {
                                                            kbdListContainer.draggingIndex = -1
                                                            kbdListContainer.draggedYOffset = 0
                                                        }
                                                    }
                                                }
                                            }

                                            // Badge
                                            Rectangle {
                                                implicitWidth: 38
                                                implicitHeight: 24
                                                radius: 6
                                                color: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.15)
                                                Text {
                                                    anchors.centerIn: parent
                                                    text: modelData.toUpperCase()
                                                    color: Theme.accent
                                                    font { family: Theme.fontFamily; pixelSize: 11; bold: true }
                                                }
                                            }

                                            // Friendly Name
                                            Text {
                                                Layout.fillWidth: true
                                                text: {
                                                    var name = I18n.t("config.language.layouts." + modelData)
                                                    if (name !== "config.language.layouts." + modelData) {
                                                        return name
                                                    }
                                                    return I18n.t("config.language.layouts.default_label").replace("{code}", modelData)
                                                }
                                                color: Theme.text
                                                font { family: Theme.fontFamily; pixelSize: 13 }
                                                elide: Text.ElideRight
                                            }

                                            // Variant Selector Button
                                            Rectangle {
                                                id: variantBtn
                                                implicitWidth: 180
                                                implicitHeight: 26
                                                radius: 6
                                                color: varHov.hovered
                                                    ? Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.08)
                                                    : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.04)
                                                border.color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.1)
                                                border.width: 1

                                                RowLayout {
                                                    anchors.fill: parent
                                                    anchors.leftMargin: 8; anchors.rightMargin: 8
                                                    Text {
                                                        Layout.fillWidth: true
                                                        text: {
                                                            var v = root.pendingKeyboardVariants[delegateItem.index]
                                                            return v ? v : I18n.t("config.language.keyboard_variant_default")
                                                        }
                                                        color: Theme.text
                                                        font { family: Theme.fontFamily; pixelSize: 13 }
                                                        elide: Text.ElideRight
                                                    }
                                                    Image {
                                                        width: 10; height: 10
                                                        sourceSize: Qt.size(10, 10)
                                                        source: Theme.iconsPath + "chevron-down.svg"
                                                        layer.enabled: true
                                                        layer.effect: MultiEffect { colorization: 1.0; colorizationColor: Theme.muted }
                                                    }
                                                }
                                                HoverHandler { id: varHov }
                                                MouseArea {
                                                    anchors.fill: parent
                                                    cursorShape: Qt.PointingHandCursor
                                                    onClicked: {
                                                        // Close other menus
                                                        root.commonKbdMenuOpen = false
                                                        root.uiLangMenuOpen = false
                                                        root.sysLangMenuOpen = false
                                                        root.modelMenuOpen = false

                                                        // Set active button
                                                        root.activeVariantBtn = variantBtn
                                                        variantPopup.targetLayoutIndex = delegateItem.index

                                                        // Load variants dynamically
                                                        kbdVariantsLoader.targetLayout = modelData
                                                        variantPopup.modal = true
                                                        variantPopup.width = 180
                                                        variantPopup.open()
                                                    }
                                                }
                                            }

                                            // Delete Action Only
                                            Rectangle {
                                                implicitWidth: 28; implicitHeight: 28; radius: 6
                                                color: hovDel.hovered ? Qt.hsva(Theme.error.hsvHue, Theme.error.hsvSaturation, Theme.error.hsvValue, 0.15) : "transparent"
                                                Image {
                                                    anchors.centerIn: parent; width: 14; height: 14
                                                    sourceSize: Qt.size(14, 14)
                                                    source: Theme.iconsPath + "delete.svg"
                                                    layer.enabled: true
                                                    layer.effect: MultiEffect { colorization: 1.0; colorizationColor: hovDel.hovered ? Theme.error : Theme.muted }
                                                }
                                                HoverHandler { id: hovDel }
                                                MouseArea {
                                                    anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                                                    onClicked: {
                                                        root.removeKbdLayout(delegateItem.index)
                                                        variantPopup.close()
                                                    }
                                                }
                                            }
                                        }
                                    }
                                }
                            }
                        }

                        // Add new layout row
                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 8

                            // Common layouts dropdown selector
                            Rectangle {
                                Layout.preferredWidth: 150
                                Layout.preferredHeight: 36
                                radius: 8
                                color: commonKbdHov.hovered
                                    ? Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.08)
                                    : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.04)
                                border.color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.1)
                                border.width: 1

                                RowLayout {
                                    anchors.fill: parent
                                    anchors.leftMargin: 10; anchors.rightMargin: 10
                                    Text {
                                        Layout.fillWidth: true
                                        text: {
                                            if (root.selectedCommonKbdCode === "") {
                                                return I18n.t("config.language.keyboard_select")
                                            }
                                            return I18n.t("config.language.layouts." + root.selectedCommonKbdCode)
                                        }
                                        color: Theme.text
                                        font { family: Theme.fontFamily; pixelSize: 12 }
                                        elide: Text.ElideRight
                                    }
                                    Image {
                                        width: 12; height: 12
                                        source: Theme.iconsPath + "chevron-down.svg"
                                        sourceSize: Qt.size(12, 12)
                                        rotation: root.commonKbdMenuOpen ? 180 : 0
                                        Behavior on rotation {
                                            enabled: Theme.animationsEnabled
                                             NumberAnimation { duration: 150 } }
                                        layer.enabled: true
                                        layer.effect: MultiEffect { colorization: 1.0; colorizationColor: Theme.muted }
                                    }
                                }
                                HoverHandler { id: commonKbdHov }
                                MouseArea {
                                                    anchors.fill: parent
                                                    cursorShape: Qt.PointingHandCursor
                                                    onClicked: {
                                                        root.commonKbdMenuOpen = !root.commonKbdMenuOpen
                                                        root.uiLangMenuOpen = false
                                                        root.sysLangMenuOpen = false
                                                        variantPopup.close()
                                                    }
                                                }
                            }

                            // Custom code text input
                            Rectangle {
                                id: kbdCustomInputContainer
                                Layout.fillWidth: true
                                Layout.preferredHeight: 36
                                radius: 10
                                color: Qt.hsva(Theme.surface.hsvHue < 0 ? 0 : Theme.surface.hsvHue,
                                               Math.min(1, Theme.surface.hsvSaturation),
                                               Math.min(1, Theme.surface.hsvValue + 0.04), 0.35)
                                border.color: kbdCustomInput.activeFocus
                                    ? Qt.hsva(Theme.accent.hsvHue < 0 ? 0 : Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.65)
                                    : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.12)
                                border.width: 1
                                Behavior on border.color {
                                    enabled: Theme.animationsEnabled
                                     ColorAnimation { duration: 150 } }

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
                                    id: kbdCustomInput
                                    anchors { fill: parent; leftMargin: 10; rightMargin: 10 }
                                    verticalAlignment: TextInput.AlignVCenter
                                    color: Theme.text
                                    font { family: Theme.fontFamily; pixelSize: 12 }
                                    clip: true
                                    selectByMouse: true
                                    CustomTextCursor {}
                                }

                                Text {
                                    text: I18n.t("config.language.keyboard_custom")
                                    color: Theme.muted
                                    font { family: Theme.fontFamily; pixelSize: 12; italic: true }
                                    anchors { fill: parent; leftMargin: 10; rightMargin: 10 }
                                    verticalAlignment: Text.AlignVCenter
                                    visible: kbdCustomInput.text === "" && !kbdCustomInput.activeFocus
                                }
                            }

                            // Add button
                            Rectangle {
                                id: addKbdBtn
                                implicitWidth: 80
                                implicitHeight: 36
                                radius: 8
                                readonly property bool canAdd: kbdCustomInput.text.trim() !== "" || root.selectedCommonKbdCode !== ""
                                scale: addKbdMa.pressed ? 0.94 : (addKbdHov.hovered && canAdd ? 1.02 : 1.0)
                                color: canAdd
                                    ? (addKbdHov.hovered
                                        ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.3)
                                        : Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.22))
                                    : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.02)
                                border.color: canAdd
                                    ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.4)
                                    : "transparent"
                                border.width: 1
                                opacity: canAdd ? 1.0 : 0.4

                                Behavior on scale {
                                    enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                                    NumberAnimation { duration: 120; easing.type: Easing.OutCubic }
                                }
                                Behavior on color {
                                    enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                                    ColorAnimation { duration: 120 }
                                }

                                Text {
                                    anchors.centerIn: parent
                                    text: I18n.t("config.language.keyboard_add")
                                    color: parent.canAdd ? Theme.accent : Theme.muted
                                    font { family: Theme.fontFamily; pixelSize: 12; bold: true }
                                }
                                HoverHandler { id: addKbdHov }
                                MouseArea {
                                    id: addKbdMa
                                    anchors.fill: parent
                                    enabled: parent.canAdd
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        var code = kbdCustomInput.text.trim()
                                        if (code === "") {
                                            code = root.selectedCommonKbdCode
                                        }
                                        root.addKbdLayout(code)
                                        kbdCustomInput.text = ""
                                        root.selectedCommonKbdCode = ""
                                        root.commonKbdMenuOpen = false
                                        variantPopup.close()
                                    }
                                }
                            }
                        }

                        Rectangle {
                            Layout.fillWidth: true
                            clip: true
                            Layout.preferredHeight: root.commonKbdMenuOpen ? Math.min(180, commonKbdListInner.implicitHeight) : 0
                            Behavior on Layout.preferredHeight {
                                enabled: Theme.animationsEnabled
                                 NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
                            radius: 8
                            color: Qt.hsva(Theme.surface.hsvHue < 0 ? 0 : Theme.surface.hsvHue, Theme.surface.hsvSaturation, Math.min(1, Theme.surface.hsvValue + 0.05), 1)
                            border.color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.1)
                            border.width: root.commonKbdMenuOpen ? 1 : 0

                            Flickable {
                                anchors.fill: parent
                                clip: true
                                contentHeight: commonKbdListInner.implicitHeight
                                boundsBehavior: Flickable.StopAtBounds

                                ScrollBar.vertical: CustomScrollBar { id: kbdDropSb; thickness: 6; alwaysOn: true; thumbOpacity: 0.6 }

                                ColumnLayout {
                                    id: commonKbdListInner
                                    x: 10
                                    width: parent.width - 16 - kbdDropSb.reservedSpace
                                    spacing: 0

                                    Repeater {
                                        model: root.commonKbdLayouts
                                        delegate: Item {
                                            Layout.fillWidth: true
                                            Layout.preferredHeight: 32

                                            // GTK4 Adwaita-style hover: accent pill con margen horizontal y borde
                                            Rectangle {
                                                anchors {
                                                    fill: parent
                                                    leftMargin: 4
                                                    rightMargin: 4
                                                    topMargin: 2
                                                    bottomMargin: 2
                                                }
                                                radius: 6
                                                color: commonItemMA.containsMouse
                                                    ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.12)
                                                    : "transparent"
                                                border.color: commonItemMA.containsMouse
                                                    ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.4)
                                                    : "transparent"
                                                border.width: 1

                                                Behavior on color {
                                                    ColorAnimation { duration: 80 }
                                                }
                                                Behavior on border.color {
                                                    ColorAnimation { duration: 80 }
                                                }
                                            }

                                            Text {
                                                anchors.fill: parent
                                                anchors.leftMargin: 16
                                                verticalAlignment: Text.AlignVCenter
                                                text: {
                                                    var name = I18n.t("config.language.layouts." + modelData.code)
                                                    return name + " (" + modelData.code + ")"
                                                }
                                                color: commonItemMA.containsMouse ? Theme.accent : Theme.text
                                                font { family: Theme.fontFamily; pixelSize: 12 }
                                            }

                                            MouseArea {
                                                id: commonItemMA
                                                anchors.fill: parent
                                                hoverEnabled: true
                                                cursorShape: Qt.PointingHandCursor
                                                onClicked: {
                                                    root.selectedCommonKbdCode = modelData.code
                                                    root.commonKbdMenuOpen = false
                                                }
                                            }
                                        }
                                    }
                                }
                            }
                        }

                        Separator {}

                        // Keyboard Model Section
                        Text {
                            text: I18n.t("config.language.keyboard_model_title", "Modelo de teclado").toUpperCase()
                            color: Theme.muted
                            font {
                                pixelSize: 10
                                bold: true
                                letterSpacing: 1.2
                                family: Theme.fontFamily
                            }
                        }

                        Rectangle {
                            id: kbdModelBtn
                            Layout.fillWidth: true
                            Layout.preferredHeight: 38
                            radius: 8
                            color: kbdModelHov.hovered
                                ? Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.08)
                                : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.04)
                            border.color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.1)
                            border.width: 1

                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: 12; anchors.rightMargin: 12
                                Text {
                                    Layout.fillWidth: true
                                    text: root.pendingKeyboardModel !== "" ? root.pendingKeyboardModel : I18n.t("config.language.keyboard_model_default")
                                    color: Theme.text
                                    font { family: Theme.fontFamily; pixelSize: 13 }
                                }
                                Image {
                                    width: 14; height: 14
                                    sourceSize: Qt.size(14, 14)
                                    source: Theme.iconsPath + "chevron-down.svg"
                                    rotation: root.modelMenuOpen ? 180 : 0
                                    Behavior on rotation {
                                        enabled: Theme.animationsEnabled
                                         NumberAnimation { duration: 150; easing.type: Easing.InOutQuad } }
                                    layer.enabled: true
                                    layer.effect: MultiEffect { colorization: 1.0; colorizationColor: Theme.muted }
                                }
                            }
                            HoverHandler { id: kbdModelHov }
                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    root.modelMenuOpen = !root.modelMenuOpen
                                    root.uiLangMenuOpen = false
                                    root.sysLangMenuOpen = false
                                    root.commonKbdMenuOpen = false
                                    root.activeVariantMenuIndex = -1
                                    variantPopup.close()
                                }
                            }
                        }

                        // Search box for models (only visible if dropdown is open)
                        Rectangle {
                            id: kbdModelSearchContainer
                            visible: root.modelMenuOpen
                            Layout.fillWidth: true
                            Layout.preferredHeight: 36
                            radius: 10
                            color: Qt.hsva(Theme.surface.hsvHue < 0 ? 0 : Theme.surface.hsvHue,
                                           Math.min(1, Theme.surface.hsvSaturation),
                                           Math.min(1, Theme.surface.hsvValue + 0.04), 0.35)
                            border.color: kbdModelSearch.activeFocus
                                ? Qt.hsva(Theme.accent.hsvHue < 0 ? 0 : Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.65)
                                : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.12)
                            border.width: 1
                            Behavior on border.color {
                                enabled: Theme.animationsEnabled
                                 ColorAnimation { duration: 150 } }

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
                                id: kbdModelSearch
                                anchors { fill: parent; leftMargin: 10; rightMargin: 10 }
                                verticalAlignment: TextInput.AlignVCenter
                                color: Theme.text
                                font { family: Theme.fontFamily; pixelSize: 13 }
                                clip: true
                                selectByMouse: true
                                CustomTextCursor {}
                                onTextChanged: root.modelSearchText = text
                            }

                            Text {
                                text: I18n.t("config.language.keyboard_model_search")
                                color: Theme.muted
                                font { family: Theme.fontFamily; pixelSize: 13; italic: true }
                                anchors { fill: parent; leftMargin: 10; rightMargin: 10 }
                                verticalAlignment: Text.AlignVCenter
                                visible: kbdModelSearch.text === "" && !kbdModelSearch.activeFocus
                            }
                        }

                        Rectangle {
                            Layout.fillWidth: true
                            clip: true
                            Layout.preferredHeight: root.modelMenuOpen ? Math.min(180, kbdModelDropInner.implicitHeight) : 0
                            Behavior on Layout.preferredHeight {
                                enabled: Theme.animationsEnabled
                                 NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
                            radius: 8
                            color: Qt.hsva(Theme.surface.hsvHue < 0 ? 0 : Theme.surface.hsvHue, Theme.surface.hsvSaturation, Math.min(1, Theme.surface.hsvValue + 0.05), 1)
                            border.color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.1)
                            border.width: root.modelMenuOpen ? 1 : 0

                            Flickable {
                                anchors.fill: parent
                                clip: true
                                contentHeight: kbdModelDropInner.implicitHeight
                                boundsBehavior: Flickable.StopAtBounds

                                ScrollBar.vertical: CustomScrollBar { id: modelDropSb; thickness: 6; alwaysOn: true; thumbOpacity: 0.6 }

                                ColumnLayout {
                                    id: kbdModelDropInner
                                    x: 10
                                    width: parent.width - 16 - modelDropSb.reservedSpace
                                    spacing: 0

                                    // Option for default (empty string)
                                    Item {
                                        visible: {
                                            var s = root.modelSearchText.trim().toLowerCase()
                                            var defText = I18n.t("config.language.keyboard_model_default").toLowerCase()
                                            return !s || defText.indexOf(s) !== -1 || "default".indexOf(s) !== -1
                                        }
                                        Layout.preferredHeight: visible ? 34 : 0
                                        Layout.fillWidth: true

                                        // GTK4 Adwaita-style hover: accent pill con margen horizontal y borde
                                        Rectangle {
                                            anchors {
                                                fill: parent
                                                leftMargin: 4
                                                rightMargin: 4
                                                topMargin: 2
                                                bottomMargin: 2
                                            }
                                            radius: 6
                                            color: defModelMA.containsMouse
                                                ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.12)
                                                : "transparent"
                                            border.color: defModelMA.containsMouse
                                                ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.4)
                                                : "transparent"
                                            border.width: 1

                                            Behavior on color {
                                                ColorAnimation { duration: 80 }
                                            }
                                            Behavior on border.color {
                                                ColorAnimation { duration: 80 }
                                            }
                                        }

                                        Text {
                                            anchors.fill: parent
                                            anchors.leftMargin: 16
                                            verticalAlignment: Text.AlignVCenter
                                            text: I18n.t("config.language.keyboard_model_default_generic")
                                            color: defModelMA.containsMouse ? Theme.accent : Theme.text
                                            font { family: Theme.fontFamily; pixelSize: 13 }
                                        }

                                        Rectangle {
                                            anchors.right: parent.right
                                            anchors.rightMargin: 16
                                            anchors.verticalCenter: parent.verticalCenter
                                            width: 8; height: 8
                                            radius: 4
                                            color: Theme.accent
                                            visible: root.pendingKeyboardModel === ""
                                        }

                                        MouseArea {
                                            id: defModelMA
                                            anchors.fill: parent
                                            hoverEnabled: true
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: {
                                                root.pendingKeyboardModel = ""
                                                root.modelMenuOpen = false
                                            }
                                        }
                                    }

                                    Repeater {
                                        model: kbdModelsModel
                                        delegate: Item {
                                            visible: {
                                                var s = root.modelSearchText.trim().toLowerCase()
                                                return !s || code.toLowerCase().indexOf(s) !== -1
                                            }
                                            Layout.preferredHeight: visible ? 34 : 0
                                            Layout.fillWidth: true

                                            // GTK4 Adwaita-style hover: accent pill con margen horizontal y borde
                                            Rectangle {
                                                anchors {
                                                    fill: parent
                                                    leftMargin: 4
                                                    rightMargin: 4
                                                    topMargin: 2
                                                    bottomMargin: 2
                                                }
                                                radius: 6
                                                color: modelItemMA.containsMouse
                                                    ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.12)
                                                    : "transparent"
                                                border.color: modelItemMA.containsMouse
                                                    ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.4)
                                                    : "transparent"
                                                border.width: 1

                                                Behavior on color {
                                                    ColorAnimation { duration: 80 }
                                                }
                                                Behavior on border.color {
                                                    ColorAnimation { duration: 80 }
                                                }
                                            }

                                            Text {
                                                anchors.fill: parent
                                                anchors.leftMargin: 16
                                                verticalAlignment: Text.AlignVCenter
                                                text: code
                                                color: modelItemMA.containsMouse ? Theme.accent : Theme.text
                                                font { family: Theme.fontFamily; pixelSize: 13 }
                                            }

                                            Rectangle {
                                                anchors.right: parent.right
                                                anchors.rightMargin: 16
                                                anchors.verticalCenter: parent.verticalCenter
                                                width: 8; height: 8
                                                radius: 4
                                                color: Theme.accent
                                                visible: root.pendingKeyboardModel === code
                                            }

                                            MouseArea {
                                                id: modelItemMA
                                                anchors.fill: parent
                                                hoverEnabled: true
                                                cursorShape: Qt.PointingHandCursor
                                                onClicked: {
                                                    root.pendingKeyboardModel = code
                                                    root.modelMenuOpen = false
                                                }
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }

            Separator {}

            // ── Corrector Ortográfico ──────────────────────────────────────
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 12

                RowLayout {
                    spacing: 8
                    Layout.fillWidth: true

                    Image {
                        width: 14
                        height: 14
                        source: Theme.iconsPath + "spellcheck.svg"
                        sourceSize: Qt.size(14, 14)
                        layer.enabled: true
                        layer.effect: MultiEffect {
                            colorization: 1
                            colorizationColor: Theme.muted
                        }
                    }

                    Text {
                        text: I18n.t("config.language.spell_title", "Corrector ortográfico").toUpperCase()
                        color: Theme.muted
                        font {
                            pixelSize: 10
                            bold: true
                            letterSpacing: 1.2
                            family: Theme.fontFamily
                        }
                    }
                }

                Text {
                    text: I18n.t("config.language.spell_subtitle", "Configuración global de verificación ortográfica y diccionarios")
                    color: Theme.muted
                    font { pixelSize: 11; family: Theme.fontFamily }
                    Layout.fillWidth: true
                    wrapMode: Text.WordWrap
                }

                // Switch Principal
                Rectangle {
                    Layout.fillWidth: true
                    implicitHeight: 48
                    radius: 8
                    color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.03)
                    border.color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.07)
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
                                text: I18n.t("config.language.spell_enabled", "Activar corrector ortográfico")
                                color: Theme.text
                                font { pixelSize: 13; family: Theme.fontFamily }
                            }
                            Text {
                                text: I18n.t("config.language.spell_enabled_desc", "Habilita la revisión ortográfica y sugerencias en tiempo real")
                                color: Theme.muted
                                font { pixelSize: 11; family: Theme.fontFamily }
                            }
                        }

                        Rectangle {
                            width: 40
                            height: 22
                            radius: 11
                            color: (typeof SpellConfig !== "undefined" && SpellConfig.enabled)
                                ? Qt.hsva(Theme.success.hsvHue, Theme.success.hsvSaturation, Theme.success.hsvValue, 0.7)
                                : Qt.hsva(Theme.muted.hsvHue, Theme.muted.hsvSaturation, Theme.muted.hsvValue, 0.35)

                            Rectangle {
                                width: 14
                                height: 14
                                radius: 7
                                color: Theme.text
                                anchors.verticalCenter: parent.verticalCenter
                                x: (typeof SpellConfig !== "undefined" && SpellConfig.enabled) ? parent.width - width - 4 : 4
                                Behavior on x { NumberAnimation { duration: 200 } }
                            }

                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    if (typeof SpellConfig !== "undefined") {
                                        SpellConfig.enabled = !SpellConfig.enabled;
                                    }
                                }
                            }
                        }
                    }
                }

                // Idiomas activos simultáneamente (Multi-idioma automático)
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 6

                    Text {
                        text: I18n.t("config.language.spell_active_title", "Idiomas activos (Detección simultánea)").toUpperCase()
                        color: Theme.muted
                        font {
                            pixelSize: 10
                            bold: true
                            letterSpacing: 1.2
                            family: Theme.fontFamily
                        }
                    }

                    Flow {
                        Layout.fillWidth: true
                        spacing: 8

                        Repeater {
                            model: (typeof SpellConfig !== "undefined" && SpellConfig.effectiveLanguages) ? SpellConfig.effectiveLanguages : ["es_AR"]
                            delegate: Rectangle {
                                implicitWidth: pillActiveTxt.implicitWidth + 20
                                implicitHeight: 24
                                radius: 12
                                color: pillHov.hovered
                                    ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.28)
                                    : Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.18)
                                border.color: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.40)
                                border.width: 1

                                HoverHandler { id: pillHov }

                                RowLayout {
                                    anchors.centerIn: parent
                                    spacing: 4
                                    Text {
                                        id: pillActiveTxt
                                        text: (index === 0 ? "★ " : "✓ ") + modelData + (index === 0 ? " (" + I18n.t("config.language.spell_primary", "Principal") + ")" : "")
                                        color: Theme.accent
                                        font { pixelSize: 11; bold: true; family: Theme.fontFamily }
                                    }
                                }

                                MouseArea {
                                    anchors.fill: parent
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        if (typeof SpellConfig !== "undefined" && typeof SpellConfig.setPrimaryLanguage === "function") {
                                            SpellConfig.setPrimaryLanguage(modelData);
                                        }
                                    }
                                }
                            }
                        }
                    }
                }

                // Barra de herramientas: Buscador de diccionarios + Importar archivo
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 10
                    Layout.topMargin: 4

                    // Buscador con CustomTextCursor, foco visual y sharedContextMenu
                    Rectangle {
                        id: dictSearchBox
                        Layout.fillWidth: true
                        Layout.preferredHeight: 36
                        radius: 8
                        color: Qt.hsva(Theme.surface.hsvHue < 0 ? 0 : Theme.surface.hsvHue,
                                       Math.min(1, Theme.surface.hsvSaturation),
                                       Math.min(1, Theme.surface.hsvValue + 0.04), 0.35)
                        border.color: dictSearchInput.activeFocus
                            ? Qt.hsva(Theme.accent.hsvHue < 0 ? 0 : Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.65)
                            : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.12)
                        border.width: 1
                        Behavior on border.color {
                            enabled: Theme.animationsEnabled
                            ColorAnimation { duration: 150 }
                        }

                        Image {
                            id: dictSearchIcon
                            width: 14; height: 14
                            anchors.left: parent.left
                            anchors.leftMargin: 12
                            anchors.verticalCenter: parent.verticalCenter
                            source: Theme.iconsPath + "search.svg"
                            sourceSize: Qt.size(14, 14)
                            opacity: 0.6
                            layer.enabled: true
                            layer.effect: MultiEffect { colorization: 1.0; colorizationColor: Theme.muted }
                        }

                        TextInput {
                            id: dictSearchInput
                            anchors {
                                left: dictSearchIcon.right
                                leftMargin: 8
                                right: dictClearBtn.visible ? dictClearBtn.left : parent.right
                                rightMargin: dictClearBtn.visible ? 6 : 12
                                top: parent.top
                                bottom: parent.bottom
                            }
                            verticalAlignment: TextInput.AlignVCenter
                            color: Theme.text
                            font { family: Theme.fontFamily; pixelSize: 13 }
                            clip: true
                            selectByMouse: true
                            CustomTextCursor {}
                            onTextChanged: root.spellDictSearchText = text

                            MouseArea {
                                anchors.fill: parent
                                acceptedButtons: Qt.RightButton
                                onClicked: (mouse) => {
                                    if (mouse.button === Qt.RightButton) {
                                        sharedContextMenu.open(parent)
                                    }
                                }
                            }
                        }

                        Text {
                            text: I18n.t("config.language.spell_search_placeholder", "Buscar diccionario o código (ej. es_AR, en_US)...")
                            color: Theme.muted
                            font { family: Theme.fontFamily; pixelSize: 13; italic: true }
                            anchors.fill: dictSearchInput
                            verticalAlignment: Text.AlignVCenter
                            visible: dictSearchInput.text === "" && !dictSearchInput.activeFocus
                            enabled: false
                        }

                        Rectangle {
                            id: dictClearBtn
                            width: 20; height: 20; radius: 10
                            anchors.right: parent.right
                            anchors.rightMargin: 8
                            anchors.verticalCenter: parent.verticalCenter
                            visible: dictSearchInput.text !== ""
                            color: dictClearMa.containsMouse
                                ? Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.18)
                                : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.08)
                            Text {
                                anchors.centerIn: parent
                                text: "✕"
                                color: Theme.muted
                                font { pixelSize: 10; bold: true }
                            }
                            MouseArea {
                                id: dictClearMa
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    dictSearchInput.text = "";
                                    dictSearchInput.forceActiveFocus();
                                }
                            }
                        }

                        MouseArea {
                            anchors.fill: parent
                            z: -1
                            cursorShape: Qt.IBeamCursor
                            onClicked: dictSearchInput.forceActiveFocus()
                        }
                    }

                    // Botón Importar (.dic, .aff, .oxt, .zip) con mismo estilo que Aplicar
                    Rectangle {
                        id: btnImportDict
                        implicitWidth: btnImportTxt.implicitWidth + 36
                        implicitHeight: 36
                        radius: 8
                        color: maImport.pressed
                            ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Math.min(1, Theme.accent.hsvValue + 0.18), 0.65)
                            : hImport.hovered
                                ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.42)
                                : Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.28)
                        scale: maImport.pressed ? 0.96 : 1.0
                        Behavior on color {
                            enabled: Theme.animationsEnabled
                            ColorAnimation { duration: 80 }
                        }
                        Behavior on scale {
                            enabled: Theme.animationsEnabled
                            NumberAnimation { duration: 80; easing.type: Easing.OutCubic }
                        }

                        HoverHandler { id: hImport }

                        RowLayout {
                            anchors.centerIn: parent
                            spacing: 6

                            Image {
                                width: 14; height: 14
                                source: Theme.iconsPath + "folder.svg"
                                sourceSize: Qt.size(14, 14)
                                layer.enabled: true
                                layer.effect: MultiEffect { colorization: 1.0; colorizationColor: Theme.accent }
                            }

                            Text {
                                id: btnImportTxt
                                text: I18n.t("config.language.spell_import_btn", "Importar archivo")
                                color: Theme.accent
                                font { pixelSize: 13; bold: true; family: Theme.fontFamily }
                            }
                        }

                        MouseArea {
                            id: maImport
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                if (!dictPickerProc.running) {
                                    dictPickerProc.running = true;
                                }
                            }
                        }
                    }
                }

                // Subtítulo indicador si se muestran recomendados o búsqueda activa
                RowLayout {
                    Layout.fillWidth: true
                    Text {
                        text: {
                            var q = root.spellDictSearchText.trim();
                            if (q !== "") {
                                return I18n.t("config.language.spell_results", "Resultados de búsqueda:") + " (" + dictColumnContainer.filteredDicts.length + ")";
                            }
                            return I18n.t("config.language.spell_recommended_hint", "Idiomas instalados y recomendados (escribe en el buscador para ver más de 20 idiomas)");
                        }
                        color: Theme.muted
                        font { pixelSize: 11; family: Theme.fontFamily; italic: (root.spellDictSearchText.trim() === "") }
                        Layout.fillWidth: true
                    }
                }

                // Lista de Diccionarios y Catálogo
                ColumnLayout {
                    id: dictColumnContainer
                    Layout.fillWidth: true
                    spacing: 6

                    // Función de filtrado: si no hay búsqueda, muestra instalados + recomendados; al escribir, busca en todo el catálogo
                    readonly property var filteredDicts: {
                        var list = (typeof SpellService !== "undefined" && SpellService.installedDicts) ? SpellService.installedDicts : [];
                        var q = root.spellDictSearchText.trim().toLowerCase();
                        if (q !== "") {
                            return list.filter(function(d) {
                                var n = (d.name || "").toLowerCase();
                                var c = (d.code || "").toLowerCase();
                                return n.indexOf(q) !== -1 || c.indexOf(q) !== -1;
                            });
                        }

                        // Modo inicial: instalados + recomendados principales
                        var sysCode = (typeof SpellConfig !== "undefined" && SpellConfig.systemLocale) ? SpellConfig.systemLocale : "es_AR";
                        var sysBase = sysCode.split("_")[0].toLowerCase();
                        var baseRec = ["es_AR", "es_ES", "en_US", "en_GB", "pt_BR", "fr_FR", "de_DE", "it_IT"];

                        var result = [];
                        var seen = {};

                        // 1. Primero todos los instalados
                        for (var i = 0; i < list.length; i++) {
                            if (list[i].installed) {
                                result.push(list[i]);
                                seen[list[i].code] = true;
                            }
                        }

                        // 2. Recomendados no instalados (hasta 4 adicionales)
                        var added = 0;
                        for (var j = 0; j < list.length; j++) {
                            var item = list[j];
                            if (seen[item.code]) continue;
                            var code = item.code;
                            var isRec = baseRec.indexOf(code) !== -1 || code.toLowerCase().startsWith(sysBase);
                            if (isRec && added < 4) {
                                result.push(item);
                                seen[code] = true;
                                added++;
                            }
                        }

                        return result;
                    }

                    // Empty State cuando la búsqueda no coincide (kitchen-sink-v2.qml)
                    Rectangle {
                        Layout.fillWidth: true
                        implicitHeight: 110
                        radius: 10
                        visible: parent.filteredDicts.length === 0
                        color: Qt.hsva(Theme.surface.hsvHue < 0 ? 0 : Theme.surface.hsvHue, Math.min(1, Theme.surface.hsvSaturation), Math.min(1, Theme.surface.hsvValue + 0.02), 0.35)
                        border.color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.08)
                        border.width: 1

                        ColumnLayout {
                            anchors.centerIn: parent
                            spacing: 6

                            Image {
                                Layout.alignment: Qt.AlignHCenter
                                width: 24; height: 24
                                source: Theme.iconsPath + "search.svg"
                                sourceSize: Qt.size(24, 24)
                                opacity: 0.35
                                layer.enabled: true
                                layer.effect: MultiEffect { colorization: 1.0; colorizationColor: Theme.muted }
                            }

                            Text {
                                Layout.alignment: Qt.AlignHCenter
                                text: I18n.t("config.language.spell_no_match", "No se encontraron diccionarios")
                                color: Theme.muted
                                font { pixelSize: 12; bold: true; family: Theme.fontFamily }
                            }

                            Text {
                                Layout.alignment: Qt.AlignHCenter
                                text: I18n.t("config.language.spell_no_match_hint", "Puedes importar manualmente archivos .dic / .aff o .oxt")
                                color: Theme.muted; opacity: 0.70
                                font { pixelSize: 10; family: Theme.fontFamily }
                            }
                        }
                    }

                    Repeater {
                        id: dictRepeater
                        model: dictColumnContainer.filteredDicts
                        delegate: Rectangle {
                            id: dictRow
                            Layout.fillWidth: true
                            implicitHeight: 52
                            radius: 10
                            color: dictRowHov.hovered
                                ? Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.06)
                                : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.03)
                            border.color: dictRowHov.hovered
                                ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.30)
                                : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.08)
                            border.width: 1

                            Behavior on color {
                                enabled: Theme.animationsEnabled
                                ColorAnimation { duration: 80 }
                            }
                            Behavior on border.color {
                                enabled: Theme.animationsEnabled
                                ColorAnimation { duration: 80 }
                            }

                            HoverHandler { id: dictRowHov }

                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: 16
                                anchors.rightMargin: 16
                                spacing: 12

                                ColumnLayout {
                                    Layout.fillWidth: true
                                    Layout.alignment: Qt.AlignLeft | Qt.AlignVCenter
                                    spacing: 2

                                    Text {
                                        text: modelData.name || modelData.code
                                        color: Theme.text
                                        font { pixelSize: 13; bold: true; family: Theme.fontFamily }
                                        elide: Text.ElideRight
                                    }
                                    Text {
                                        text: modelData.code + (modelData.source === "system" ? " · " + I18n.t("config.language.spell_system", "Sistema") : "")
                                        color: Theme.muted
                                        font { pixelSize: 11; family: Theme.fontFamily }
                                    }
                                }

                                // Contenedor de acciones estrictamente alineado a la derecha y centrado verticalmente
                                RowLayout {
                                    Layout.alignment: Qt.AlignRight | Qt.AlignVCenter
                                    spacing: 8

                                    // Badge "Instalado" o "Sistema"
                                    Rectangle {
                                        id: pillInst
                                        visible: modelData.installed
                                        implicitWidth: pillInstTxt.implicitWidth + 20
                                        implicitHeight: 32
                                        radius: 8
                                        color: Qt.hsva(Theme.success.hsvHue, Theme.success.hsvSaturation, Theme.success.hsvValue, 0.16)
                                        border.color: Qt.hsva(Theme.success.hsvHue, Theme.success.hsvSaturation, Theme.success.hsvValue, 0.40)
                                        border.width: 1

                                        Text {
                                            id: pillInstTxt
                                            anchors.centerIn: parent
                                            text: modelData.source === "system" ? "✓ " + I18n.t("config.language.spell_system", "Sistema") : "✓ " + I18n.t("config.language.spell_installed", "Instalado")
                                            color: Theme.success
                                            font { pixelSize: 11; bold: true; family: Theme.fontFamily }
                                        }
                                    }

                                    // Toggle Activo / Pausado (con estilo idéntico al botón Aplicar)
                                    Rectangle {
                                        id: btnToggleActive
                                        visible: modelData.installed
                                        property bool isLangActive: (typeof SpellConfig !== "undefined") ? SpellConfig.isLanguageEnabled(modelData.code) : true
                                        implicitWidth: lblToggleTxt.implicitWidth + 24
                                        implicitHeight: 32
                                        radius: 8
                                        color: maToggle.pressed
                                            ? (isLangActive ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Math.min(1, Theme.accent.hsvValue + 0.18), 0.65) : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.16))
                                            : (hToggle.hovered
                                                ? (isLangActive ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.42) : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.10))
                                                : (isLangActive ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.28) : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.05)))
                                        scale: maToggle.pressed ? 0.96 : 1.0

                                        Behavior on color {
                                            enabled: Theme.animationsEnabled
                                            ColorAnimation { duration: 80 }
                                        }
                                        Behavior on scale {
                                            enabled: Theme.animationsEnabled
                                            NumberAnimation { duration: 80; easing.type: Easing.OutCubic }
                                        }

                                        HoverHandler { id: hToggle }

                                        Text {
                                            id: lblToggleTxt
                                            anchors.centerIn: parent
                                            text: btnToggleActive.isLangActive ? I18n.t("config.language.spell_active", "Activo") : I18n.t("config.language.spell_paused", "Pausado")
                                            color: btnToggleActive.isLangActive ? Theme.accent : Theme.muted
                                            font { pixelSize: 12; bold: true; family: Theme.fontFamily }
                                        }

                                        MouseArea {
                                            id: maToggle
                                            anchors.fill: parent
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: {
                                                if (typeof SpellConfig !== "undefined") {
                                                    SpellConfig.toggleLanguage(modelData.code);
                                                }
                                            }
                                        }
                                    }

                                    // Botón Quitar / Borrar (con estilo Aplicar usando Theme.color3)
                                    Rectangle {
                                        id: btnRemove
                                        visible: modelData.installed && modelData.source !== "system"
                                        implicitWidth: lblRemTxt.implicitWidth + 28
                                        implicitHeight: 32
                                        radius: 8
                                        color: maRem.pressed
                                            ? Qt.hsva(Theme.color3.hsvHue, Theme.color3.hsvSaturation, Math.min(1, Theme.color3.hsvValue + 0.18), 0.65)
                                            : hRem.hovered
                                                ? Qt.hsva(Theme.color3.hsvHue, Theme.color3.hsvSaturation, Theme.color3.hsvValue, 0.42)
                                                : Qt.hsva(Theme.color3.hsvHue, Theme.color3.hsvSaturation, Theme.color3.hsvValue, 0.28)
                                        scale: maRem.pressed ? 0.96 : 1.0

                                        Behavior on color {
                                            enabled: Theme.animationsEnabled
                                            ColorAnimation { duration: 80 }
                                        }
                                        Behavior on scale {
                                            enabled: Theme.animationsEnabled
                                            NumberAnimation { duration: 80; easing.type: Easing.OutCubic }
                                        }

                                        HoverHandler { id: hRem }

                                        Text {
                                            id: lblRemTxt
                                            anchors.centerIn: parent
                                            text: I18n.t("config.language.spell_remove", "Quitar")
                                            color: Theme.color3
                                            font { pixelSize: 12; bold: true; family: Theme.fontFamily }
                                        }

                                        MouseArea {
                                            id: maRem
                                            anchors.fill: parent
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: {
                                                spellRemoveProc.command = ["python3", "-B", root.spellDictScriptPath, "remove", modelData.code];
                                                spellRemoveProc.running = true;
                                            }
                                        }
                                    }

                                    // Barra de progreso animada en tiempo real durante la instalación
                                    Rectangle {
                                        id: installProgressBar
                                        visible: !modelData.installed && (root.spellInstallingCode === modelData.code)
                                        width: 130
                                        height: 32
                                        radius: 8
                                        clip: true
                                        color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.08)
                                        border.color: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.40)
                                        border.width: 1

                                        Rectangle {
                                            id: progressFill
                                            anchors.left: parent.left
                                            anchors.top: parent.top
                                            anchors.bottom: parent.bottom
                                            width: Math.max(8, Math.round(parent.width * (Math.min(100, Math.max(0, root.spellInstallProgress)) / 100.0)))
                                            radius: 8

                                            gradient: Gradient {
                                                orientation: Gradient.Horizontal
                                                GradientStop { position: 0.0; color: Theme.accent }
                                                GradientStop { position: 1.0; color: Theme.success }
                                            }

                                            Behavior on width {
                                                enabled: Theme.animationsEnabled
                                                NumberAnimation { duration: 160; easing.type: Easing.OutCubic }
                                            }
                                        }

                                        Text {
                                            anchors.centerIn: parent
                                            text: root.spellInstallProgress + "%" + (root.spellInstallStage === "aff" ? " (reglas)" : " (vocabulario)")
                                            color: Theme.text
                                            font { pixelSize: 10; bold: true; family: Theme.fontFamily }
                                        }
                                    }

                                    // Botón Instalar (con mismo estilo y dimensiones que Aplicar)
                                    Rectangle {
                                        id: btnInstall
                                        visible: !modelData.installed && (root.spellInstallingCode !== modelData.code)
                                        implicitWidth: lblInstTxt.implicitWidth + 28
                                        implicitHeight: 32
                                        radius: 8
                                        color: maInst.pressed
                                            ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Math.min(1, Theme.accent.hsvValue + 0.18), 0.65)
                                            : hInst.hovered
                                                ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.42)
                                                : Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.28)
                                        scale: maInst.pressed ? 0.96 : 1.0

                                        Behavior on color {
                                            enabled: Theme.animationsEnabled
                                            ColorAnimation { duration: 80 }
                                        }
                                        Behavior on scale {
                                            enabled: Theme.animationsEnabled
                                            NumberAnimation { duration: 80; easing.type: Easing.OutCubic }
                                        }

                                        HoverHandler { id: hInst }

                                        Text {
                                            id: lblInstTxt
                                            anchors.centerIn: parent
                                            text: I18n.t("config.language.spell_install", "Instalar")
                                            color: Theme.accent
                                            font { pixelSize: 12; bold: true; family: Theme.fontFamily }
                                        }

                                        MouseArea {
                                            id: maInst
                                            anchors.fill: parent
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: {
                                                root.spellInstallingCode = modelData.code;
                                                root.spellInstallProgress = 5;
                                                root.spellInstallStage = "start";
                                                spellInstallProc.command = ["python3", "-B", root.spellDictScriptPath, "install", modelData.code];
                                                spellInstallProc.running = true;
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }

            Separator {}

        // ── Footer / Status / Acciones ─────────────────────────────────────
        ColumnLayout {
            Layout.fillWidth: true
            spacing: 6

            // Status message
            Text {
                id: statusText
                text: root.statusMessage
                color: root.statusIsError ? Theme.error : Theme.success
                font { family: Theme.fontFamily; pixelSize: 12; bold: true }
                visible: opacity > 0
                opacity: 0
                horizontalAlignment: Text.AlignRight
                Layout.fillWidth: true

                Behavior on opacity {
                    enabled: Theme.animationsEnabled
                    
                    NumberAnimation {
                        duration: 300
                        easing.type: Easing.InOutQuad
                        onRunningChanged: {
                            if (!running && statusText.opacity === 0) {
                                root.statusMessage = ""
                            }
                        }
                    }
                }
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: 12

                Item { Layout.fillWidth: true }

                // Cancelar
                Rectangle {
                    implicitWidth: 100
                    implicitHeight: 36
                    radius: 8
                    visible: root.hasChanges && !root.isApplying
                    color: cancelMA.pressed
                        ? Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.18)
                        : cancelHov.hovered
                            ? Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.12)
                            : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.06)
                    border.color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.10)
                    border.width: 1
                    Behavior on color {
                        enabled: Theme.animationsEnabled
                         ColorAnimation { duration: 80 } }
                    HoverHandler { id: cancelHov }
                    Text {
                        anchors.centerIn: parent
                        text: I18n.t("config.language.cancel")
                        color: Theme.text
                        font { pixelSize: 13; family: Theme.fontFamily }
                    }
                    MouseArea {
                        id: cancelMA
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.resetPending()
                    }
                }

                // Aplicar
                Rectangle {
                    implicitWidth: applyTxt.implicitWidth + 36
                    implicitHeight: 36
                    radius: 8
                    opacity: (root.hasChanges && !root.isApplying) ? 1.0 : 0.5
                    color: applyMA.pressed
                        ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Math.min(1, Theme.accent.hsvValue + 0.18), 0.65)
                        : (applyHov.hovered && root.hasChanges && !root.isApplying)
                            ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.42)
                            : Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.28)
                    scale: applyMA.pressed ? 0.96 : 1.0
                    Behavior on color {
                        enabled: Theme.animationsEnabled
                         ColorAnimation { duration: 80 } }
                    Behavior on scale {
                        enabled: Theme.animationsEnabled
                         NumberAnimation { duration: 80; easing.type: Easing.OutCubic } }
                    HoverHandler { id: applyHov }
                    Text {
                        id: applyTxt
                        anchors.centerIn: parent
                        text: root.isApplying ? I18n.t("config.language.applying") : I18n.t("config.language.apply")
                        color: Theme.accent
                        font { pixelSize: 13; bold: true; family: Theme.fontFamily }
                    }
                    MouseArea {
                        id: applyMA
                        anchors.fill: parent
                        enabled: root.hasChanges && !root.isApplying
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.applyPending()
                    }
                }
            }
        }
    }
    } // closes scroll Flickable

    Popup {
        id: variantPopup
        width: 180
        height: Math.min(180, variantsColumn.implicitHeight + 16)
        padding: 8
        modal: true
        dim: false
        focus: true
        closePolicy: Popup.CloseOnEscape | Popup.CloseOnPressOutside
        
        x: {
            if (!root.activeVariantBtn) return 0
            var dep = root.width + root.height + root.activeVariantBtn.x + root.activeVariantBtn.y + root.activeVariantBtn.width + root.activeVariantBtn.height
            var globalCoords = root.activeVariantBtn.mapToItem(root, 0, 0)
            return globalCoords.x + root.activeVariantBtn.width - width
        }
        y: {
            if (!root.activeVariantBtn) return 0
            var dep = root.width + root.height + root.activeVariantBtn.x + root.activeVariantBtn.y + root.activeVariantBtn.width + root.activeVariantBtn.height
            var globalCoords = root.activeVariantBtn.mapToItem(root, 0, 0)
            return globalCoords.y + root.activeVariantBtn.height + 4
        }
        
        onClosed: {
            root.activeVariantBtn = null
        }
        
        background: Rectangle {
            color: Qt.hsva(Theme.surface.hsvHue < 0 ? 0 : Theme.surface.hsvHue, Theme.surface.hsvSaturation, Math.min(1, Theme.surface.hsvValue + 0.05), 1)
            border.color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.12)
            border.width: 1
            radius: 8
        }
        
        property int targetLayoutIndex: -1

        Flickable {
            anchors.fill: parent
            clip: true
            contentHeight: variantsColumn.implicitHeight
            boundsBehavior: Flickable.StopAtBounds

            ScrollBar.vertical: CustomScrollBar { id: varSb; alwaysOn: true; thumbOpacity: 0.6 }

            ColumnLayout {
                id: variantsColumn
                width: parent.width - (varSb.isShowing ? 8 : 0)
                spacing: 0

                Repeater {
                    model: kbdVariantsModel
                    delegate: Item {
                        Layout.fillWidth: true
                        Layout.preferredHeight: 28

                        // GTK4 Adwaita-style hover: accent pill con margen horizontal y borde
                        Rectangle {
                            anchors {
                                fill: parent
                                leftMargin: 4
                                rightMargin: 4
                                topMargin: 1
                                bottomMargin: 1
                            }
                            radius: 5
                            color: varItemMA.containsMouse
                                ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.12)
                                : "transparent"
                            border.color: varItemMA.containsMouse
                                ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.4)
                                : "transparent"
                            border.width: 1

                            Behavior on color {
                                ColorAnimation { duration: 80 }
                            }
                            Behavior on border.color {
                                ColorAnimation { duration: 80 }
                            }
                        }

                        Text {
                            anchors.fill: parent
                            anchors.leftMargin: 12
                            verticalAlignment: Text.AlignVCenter
                            text: code === "" ? I18n.t("config.language.keyboard_variant_default") : code
                            color: varItemMA.containsMouse ? Theme.accent : Theme.text
                            font { family: Theme.fontFamily; pixelSize: 13 }
                        }

                        Rectangle {
                            anchors.right: parent.right
                            anchors.rightMargin: 8
                            anchors.verticalCenter: parent.verticalCenter
                            width: 6; height: 6
                            radius: 3
                            color: Theme.accent
                            visible: {
                                if (variantPopup.targetLayoutIndex === -1) return false
                                var currentVar = root.pendingKeyboardVariants[variantPopup.targetLayoutIndex]
                                return (currentVar === code) || (code === "" && !currentVar)
                            }
                        }

                        MouseArea {
                            id: varItemMA
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                if (variantPopup.targetLayoutIndex !== -1) {
                                    var newVars = root.pendingKeyboardVariants.slice()
                                    newVars[variantPopup.targetLayoutIndex] = code
                                    root.pendingKeyboardVariants = newVars
                                }
                                variantPopup.close()
                            }
                        }
                    }
                }
            }
        }
    }

    component Separator: Rectangle {
        Layout.fillWidth: true
        height: 1
        color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.07)
        Layout.topMargin: 4
        Layout.bottomMargin: 4
    }

    ContextMenu {
        id: sharedContextMenu
    }
}
