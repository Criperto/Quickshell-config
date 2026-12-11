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
    property string bangEditType:   "url"   // "url" | "command"

    // Feedback temporal al limpiar historial de Frecency
    property bool _frecencyClearedFeedback: false

    Timer {
        id: frecencyFeedbackTimer
        interval: 2000
        repeat: false
        onTriggered: root._frecencyClearedFeedback = false
    }

    Component.onDestruction: {
        frecencyFeedbackTimer.stop()
    }

    // Validaciones para el modal
    readonly property bool _bangPrefixValid:  bangEditPrefix.trim().length >= 1
    readonly property bool _bangUrlValid:     bangEditType === "command"
        ? bangEditUrl.trim().length > 0
        : bangEditUrl.indexOf("{query}") >= 0
    readonly property bool _bangNameValid:    bangEditName.trim().length > 0
    readonly property bool _bangNoDuplicate: {
        if (!_bangPrefixValid) return true
        var pLow = "!" + bangEditPrefix.toLowerCase().trim()
        var list = AppService.bangsList || []
        for (var i = 0; i < list.length; i++) {
            if (bangEditIndex >= 0 && i === bangEditIndex) continue
            if (list[i] && list[i].prefix && list[i].prefix.toLowerCase() === pLow) return false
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

            // Formulario declarativo unificado (AppService.schema)
            SchemaForm {
                Layout.fillWidth: true
                moduleId: "applauncher"
                scrollable: false
                showHeader: true
                showFooterButtons: false
            }

            // Limpiar historial de uso (Frecency)
            RowLayout {
                Layout.fillWidth: true
                visible: AppService.enable_frecency
                spacing: 10

                SettingsActionButton {
                    id: clearFrecencyBtn
                    implicitHeight: 34
                    iconSize: 14
                    fontSize: 12
                    text: root._frecencyClearedFeedback
                        ? I18n.t("config.applauncher.clear_frecency_done", "Historial limpiado")
                        : I18n.t("config.applauncher.clear_frecency", "Limpiar historial de uso")
                    iconSource: Theme.iconsPath + "delete.svg"
                    btnColor: Theme.warning
                    onClicked: {
                        AppService.clearFrecency()
                        root._frecencyClearedFeedback = true
                        frecencyFeedbackTimer.restart()
                    }
                }

                Item { Layout.fillWidth: true }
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
                        readonly property bool isCommand: ((modelData && modelData.type) || "url") === "command"
                        Layout.fillWidth: true
                        height: 54
                        radius: 8
                        color: Qt.hsva(Math.max(0, Theme.surface.hsvHue), Theme.surface.hsvSaturation, Math.min(1, Theme.surface.hsvValue + 0.02), 1.0)
                        border.color: Qt.hsva(Math.max(0, Theme.text.hsvHue), Theme.text.hsvSaturation, Theme.text.hsvValue, 0.08)
                        border.width: 1

                        HoverHandler { id: bangCardHov }

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 12
                            anchors.rightMargin: 10
                            spacing: 10

                            // Favicon / ícono de comando
                            ClippingRectangle {
                                width: 28; height: 28
                                radius: 6
                                color: "transparent"
                                Layout.alignment: Qt.AlignVCenter

                                Image {
                                    id: bangFavico
                                    anchors.fill: parent
                                    source: {
                                        if (bangCard.isCommand || !modelData || !modelData.prefix) return ""
                                        var path = AppService.bangIconPath(modelData.prefix)
                                        return "file://" + path + "?v=" + AppService.faviconVersion
                                    }
                                    asynchronous: true
                                    cache: false
                                    smooth: true
                                    fillMode: Image.PreserveAspectCrop
                                    sourceSize: Qt.size(28, 28)
                                    visible: !bangCard.isCommand && status === Image.Ready && paintedWidth > 0
                                }
                                Rectangle {
                                    visible: bangCard.isCommand || !bangFavico.visible
                                    anchors.fill: parent
                                    radius: 6
                                    color: Qt.hsva(Math.max(0, Theme.accent.hsvHue), Math.min(1, Theme.accent.hsvSaturation * 0.55), Math.min(1, Theme.accent.hsvValue), 0.24)

                                    Image {
                                        visible: bangCard.isCommand
                                        anchors.centerIn: parent
                                        width: 16
                                        height: 16
                                        sourceSize: Qt.size(16, 16)
                                        source: bangCard.isCommand ? (Theme.iconsPath + "terminal.svg") : ""
                                        smooth: true
                                        layer.enabled: visible
                                        layer.effect: MultiEffect {
                                            colorization: 1
                                            colorizationColor: Theme.accent
                                        }
                                    }

                                    Text {
                                        visible: !bangCard.isCommand
                                        anchors.centerIn: parent
                                        text: (modelData && modelData.name) ? modelData.name.charAt(0).toUpperCase() : "?"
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
                                        text: (modelData && modelData.name) ? modelData.name : ""
                                        color: Theme.text
                                        font { pixelSize: 13; bold: true; family: Theme.fontFamily }
                                    }
                                    // Badge de prefijo
                                    Rectangle {
                                        height: 18
                                        width: prefixLbl.implicitWidth + 12
                                        radius: 4
                                        color: Qt.hsva(Math.max(0, Theme.color2.hsvHue), Theme.color2.hsvSaturation, Theme.color2.hsvValue, 0.15)
                                        border.color: Qt.hsva(Math.max(0, Theme.color2.hsvHue), Theme.color2.hsvSaturation, Theme.color2.hsvValue, 0.35)
                                        border.width: 1
                                        Text {
                                            id: prefixLbl
                                            anchors.centerIn: parent
                                            text: (modelData && modelData.prefix) ? modelData.prefix : ""
                                            color: Theme.color2
                                            font { pixelSize: 10; bold: true; family: Theme.fontFamilyMonospace }
                                        }
                                    }
                                    // Badge de tipo comando
                                    Rectangle {
                                        visible: bangCard.isCommand
                                        height: 18
                                        width: cmdBadgeLbl.implicitWidth + 12
                                        radius: 4
                                        color: Qt.hsva(Math.max(0, Theme.accent.hsvHue), Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.15)
                                        border.color: Qt.hsva(Math.max(0, Theme.accent.hsvHue), Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.35)
                                        border.width: 1
                                        Text {
                                            id: cmdBadgeLbl
                                            anchors.centerIn: parent
                                            text: I18n.t("config.applauncher.bang_type_command", "Comando")
                                            color: Theme.accent
                                            font { pixelSize: 10; bold: true; family: Theme.fontFamily }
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
                                        if (!modelData) return
                                        bangEditIndex = index
                                        bangEditName = modelData.name || ""
                                        var rawPrefix = modelData.prefix || ""
                                        var cleanPrefix = rawPrefix.startsWith("!") ? rawPrefix.slice(1) : rawPrefix
                                        bangEditPrefix = cleanPrefix
                                        bangEditUrl = modelData.url || ""
                                        bangEditType = (modelData.type === "command") ? "command" : "url"
                                        bangEditNameInput.text = bangEditName
                                        bangEditPrefixInput.text = cleanPrefix
                                        bangEditUrlInput.text = bangEditUrl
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
                                    tooltipText: I18n.t("config.applauncher.bang_delete", "Delete quick search")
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
                    bangEditType = "url"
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
                    onClicked: ConfigRegistry.resetModule("applauncher")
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
                shadowEnabled: !GamemodeService.gamemodeActive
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

                // Campo Tipo (URL vs Comando)
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 4
                    Text {
                        text: I18n.t("config.applauncher.bang_type_label", "Tipo de acción")
                        color: Theme.muted
                        font { pixelSize: 10; family: Theme.fontFamily }
                    }
                    SettingsSegmentedPicker {
                        Layout.fillWidth: true
                        barHeight: 34
                        barRadius: 10
                        indicatorRadius: 8
                        values: ["url", "command"]
                        labels: [
                            I18n.t("config.applauncher.bang_type_url", "URL web"),
                            I18n.t("config.applauncher.bang_type_command", "Comando")
                        ]
                        currentValue: root.bangEditType
                        onSelected: (val) => { root.bangEditType = val }
                    }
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

                // Campo URL o Comando
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 4
                    Text {
                        text: root.bangEditType === "command"
                            ? I18n.t("config.applauncher.bang_cmd_label", "Comando a ejecutar ({query} opcional)")
                            : I18n.t("config.applauncher.bang_url_label")
                        color: Theme.muted
                        font { pixelSize: 10; family: Theme.fontFamily }
                    }
                    Rectangle {
                        Layout.fillWidth: true; height: 36; radius: 10
                        color: Qt.hsva(Theme.surface.hsvHue, Math.min(1, Theme.surface.hsvSaturation), Math.min(1, Theme.surface.hsvValue + 0.04), 0.35)
                        border.color: {
                            if (bangEditUrlInput.activeFocus) return Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.65)
                            if (root.bangEditType !== "command" && root.bangEditUrl.length > 0 && !root._bangUrlValid) return Qt.hsva(Theme.danger.hsvHue, Theme.danger.hsvSaturation, Theme.danger.hsvValue, 0.65)
                            return Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.12)
                        }
                        border.width: 1
                        TextInput {
                            id: bangEditUrlInput
                            anchors.fill: parent; anchors.leftMargin: 12; anchors.rightMargin: 12
                            color: Theme.text
                            font {
                                pixelSize: 12
                                family: root.bangEditType === "command" ? Theme.fontFamilyMonospace : Theme.fontFamily
                            }
                            verticalAlignment: TextInput.AlignVCenter
                            selectByMouse: true; clip: true
                            CustomTextCursor {}
                            onTextChanged: root.bangEditUrl = text
                            Text {
                                text: root.bangEditType === "command"
                                    ? I18n.t("config.applauncher.bang_cmd_placeholder", "Ej: kitty -e {query}  o  notify-send {query}")
                                    : I18n.t("config.applauncher.bang_url_placeholder")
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
                        visible: root.bangEditType !== "command" && root.bangEditUrl.length > 0 && !root._bangUrlValid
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
                                AppService.editBang(root.bangEditIndex, root.bangEditName.trim(), finalPrefix, root.bangEditUrl.trim(), root.bangEditType)
                            else
                                AppService.addBang(root.bangEditName.trim(), finalPrefix, root.bangEditUrl.trim(), root.bangEditType)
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
