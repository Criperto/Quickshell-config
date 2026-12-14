// SchemaForm.qml — render dinámico del schema de un módulo.

import "."
import "schema"

import QtQuick
import QtQuick.Controls
import QtQuick.Effects
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import CripertoShell 1.0

Item {
    id: root

    property string moduleId
    property var customSchema: null
    property bool showHeader: true
    property bool showFooterButtons: true
    property bool scrollable: true
    property bool _shareTokensCleared: false
    property bool _destroyed: false
    readonly property var module: ConfigRegistry.findModule(moduleId)
    readonly property var schema: {
        if (root.customSchema !== null)
            return root.customSchema;
        if (!module) return [];
        if (module.schema)
            return module.schema;
        if (module.singleton && module.singleton.schema)
            return module.singleton.schema;
        return [];
    }
    property bool isDragging: false

    function formatFieldLabel(entry) {
        if (!entry) return "";
        var label = entry.label || entry.key;
        if (root.moduleId === "test") {
            var details = entry.type;
            if (entry.widget) details += ":" + entry.widget;
            return label + " (" + details + ")";
        }
        return label;
    }

    implicitHeight: root.scrollable ? 0 : col.implicitHeight

    Flickable {
        id: scroll
        anchors.fill: parent
        visible: root.scrollable
        contentHeight: root.scrollable ? col.implicitHeight : 0
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        interactive: root.scrollable && !root.isDragging
        enabled: root.scrollable && !colorPickerPopup.visible
        ScrollBar.vertical: CustomScrollBar { id: vbar }
        layer.enabled: root.scrollable && colorPickerPopup.visible && HyprlandConfig.blurEnabled && !GamemodeService.gamemodeActive

        layer.effect: MultiEffect {
            blurEnabled: HyprlandConfig.blurEnabled && !GamemodeService.gamemodeActive
            blur: 0.85
            blurMax: HyprlandConfig.quickshellBlurMax
        }
    }

    ColumnLayout {
        id: col
        parent: root.scrollable ? scroll.contentItem : root
        x: root.scrollable ? 10 : 0
        width: root.scrollable ? (scroll.width - 20 - vbar.reservedSpace) : root.width
        enabled: !colorPickerPopup.visible
        spacing: 14

            ColumnLayout {
                visible: root.showHeader
                Layout.fillWidth: true
                Layout.topMargin: 2
                Layout.bottomMargin: 6
                spacing: 4

                Text {
                    text: root.module ? root.module.title : ""
                    color: Theme.text
                    font { pixelSize: Theme.fontSizeDisplay; bold: true; family: Theme.fontFamilyDisplay }
                }

                Text {
                    visible: root.module && root.module.id !== ""
                    text: I18n.t("config.schema.preferences_of", "Preferencias de") + " " + (root.module ? root.module.title.toLowerCase() : "")
                    color: Theme.muted
                    font { pixelSize: Theme.fontSizeBodySecondary; family: Theme.fontFamily }
                }
            }

            Repeater {
                model: root.schema

                delegate: ColumnLayout {
                    id: fieldDelegateWrapper
                    required property var modelData
                    readonly property bool hasHeader: !!modelData.header
                    readonly property bool hasSubheader: !!modelData.subheader
                    readonly property bool isVisible: {
                        if (!modelData.showIf) return true;
                        var raw = modelData.showIf;
                        var conds = [];
                        if (typeof raw === "string") {
                            conds = [raw];
                        } else if (raw && typeof raw === "object" && typeof raw.length === "number") {
                            for (var k = 0; k < raw.length; k++) conds.push(String(raw[k]));
                        } else if (raw) {
                            conds = [String(raw)];
                        }

                        for (var i = 0; i < conds.length; i++) {
                            var condKey = String(conds[i]).trim();
                            var expectedVal = true;
                            var targetVal = undefined;

                            if (condKey.indexOf(":") !== -1) {
                                var parts = condKey.split(":");
                                condKey = parts[0].trim();
                                targetVal = parts[1].trim();
                            }
                            if (condKey.startsWith("!")) {
                                condKey = condKey.substring(1).trim();
                                expectedVal = false;
                            }

                            var effModId = (fieldDelegateWrapper.modelData && fieldDelegateWrapper.modelData.moduleId)
                                ? fieldDelegateWrapper.modelData.moduleId
                                : root.moduleId;
                            var curVal = ConfigRegistry.getValue(effModId, condKey);
                            if (curVal === undefined) {
                                for (var j = 0; j < root.schema.length; j++) {
                                    if (root.schema[j].key === condKey) {
                                        curVal = root.schema[j].default;
                                        break;
                                    }
                                }
                            }
                            if (curVal === undefined) curVal = false;

                            if (targetVal !== undefined) {
                                var allowedVals = targetVal.split("|").map(function(s) { return s.trim(); });
                                var matches = (allowedVals.indexOf(String(curVal)) !== -1);
                                if (expectedVal ? !matches : matches) return false;
                            } else {
                                if (curVal !== expectedVal) return false;
                            }
                        }
                        return true;
                    }

                    visible: isVisible
                    Layout.fillWidth: true
                    spacing: 0

                    Loader {
                        visible: fieldDelegateWrapper.hasHeader && fieldDelegateWrapper.isVisible
                        Layout.fillWidth: true
                        sourceComponent: headerField
                        onLoaded: {
                            if (item) {
                                item.entry = { "header": fieldDelegateWrapper.modelData.header };
                                item.moduleId = (fieldDelegateWrapper.modelData && fieldDelegateWrapper.modelData.moduleId) ? fieldDelegateWrapper.modelData.moduleId : root.moduleId;
                            }
                        }
                    }

                    Loader {
                        visible: fieldDelegateWrapper.hasSubheader && fieldDelegateWrapper.isVisible
                        Layout.fillWidth: true
                        sourceComponent: subheaderField
                        onLoaded: {
                            if (item) {
                                item.entry = { "subheader": fieldDelegateWrapper.modelData.subheader };
                                item.moduleId = (fieldDelegateWrapper.modelData && fieldDelegateWrapper.modelData.moduleId) ? fieldDelegateWrapper.modelData.moduleId : root.moduleId;
                            }
                        }
                    }

                    Loader {
                        Layout.fillWidth: true
                        sourceComponent: {
                            if (fieldDelegateWrapper.modelData.internal) return null;
                            if ((fieldDelegateWrapper.modelData.header || fieldDelegateWrapper.modelData.subheader) && !fieldDelegateWrapper.modelData.type)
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
                                item.moduleId = (fieldDelegateWrapper.modelData && fieldDelegateWrapper.modelData.moduleId) ? fieldDelegateWrapper.modelData.moduleId : root.moduleId;
                            }
                        }
                    }
                }
            }

            // Sección extra en General para restablecer tokens persistentes de compartición de pantalla
            ColumnLayout {
                visible: root.moduleId === "general" && root.showFooterButtons
                Layout.fillWidth: true
                spacing: 8

                SettingsHeader {
                    title: I18n.t("config.general.header_share_picker", "Screen sharing")
                    icon: "cast.svg"
                }

                SettingsRow {
                    title: I18n.t("config.general.clear_share_tokens", "Saved screen sharing choices")
                    comment: I18n.t("config.general.clear_share_tokens_comment", "Clears screen/window choices remembered by apps (OBS, browsers, etc.) so the picker asks again.")

                    SettingsActionButton {
                        text: root._shareTokensCleared
                            ? I18n.t("config.general.clear_share_tokens_done", "Cleared")
                            : I18n.t("config.general.clear_share_tokens_btn", "Reset saved choice")
                        iconSource: Theme.iconsPath + (root._shareTokensCleared ? "check.svg" : "refresh.svg")
                        btnColor: root._shareTokensCleared ? Theme.success : Theme.accent
                        implicitHeight: 30
                        fontSize: Theme.fontSizeBodySecondary
                        active: !clearShareTokensProc.running
                        onClicked: {
                            clearShareTokensProc.running = false
                            clearShareTokensProc.running = true
                        }
                    }
                }
            }

            Item { visible: root.showFooterButtons; Layout.fillWidth: true; height: 8 }

            RowLayout {
                visible: root.showFooterButtons
                Layout.fillWidth: true
                Layout.topMargin: 6
                spacing: 12

                Item { Layout.fillWidth: true }

                SettingsActionButton {
                    visible: root.moduleId === "hyprland" || root.moduleId.indexOf("hyprland_") === 0
                    text: I18n.t("config.hyprland.wiki", "Wiki de Hyprland")
                    btnColor: Theme.warning
                    implicitHeight: 32
                    fontSize: Theme.fontSizeBody
                    onClicked: Qt.openUrlExternally("https://wiki.hypr.land/")
                }

                SettingsActionButton {
                    text: I18n.t("config.schema.restore_defaults", "Restaurar valores por defecto")
                    btnColor: Theme.warning
                    implicitHeight: 32
                    fontSize: Theme.fontSizeBody
                    onClicked: ConfigRegistry.resetModule(root.moduleId)
                }
            }
        }

    Component {
        id: headerField
        SchemaHeaderField { isSubheader: false }
    }
    Component {
        id: subheaderField
        SchemaHeaderField { isSubheader: true }
    }
    Component {
        id: fileField
        SchemaFileField {
            labelText: entry ? root.formatFieldLabel(entry) : ""
            contextMenu: sharedContextMenu
        }
    }
    Component {
        id: colorPickerField
        SchemaColorField {
            labelText: entry ? root.formatFieldLabel(entry) : ""
            colorPickerPopup: colorPickerPopup
        }
    }
    Component {
        id: boolField
        SchemaBoolField {
            labelText: entry ? root.formatFieldLabel(entry) : ""
        }
    }
    Component {
        id: numField
        SchemaNumberSliderField {
            labelText: entry ? root.formatFieldLabel(entry) : ""
        }
    }
    Component {
        id: numSpinBoxField
        SchemaSpinBoxField {
            labelText: entry ? root.formatFieldLabel(entry) : ""
            contextMenu: sharedContextMenu
        }
    }
    Component {
        id: enumField
        SchemaEnumField {
            labelText: entry ? root.formatFieldLabel(entry) : ""
        }
    }
    Component {
        id: comboboxField
        SchemaComboboxField {
            labelText: entry ? root.formatFieldLabel(entry) : ""
        }
    }
    Component {
        id: stringField
        SchemaStringField {
            labelText: entry ? root.formatFieldLabel(entry) : ""
            contextMenu: sharedContextMenu
        }
    }
    Component {
        id: listField
        SchemaListField {
            labelText: entry ? root.formatFieldLabel(entry) : ""
            contextMenu: sharedContextMenu
            onDraggingActiveChanged: (active) => { root.isDragging = active; }
        }
    }
    Component {
        id: rangeField
        SchemaRangeField {
            labelText: entry ? root.formatFieldLabel(entry) : ""
        }
    }
    Component {
        id: passwordField
        SchemaPasswordField {
            labelText: entry ? root.formatFieldLabel(entry) : ""
            contextMenu: sharedContextMenu
        }
    }
    Component {
        id: unknownField
        Text {
            property var entry
            property string moduleId
            text: I18n.t("config.schema.unsupported_type", "Tipo no soportado: %1").replace("%1", entry ? entry.type : "?")
            color: Theme.warning
            font { pixelSize: Theme.fontSizeBody; family: Theme.fontFamilyMonospace }
        }
    }

    ColorPickerModal {
        id: colorPickerPopup
        property string activeModuleId: ""
        property string activeKey: ""

        function open(moduleId, key, label, alphaEnabled) {
            activeModuleId = moduleId;
            activeKey = key;
            var useAlpha = !!alphaEnabled;
            var hex = ConfigRegistry.getValue(moduleId, key) || (useAlpha ? "#ffffffff" : "#ffffff");
            var titleStr = I18n.t("config.theme.edit_color_label", "Editar %1").arg(label);
            openColor(titleStr, hex, useAlpha);
        }

        anchors.fill: parent
        z: 9999
        onColorSelected: (hex) => {
            if (activeModuleId !== "" && activeKey !== "")
                ConfigRegistry.setValue(activeModuleId, activeKey, hex);
        }
        onClosed: {
            activeModuleId = "";
            activeKey = "";
        }
    }

    Component.onDestruction: {
        root._destroyed = true
        clearShareTokensProc.running = false
    }

    Process {
        id: clearShareTokensProc
        readonly property string _helperBin: (Quickshell.env("XDG_CONFIG_HOME") || (Quickshell.env("HOME") + "/.config")) + "/quickshell/CripertoShell/bin/qs-helper"
        command: [_helperBin, "share-picker", "--clear-tokens"]
        running: false
        onExited: (exitCode, exitStatus) => {
            if (root._destroyed) return
            if (exitCode === 0) {
                root._shareTokensCleared = true
                clearTokensFeedbackTimer.restart()
            }
        }
    }

    Timer {
        id: clearTokensFeedbackTimer
        interval: 2200
        repeat: false
        onTriggered: {
            if (!root._destroyed) root._shareTokensCleared = false
        }
    }

    ContextMenu {
        id: sharedContextMenu
    }
}
