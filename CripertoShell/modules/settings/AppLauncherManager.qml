// AppLauncherManager.qml — Vista de control/configuración propia para el lanzador de aplicaciones (AppLauncher).
// Mantiene los mismos elementos de la interfaz original (del SchemaForm),
// pero con un archivo QML dedicado y enlace directo a las propiedades de AppService.

import "."

import QtQuick
import QtQuick.Layouts
import QtQuick.Effects
import QtQuick.Controls
import Quickshell
import Quickshell.Io
import Quickshell.Widgets
import CripertoShell 1.0

Item {
    id: root

    // Estado Modal de Edición de Bangs
    property bool   bangEditMode:   false
    property int    bangEditIndex:  -1      // -1 = nuevo, >= 0 = editar
    property string bangEditName:   ""
    property string bangEditPrefix: ""
    property string bangEditUrl:    ""

    // Validaciones para el modal
    readonly property bool _bangPrefixValid:  bangEditPrefix.trim().length >= 1
    readonly property bool _bangUrlValid:     bangEditUrl.indexOf("{query}") >= 0
    readonly property bool _bangNameValid:    bangEditName.trim().length > 0
    readonly property bool _bangNoDuplicate: {
        if (!_bangPrefixValid) return true
        var pLow = "!" + bangEditPrefix.toLowerCase().trim()
        var list = AppService.bangsList
        for (var i = 0; i < list.length; i++) {
            if (bangEditIndex >= 0 && i === bangEditIndex) continue
            if (list[i].prefix.toLowerCase() === pLow) return false
        }
        return true
    }
    readonly property bool _bangCanSave: _bangPrefixValid && _bangUrlValid && _bangNameValid && _bangNoDuplicate

    // Estructura de la Vista de Configuración

    Flickable {
        anchors.fill: parent
        contentHeight: mainCol.implicitHeight + 24
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        ScrollBar.vertical: CustomScrollBar { id: vbar }

        ColumnLayout {
            id: mainCol
            x: 10
            width: parent.width - 20 - vbar.reservedSpace
            spacing: 14

            // Título del Módulo
            ColumnLayout {
                Layout.fillWidth: true
                Layout.topMargin: 2
                Layout.bottomMargin: 6
                spacing: 4

                Text {
                    text: I18n.t("config.modules.applauncher")
                    color: Theme.text
                    font {
                        pixelSize: 22
                        bold: true
                        family: Theme.fontFamilyDisplay
                    }
                }

                Text {
                    text: I18n.t("config.schema.preferences_of", "Preferencias de") + " " + I18n.t("config.modules.applauncher").toLowerCase()
                    color: Theme.muted
                    font {
                        pixelSize: 11
                        family: Theme.fontFamily
                    }
                }
            }

            // Búsqueda
            SettingsHeader {
                title: I18n.t("config.applauncher.header_search")
            }

            SettingsRow {
                title: I18n.t("config.applauncher.search_generic")
                comment: I18n.t("config.applauncher.search_generic_comment")
                SettingsSwitch {
                    elastic: true
                    checked: AppService.search_generic_name
                    onToggled: AppService.search_generic_name = !AppService.search_generic_name
                }
            }

            SettingsRow {
                title: I18n.t("config.applauncher.search_categories")
                comment: I18n.t("config.applauncher.search_categories_comment")
                SettingsSwitch {
                    elastic: true
                    checked: AppService.search_categories
                    onToggled: AppService.search_categories = !AppService.search_categories
                }
            }

            SettingsRow {
                title: I18n.t("config.applauncher.search_keywords")
                comment: I18n.t("config.applauncher.search_keywords_comment")
                SettingsSwitch {
                    elastic: true
                    checked: AppService.search_keywords
                    onToggled: AppService.search_keywords = !AppService.search_keywords
                }
            }

            SettingsRow {
                title: I18n.t("config.applauncher.enable_calculator")
                comment: I18n.t("config.applauncher.enable_calculator_comment")
                SettingsSwitch {
                    elastic: true
                    checked: AppService.enable_calculator
                    onToggled: AppService.enable_calculator = !AppService.enable_calculator
                }
            }

            // Portapapeles
            SettingsHeader {
                title: I18n.t("config.applauncher.header_clipboard")
            }

            SettingsSegmentedPicker {
                title: I18n.t("config.applauncher.preview_position")
                comment: I18n.t("config.applauncher.preview_position_comment")
                currentValue: AppService.preview_position
                values: ["right", "left", "top", "bottom"]
                labels: [
                    I18n.t("config.applauncher.preview_pos_right"),
                    I18n.t("config.applauncher.preview_pos_left"),
                    I18n.t("config.applauncher.preview_pos_top"),
                    I18n.t("config.applauncher.preview_pos_bottom")
                ]
                onSelected: (val) => { AppService.preview_position = val }
            }

            SettingsSlider {
                title: I18n.t("config.applauncher.preview_width")
                value: AppService.preview_width
                minVal: 80
                maxVal: 800
                isInt: true
                onMoved: (v) => { AppService.preview_width = v }
            }

            SettingsSlider {
                title: I18n.t("config.applauncher.preview_height")
                value: AppService.preview_height
                minVal: 60
                maxVal: 600
                isInt: true
                onMoved: (v) => { AppService.preview_height = v }
            }

            SettingsRow {
                title: I18n.t("config.applauncher.show_hint")
                comment: I18n.t("config.applauncher.show_hint_comment")
                SettingsSwitch {
                    elastic: true
                    checked: AppService.show_shortcut_hint
                    onToggled: AppService.show_shortcut_hint = !AppService.show_shortcut_hint
                }
            }

            // Apariencia
            SettingsHeader {
                title: I18n.t("config.applauncher.header_appearance")
            }

            SettingsSlider {
                title: I18n.t("config.applauncher.bg_opacity")
                value: AppService.bgOpacity
                minVal: 0.10
                maxVal: 1.0
                isInt: false
                onMoved: (v) => { AppService.bgOpacity = v }
            }

            SettingsSlider {
                title: I18n.t("config.applauncher.compact_radius")
                comment: I18n.t("config.applauncher.compact_radius_comment")
                value: AppService.compactRadius
                minVal: -1
                maxVal: 36
                isInt: true
                syncFrom: "Hyprland"
                suffix: " px"
                onMoved: (v) => { AppService.compactRadius = v }
            }

            SettingsSlider {
                title: I18n.t("config.applauncher.expanded_radius")
                comment: I18n.t("config.applauncher.expanded_radius_comment")
                value: AppService.expandedRadius
                minVal: -1
                maxVal: 36
                isInt: true
                syncFrom: "Hyprland"
                suffix: " px"
                onMoved: (v) => { AppService.expandedRadius = v }
            }

            SettingsSlider {
                title: I18n.t("config.applauncher.highlight_radius")
                comment: I18n.t("config.applauncher.highlight_radius_comment")
                value: AppService.highlightRadius
                minVal: -1
                maxVal: 36
                isInt: true
                syncFrom: "Hyprland"
                suffix: " px"
                onMoved: (v) => { AppService.highlightRadius = v }
            }

            SettingsRow {
                title: I18n.t("config.applauncher.show_separator")
                comment: I18n.t("config.applauncher.show_separator_comment")
                SettingsSwitch {
                    elastic: true
                    checked: AppService.show_separator
                    onToggled: AppService.show_separator = !AppService.show_separator
                }
            }

            SettingsRow {
                title: I18n.t("config.applauncher.show_highlight_indicator")
                comment: I18n.t("config.applauncher.show_highlight_indicator_comment")
                SettingsSwitch {
                    elastic: true
                    checked: AppService.show_highlight_indicator
                    onToggled: AppService.show_highlight_indicator = !AppService.show_highlight_indicator
                }
            }

            SettingsRow {
                title: I18n.t("config.applauncher.adaptive_highlight_contrast")
                comment: I18n.t("config.applauncher.adaptive_highlight_contrast_comment")
                SettingsSwitch {
                    elastic: true
                    checked: AppService.adaptive_highlight_contrast
                    onToggled: AppService.adaptive_highlight_contrast = !AppService.adaptive_highlight_contrast
                }
            }

            SettingsRow {
                visible: !AppService.adaptive_highlight_contrast
                Layout.leftMargin: 12
                title: I18n.t("config.applauncher.high_contrast_highlight")
                comment: I18n.t("config.applauncher.high_contrast_highlight_comment")
                SettingsSwitch {
                    elastic: true
                    checked: AppService.high_contrast_highlight
                    onToggled: AppService.high_contrast_highlight = !AppService.high_contrast_highlight
                }
            }

            // Bangs: Búsquedas Rápidas
            SettingsHeader {
                title: I18n.t("config.applauncher.header_bangs")
            }

            SettingsRow {
                title: I18n.t("config.applauncher.enable_bangs")
                comment: I18n.t("config.applauncher.enable_bangs_comment")
                SettingsSwitch {
                    elastic: true
                    checked: AppService.enable_bangs
                    onToggled: AppService.enable_bangs = !AppService.enable_bangs
                }
            }

            Text {
                text: I18n.t("config.applauncher.bangs_description")
                color: Theme.muted
                font { pixelSize: 11; family: Theme.fontFamily }
                Layout.fillWidth: true
                wrapMode: Text.WordWrap
            }

            // Lista de bangs
            ColumnLayout {
                id: bangsList
                Layout.fillWidth: true
                spacing: 6

                Repeater {
                    model: AppService.bangsList

                    delegate: Rectangle {
                        id: bangCard
                        required property var modelData
                        required property int index
                        Layout.fillWidth: true
                        height: 54
                        radius: 8
                        color: Qt.hsva(Theme.surface.hsvHue, Theme.surface.hsvSaturation, Theme.surface.hsvValue + 0.02, 1.0)
                        border.color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.08)
                        border.width: 1

                        HoverHandler { id: bangCardHov }

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 12
                            anchors.rightMargin: 10
                            spacing: 10

                            // Favicon
                            ClippingRectangle {
                                width: 28; height: 28
                                radius: 6
                                color: "transparent"
                                Layout.alignment: Qt.AlignVCenter

                                Image {
                                    id: bangFavico
                                    anchors.fill: parent
                                    source: {
                                        var path = AppService.bangIconPath(modelData.prefix)
                                        return "file://" + path + "?v=" + AppService.faviconVersion
                                    }
                                    asynchronous: true
                                    cache: true
                                    smooth: true
                                    fillMode: Image.PreserveAspectCrop
                                    sourceSize: Qt.size(28, 28)
                                    visible: status === Image.Ready && paintedWidth > 0
                                }
                                Rectangle {
                                    visible: !bangFavico.visible
                                    anchors.fill: parent
                                    radius: 6
                                    color: Qt.hsva(Theme.accent.hsvHue, Math.min(1, Theme.accent.hsvSaturation * 0.55), Math.min(1, Theme.accent.hsvValue), 0.24)
                                    Text {
                                        anchors.centerIn: parent
                                        text: modelData.name ? modelData.name.charAt(0).toUpperCase() : "?"
                                        color: Theme.accent
                                        font { pixelSize: 13; bold: true; family: Theme.fontFamily }
                                    }
                                }
                            }

                            // Info: nombre + prefijo + URL
                            ColumnLayout {
                                Layout.fillWidth: true
                                spacing: 2

                                RowLayout {
                                    spacing: 6
                                    Text {
                                        text: modelData.name
                                        color: Theme.text
                                        font { pixelSize: 13; bold: true; family: Theme.fontFamily }
                                    }
                                    // Badge de prefijo
                                    Rectangle {
                                        height: 18
                                        width: prefixLbl.implicitWidth + 12
                                        radius: 4
                                        color: Qt.hsva(Theme.color2.hsvHue, Theme.color2.hsvSaturation, Theme.color2.hsvValue, 0.15)
                                        border.color: Qt.hsva(Theme.color2.hsvHue, Theme.color2.hsvSaturation, Theme.color2.hsvValue, 0.35)
                                        border.width: 1
                                        Text {
                                            id: prefixLbl
                                            anchors.centerIn: parent
                                            text: modelData.prefix
                                            color: Theme.color2
                                            font { pixelSize: 10; bold: true; family: Theme.fontFamilyMonospace }
                                        }
                                    }
                                }

                                // URL con {query} resaltado
                                Item {
                                    Layout.fillWidth: true
                                    height: urlRow.implicitHeight
                                    clip: true

                                    Row {
                                        id: urlRow
                                        spacing: 0
                                        width: parent.width

                                        property var _parts: {
                                            var url = modelData.url || ""
                                            var idx = url.indexOf("{query}")
                                            if (idx < 0) return [{ text: url, isQuery: false }]
                                            return [
                                                { text: url.slice(0, idx), isQuery: false },
                                                { text: "{query}", isQuery: true },
                                                { text: url.slice(idx + 7), isQuery: false }
                                            ]
                                        }

                                        Repeater {
                                            model: urlRow._parts
                                            delegate: Text {
                                                required property var modelData
                                                text: modelData.text
                                                color: modelData.isQuery ? Theme.accent : Theme.muted
                                                font {
                                                    pixelSize: 10
                                                    family: Theme.fontFamily
                                                    bold: modelData.isQuery
                                                }
                                                elide: Text.ElideRight
                                                width: Math.min(implicitWidth, urlRow.width)
                                            }
                                        }
                                    }
                                }
                            }

                            // Botones Editar / Eliminar (Estilo ShortcutsManager)
                            RowLayout {
                                spacing: 6
                                opacity: bangCardHov.hovered ? 1.0 : 0.45
                                Behavior on opacity { enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive; NumberAnimation { duration: 150 } }
                                // Botón editar
                                SettingsActionButton {
                                    id: editBangBtn
                                    implicitWidth: 30
                                    implicitHeight: 30
                                    iconSize: 15
                                    iconSource: Theme.iconsPath + "edit.svg"
                                    btnColor: Theme.accent
                                    tooltipText: I18n.t("config.applauncher.bang_modal_edit")
                                    onClicked: {
                                        bangEditIndex = index
                                        bangEditName = modelData.name
                                        var cleanPrefix = modelData.prefix.startsWith("!") ? modelData.prefix.slice(1) : modelData.prefix
                                        bangEditPrefix = cleanPrefix
                                        bangEditUrl = modelData.url
                                        bangEditNameInput.text = modelData.name
                                        bangEditPrefixInput.text = cleanPrefix
                                        bangEditUrlInput.text = modelData.url
                                        bangEditMode = true
                                    }
                                }

                                // Botón eliminar
                                SettingsActionButton {
                                    id: delBangBtn
                                    implicitWidth: 30
                                    implicitHeight: 30
                                    iconSize: 15
                                    iconSource: Theme.iconsPath + "delete.svg"
                                    btnColor: Theme.danger
                                    tooltipText: "Eliminar búsqueda rápida"
                                    onClicked: AppService.deleteBang(index)
                                }
                            }
                        }
                    }
                }
            }

            // Botón Añadir Bang
            SettingsActionButton {
                id: addBangBtn
                Layout.fillWidth: true
                implicitHeight: 36
                text: I18n.t("config.applauncher.bang_add")
                iconSource: Theme.iconsPath + "add.svg"
                iconSize: 14
                btnColor: Theme.accent
                fontSize: 12
                onClicked: {
                    bangEditIndex = -1
                    bangEditName = ""
                    bangEditPrefix = ""
                    bangEditUrl = ""
                    bangEditNameInput.text = ""
                    bangEditPrefixInput.text = ""
                    bangEditUrlInput.text = ""
                    bangEditMode = true
                }
            }

            // Footer: Restaurar defaults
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

                SettingsActionButton {
                    id: resetBtn
                    implicitHeight: 32
                    fontSize: 12
                    text: I18n.t("config.schema.restore_defaults", "Restaurar valores por defecto")
                    btnColor: Theme.warning
                    onClicked: {
                        AppService.search_generic_name = true;
                        AppService.search_categories = false;
                        AppService.search_keywords = false;
                        AppService.preview_position = "right";
                        AppService.preview_width = 320;
                        AppService.preview_height = 180;
                        AppService.show_shortcut_hint = true;
                        AppService.bgOpacity = 0.75;
                        AppService.compactRadius = -1;
                        AppService.expandedRadius = -1;
                        AppService.highlightRadius = 10;
                        AppService.show_separator = true;
                        AppService.show_highlight_indicator = true;
                        AppService.adaptive_highlight_contrast = true;
                        AppService.high_contrast_highlight = false;
                        AppService.bangsJson = JSON.stringify([
                            {name:"YouTube",prefix:"!yt",url:"https://www.youtube.com/results?search_query={query}",icon:""},
                            {name:"X",prefix:"!x",url:"https://x.com/search?q={query}",icon:""},
                            {name:"Reddit",prefix:"!r",url:"https://www.reddit.com/search/?q={query}",icon:""},
                            {name:"DuckDuckGo",prefix:"!d",url:"https://duckduckgo.com/?q={query}",icon:""},
                            {name:"TikTok",prefix:"!tt",url:"https://www.tiktok.com/search?q={query}",icon:""}
                        ]);
                    }
                }
            }
        }
    }

    // MODAL: Crear / Editar Bang
    Rectangle {
        id: bangEditOverlay
        anchors.fill: parent
        color: "#D9050508"
        visible: root.bangEditMode
        z: 100

        MouseArea {
            anchors.fill: parent
            onClicked: root.bangEditMode = false
        }

        Rectangle {
            id: bangEditCard
            anchors.centerIn: parent
            width: 460
            height: bangEditCardCol.implicitHeight + 48
            radius: 16
            color: Qt.hsva(Theme.surface.hsvHue, Theme.surface.hsvSaturation, Theme.surface.hsvValue + 0.02, 1.0)
            border.color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.12)
            border.width: 1

            layer.enabled: bangEditOverlay.visible && !GamemodeService.gamemodeActive
            layer.effect: MultiEffect {
                shadowEnabled: true
                shadowColor: "#E0000000"
                shadowBlur: 0.8
                shadowVerticalOffset: 12
            }

            MouseArea { anchors.fill: parent }

            ColumnLayout {
                id: bangEditCardCol
                anchors {
                    top: parent.top; left: parent.left; right: parent.right
                    margins: 26
                }
                spacing: 14

                // Título
                Text {
                    text: root.bangEditIndex >= 0
                        ? I18n.t("config.applauncher.bang_modal_edit")
                        : I18n.t("config.applauncher.bang_modal_new")
                    color: Theme.accent
                    font { pixelSize: 11; bold: true; family: Theme.fontFamilyDisplay; letterSpacing: 1.0 }
                    Layout.alignment: Qt.AlignHCenter
                }

                // Campo Nombre
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 4
                    Text { text: I18n.t("config.applauncher.bang_name_label"); color: Theme.muted; font { pixelSize: 10; family: Theme.fontFamily } }
                    Rectangle {
                        Layout.fillWidth: true; height: 36; radius: 10
                        color: Qt.hsva(Theme.surface.hsvHue, Math.min(1, Theme.surface.hsvSaturation), Math.min(1, Theme.surface.hsvValue + 0.04), 0.35)
                        border.color: bangEditNameInput.activeFocus
                            ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.65)
                            : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.12)
                        border.width: 1
                        TextInput {
                            id: bangEditNameInput
                            anchors.fill: parent; anchors.leftMargin: 12; anchors.rightMargin: 12
                            color: Theme.text
                            font { pixelSize: 13; family: Theme.fontFamily }
                            verticalAlignment: TextInput.AlignVCenter
                            selectByMouse: true; clip: true
                            CustomTextCursor {}
                            onTextChanged: root.bangEditName = text
                            Text {
                                text: I18n.t("config.applauncher.bang_name_placeholder")
                                color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.35)
                                visible: parent.text === ""
                                font: parent.font
                                anchors.verticalCenter: parent.verticalCenter
                            }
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
                    }
                }

                // Campo Prefijo (Diseño con '!' rígido a la izquierda y el text input a la derecha)
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 4
                    Text { text: I18n.t("config.applauncher.bang_prefix_label"); color: Theme.muted; font { pixelSize: 10; family: Theme.fontFamily } }
                    Rectangle {
                        Layout.fillWidth: true; height: 36; radius: 10
                        color: Qt.hsva(Theme.surface.hsvHue, Math.min(1, Theme.surface.hsvSaturation), Math.min(1, Theme.surface.hsvValue + 0.04), 0.35)
                        border.color: {
                            if (bangEditPrefixInput.activeFocus) return Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.65)
                            if (root.bangEditPrefix.length > 0 && !root._bangPrefixValid) return Qt.hsva(Theme.danger.hsvHue, Theme.danger.hsvSaturation, Theme.danger.hsvValue, 0.65)
                            if (!root._bangNoDuplicate) return Qt.hsva(Theme.danger.hsvHue, Theme.danger.hsvSaturation, Theme.danger.hsvValue, 0.65)
                            return Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.12)
                        }
                        border.width: 1

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 12
                            anchors.rightMargin: 12
                            spacing: 2

                            Text {
                                text: "!"
                                color: Theme.accent
                                font { pixelSize: 14; bold: true; family: Theme.fontFamilyMonospace }
                                Layout.alignment: Qt.AlignVCenter
                            }

                            TextInput {
                                id: bangEditPrefixInput
                                Layout.fillWidth: true
                                color: Theme.text
                                font { pixelSize: 13; family: Theme.fontFamilyMonospace }
                                verticalAlignment: TextInput.AlignVCenter
                                selectByMouse: true; clip: true
                                CustomTextCursor {}
                                onTextChanged: root.bangEditPrefix = text
                                Text {
                                    text: "yt, ddg, gh..."
                                    color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.35)
                                    visible: parent.text === ""
                                    font: parent.font
                                    anchors.verticalCenter: parent.verticalCenter
                                }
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
                        }
                    }
                    Text {
                        visible: root.bangEditPrefix.length > 0 && !root._bangNoDuplicate
                        text: I18n.t("config.applauncher.bang_prefix_duplicate")
                        color: Theme.danger
                        font { pixelSize: 10; bold: true; family: Theme.fontFamily }
                    }
                }

                // Campo URL
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 4
                    Text { text: I18n.t("config.applauncher.bang_url_label"); color: Theme.muted; font { pixelSize: 10; family: Theme.fontFamily } }
                    Rectangle {
                        Layout.fillWidth: true; height: 36; radius: 10
                        color: Qt.hsva(Theme.surface.hsvHue, Math.min(1, Theme.surface.hsvSaturation), Math.min(1, Theme.surface.hsvValue + 0.04), 0.35)
                        border.color: {
                            if (bangEditUrlInput.activeFocus) return Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.65)
                            if (root.bangEditUrl.length > 0 && !root._bangUrlValid) return Qt.hsva(Theme.danger.hsvHue, Theme.danger.hsvSaturation, Theme.danger.hsvValue, 0.65)
                            return Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.12)
                        }
                        border.width: 1
                        TextInput {
                            id: bangEditUrlInput
                            anchors.fill: parent; anchors.leftMargin: 12; anchors.rightMargin: 12
                            color: Theme.text
                            font { pixelSize: 12; family: Theme.fontFamily }
                            verticalAlignment: TextInput.AlignVCenter
                            selectByMouse: true; clip: true
                            CustomTextCursor {}
                            onTextChanged: root.bangEditUrl = text
                            Text {
                                text: I18n.t("config.applauncher.bang_url_placeholder")
                                color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.35)
                                visible: parent.text === ""
                                font: parent.font
                                anchors.verticalCenter: parent.verticalCenter
                            }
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
                    }
                    Text {
                        visible: root.bangEditUrl.length > 0 && !root._bangUrlValid
                        text: I18n.t("config.applauncher.bang_url_missing_query")
                        color: Theme.danger
                        font { pixelSize: 10; bold: true; family: Theme.fontFamily }
                    }
                }

                // Botones
                RowLayout {
                    Layout.alignment: Qt.AlignHCenter
                    spacing: 12

                    // Guardar
                    SettingsActionButton {
                        text: I18n.t("config.applauncher.bang_save")
                        btnColor: Theme.accent
                        implicitHeight: 34
                        horizontalPadding: 28
                        fontSize: 12
                        active: root._bangCanSave
                        onClicked: {
                            var finalPrefix = "!" + root.bangEditPrefix.trim()
                            if (root.bangEditIndex >= 0)
                                AppService.editBang(root.bangEditIndex, root.bangEditName.trim(), finalPrefix, root.bangEditUrl.trim())
                            else
                                AppService.addBang(root.bangEditName.trim(), finalPrefix, root.bangEditUrl.trim())
                            root.bangEditMode = false
                        }
                    }

                    // Cancelar
                    SettingsActionButton {
                        text: I18n.t("config.applauncher.bang_cancel")
                        btnColor: Theme.color2
                        implicitHeight: 34
                        horizontalPadding: 28
                        fontSize: 12
                        onClicked: root.bangEditMode = false
                    }
                }
            }
        }
    }

    ContextMenu {
        id: sharedContextMenu
    }
}
