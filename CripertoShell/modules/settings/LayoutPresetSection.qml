import "."
import QtQuick
import QtQuick.Controls
import QtQuick.Effects
import QtQuick.Layouts
import CripertoShell 1.0

// LayoutPresetSection.qml — Sección reutilizable para aplicar y guardar presets de Barra + Dock.
ColumnLayout {
    id: root

    property var contextMenu: null
    property string draftPresetName: ""
    property string feedbackMessage: ""
    property bool feedbackIsError: false

    readonly property var pendingWarning: LayoutPresetService.pendingImportWarning || null
    readonly property var pendingCommands: (pendingWarning && Array.isArray(pendingWarning.commands)) ? pendingWarning.commands : []

    function showFeedback(msg, isError) {
        root.feedbackMessage = String(msg || "");
        root.feedbackIsError = Boolean(isError);
        if (root.feedbackMessage !== "") {
            feedbackTimer.restart();
        } else {
            feedbackTimer.stop();
        }
    }

    Timer {
        id: feedbackTimer
        interval: 4000
        repeat: false
        onTriggered: root.feedbackMessage = ""
    }

    Component.onDestruction: feedbackTimer.stop()

    Connections {
        target: LayoutPresetService
        function onPresetExported(path) {
            var p = String(path || "");
            var slash = p.lastIndexOf("/");
            var fileName = slash >= 0 ? p.slice(slash + 1) : p;
            root.showFeedback(
                I18n.t("config.presets.export_success", "Preset exportado: %1").replace("%1", fileName || p),
                false
            );
        }
        function onPresetImported(name) {
            root.showFeedback(
                I18n.t("config.presets.import_success", "Preset \"%1\" importado en Mis presets.").replace("%1", String(name || "")),
                false
            );
        }
        function onPresetTransferError(message) {
            root.showFeedback(
                String(message || I18n.t("config.presets.transfer_error", "Error al transferir el preset.")),
                true
            );
        }
    }

    Layout.fillWidth: true
    spacing: 14

    // Fila superior: guardar layout actual como preset
    RowLayout {
        Layout.fillWidth: true
        spacing: 10

        SettingsTextField {
            id: presetNameField
            Layout.fillWidth: true
            placeholder: I18n.t("config.presets.name_placeholder", "Nombre del nuevo preset de layout...")
            value: root.draftPresetName
            uppercaseTitle: false
            contextMenu: root.contextMenu
            onEdited: newValue => { root.draftPresetName = newValue; }
            onCommitted: newValue => { root.draftPresetName = newValue; }
        }

        SettingsActionButton {
            text: I18n.t("config.presets.save_current", "Guardar layout actual")
            iconSource: Theme.iconsPath + "check.svg"
            btnColor: Theme.accent
            implicitHeight: 36
            horizontalPadding: 16
            fontSize: Theme.fontSizeBody
            active: root.draftPresetName.trim() !== ""
            onClicked: {
                var cleanName = root.draftPresetName.trim();
                if (!cleanName) return;
                if (LayoutPresetService.saveCurrentAsPreset(cleanName)) {
                    root.draftPresetName = "";
                }
            }
        }
    }

    // Fila secundaria: exportar layout actual e importar desde archivo JSON
    Flow {
        Layout.fillWidth: true
        spacing: 8

        SettingsActionButton {
            text: I18n.t("config.presets.export_current", "Exportar actual")
            iconSource: Theme.iconsPath + "download.svg"
            btnColor: Theme.text
            implicitHeight: 32
            horizontalPadding: 14
            fontSize: Theme.fontSizeBodySecondary
            active: !LayoutPresetService.busy
            onClicked: LayoutPresetService.exportPresetWithPicker("__current__")
        }

        SettingsActionButton {
            text: I18n.t("config.presets.import_json", "Importar JSON")
            iconSource: Theme.iconsPath + "upload-file.svg"
            btnColor: Theme.accent
            implicitHeight: 32
            horizontalPadding: 14
            fontSize: Theme.fontSizeBodySecondary
            active: !LayoutPresetService.busy
            onClicked: LayoutPresetService.importPresetWithPicker()
        }
    }

    // Banner compacto de feedback para importación/exportación
    Rectangle {
        id: feedbackBanner
        visible: root.feedbackMessage !== ""
        Layout.fillWidth: true
        implicitHeight: bannerRow.implicitHeight + 16
        radius: 10
        color: root.feedbackIsError
            ? Theme.tint(Theme.danger, 0.14)
            : Theme.tint(Theme.success, 0.14)
        border.width: 1
        border.color: root.feedbackIsError
            ? Theme.tint(Theme.danger, 0.45)
            : Theme.tint(Theme.success, 0.45)

        RowLayout {
            id: bannerRow
            anchors {
                top: parent.top
                left: parent.left
                right: parent.right
                margins: 8
            }
            spacing: 8

            Image {
                Layout.alignment: Qt.AlignVCenter
                width: 15
                height: 15
                source: Theme.iconsPath + (root.feedbackIsError ? "error.svg" : "check.svg")
                sourceSize: Qt.size(15, 15)
                fillMode: Image.PreserveAspectFit
                layer.enabled: feedbackBanner.visible
                layer.effect: MultiEffect {
                    colorization: 1.0
                    colorizationColor: root.feedbackIsError ? Theme.danger : Theme.success
                }
            }

            Text {
                Layout.fillWidth: true
                text: root.feedbackMessage
                color: root.feedbackIsError ? Theme.danger : Theme.success
                font { family: Theme.fontFamily; pixelSize: Theme.fontSizeBodySecondary; bold: true }
                wrapMode: Text.WordWrap
            }
        }
    }

    // Banner de confirmación cuando el preset importado contiene comandos personalizados
    Rectangle {
        id: importWarningBanner
        visible: root.pendingWarning !== null
        Layout.fillWidth: true
        implicitHeight: warningCol.implicitHeight + 20
        radius: 10
        color: Theme.tint(Theme.warning, 0.14)
        border.width: 1
        border.color: Theme.tint(Theme.warning, 0.50)

        ColumnLayout {
            id: warningCol
            anchors {
                top: parent.top
                left: parent.left
                right: parent.right
                margins: 10
            }
            spacing: 8

            RowLayout {
                Layout.fillWidth: true
                spacing: 8

                Image {
                    Layout.alignment: Qt.AlignVCenter
                    width: 16
                    height: 16
                    source: Theme.iconsPath + "alert.svg"
                    sourceSize: Qt.size(16, 16)
                    fillMode: Image.PreserveAspectFit
                    layer.enabled: importWarningBanner.visible
                    layer.effect: MultiEffect {
                        colorization: 1.0
                        colorizationColor: Theme.warning
                    }
                }

                Text {
                    Layout.fillWidth: true
                    text: I18n.t("config.presets.import_warning_title", "Este preset contiene comandos personalizados")
                    color: Theme.warning
                    font { family: Theme.fontFamily; pixelSize: Theme.fontSizeBody; bold: true }
                    wrapMode: Text.WordWrap
                }
            }

            Text {
                Layout.fillWidth: true
                readonly property string _pName: root.pendingWarning && root.pendingWarning.presetName ? String(root.pendingWarning.presetName) : ""
                readonly property string _fName: root.pendingWarning && root.pendingWarning.fileName ? String(root.pendingWarning.fileName) : ""
                readonly property string _displayName: _pName && _fName && _pName !== _fName
                    ? (_pName + " (" + _fName + ")")
                    : (_pName || _fName)
                text: I18n.t("config.presets.import_warning_desc", "Revisá los comandos detectados en \"%1\" antes de importarlo.").replace("%1", _displayName)
                color: Theme.text
                font { family: Theme.fontFamily; pixelSize: Theme.fontSizeBodySecondary }
                wrapMode: Text.WordWrap
            }

            Rectangle {
                visible: root.pendingCommands.length > 0
                Layout.fillWidth: true
                implicitHeight: Math.min(160, cmdCol.implicitHeight + 12)
                radius: 8
                color: Theme.tint(Theme.surface, 0.55)
                border.width: 1
                border.color: Theme.tint(Theme.warning, 0.25)
                clip: true

                Flickable {
                    id: cmdFlick
                    anchors.fill: parent
                    anchors.margins: 6
                    contentWidth: width
                    contentHeight: cmdCol.implicitHeight
                    boundsBehavior: Flickable.StopAtBounds
                    clip: true
                    ScrollBar.vertical: CustomScrollBar { id: cmdSb }

                    ColumnLayout {
                        id: cmdCol
                        width: cmdFlick.width - cmdSb.reservedSpace
                        spacing: 4

                        Repeater {
                            model: root.pendingCommands
                            delegate: Text {
                                required property var modelData
                                Layout.fillWidth: true
                                text: String(modelData || "")
                                color: Theme.text
                                font { family: Theme.fontFamilyMonospace; pixelSize: Theme.fontSizeSmall }
                                wrapMode: Text.WrapAnywhere
                            }
                        }
                    }
                }
            }

            Flow {
                Layout.fillWidth: true
                spacing: 8

                SettingsActionButton {
                    text: I18n.t("config.presets.import_with_commands", "Importar con comandos")
                    btnColor: Theme.warning
                    implicitHeight: 30
                    horizontalPadding: 12
                    fontSize: Theme.fontSizeSmall
                    onClicked: LayoutPresetService.confirmPendingImport()
                }

                SettingsActionButton {
                    text: I18n.t("config.presets.import_without_commands", "Importar sin comandos")
                    btnColor: Theme.accent
                    implicitHeight: 30
                    horizontalPadding: 12
                    fontSize: Theme.fontSizeSmall
                    onClicked: LayoutPresetService.confirmPendingImportSafe()
                }

                SettingsActionButton {
                    text: I18n.t("common.actions.cancel", "Cancelar")
                    btnColor: Theme.muted
                    implicitHeight: 30
                    horizontalPadding: 12
                    fontSize: Theme.fontSizeSmall
                    onClicked: LayoutPresetService.cancelPendingImport()
                }
            }
        }
    }

    // Presets integrados
    Text {
        text: I18n.t("config.presets.builtin_title", "Presets incluidos")
        color: Theme.muted
        font {
            family: Theme.fontFamily
            pixelSize: Theme.fontSizeBodySecondary
            capitalization: Font.AllUppercase
            letterSpacing: 0.8
        }
    }

    GridLayout {
        Layout.fillWidth: true
        columns: width > 560 ? 2 : 1
        columnSpacing: 10
        rowSpacing: 10

        Repeater {
            model: LayoutPresetService.builtinPresets || []

            delegate: Rectangle {
                id: builtinCard
                required property var modelData
                Layout.fillWidth: true
                implicitHeight: builtinCol.implicitHeight + 24
                radius: 10
                color: "transparent"
                border.width: 1
                border.color: Theme.tint(Theme.text, 0.08)

                ColumnLayout {
                    id: builtinCol
                    anchors {
                        top: parent.top
                        left: parent.left
                        right: parent.right
                        margins: 12
                    }
                    spacing: 8

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 8

                        Text {
                            text: (builtinCard.modelData && builtinCard.modelData.name) ? String(builtinCard.modelData.name) : ""
                            color: Theme.text
                            font { family: Theme.fontFamilyDisplay; pixelSize: Theme.fontSizeSubheading; bold: true }
                            elide: Text.ElideRight
                            Layout.fillWidth: true
                        }

                        SettingsActionButton {
                            text: ""
                            iconSource: Theme.iconsPath + "download.svg"
                            tooltipText: I18n.t("config.presets.export", "Exportar")
                            btnColor: Theme.text
                            implicitHeight: 28
                            iconSize: 14
                            active: !LayoutPresetService.busy
                            onClicked: {
                                if (builtinCard.modelData && builtinCard.modelData.id) {
                                    LayoutPresetService.exportPresetWithPicker(builtinCard.modelData.id);
                                }
                            }
                        }

                        SettingsActionButton {
                            text: I18n.t("config.presets.apply", "Aplicar")
                            btnColor: Theme.accent
                            implicitHeight: 28
                            horizontalPadding: 12
                            fontSize: Theme.fontSizeSmall
                            onClicked: {
                                if (builtinCard.modelData && builtinCard.modelData.id) {
                                    LayoutPresetService.applyPreset(builtinCard.modelData.id);
                                }
                            }
                        }
                    }

                    Text {
                        visible: text !== ""
                        text: (builtinCard.modelData && builtinCard.modelData.description) ? String(builtinCard.modelData.description) : ""
                        color: Theme.muted
                        font { family: Theme.fontFamily; pixelSize: Theme.fontSizeBodySecondary }
                        wrapMode: Text.WordWrap
                        Layout.fillWidth: true
                    }
                }
            }
        }
    }

    // Presets de usuario
    Text {
        text: I18n.t("config.presets.user_title", "Mis presets")
        color: Theme.muted
        font {
            family: Theme.fontFamily
            pixelSize: Theme.fontSizeBodySecondary
            capitalization: Font.AllUppercase
            letterSpacing: 0.8
        }
    }

    Text {
        visible: !LayoutPresetService.userPresets || LayoutPresetService.userPresets.length === 0
        text: I18n.t("config.presets.user_empty", "Todavía no guardaste ningún preset personalizado.")
        color: Theme.muted
        font { family: Theme.fontFamily; pixelSize: Theme.fontSizeBodySecondary; italic: true }
        Layout.fillWidth: true
    }

    GridLayout {
        visible: LayoutPresetService.userPresets && LayoutPresetService.userPresets.length > 0
        Layout.fillWidth: true
        columns: width > 560 ? 2 : 1
        columnSpacing: 10
        rowSpacing: 10

        Repeater {
            model: LayoutPresetService.userPresets || []

            delegate: Rectangle {
                id: userCard
                required property string modelData
                Layout.fillWidth: true
                implicitHeight: userCol.implicitHeight + 24
                radius: 10
                color: "transparent"
                border.width: 1
                border.color: Theme.tint(Theme.text, 0.08)

                ColumnLayout {
                    id: userCol
                    anchors {
                        top: parent.top
                        left: parent.left
                        right: parent.right
                        margins: 12
                    }
                    spacing: 8

                    Text {
                        text: userCard.modelData
                        color: Theme.text
                        font { family: Theme.fontFamily; pixelSize: Theme.fontSizeBody; bold: true }
                        elide: Text.ElideRight
                        Layout.fillWidth: true
                    }

                    Flow {
                        Layout.fillWidth: true
                        spacing: 6

                        SettingsActionButton {
                            text: I18n.t("config.presets.apply", "Aplicar")
                            btnColor: Theme.accent
                            implicitHeight: 28
                            horizontalPadding: 10
                            fontSize: Theme.fontSizeSmall
                            onClicked: LayoutPresetService.applyPreset(userCard.modelData)
                        }

                        SettingsActionButton {
                            text: I18n.t("config.presets.export", "Exportar")
                            iconSource: Theme.iconsPath + "download.svg"
                            iconSize: 13
                            btnColor: Theme.text
                            implicitHeight: 28
                            horizontalPadding: 9
                            fontSize: Theme.fontSizeSmall
                            active: !LayoutPresetService.busy
                            onClicked: LayoutPresetService.exportPresetWithPicker(userCard.modelData)
                        }

                        SettingsActionButton {
                            text: I18n.t("config.presets.delete", "Eliminar")
                            btnColor: Theme.danger
                            implicitHeight: 28
                            horizontalPadding: 10
                            fontSize: Theme.fontSizeSmall
                            onClicked: LayoutPresetService.deleteUserPreset(userCard.modelData)
                        }
                    }
                }
            }
        }
    }
}
