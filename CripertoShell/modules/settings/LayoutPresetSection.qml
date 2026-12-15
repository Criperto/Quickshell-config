import "."
import QtQuick
import QtQuick.Effects
import QtQuick.Layouts
import CripertoShell 1.0

// LayoutPresetSection.qml — Sección reutilizable para aplicar y guardar presets de Barra + Dock.
ColumnLayout {
    id: root

    property var contextMenu: null
    property string draftPresetName: ""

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
            iconSource: Theme.iconsPath + "save.svg"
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
                required property var modelData
                Layout.fillWidth: true
                implicitHeight: builtinCol.implicitHeight + 24
                radius: 10
                color: Qt.hsva(Theme.surface.hsvHue, Theme.surface.hsvSaturation, Math.min(1, Theme.surface.hsvValue + 0.03), 0.35)
                border.width: 1
                border.color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.08)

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
                            text: (modelData && modelData.name) ? String(modelData.name) : ""
                            color: Theme.text
                            font { family: Theme.fontFamilyDisplay; pixelSize: Theme.fontSizeSubheading; bold: true }
                            elide: Text.ElideRight
                            Layout.fillWidth: true
                        }

                        SettingsActionButton {
                            text: I18n.t("config.presets.apply", "Aplicar")
                            btnColor: Theme.accent
                            implicitHeight: 28
                            horizontalPadding: 14
                            fontSize: Theme.fontSizeSmall
                            onClicked: {
                                if (modelData && modelData.id) {
                                    LayoutPresetService.applyPreset(modelData.id);
                                }
                            }
                        }
                    }

                    Text {
                        visible: text !== ""
                        text: (modelData && modelData.description) ? String(modelData.description) : ""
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
                required property string modelData
                Layout.fillWidth: true
                implicitHeight: 50
                radius: 10
                color: Qt.hsva(Theme.surface.hsvHue, Theme.surface.hsvSaturation, Math.min(1, Theme.surface.hsvValue + 0.03), 0.35)
                border.width: 1
                border.color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.08)

                RowLayout {
                    anchors {
                        fill: parent
                        leftMargin: 12
                        rightMargin: 10
                    }
                    spacing: 8

                    Text {
                        text: modelData
                        color: Theme.text
                        font { family: Theme.fontFamily; pixelSize: Theme.fontSizeBody; bold: true }
                        elide: Text.ElideRight
                        Layout.fillWidth: true
                    }

                    SettingsActionButton {
                        text: I18n.t("config.presets.apply", "Aplicar")
                        btnColor: Theme.accent
                        implicitHeight: 28
                        horizontalPadding: 12
                        fontSize: Theme.fontSizeSmall
                        onClicked: LayoutPresetService.applyPreset(modelData)
                    }

                    SettingsActionButton {
                        text: I18n.t("config.presets.delete", "Eliminar")
                        btnColor: Theme.danger
                        implicitHeight: 28
                        horizontalPadding: 12
                        fontSize: Theme.fontSizeSmall
                        onClicked: LayoutPresetService.deleteUserPreset(modelData)
                    }
                }
            }
        }
    }
}
