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
import CripertoShell 1.0

Item {
    id: root
    width: parent ? parent.width : 0
    height: parent ? parent.height : 0

    // Estado
    property string pendingLanguage: I18n.currentLanguage
    property string activeSystemLocale: ""
    property string pendingSystemLocale: ""
    property var activeKeyboardLayouts: []
    property var pendingKeyboardLayouts: []
    property string activeKeyboardModel: ""
    property string pendingKeyboardModel: ""
    property var activeKeyboardVariants: []
    property var pendingKeyboardVariants: []

    property bool commonKbdMenuOpen: false
    property string selectedCommonKbdCode: ""
    property bool modelMenuOpen: false
    property int activeVariantMenuIndex: -1
    property Item activeVariantBtn: null

    property string statusKey: ""
    property bool statusIsError: false

    function _updateStatusTimer() {
        if (statusKey !== "") {
            statusText.opacity = 1
            if (isApplying) {
                statusTimer.stop()
            } else {
                statusTimer.restart()
            }
        } else {
            statusText.opacity = 0
            statusTimer.stop()
        }
    }

    function _closeAllMenus() {
        if (uiLangCombo.menuOpen) uiLangCombo.menuOpen = false
        if (sysLangCombo.menuOpen) sysLangCombo.menuOpen = false
        if (kbdModelCombo.menuOpen) kbdModelCombo.menuOpen = false
        commonKbdMenuOpen = false
        variantPopup.close()
    }

    onStatusKeyChanged: _updateStatusTimer()
    onIsApplyingChanged: if (!isApplying && statusKey !== "") statusTimer.restart()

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

    readonly property bool isApplying: sysLocaleApplyProcess.running || kbdLayoutApplyProcess.running

    function resetPending() {
        pendingLanguage = I18n.currentLanguage
        pendingSystemLocale = activeSystemLocale
        pendingKeyboardLayouts = activeKeyboardLayouts.slice()
        pendingKeyboardVariants = activeKeyboardVariants.slice()
        pendingKeyboardModel = activeKeyboardModel
        statusKey = ""
        statusIsError = false
        activeVariantMenuIndex = -1
        modelMenuOpen = false
        activeVariantBtn = null
        _closeAllMenus()
    }

    function applyPending() {
        if (!hasChanges || isApplying) return
        _closeAllMenus()
        statusIsError = false

        var didUiChange = (pendingLanguage !== I18n.currentLanguage)
        var didSysChange = (pendingSystemLocale !== activeSystemLocale && pendingSystemLocale !== "")
        var didKbdChange = hasKbdChanges

        if (didSysChange) {
            var charset = "UTF-8"
            for (var i = 0; i < systemLocaleOptions.length; i++) {
                if (systemLocaleOptions[i].value === pendingSystemLocale) {
                    charset = systemLocaleOptions[i].charset
                    break
                }
            }
            applySystemLocale(pendingSystemLocale, charset)
        }

        if (didKbdChange) {
            applyKbdLayouts(pendingKeyboardLayouts, pendingKeyboardVariants, pendingKeyboardModel)
        }

        if (didUiChange) {
            I18n.setLanguage(pendingLanguage)
        }

        if (didSysChange || didKbdChange) {
            statusKey = "config.language.applying_changes"
        } else if (didUiChange) {
            statusKey = "config.language.ui_updated"
        }
        _updateStatusTimer()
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

    // Backend / Procesos
    property var systemLocaleOptions: []
    property var _localeBuffer: []
    property var _localeSeen: ({})

    property var commonKbdLayouts: [
        {"code": "us"},
        {"code": "es"},
        {"code": "latam"},
        {"code": "br"},
        {"code": "fr"},
        {"code": "de"},
        {"code": "it"},
        {"code": "pt"},
        {"code": "ru"},
        {"code": "gb"}
    ]

    Process {
        id: localeGenLoader
        command: ["sh", "-c", "grep -E '^(#[a-z]|[a-z])' /etc/locale.gen | sed -E 's/^# *//' | sort -u"]
        running: true
        onStarted: {
            root._localeBuffer = []
            root._localeSeen = ({})
        }
        stdout: SplitParser {
            onRead: line => {
                var cleaned = line.trim()
                if (cleaned) {
                    var parts = cleaned.split(/\s+/)
                    var loc = parts[0]
                    var charset = parts[1] || "UTF-8"
                    if (!root._localeSeen[loc]) {
                        root._localeSeen[loc] = true
                        root._localeBuffer.push({
                            value: loc,
                            label: loc + " (" + charset + ")",
                            charset: charset,
                            search: charset
                        })
                    }
                }
            }
        }
        onExited: {
            root.systemLocaleOptions = root._localeBuffer.slice()
            root._localeBuffer = []
            root._localeSeen = ({})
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
        path: (Quickshell.env("XDG_CONFIG_HOME") || (Quickshell.env("HOME") + "/.config")) + "/hypr/defaults/input.lua"
        preload: true
        watchChanges: true
        printErrors: false
        onLoaded: parseKbdLayouts()
        onFileChanged: {
            reload()
            parseKbdLayouts()
        }
    }

    FileView {
        id: inputLocalLuaFile
        path: (Quickshell.env("XDG_CONFIG_HOME") || (Quickshell.env("HOME") + "/.config")) + "/hypr/local/input.local.lua"
        preload: true
        watchChanges: true
        printErrors: false
        onLoaded: parseKbdLayouts()
        onLoadFailed: parseKbdLayouts()
        onFileChanged: {
            reload()
            parseKbdLayouts()
        }
    }

    function parseKbdLayouts() {
        var baseTxt = inputLuaFile.text() || ""
        var localTxt = inputLocalLuaFile.text() || ""

        var layVal = HyprlandConfig._readLuaField(baseTxt, ["hl.config", "input"], "kb_layout", undefined)
        var localLay = HyprlandConfig._readLuaField(localTxt, ["hl.config", "input"], "kb_layout", undefined)
        if (localLay !== undefined) layVal = localLay

        var varVal = HyprlandConfig._readLuaField(baseTxt, ["hl.config", "input"], "kb_variant", undefined)
        var localVar = HyprlandConfig._readLuaField(localTxt, ["hl.config", "input"], "kb_variant", undefined)
        if (localVar !== undefined) varVal = localVar

        var modVal = HyprlandConfig._readLuaField(baseTxt, ["hl.config", "input"], "kb_model", undefined)
        var localMod = HyprlandConfig._readLuaField(localTxt, ["hl.config", "input"], "kb_model", undefined)
        if (localMod !== undefined) modVal = localMod

        // 1. Layouts
        var layoutsList = []
        if (layVal !== undefined && layVal !== null) {
            var layoutsStr = String(layVal)
            layoutsList = layoutsStr ? layoutsStr.split(",").filter(function(x) { return x.trim() !== ""; }) : []
            activeKeyboardLayouts = layoutsList
        } else {
            activeKeyboardLayouts = []
        }

        // 2. Variants
        var variantsList = []
        if (varVal !== undefined && varVal !== null) {
            var variantsStr = String(varVal)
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
        var modelStr = (modVal !== undefined && modVal !== null) ? String(modVal).trim() : ""
        activeKeyboardModel = modelStr

        // Copy to pending if there are no pending changes
        if (pendingKeyboardLayouts.length === 0 || !hasKbdChanges) {
            pendingKeyboardLayouts = layoutsList.slice()
            pendingKeyboardVariants = variantsList.slice()
            pendingKeyboardModel = modelStr
        }
    }

    function applySystemLocale(locale, charset) {
        var cleanLoc = String(locale || "").trim()
        var cleanCharset = String(charset || "UTF-8").trim()
        if (!/^[A-Za-z0-9_.@-]+$/.test(cleanLoc) || !/^[A-Za-z0-9_.-]+$/.test(cleanCharset)) {
            statusIsError = true
            statusKey = "config.language.system_error"
            return
        }
        var askpass = (Quickshell.env("XDG_CONFIG_HOME") || (Quickshell.env("HOME") + "/.config")) + "/quickshell/CripertoShell/modules/polkit/asksudo"
        var innerScript = "loc=\"$1\"; cs=\"$2\"; "
                + "(awk -v loc=\"$loc\" -v cs=\"$cs\" '{ if (index($0, \"#\") == 1 && index($0, loc) > 0 && index($0, cs) > 0) sub(/^#[[:space:]]*/, \"\"); print }' /etc/locale.gen > /etc/locale.gen.tmp "
                + "&& mv -f /etc/locale.gen.tmp /etc/locale.gen && locale-gen && printf 'LANG=%s\\n' \"$loc\" > /etc/locale.conf) "
                + "|| (command -v localectl >/dev/null 2>&1 && localectl set-locale \"LANG=$loc\")"
        sysLocaleApplyProcess.command = ["env", "SUDO_ASKPASS=" + askpass, "sudo", "-A", "sh", "-c", innerScript, "_", cleanLoc, cleanCharset]
        sysLocaleApplyProcess.running = true
    }

    Process {
        id: sysLocaleApplyProcess
        running: false
        onExited: (exitCode, exitStatus) => {
            if (exitCode === 0) {
                statusIsError = false
                statusKey = "config.language.system_updated"
                activeSystemLocale = pendingSystemLocale
                activeLocaleLoader.running = true
            } else {
                statusIsError = true
                statusKey = "config.language.system_error"
            }
        }
    }

    function applyKbdLayouts(layouts, variants, model) {
        var newLayoutsStr = layouts.join(",")
        var newVariantsStr = variants.slice(0, layouts.length).join(",")
        var newModelStr = model || ""
        var hyprDir = (Quickshell.env("XDG_CONFIG_HOME") || (Quickshell.env("HOME") + "/.config")) + "/hypr"
        var localDir = hyprDir + "/local"
        var targetInput = localDir + "/input.local.lua"
        var origLocal = inputLocalLuaFile.text() || ""
        var nextContent = origLocal.trim() !== ""
            ? origLocal
            : "-- Overrides locales (editado por CripertoShell)\nhl.config({\n    input = {\n    },\n})\n"
        nextContent = HyprlandConfig._writeLuaField(nextContent, ["hl.config", "input"], "kb_layout", JSON.stringify(newLayoutsStr))
        nextContent = HyprlandConfig._writeLuaField(nextContent, ["hl.config", "input"], "kb_variant", JSON.stringify(newVariantsStr))
        nextContent = HyprlandConfig._writeLuaField(nextContent, ["hl.config", "input"], "kb_model", JSON.stringify(newModelStr))
        kbdLayoutApplyProcess.command = [
            "sh", "-c",
            "mkdir -p \"$1\" && tmp=\"${2}.tmp.$$\" && printf '%s' \"$3\" > \"$tmp\" && mv -f \"$tmp\" \"$2\"",
            "_", localDir, targetInput, nextContent
        ]
        kbdLayoutApplyProcess.running = true
    }

    Process {
        id: kbdLayoutApplyProcess
        running: false
        onExited: (exitCode, exitStatus) => {
            if (exitCode === 0) {
                statusIsError = false
                statusKey = "config.language.keyboard_updated"
                activeKeyboardLayouts = pendingKeyboardLayouts.slice()
                activeKeyboardVariants = pendingKeyboardVariants.slice()
                activeKeyboardModel = pendingKeyboardModel
                inputLocalLuaFile.reload()
                HyprlandConfig.triggerReload()
            } else {
                statusIsError = true
                statusKey = "config.language.keyboard_error"
            }
        }
    }

    property var _rawKbdModels: []
    property var _kbdModelBuffer: []
    property var _kbdModelSeen: ({})
    readonly property var kbdModelOptions: {
        var _lang = I18n.currentLanguage
        var _strs = I18n.strings
        var defLabel = I18n.t("config.language.keyboard_model_default_generic", "Default (generic)")
        var defSearch = "default " + I18n.t("config.language.keyboard_model_default", "Default")
        var out = [{ value: "", label: defLabel, search: defSearch }]
        for (var i = 0; i < _rawKbdModels.length; i++) {
            out.push({ value: _rawKbdModels[i], label: _rawKbdModels[i] })
        }
        return out
    }

    Process {
        id: kbdModelsLoader
        command: ["localectl", "list-x11-keymap-models"]
        running: true
        onStarted: {
            root._kbdModelBuffer = []
            root._kbdModelSeen = ({ "": true })
        }
        stdout: SplitParser {
            onRead: line => {
                var m = line.trim()
                if (m && !root._kbdModelSeen[m]) {
                    root._kbdModelSeen[m] = true
                    root._kbdModelBuffer.push(m)
                }
            }
        }
        onExited: {
            root._rawKbdModels = root._kbdModelBuffer.slice()
            root._kbdModelBuffer = []
            root._kbdModelSeen = ({})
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

    // Layout Visual (scroll + footer fijo abajo como en DisplaysManager)
    ColumnLayout {
        anchors.fill: parent
        spacing: 6

        Flickable {
            id: scroll
            Layout.fillWidth: true
            Layout.fillHeight: true
            contentHeight: mainCol.implicitHeight + 16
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

            SettingsHeader { lineOnly: true; topSpacing: 4; bottomSpacing: 4 }

            // SECCIÓN 1: Idioma de la interfaz (Quickshell)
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

                        SettingsComboBox {
                            id: uiLangCombo
                            currentValue: root.pendingLanguage
                            options: I18n.availableLanguages.map(l => ({
                                value: l.code,
                                label: (l.name || l.code) + "  ·  " + (l.nameEn || l.code)
                            }))
                            onMenuOpenChanged: {
                                if (menuOpen) {
                                    if (sysLangCombo.menuOpen) sysLangCombo.menuOpen = false
                                    if (kbdModelCombo.menuOpen) kbdModelCombo.menuOpen = false
                                    root.commonKbdMenuOpen = false
                                    variantPopup.close()
                                }
                            }
                            onSelected: val => { root.pendingLanguage = String(val) }
                        }
                    }

            SettingsHeader { lineOnly: true; topSpacing: 4; bottomSpacing: 4 }

            // SECCIÓN 2: Idioma del sistema (OS)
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

                        SettingsComboBox {
                            id: sysLangCombo
                            currentValue: root.pendingSystemLocale
                            placeholder: I18n.t("config.language.system_select")
                            options: root.systemLocaleOptions
                            searchable: true
                            searchPlaceholder: I18n.t("config.language.system_search")
                            maxDropHeight: 220
                            contextMenu: sharedContextMenu
                            onMenuOpenChanged: {
                                if (menuOpen) {
                                    if (uiLangCombo.menuOpen) uiLangCombo.menuOpen = false
                                    if (kbdModelCombo.menuOpen) kbdModelCombo.menuOpen = false
                                    root.commonKbdMenuOpen = false
                                    variantPopup.close()
                                }
                            }
                            onSelected: val => { root.pendingSystemLocale = String(val) }
                        }
                    }

            SettingsHeader { lineOnly: true; topSpacing: 4; bottomSpacing: 4 }

            // SECCIÓN 3: Distribución del teclado (Hyprland)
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
                        text: I18n.t("config.language.keyboard_title", "Keyboard Layout").toUpperCase()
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
                                            enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive && (kbdListContainer.draggingIndex !== -1 && index !== kbdListContainer.draggingIndex)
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
                                                        if (uiLangCombo.menuOpen) uiLangCombo.menuOpen = false
                                                        if (sysLangCombo.menuOpen) sysLangCombo.menuOpen = false
                                                        if (kbdModelCombo.menuOpen) kbdModelCombo.menuOpen = false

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
                                            var kname = I18n.t("config.language.layouts." + root.selectedCommonKbdCode)
                                            return (kname !== "config.language.layouts." + root.selectedCommonKbdCode)
                                                ? kname
                                                : I18n.t("config.language.layouts.default_label", "Layout '{code}'").replace("{code}", root.selectedCommonKbdCode)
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
                                            enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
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
                                                        if (uiLangCombo.menuOpen) uiLangCombo.menuOpen = false
                                                        if (sysLangCombo.menuOpen) sysLangCombo.menuOpen = false
                                                        if (kbdModelCombo.menuOpen) kbdModelCombo.menuOpen = false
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
                                    enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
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
                                enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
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
                                        delegate: LanguageRowDelegate {
                                            rowHeight: 32
                                            titlePixelSize: Theme.fontSizeBody
                                            titleText: {
                                                var key = "config.language.layouts." + modelData.code
                                                var name = I18n.t(key)
                                                if (name === key) {
                                                    name = I18n.t("config.language.layouts.default_label", "Layout '{code}'").replace("{code}", modelData.code)
                                                }
                                                return name + " (" + modelData.code + ")"
                                            }
                                            onClicked: {
                                                root.selectedCommonKbdCode = modelData.code
                                                root.commonKbdMenuOpen = false
                                            }
                                        }
                                    }
                                }
                            }
                        }

                        SettingsHeader { lineOnly: true; topSpacing: 4; bottomSpacing: 4 }

                        // Keyboard Model Section
                        Text {
                            text: I18n.t("config.language.keyboard_model_title", "Keyboard Model").toUpperCase()
                            color: Theme.muted
                            font {
                                pixelSize: 10
                                bold: true
                                letterSpacing: 1.2
                                family: Theme.fontFamily
                            }
                        }

                        SettingsComboBox {
                            id: kbdModelCombo
                            currentValue: root.pendingKeyboardModel
                            placeholder: I18n.t("config.language.keyboard_model_default")
                            options: root.kbdModelOptions
                            searchable: true
                            searchPlaceholder: I18n.t("config.language.keyboard_model_search")
                            contextMenu: sharedContextMenu
                            onMenuOpenChanged: {
                                root.modelMenuOpen = menuOpen
                                if (menuOpen) {
                                    if (uiLangCombo.menuOpen) uiLangCombo.menuOpen = false
                                    if (sysLangCombo.menuOpen) sysLangCombo.menuOpen = false
                                    root.commonKbdMenuOpen = false
                                    root.activeVariantMenuIndex = -1
                                    variantPopup.close()
                                }
                            }
                            onSelected: val => { root.pendingKeyboardModel = String(val) }
                        }
                    }
                }
            } // closes scroll Flickable

        // Footer fijo abajo (igual que DisplaysManager.qml)
        RowLayout {
            Layout.fillWidth: true
            Layout.leftMargin: 10
            Layout.rightMargin: 10
            Layout.topMargin: 4
            Layout.bottomMargin: 4
            spacing: 8

            // Status message reactivo al idioma activo
            Text {
                id: statusText
                Layout.fillWidth: true
                text: root.statusKey !== "" ? I18n.t(root.statusKey) : ""
                color: root.statusIsError ? Theme.danger : Theme.success
                font { family: Theme.fontFamily; pixelSize: 12; bold: true }
                opacity: 0
                elide: Text.ElideRight

                Behavior on opacity {
                    enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive

                    NumberAnimation {
                        duration: 300
                        easing.type: Easing.InOutQuad
                        onRunningChanged: {
                            if (!running && statusText.opacity === 0) {
                                root.statusKey = ""
                            }
                        }
                    }
                }
            }

            SettingsActionButton {
                visible: root.hasChanges && !root.isApplying
                text: I18n.t("config.language.cancel", "Cancel")
                iconSource: Theme.iconsPath + "x.svg"
                iconSize: 13
                btnColor: Theme.color2
                implicitHeight: 34
                fontSize: 12
                horizontalPadding: 28
                onClicked: root.resetPending()
            }

            SettingsActionButton {
                text: root.isApplying
                    ? I18n.t("config.language.applying", "Applying…")
                    : I18n.t("config.language.apply", "Apply")
                btnColor: Theme.accent
                implicitHeight: 34
                fontSize: 13
                horizontalPadding: 32
                indicatorVisible: root.hasChanges && !root.isApplying
                active: root.hasChanges && !root.isApplying
                onClicked: root.applyPending()
            }
        }
    } // closes root ColumnLayout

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
                    delegate: LanguageRowDelegate {
                        rowHeight: 28
                        horizontalPadding: 12
                        pillMarginV: 1
                        pillRadius: 5
                        dotSize: 6
                        dotMarginRight: 8
                        titleText: code === "" ? I18n.t("config.language.keyboard_variant_default") : code
                        selected: {
                            if (variantPopup.targetLayoutIndex === -1) return false
                            var currentVar = root.pendingKeyboardVariants[variantPopup.targetLayoutIndex]
                            return (currentVar === code) || (code === "" && !currentVar)
                        }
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

    ContextMenu {
        id: sharedContextMenu
    }

    Component.onDestruction: {
        if (localeGenLoader.running) localeGenLoader.running = false
        if (activeLocaleLoader.running) activeLocaleLoader.running = false
        if (sysLocaleApplyProcess.running) sysLocaleApplyProcess.running = false
        if (kbdLayoutApplyProcess.running) kbdLayoutApplyProcess.running = false
        if (kbdModelsLoader.running) kbdModelsLoader.running = false
        if (kbdVariantsLoader.running) kbdVariantsLoader.running = false
    }
}
