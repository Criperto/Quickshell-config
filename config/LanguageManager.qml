// LanguageManager.qml — vista del módulo "Idioma" (Sistema).
//
// Lista y cambia:
// 1. Idioma de la interfaz de Quickshell (availableLanguages desde meta.json)
// 2. Idioma del sistema (descomenta en /etc/locale.gen y actualiza /etc/locale.conf)
// 3. Distribución del teclado de Hyprland (en input.lua)
//
// Usa sudo -A para cambiar archivos de sistema de forma segura.

import "."
import ".."
import QtQuick
import QtQuick.Controls
import QtQuick.Effects
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Widgets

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

    property bool uiLangMenuOpen: false
    property bool sysLangMenuOpen: false
    property string sysLangSearchText: ""
    property bool commonKbdMenuOpen: false
    property string selectedCommonKbdCode: ""

    property string statusMessage: ""
    property bool statusIsError: false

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
        statusMessage = ""
        uiLanguageChanging = false
        uiLangApplyTimer.stop()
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
            applyKbdLayouts(pendingKeyboardLayouts)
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
        var idx = newList.indexOf(code)
        if (idx !== -1) {
            newList.splice(idx, 1)
        }
        newList.unshift(code) // Agregar al inicio de todo (parte superior de la lista)
        pendingKeyboardLayouts = newList
    }

    function removeKbdLayout(index) {
        var newList = pendingKeyboardLayouts.slice()
        newList.splice(index, 1)
        pendingKeyboardLayouts = newList
    }

    function moveKbdLayout(index, direction) {
        var newList = pendingKeyboardLayouts.slice()
        var targetIndex = index + direction
        if (targetIndex >= 0 && targetIndex < newList.length) {
            var temp = newList[index]
            newList[index] = newList[targetIndex]
            newList[targetIndex] = temp
            pendingKeyboardLayouts = newList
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
        var match = content.match(/kb_layout\s*=\s*\"([^\"]*)\"/)
        if (match) {
            var layoutsStr = match[1]
            var list = layoutsStr ? layoutsStr.split(",").filter(function(x) { return x.trim() !== ""; }) : []
            activeKeyboardLayouts = list
            if (pendingKeyboardLayouts.length === 0 || !hasKbdChanges) {
                pendingKeyboardLayouts = list.slice()
            }
        }
    }

    function applySystemLocale(locale, charset) {
        var cmd = "env SUDO_ASKPASS=\"" + Quickshell.env("HOME") + "/.config/quickshell/polkit/asksudo\" sudo -A sh -c '"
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

    function applyKbdLayouts(layouts) {
        var newLayoutsStr = layouts.join(",")
        var cmd = "sed -i -E 's/(kb_layout\\s*=\\s*\")[^\"]*(\")/\\1" + newLayoutsStr + "\\2/' \"" + Quickshell.env("HOME") + "/.config/hypr/input.lua\""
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
                inputLuaFile.reload()
            } else {
                statusMessage = I18n.t("config.language.keyboard_error")
                statusIsError = true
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
    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 16
        spacing: 12

        // Cabecera Principal
        ColumnLayout {
            Layout.fillWidth: true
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

        Rectangle {
            Layout.fillWidth: true; Layout.preferredHeight: 1
            color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.12)
        }

        // Scroll principal con los controles agrupados
        Flickable {
            id: mainScroll
            Layout.fillWidth: true
            Layout.fillHeight: true
            clip: true
            contentHeight: mainCol.implicitHeight + 24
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
                id: mainCol
                width: mainScroll.width - 12
                spacing: 16

                // CARD 1: Idioma de la interfaz (Quickshell)
                Rectangle {
                    Layout.fillWidth: true
                    implicitHeight: uiCardLayout.implicitHeight + 24
                    radius: 12
                    color: Qt.hsva(Theme.surface.hsvHue, Theme.surface.hsvSaturation, Math.min(1, Theme.surface.hsvValue + 0.02), 1)
                    border.color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.08)
                    border.width: 1

                    ColumnLayout {
                        id: uiCardLayout
                        anchors.fill: parent
                        anchors.margins: 12
                        spacing: 10

                        Text {
                            text: I18n.t("config.language.ui_title")
                            color: Theme.text
                            font { pixelSize: 14; bold: true; family: Theme.fontFamily }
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
                            Behavior on color { ColorAnimation { duration: 100 } }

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
                                    Behavior on rotation { NumberAnimation { duration: 150; easing.type: Easing.InOutQuad } }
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
                                }
                            }
                        }

                        // Collapsible UI languages list
                        Rectangle {
                            Layout.fillWidth: true
                            clip: true
                            Layout.preferredHeight: root.uiLangMenuOpen ? Math.min(180, uiLangDropInner.implicitHeight) : 0
                            Behavior on Layout.preferredHeight { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
                            radius: 8
                            color: Qt.hsva(Theme.surface.hsvHue, Theme.surface.hsvSaturation, Math.min(1, Theme.surface.hsvValue + 0.05), 1)
                            border.color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.1)
                            border.width: root.uiLangMenuOpen ? 1 : 0

                            Flickable {
                                anchors.fill: parent
                                clip: true
                                contentHeight: uiLangDropInner.implicitHeight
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
                                    id: uiLangDropInner
                                    width: parent.width - 12
                                    spacing: 0

                                    Repeater {
                                        model: I18n.availableLanguages
                                        delegate: Rectangle {
                                            Layout.preferredHeight: 34
                                            Layout.fillWidth: true
                                            color: uiItemMA.containsMouse
                                                ? Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.08)
                                                : "transparent"

                                            Text {
                                                anchors.fill: parent
                                                anchors.leftMargin: 12
                                                verticalAlignment: Text.AlignVCenter
                                                text: (modelData.name || modelData.code) + "  ·  " + (modelData.nameEn || modelData.code)
                                                color: Theme.text
                                                font { family: Theme.fontFamily; pixelSize: 13 }
                                            }

                                            Rectangle {
                                                anchors.right: parent.right
                                                anchors.rightMargin: 12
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
                }

                // CARD 2: Idioma del sistema
                Rectangle {
                    Layout.fillWidth: true
                    implicitHeight: sysCardLayout.implicitHeight + 24
                    radius: 12
                    color: Qt.hsva(Theme.surface.hsvHue, Theme.surface.hsvSaturation, Math.min(1, Theme.surface.hsvValue + 0.02), 1)
                    border.color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.08)
                    border.width: 1

                    ColumnLayout {
                        id: sysCardLayout
                        anchors.fill: parent
                        anchors.margins: 12
                        spacing: 10

                        Text {
                            text: I18n.t("config.language.system_title")
                            color: Theme.text
                            font { pixelSize: 14; bold: true; family: Theme.fontFamily }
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
                            Behavior on color { ColorAnimation { duration: 100 } }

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
                                    Behavior on rotation { NumberAnimation { duration: 150; easing.type: Easing.InOutQuad } }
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
                                }
                            }
                        }

                        // Search box for locales (only visible if dropdown is open)
                        TextField {
                            id: sysLangSearch
                            visible: root.sysLangMenuOpen
                            placeholderText: I18n.t("config.language.system_search")
                            Layout.fillWidth: true
                            color: Theme.text
                            font { family: Theme.fontFamily; pixelSize: 13 }
                            background: Rectangle {
                                color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.06)
                                border.color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.12)
                                border.width: 1
                                radius: 8
                            }
                            onTextChanged: root.sysLangSearchText = text
                        }

                        // Collapsible system languages list
                        Rectangle {
                            Layout.fillWidth: true
                            clip: true
                            Layout.preferredHeight: root.sysLangMenuOpen ? Math.min(220, sysLangDropInner.implicitHeight) : 0
                            Behavior on Layout.preferredHeight { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
                            radius: 8
                            color: Qt.hsva(Theme.surface.hsvHue, Theme.surface.hsvSaturation, Math.min(1, Theme.surface.hsvValue + 0.05), 1)
                            border.color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.1)
                            border.width: root.sysLangMenuOpen ? 1 : 0

                            Flickable {
                                anchors.fill: parent
                                clip: true
                                contentHeight: sysLangDropInner.implicitHeight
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
                                    id: sysLangDropInner
                                    width: parent.width - 12
                                    spacing: 0

                                    Repeater {
                                        model: systemLocalesModel
                                        delegate: Rectangle {
                                            // Simple javascript filter:
                                            visible: {
                                                var s = root.sysLangSearchText.trim().toLowerCase()
                                                return !s || locale.toLowerCase().indexOf(s) !== -1 || charset.toLowerCase().indexOf(s) !== -1
                                            }
                                            Layout.preferredHeight: visible ? 34 : 0
                                            Layout.fillWidth: true
                                            color: sysItemMA.containsMouse
                                                ? Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.08)
                                                : "transparent"

                                            Text {
                                                anchors.fill: parent
                                                anchors.leftMargin: 12
                                                verticalAlignment: Text.AlignVCenter
                                                text: locale + " (" + charset + ")"
                                                color: Theme.text
                                                font { family: Theme.fontFamily; pixelSize: 13 }
                                            }

                                            Rectangle {
                                                anchors.right: parent.right
                                                anchors.rightMargin: 12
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
                }

                // CARD 3: Distribución del teclado (Hyprland)
                Rectangle {
                    Layout.fillWidth: true
                    implicitHeight: kbdCardLayout.implicitHeight + 24
                    radius: 12
                    color: Qt.hsva(Theme.surface.hsvHue, Theme.surface.hsvSaturation, Math.min(1, Theme.surface.hsvValue + 0.02), 1)
                    border.color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.08)
                    border.width: 1

                    ColumnLayout {
                        id: kbdCardLayout
                        anchors.fill: parent
                        anchors.margins: 12
                        spacing: 10

                        Text {
                            text: I18n.t("config.language.keyboard_title")
                            color: Theme.text
                            font { pixelSize: 14; bold: true; family: Theme.fontFamily }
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
                                    height: kbdListContainer.rowHeight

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
                                            enabled: kbdListContainer.draggingIndex !== -1 && index !== kbdListContainer.draggingIndex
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

                                                    property real pressYInContainer: 0

                                                    onPressed: (mouse) => {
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
                                                                var currentVal = Array.from(root.pendingKeyboardLayouts)
                                                                var element = currentVal.splice(kbdListContainer.draggingIndex, 1)[0]
                                                                currentVal.splice(targetIdx, 0, element)
                                                                root.pendingKeyboardLayouts = currentVal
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
                                                    onClicked: root.removeKbdLayout(index)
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
                                        Behavior on rotation { NumberAnimation { duration: 150 } }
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
                                    }
                                }
                            }

                            // Custom code text input
                            TextField {
                                id: kbdCustomInput
                                placeholderText: I18n.t("config.language.keyboard_custom")
                                Layout.fillWidth: true
                                Layout.preferredHeight: 36
                                color: Theme.text
                                font { family: Theme.fontFamily; pixelSize: 12 }
                                background: Rectangle {
                                    color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.04)
                                    border.color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.1)
                                    border.width: 1
                                    radius: 8
                                }
                            }

                            // Add button
                            Rectangle {
                                implicitWidth: 80
                                implicitHeight: 36
                                radius: 8
                                readonly property bool canAdd: kbdCustomInput.text.trim() !== "" || root.selectedCommonKbdCode !== ""
                                color: canAdd
                                    ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.22)
                                    : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.02)
                                border.color: canAdd
                                    ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.4)
                                    : "transparent"
                                border.width: 1
                                opacity: canAdd ? 1.0 : 0.4

                                Text {
                                    anchors.centerIn: parent
                                    text: I18n.t("config.language.keyboard_add")
                                    color: parent.canAdd ? Theme.accent : Theme.muted
                                    font { family: Theme.fontFamily; pixelSize: 12; bold: true }
                                }
                                MouseArea {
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
                                    }
                                }
                            }
                        }

                        // Collapsible Common Keyboard Layouts Selector List
                        Rectangle {
                            Layout.fillWidth: true
                            clip: true
                            Layout.preferredHeight: root.commonKbdMenuOpen ? Math.min(180, commonKbdListInner.implicitHeight) : 0
                            Behavior on Layout.preferredHeight { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
                            radius: 8
                            color: Qt.hsva(Theme.surface.hsvHue, Theme.surface.hsvSaturation, Math.min(1, Theme.surface.hsvValue + 0.05), 1)
                            border.color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.1)
                            border.width: root.commonKbdMenuOpen ? 1 : 0

                            Flickable {
                                anchors.fill: parent
                                clip: true
                                contentHeight: commonKbdListInner.implicitHeight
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
                                    id: commonKbdListInner
                                    width: parent.width - 12
                                    spacing: 0

                                    Repeater {
                                        model: root.commonKbdLayouts
                                        delegate: Rectangle {
                                            Layout.fillWidth: true
                                            Layout.preferredHeight: 32
                                            color: commonItemMA.containsMouse
                                                ? Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.08)
                                                : "transparent"

                                            Text {
                                                anchors.fill: parent
                                                anchors.leftMargin: 12
                                                verticalAlignment: Text.AlignVCenter
                                                text: {
                                                    var name = I18n.t("config.language.layouts." + modelData.code)
                                                    return name + " (" + modelData.code + ")"
                                                }
                                                color: Theme.text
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
                    }
                }
            }
        }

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
                    Behavior on color { ColorAnimation { duration: 80 } }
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
                    Behavior on color { ColorAnimation { duration: 80 } }
                    Behavior on scale { NumberAnimation { duration: 80; easing.type: Easing.OutCubic } }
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
}
