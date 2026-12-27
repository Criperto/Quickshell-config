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
    property bool draggingActive: false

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
                        if (fieldDelegate.fieldType === "ordered_toggle_list") return orderedToggleListComp;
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
                    id: orderedToggleListComp
                    ColumnLayout {
                        id: otlRoot
                        width: parent ? parent.width : implicitWidth
                        spacing: 6

                        property int draggingIndex: -1
                        property real draggedYOffset: 0
                        readonly property int rowHeight: 38
                        readonly property int rowSpacing: 4
                        readonly property int rowTotalHeight: rowHeight + rowSpacing

                        readonly property var catalogItems: (fieldDelegate.modelData && Array.isArray(fieldDelegate.modelData.items))
                            ? fieldDelegate.modelData.items
                            : []

                        readonly property var itemById: {
                            var map = ({});
                            for (var i = 0; i < catalogItems.length; i++) {
                                var it = catalogItems[i];
                                if (it && it.id) map[String(it.id)] = it;
                            }
                            return map;
                        }

                        readonly property var orderedIds: {
                            var raw = Array.isArray(fieldDelegate.fieldVal) ? fieldDelegate.fieldVal : [];
                            var seen = ({});
                            var out = [];
                            for (var i = 0; i < raw.length; i++) {
                                var id = String(raw[i] || "");
                                if (itemById[id] && !seen[id]) {
                                    seen[id] = true;
                                    out.push(id);
                                }
                            }
                            for (var j = 0; j < catalogItems.length; j++) {
                                var defItem = catalogItems[j];
                                if (!defItem || !defItem.id) continue;
                                var defId = String(defItem.id);
                                if (!seen[defId]) {
                                    seen[defId] = true;
                                    out.push(defId);
                                }
                            }
                            return out;
                        }

                        Component.onDestruction: {
                            if (draggingIndex !== -1) {
                                draggingIndex = -1;
                                draggedYOffset = 0;
                                root.draggingActive = false;
                            }
                        }

                        Text {
                            visible: fieldDelegate.fieldLabel !== ""
                            text: fieldDelegate.fieldLabel
                            color: Theme.muted
                            font {
                                family: Theme.fontFamily
                                pixelSize: Theme.fontSizeBodySecondary
                                capitalization: Font.AllUppercase
                                letterSpacing: 0.8
                            }
                        }

                        ColumnLayout {
                            id: otlList
                            Layout.fillWidth: true
                            spacing: otlRoot.rowSpacing

                            Repeater {
                                model: otlRoot.orderedIds

                                delegate: Rectangle {
                                    id: otlRow
                                    required property string modelData
                                    required property int index

                                    readonly property var itemMeta: otlRoot.itemById[modelData] || null
                                    readonly property string toggleKey: (itemMeta && itemMeta.toggleKey) ? String(itemMeta.toggleKey) : ""
                                    readonly property bool isItemOn: toggleKey !== ""
                                        ? (root.cfg && root.cfg[toggleKey] !== undefined ? Boolean(root.cfg[toggleKey]) : true)
                                        : true
                                    readonly property bool isDragging: otlRoot.draggingIndex === index

                                    Layout.fillWidth: true
                                    Layout.preferredHeight: otlRoot.rowHeight
                                    height: otlRoot.rowHeight
                                    radius: 9
                                    z: isDragging ? 100 : 1
                                    opacity: isDragging ? 0.88 : 1.0
                                    color: isDragging
                                        ? Theme.tint(Theme.accent, 0.14)
                                        : "transparent"
                                    border.width: 1
                                    border.color: isDragging
                                        ? Theme.accent
                                        : Theme.tint(Theme.text, 0.10)

                                    Component.onDestruction: {
                                        if (otlRoot.draggingIndex === index) {
                                            otlRoot.draggingIndex = -1;
                                            otlRoot.draggedYOffset = 0;
                                            root.draggingActive = false;
                                        }
                                    }

                                    RowLayout {
                                        anchors {
                                            fill: parent
                                            leftMargin: 10
                                            rightMargin: 10
                                        }
                                        spacing: 8

                                        Item {
                                            Layout.preferredWidth: 24
                                            Layout.fillHeight: true

                                            Image {
                                                anchors.centerIn: parent
                                                width: 16
                                                height: 16
                                                source: Theme.iconsPath + "drag-indicator.svg"
                                                sourceSize: Qt.size(16, 16)
                                                fillMode: Image.PreserveAspectFit
                                                layer.enabled: visible
                                                layer.effect: MultiEffect {
                                                    colorization: 1.0
                                                    colorizationColor: (otlDragMa.pressed || otlRow.isDragging) ? Theme.accent : Theme.muted
                                                }
                                            }

                                            MouseArea {
                                                id: otlDragMa
                                                property real pressYInList: 0
                                                anchors.fill: parent
                                                preventStealing: true
                                                cursorShape: Qt.SizeAllCursor
                                                onPressed: (mouse) => {
                                                    pressYInList = mapToItem(otlList, mouse.x, mouse.y).y;
                                                    otlRoot.draggingIndex = otlRow.index;
                                                    otlRoot.draggedYOffset = 0;
                                                    root.draggingActive = true;
                                                }
                                                onPositionChanged: (mouse) => {
                                                    if (otlRoot.draggingIndex === otlRow.index) {
                                                        var curY = mapToItem(otlList, mouse.x, mouse.y).y;
                                                        otlRoot.draggedYOffset = curY - pressYInList;
                                                    }
                                                }
                                                onReleased: {
                                                    if (otlRoot.draggingIndex === otlRow.index) {
                                                        var len = otlRoot.orderedIds.length;
                                                        var targetIdx = otlRoot.draggingIndex + Math.round(otlRoot.draggedYOffset / otlRoot.rowTotalHeight);
                                                        targetIdx = Math.max(0, Math.min(len - 1, targetIdx));
                                                        if (targetIdx !== otlRoot.draggingIndex) {
                                                            var nextOrder = otlRoot.orderedIds.slice();
                                                            var moved = nextOrder.splice(otlRoot.draggingIndex, 1)[0];
                                                            nextOrder.splice(targetIdx, 0, moved);
                                                            root.updateField(fieldDelegate.fieldKey, nextOrder);
                                                        }
                                                        otlRoot.draggingIndex = -1;
                                                        otlRoot.draggedYOffset = 0;
                                                        root.draggingActive = false;
                                                    }
                                                }
                                                onCanceled: {
                                                    if (otlRoot.draggingIndex === otlRow.index) {
                                                        otlRoot.draggingIndex = -1;
                                                        otlRoot.draggedYOffset = 0;
                                                        root.draggingActive = false;
                                                    }
                                                }
                                            }
                                        }

                                        Image {
                                            visible: otlRow.itemMeta && otlRow.itemMeta.icon && otlRow.itemMeta.icon !== ""
                                            Layout.alignment: Qt.AlignVCenter
                                            width: 15
                                            height: 15
                                            source: (otlRow.itemMeta && otlRow.itemMeta.icon) ? (Theme.iconsPath + otlRow.itemMeta.icon) : ""
                                            sourceSize: Qt.size(15, 15)
                                            fillMode: Image.PreserveAspectFit
                                            opacity: otlRow.isItemOn ? 1.0 : 0.45
                                            layer.enabled: visible
                                            layer.effect: MultiEffect {
                                                colorization: 1.0
                                                colorizationColor: otlRow.isItemOn ? Theme.text : Theme.muted
                                            }
                                        }

                                        Text {
                                            Layout.fillWidth: true
                                            text: (otlRow.itemMeta && otlRow.itemMeta.label) ? String(otlRow.itemMeta.label) : otlRow.modelData
                                            color: otlRow.isItemOn ? Theme.text : Theme.muted
                                            font { family: Theme.fontFamily; pixelSize: Theme.fontSizeBody }
                                            elide: Text.ElideRight
                                        }

                                        SettingsSwitch {
                                            visible: otlRow.toggleKey !== ""
                                            checked: otlRow.isItemOn
                                            onToggled: root.updateField(otlRow.toggleKey, !otlRow.isItemOn)
                                        }
                                    }

                                    transform: Translate {
                                        y: {
                                            if (otlRoot.draggingIndex === -1) return 0;
                                            if (otlRow.index === otlRoot.draggingIndex) return otlRoot.draggedYOffset;
                                            var len = otlRoot.orderedIds.length;
                                            var targetIdx = otlRoot.draggingIndex + Math.round(otlRoot.draggedYOffset / otlRoot.rowTotalHeight);
                                            targetIdx = Math.max(0, Math.min(len - 1, targetIdx));
                                            if (otlRoot.draggedYOffset > 0) {
                                                if (otlRow.index > otlRoot.draggingIndex && otlRow.index <= targetIdx) return -otlRoot.rowTotalHeight;
                                            } else if (otlRoot.draggedYOffset < 0) {
                                                if (otlRow.index < otlRoot.draggingIndex && otlRow.index >= targetIdx) return otlRoot.rowTotalHeight;
                                            }
                                            return 0;
                                        }
                                        Behavior on y {
                                            enabled: otlRoot.draggingIndex !== -1 && otlRow.index !== otlRoot.draggingIndex && Theme.animationsEnabled && !GamemodeService.gamemodeActive
                                            NumberAnimation { duration: 150; easing.type: Easing.OutQuad }
                                        }
                                    }
                                }
                            }
                        }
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
