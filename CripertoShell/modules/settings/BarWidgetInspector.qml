import "."
import QtQuick
import QtQuick.Effects
import QtQuick.Layouts
import CripertoShell 1.0

// BarWidgetInspector.qml — Inspector inline de configuración para un widget de la barra.
Rectangle {
    id: root

    property string widgetId: ""
    property string widgetType: ""
    property var contextMenu: null

    readonly property var meta: root.widgetType !== "" ? BarWidgetRegistry.get(root.widgetType) : null
    readonly property var cfg: (root.widgetId !== "" && root.widgetType !== "")
        ? BarStyleConfig.getWidgetConfig(root.widgetId, root.widgetType)
        : ({})

    readonly property var customButtonOptions: {
        var out = [{
            value: "",
            label: I18n.t("config.bar.custom_btn_none", "— Seleccionar botón —")
        }];
        var btns = BarStyleConfig.customBarButtons || [];
        for (var i = 0; i < btns.length; i++) {
            var b = btns[i];
            if (!b || !b.id) continue;
            var lbl = (b.label && String(b.label).trim() !== "") ? String(b.label) : String(b.id);
            out.push({ value: String(b.id), label: lbl });
        }
        return out;
    }

    function evalShowIf(expr, currentCfg) {
        if (!expr || expr === "") return true;
        var c = currentCfg || ({});
        var s = String(expr);
        var colonIdx = s.indexOf(":");
        if (colonIdx !== -1) {
            var k = s.slice(0, colonIdx);
            var expected = s.slice(colonIdx + 1);
            return String(c[k] !== undefined ? c[k] : "") === expected;
        }
        return Boolean(c[s]);
    }

    function updateField(key, val) {
        if (!root.widgetId || !key) return;
        if (root.cfg && root.cfg[key] === val) return;
        var patch = {};
        patch[key] = val;
        BarStyleConfig.setWidgetConfig(root.widgetId, patch);
    }

    visible: root.widgetId !== "" && root.meta !== null
    Layout.fillWidth: true
    implicitHeight: inspectorCol.implicitHeight + 28
    radius: 10
    color: "transparent"
    border.width: 1
    border.color: Theme.tint(Theme.accent, 0.25)

    ColumnLayout {
        id: inspectorCol
        anchors {
            top: parent.top
            left: parent.left
            right: parent.right
            margins: 14
        }
        spacing: 12

        // Cabecera: icono + título + widgetId + botón restaurar
        RowLayout {
            Layout.fillWidth: true
            spacing: 10

            Item {
                visible: root.meta && root.meta.icon && root.meta.icon !== ""
                width: 24
                height: 24

                Image {
                    anchors.centerIn: parent
                    width: 18
                    height: 18
                    source: (root.meta && root.meta.icon) ? (Theme.iconsPath + root.meta.icon) : ""
                    sourceSize: Qt.size(18, 18)
                    fillMode: Image.PreserveAspectFit
                    layer.enabled: visible
                    layer.effect: MultiEffect {
                        colorization: 1.0
                        colorizationColor: Theme.accent
                    }
                }
            }

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 2

                Text {
                    text: root.meta
                        ? I18n.t(root.meta.titleKey || "", root.meta.titleFallback || root.widgetType)
                        : root.widgetType
                    color: Theme.text
                    font { family: Theme.fontFamilyDisplay; pixelSize: Theme.fontSizeSubheading; bold: true }
                    elide: Text.ElideRight
                    Layout.fillWidth: true
                }

                Text {
                    text: root.widgetId
                    color: Theme.muted
                    font { family: Theme.fontFamilyMonospace; pixelSize: Theme.fontSizeSmall }
                    elide: Text.ElideRight
                    Layout.fillWidth: true
                }
            }

            SettingsActionButton {
                text: I18n.t("config.bar.restore_widget", "Restaurar widget")
                iconSource: Theme.iconsPath + "restore.svg"
                btnColor: Theme.color3
                implicitHeight: 30
                horizontalPadding: 14
                fontSize: Theme.fontSizeSmall
                onClicked: {
                    var defaults = BarWidgetRegistry.defaultConfigFor(root.widgetType);
                    BarStyleConfig.setWidgetConfig(root.widgetId, defaults);
                }
            }
        }

        // Alternador rápido de modo OSD cuando se inspecciona Workspaces o Indicador OSD
        SettingsSegmentedPicker {
            visible: root.widgetType === "bar_osd" || root.widgetType === "workspaces"
            Layout.fillWidth: true
            title: I18n.t("bar.osd_mode.title", "Modo de OSD en barra")
            values: ["workspaces_morph", "center_bar", "unified_osd"]
            labels: [
                I18n.t("bar.osd_mode.workspaces_morph", "Morph en Workspaces"),
                I18n.t("bar.osd_mode.center_bar", "Widget OSD en barra"),
                I18n.t("bar.osd_mode.unified_osd", "OSD flotante")
            ]
            currentValue: BarStyleConfig.osdMode
            onSelected: value => {
                BarStyleConfig.osdMode = String(value);
            }
        }

        // Selector rápido de botón personalizado cuando widgetType === "custom_btn"
        SettingsComboBox {
            visible: root.widgetType === "custom_btn"
            Layout.fillWidth: true
            title: I18n.t("config.bar.custom_btn_select", "Botón personalizado asignado")
            options: root.customButtonOptions
            currentValue: (root.cfg && root.cfg.buttonId !== undefined) ? String(root.cfg.buttonId) : ""
            contextMenu: root.contextMenu
            onSelected: value => {
                root.updateField("buttonId", String(value));
            }
        }

        // Esquema dinámico de configuración del widget
        Repeater {
            model: root.meta ? (root.meta.configSchema || []) : []

            delegate: Item {
                id: fieldDelegate
                required property var modelData

                readonly property string fieldKey: (modelData && modelData.key) ? String(modelData.key) : ""
                readonly property string fieldType: (modelData && modelData.type) ? String(modelData.type) : "string"
                readonly property string fieldLabel: (modelData && modelData.label) ? String(modelData.label) : fieldKey
                readonly property var fieldVal: (root.cfg && root.cfg[fieldKey] !== undefined)
                    ? root.cfg[fieldKey]
                    : (modelData ? modelData.default : undefined)
                readonly property bool conditionMet: root.evalShowIf(modelData ? modelData.showIf : "", root.cfg)

                visible: conditionMet && !(root.widgetType === "custom_btn" && fieldKey === "buttonId")
                Layout.fillWidth: true
                Layout.preferredHeight: implicitHeight
                implicitHeight: visible ? (fieldLoader.item ? Math.max(0, fieldLoader.item.implicitHeight) : 0) : 0

                Loader {
                    id: fieldLoader
                    width: fieldDelegate.width
                    active: fieldDelegate.visible
                    sourceComponent: {
                        if (fieldDelegate.fieldType === "bool") return boolComp;
                        if (fieldDelegate.fieldType === "int") return intComp;
                        if (fieldDelegate.fieldType === "enum") return enumComp;
                        return stringComp;
                    }
                }

                Component {
                    id: boolComp
                    SettingsRow {
                        width: parent ? parent.width : implicitWidth
                        title: fieldDelegate.fieldLabel
                        bordered: false
                        SettingsSwitch {
                            checked: Boolean(fieldDelegate.fieldVal)
                            onToggled: root.updateField(fieldDelegate.fieldKey, !Boolean(fieldDelegate.fieldVal))
                        }
                    }
                }

                Component {
                    id: intComp
                    Item {
                        id: intFieldWrap
                        property int draftVal: Math.round(Number(fieldDelegate.fieldVal !== undefined ? fieldDelegate.fieldVal : 0))
                        property bool _hasPending: false
                        property int _pendingVal: 0
                        property string _pendingWidgetId: ""
                        property string _pendingWidgetType: ""
                        property string _pendingKey: ""

                        width: parent ? parent.width : implicitWidth
                        implicitHeight: intSlider.implicitHeight

                        function flushPending() {
                            if (!_hasPending) return;
                            var wId = _pendingWidgetId;
                            var wType = _pendingWidgetType;
                            var k = _pendingKey;
                            var v = _pendingVal;
                            _hasPending = false;
                            intCommitTimer.stop();
                            if (!wId || !k) return;
                            var cur = BarStyleConfig.getWidgetConfig(wId, wType);
                            if (cur && cur[k] === v) return;
                            var patch = {};
                            patch[k] = v;
                            BarStyleConfig.setWidgetConfig(wId, patch);
                        }

                        Connections {
                            target: fieldDelegate
                            function onFieldValChanged() {
                                if (!intFieldWrap._hasPending) {
                                    var next = Math.round(Number(fieldDelegate.fieldVal !== undefined ? fieldDelegate.fieldVal : 0));
                                    if (intFieldWrap.draftVal !== next) intFieldWrap.draftVal = next;
                                }
                            }
                        }

                        Timer {
                            id: intCommitTimer
                            interval: 80
                            repeat: false
                            onTriggered: intFieldWrap.flushPending()
                        }

                        Component.onDestruction: intFieldWrap.flushPending()

                        SettingsSlider {
                            id: intSlider
                            width: parent.width
                            title: fieldDelegate.fieldLabel
                            value: intFieldWrap.draftVal
                            minVal: (fieldDelegate.modelData && fieldDelegate.modelData.min !== undefined) ? Number(fieldDelegate.modelData.min) : 0
                            maxVal: (fieldDelegate.modelData && fieldDelegate.modelData.max !== undefined) ? Number(fieldDelegate.modelData.max) : 100
                            isInt: true
                            suffix: (fieldDelegate.modelData && fieldDelegate.modelData.suffix) ? String(fieldDelegate.modelData.suffix) : ""
                            onMoved: newValue => {
                                var rounded = Math.round(newValue);
                                if (intFieldWrap.draftVal !== rounded) {
                                    intFieldWrap.draftVal = rounded;
                                    intFieldWrap._pendingVal = rounded;
                                    intFieldWrap._pendingWidgetId = root.widgetId;
                                    intFieldWrap._pendingWidgetType = root.widgetType;
                                    intFieldWrap._pendingKey = fieldDelegate.fieldKey;
                                    intFieldWrap._hasPending = true;
                                    intCommitTimer.restart();
                                }
                            }
                            onCommitted: newValue => {
                                var rounded = Math.round(newValue);
                                intFieldWrap.draftVal = rounded;
                                intFieldWrap._pendingVal = rounded;
                                intFieldWrap._pendingWidgetId = root.widgetId;
                                intFieldWrap._pendingWidgetType = root.widgetType;
                                intFieldWrap._pendingKey = fieldDelegate.fieldKey;
                                intFieldWrap._hasPending = true;
                                intFieldWrap.flushPending();
                            }
                        }
                    }
                }

                Component {
                    id: enumComp
                    SettingsSegmentedPicker {
                        width: parent ? parent.width : implicitWidth
                        title: fieldDelegate.fieldLabel
                        values: (fieldDelegate.modelData && fieldDelegate.modelData.values) ? fieldDelegate.modelData.values : []
                        labels: (fieldDelegate.modelData && fieldDelegate.modelData.labels) ? fieldDelegate.modelData.labels : []
                        currentValue: fieldDelegate.fieldVal !== undefined ? String(fieldDelegate.fieldVal) : ""
                        onSelected: value => root.updateField(fieldDelegate.fieldKey, String(value))
                    }
                }

                Component {
                    id: stringComp
                    SettingsTextField {
                        width: parent ? parent.width : implicitWidth
                        title: fieldDelegate.fieldLabel
                        value: fieldDelegate.fieldVal !== undefined ? String(fieldDelegate.fieldVal) : ""
                        uppercaseTitle: false
                        contextMenu: root.contextMenu
                        onCommitted: newValue => root.updateField(fieldDelegate.fieldKey, newValue)
                    }
                }
            }
        }

        Text {
            visible: root.meta !== null
                && (!root.meta.configSchema || root.meta.configSchema.length === 0)
                && root.widgetType !== "custom_btn"
            text: I18n.t("config.bar.widget_no_options", "Este widget no tiene opciones configurables.")
            color: Theme.muted
            font { family: Theme.fontFamily; pixelSize: Theme.fontSizeBodySecondary; italic: true }
            Layout.fillWidth: true
        }
    }
}
