// SchemaForm.qml — render dinámico del schema de un módulo.
//
// Lee module.schema (lista de { key, type, label, help, default, ... }) y
// genera el control adecuado por tipo. Cambios se propagan vía
// ConfigRegistry.setValue → (fase backend) singleton.property → saveConfig().
//
// Tipos soportados: bool · int · real · enum · string · list.

import "."
import ".."
import QtQuick
import QtQuick.Layouts
import QtQuick.Controls
import QtQuick.Effects
import Quickshell
import Quickshell.Widgets

Item {
    id: root

    property string moduleId
    readonly property var module: ConfigRegistry.findModule(moduleId)
    readonly property var schema: {
        if (!module) return []
        if (module.singleton && module.singleton.schema) return module.singleton.schema
        return module.schema || []
    }

    Flickable {
        id: scroll
        anchors.fill: parent
        contentHeight: col.implicitHeight
        clip: true
        boundsBehavior: Flickable.StopAtBounds

        ScrollBar.vertical: ScrollBar {
            policy: ScrollBar.AsNeeded
            visible: size < 1.0
            contentItem: Rectangle {
                implicitWidth: 4; radius: 2
                color: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.45)
            }
        }

        ColumnLayout {
            id: col
            width: scroll.width - 12
            spacing: 14

            // ── Título del módulo ────────────────────────────────────────
            ColumnLayout {
                Layout.fillWidth: true
                Layout.topMargin: 2
                Layout.bottomMargin: 6
                spacing: 4
                Text {
                    text: root.module ? root.module.title : ""
                    color: Theme.text
                    font { pixelSize: 22; bold: true; family: Theme.fontFamilyDisplay }
                }
                Text {
                    visible: root.module && root.module.id !== ""
                    text: I18n.t("config.schema.preferences_of", "Preferencias de") + " " + (root.module ? root.module.title.toLowerCase() : "")
                    color: Theme.muted
                    font { pixelSize: 11; family: Theme.fontFamily }
                }
            }

            // ── Campos generados ────────────────────────────────────────
            Repeater {
                model: root.schema

                delegate: ColumnLayout {
                    id: fieldDelegateWrapper
                    required property var modelData
                    Layout.fillWidth: true
                    spacing: 0

                    readonly property bool hasHeader: !!modelData.header

                    Loader {
                        id: headerLoader
                        visible: fieldDelegateWrapper.hasHeader
                        Layout.fillWidth: true
                        sourceComponent: headerField
                        onLoaded: {
                            if (item) {
                                item.entry = { header: fieldDelegateWrapper.modelData.header }
                                item.moduleId = root.moduleId
                            }
                        }
                    }

                    Loader {
                        id: fieldLoader
                        Layout.fillWidth: true

                        sourceComponent: {
                            if (fieldDelegateWrapper.modelData.internal) return null
                            if (fieldDelegateWrapper.modelData.header && !fieldDelegateWrapper.modelData.type) return null

                            switch (fieldDelegateWrapper.modelData.type) {
                                case "bool":   return boolField
                                case "int":
                                case "real":   return fieldDelegateWrapper.modelData.widget === "spinbox" ? numSpinBoxField : (fieldDelegateWrapper.modelData.widget === "input" ? numInputField : numField)
                                case "enum":   return enumField
                                case "string": return stringField
                                case "list":   return listField
                                default:       return unknownField
                            }
                        }
                        onLoaded: {
                            if (item) {
                                item.entry = fieldDelegateWrapper.modelData
                                item.moduleId = root.moduleId
                            }
                        }
                    }
                }
            }

            // ── Footer: Restaurar defaults ──────────────────────────────
            Item { Layout.fillWidth: true; height: 8 }

            RowLayout {
                Layout.fillWidth: true
                Layout.topMargin: 6
                spacing: 8

                Item { Layout.fillWidth: true }

                Rectangle {
                    implicitWidth: resetLbl.implicitWidth + 24
                    implicitHeight: 32
                    radius: 8
                    color: resetMa.pressed
                        ? Qt.hsva(Theme.warning.hsvHue, Theme.warning.hsvSaturation, Math.min(1, Theme.warning.hsvValue + 0.15), 0.60)
                        : resetHov.containsMouse
                          ? Qt.hsva(Theme.warning.hsvHue, Theme.warning.hsvSaturation, Theme.warning.hsvValue, 0.42)
                          : Qt.hsva(Theme.warning.hsvHue, Theme.warning.hsvSaturation, Theme.warning.hsvValue, 0.28)
                    scale: resetMa.pressed ? 0.94 : 1
                    Behavior on color { ColorAnimation { duration: 80 } }
                    Behavior on scale { NumberAnimation { duration: 80; easing.type: Easing.OutCubic } }
                    HoverHandler { id: resetHov }
                    Text {
                        id: resetLbl
                        anchors.centerIn: parent
                        text: I18n.t("config.schema.restore_defaults", "Restaurar valores por defecto")
                        color: Theme.warning
                        font { pixelSize: 12; bold: true; family: Theme.fontFamily }
                    }
                    MouseArea {
                        id: resetMa
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: ConfigRegistry.resetModule(root.moduleId)
                    }
                }
            }
        }
    }

    // ════════════════════════════════════════════════════════════════════
    // Componentes por tipo
    // ════════════════════════════════════════════════════════════════════

    // ── BOOL: row con label + switch a la derecha ──────────────────────
    Component {
        id: boolField
        Rectangle {
            id: bf
            property var entry
            property string moduleId

            width: parent ? parent.width : 0
            implicitHeight: 48
            radius: 8
            color: "transparent"
            border.color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.06)
            border.width: 1

            readonly property bool val: bf.entry ? ConfigRegistry.getValue(bf.moduleId, bf.entry.key) === true : false

            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 12
                anchors.rightMargin: 12
                spacing: 10

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 2
                    Text {
                        text: bf.entry ? (bf.entry.label || bf.entry.key) : ""
                        color: Theme.text
                        font { pixelSize: 13; family: Theme.fontFamily }
                    }
                    Text {
                        visible: text !== ""
                        text: bf.entry ? (bf.entry.help || "") : ""
                        color: Theme.muted
                        elide: Text.ElideRight
                        Layout.fillWidth: true
                        font { pixelSize: 11; family: Theme.fontFamily }
                    }
                }

                // Switch (kitchen-sink L668-686)
                Rectangle {
                    width: 38; height: 20; radius: 10
                    Layout.alignment: Qt.AlignRight | Qt.AlignVCenter
                    color: bf.val
                        ? Qt.hsva(Theme.success.hsvHue, Theme.success.hsvSaturation, Theme.success.hsvValue, 0.75)
                        : Qt.hsva(Theme.muted.hsvHue, Theme.muted.hsvSaturation, Theme.muted.hsvValue, 0.4)
                    Behavior on color { ColorAnimation { duration: 200 } }
                    Rectangle {
                        width: 14; height: 14; radius: 7; color: Theme.text
                        anchors.verticalCenter: parent.verticalCenter
                        x: bf.val ? parent.width - width - 3 : 3
                        Behavior on x { NumberAnimation { duration: 200; easing.type: Easing.OutCubic } }
                    }
                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: if (bf.entry) ConfigRegistry.setValue(bf.moduleId, bf.entry.key, !bf.val)
                    }
                }
            }
        }
    }

    // ── HEADER: separador visual con título de sección ─────────────────
    Component {
        id: headerField
        ColumnLayout {
            id: hf
            property var entry
            property string moduleId
            width: parent ? parent.width : implicitWidth
            spacing: 0

            Item { Layout.fillWidth: true; height: 8 }

            Text {
                text: hf.entry ? (hf.entry.header || "") : ""
                color: Theme.accent
                font { pixelSize: 11; bold: true; family: Theme.fontFamily; capitalization: Font.AllUppercase; letterSpacing: 1.2 }
            }

            Rectangle {
                Layout.fillWidth: true; height: 1
                color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.08)
            }

            Item { Layout.fillWidth: true; height: 4 }
        }
    }

    // ─ INT/REAL: label + valor + slider ────────────────────────────────
    Component {
        id: numField
        ColumnLayout {
            id: nf
            property var entry
            property string moduleId

            width: parent ? parent.width : implicitWidth
            spacing: 6

            readonly property real val: {
                if (!nf.entry) return 0
                var v = ConfigRegistry.getValue(nf.moduleId, nf.entry.key)
                return v === undefined ? (nf.entry.default ?? 0) : v
            }
            readonly property real minV: {
                if (!nf.entry) return 0
                // Soporte para mínimo dinámico (ej. magnificationSize min = iconSize)
                if (nf.entry.dynamicMinKey) {
                    var dynVal = ConfigRegistry.getValue(nf.moduleId, nf.entry.dynamicMinKey)
                    if (dynVal !== undefined) return dynVal
                }
                return nf.entry.min !== undefined ? nf.entry.min : 0
            }
            readonly property real maxV: nf.entry && nf.entry.max !== undefined ? nf.entry.max : 100
            readonly property bool isInt: nf.entry && nf.entry.type === "int"

            RowLayout {
                Layout.fillWidth: true
                Text {
                    Layout.fillWidth: true
                    text: nf.entry ? (nf.entry.label || nf.entry.key) : ""
                    color: Theme.text
                    font { pixelSize: 13; family: Theme.fontFamily }
                }
                Text {
                    text: nf.isInt ? Math.round(nf.val).toString() : nf.val.toFixed(2)
                    color: Theme.accent
                    font { pixelSize: 12; bold: true; family: Theme.fontFamily }
                }
            }

            Item {
                id: track
                readonly property real frac: (nf.val - nf.minV) / Math.max(0.0001, (nf.maxV - nf.minV))
                Layout.fillWidth: true
                Layout.preferredHeight: 6
                Layout.topMargin: 4
                Layout.leftMargin: 3
                Layout.rightMargin: 3

                Rectangle {
                    anchors.fill: parent; radius: 3
                    color: Qt.hsva(Theme.muted.hsvHue, Theme.muted.hsvSaturation, Theme.muted.hsvValue, 0.20)
                }
                Rectangle {
                    width: Math.max(height, track.frac * track.width)
                    height: parent.height; radius: 3
                    color: Theme.accent
                }
                Rectangle {
                    id: knob
                    z: 1
                    width: 6; height: 20; radius: 3
                    anchors.verticalCenter: parent.verticalCenter
                    x: track.frac * track.width - 3
                    color: Theme.color2
                    scale: kDrag.active ? 1.25 : 1
                    Behavior on scale { NumberAnimation { duration: 100 } }

                    DragHandler {
                        id: kDrag
                        target: null
                        xAxis.enabled: true
                        yAxis.enabled: false
                        onCentroidChanged: {
                            if (active && nf.entry) {
                                var nx = Math.max(0, Math.min(track.width, centroid.position.x + knob.x + 3))
                                var frac = nx / track.width
                                var newVal = nf.minV + frac * (nf.maxV - nf.minV)
                                if (nf.isInt) newVal = Math.round(newVal)
                                ConfigRegistry.setValue(nf.moduleId, nf.entry.key, newVal)
                            }
                        }
                    }
                    MouseArea {
                        anchors.fill: parent
                        acceptedButtons: Qt.NoButton
                        cursorShape: Qt.SizeHorCursor
                    }
                }

                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: mouse => {
                        if (!nf.entry) return
                        var frac = Math.max(0, Math.min(1, mouse.x / track.width))
                        var newVal = nf.minV + frac * (nf.maxV - nf.minV)
                        if (nf.isInt) newVal = Math.round(newVal)
                        ConfigRegistry.setValue(nf.moduleId, nf.entry.key, newVal)
                    }
                }
            }

            Text {
                visible: text !== ""
                text: nf.entry ? (nf.entry.help || "") : ""
                color: Theme.muted
                Layout.fillWidth: true
                wrapMode: Text.WordWrap
                font { pixelSize: 11; family: Theme.fontFamily }
            }
        }
    }

    // ── INT/REAL con widget:"input": label + text input numérico ───────
    Component {
        id: numInputField
        ColumnLayout {
            id: nif
            property var entry
            property string moduleId

            width: parent ? parent.width : implicitWidth
            spacing: 4

            readonly property real val: {
                if (!nif.entry) return 0
                var v = ConfigRegistry.getValue(nif.moduleId, nif.entry.key)
                return v === undefined ? (nif.entry.default ?? 0) : v
            }
            readonly property real minV: nif.entry && nif.entry.min !== undefined ? nif.entry.min : -Number.MAX_VALUE
            readonly property real maxV: nif.entry && nif.entry.max !== undefined ? nif.entry.max : Number.MAX_VALUE
            readonly property bool isInt: nif.entry && nif.entry.type === "int"

            // Soporte para disabledWhen: { key: "otherKey", equals: "value" }
            readonly property bool isDisabled: {
                if (!nif.entry || !nif.entry.disabledWhen) return false
                var dw = nif.entry.disabledWhen
                var otherVal = ConfigRegistry.getValue(nif.moduleId, dw.key)
                return otherVal === dw.equals
            }

            onValChanged: {
                var t = isInt ? Math.round(val).toString() : Number(val).toString()
                if (input.text !== t) input.text = t
            }

            Text {
                text: nif.entry ? (nif.entry.label || nif.entry.key) : ""
                color: nif.isDisabled ? Theme.muted : Theme.text
                opacity: nif.isDisabled ? 0.5 : 1.0
                font { pixelSize: 11; family: Theme.fontFamily; capitalization: Font.AllUppercase; letterSpacing: 0.8 }
            }

            Rectangle {
                Layout.fillWidth: true; implicitHeight: 34; radius: 8
                color: Qt.hsva(Theme.surface.hsvHue,
                               Math.min(1, Theme.surface.hsvSaturation),
                               Math.min(1, Theme.surface.hsvValue + 0.06), 1)
                border.color: input.activeFocus
                    ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.55)
                    : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.10)
                border.width: 1
                opacity: nif.isDisabled ? 0.4 : 1.0
                Behavior on border.color { ColorAnimation { duration: 120 } }

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 10
                    anchors.rightMargin: 10
                    spacing: 6

                    TextInput {
                        id: input
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        verticalAlignment: TextInput.AlignVCenter
                        color: nif.isDisabled ? Theme.muted : Theme.text
                        text: nif.isInt ? Math.round(nif.val).toString() : Number(nif.val).toString()
                        inputMethodHints: nif.isInt ? Qt.ImhDigitsOnly : Qt.ImhFormattedNumbersOnly
                        // Validación final + clamp en onEditingFinished
                        font { pixelSize: 12; family: "Monospace" }
                        clip: true
                        readOnly: nif.isDisabled
                        selectionColor: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.38)
                        selectedTextColor: Theme.text
                        onEditingFinished: {
                            if (!nif.entry || nif.isDisabled) return
                            var parsed = nif.isInt ? parseInt(text, 10) : parseFloat(text)
                            if (isNaN(parsed)) {
                                text = nif.isInt ? Math.round(nif.val).toString() : Number(nif.val).toString()
                                return
                            }
                            var clamped = Math.max(nif.minV, Math.min(nif.maxV, parsed))
                            ConfigRegistry.setValue(nif.moduleId, nif.entry.key, clamped)
                        }
                        cursorDelegate: Component {
                            Rectangle {
                                width: 3; radius: 1.5
                                color: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.65)
                            }
                        }
                    }

                    Text {
                        visible: nif.entry && nif.entry.suffix !== undefined
                        text: nif.entry ? (nif.entry.suffix || "") : ""
                        color: Theme.muted
                        font { pixelSize: 11; family: Theme.fontFamily }
                    }
                }
            }

            Text {
                visible: text !== ""
                text: nif.entry ? (nif.entry.help || nif.entry.comment || "") : ""
                color: Theme.muted
                Layout.fillWidth: true
                wrapMode: Text.WordWrap
                font { pixelSize: 11; family: Theme.fontFamily }
            }
        }
    }

    // ── INT/REAL con widget:"spinbox": spinbox numérico con botones e incremento rápido ──
    Component {
        id: numSpinBoxField
        ColumnLayout {
            id: nsf
            property var entry
            property string moduleId

            width: parent ? parent.width : implicitWidth
            spacing: 4

            readonly property real val: {
                if (!nsf.entry) return 0
                var v = ConfigRegistry.getValue(nsf.moduleId, nsf.entry.key)
                return v === undefined ? (nsf.entry.default ?? 0) : v
            }
            readonly property real minV: nsf.entry && nsf.entry.min !== undefined ? nsf.entry.min : -Number.MAX_VALUE
            readonly property real maxV: nsf.entry && nsf.entry.max !== undefined ? nsf.entry.max : Number.MAX_VALUE
            readonly property bool isInt: nsf.entry && nsf.entry.type === "int"
            readonly property real stepV: nsf.entry && nsf.entry.step !== undefined ? nsf.entry.step : 1

            readonly property bool isDisabled: {
                if (!nsf.entry || !nsf.entry.disabledWhen) return false
                var dw = nsf.entry.disabledWhen
                var otherVal = ConfigRegistry.getValue(nsf.moduleId, dw.key)
                return otherVal === dw.equals
            }

            onValChanged: {
                var t = isInt ? Math.round(val).toString() : Number(val).toString()
                if (input.text !== t) input.text = t
            }

            Timer {
                id: delayTimer
                interval: 400
                repeat: false
                onTriggered: repeatTimer.start()
            }

            Timer {
                id: repeatTimer
                interval: 50
                repeat: true
                property bool isIncrement: true
                onTriggered: nsf.adjustValue(isIncrement ? 1 : -1)
            }

            function adjustValue(delta) {
                if (isDisabled) return
                var currentVal = isInt ? Math.round(val) : val
                var newVal = currentVal + delta * stepV
                var clamped = Math.max(nsf.minV, Math.min(nsf.maxV, newVal))
                if (nsf.isInt) clamped = Math.round(clamped)
                ConfigRegistry.setValue(nsf.moduleId, nsf.entry.key, clamped)
            }

            Text {
                text: nsf.entry ? (nsf.entry.label || nsf.entry.key) : ""
                color: nsf.isDisabled ? Theme.muted : Theme.text
                opacity: nsf.isDisabled ? 0.5 : 1.0
                font { pixelSize: 11; family: Theme.fontFamily; capitalization: Font.AllUppercase; letterSpacing: 0.8 }
            }

            RowLayout {
                width: parent ? parent.width : implicitWidth
                height: 38
                spacing: 6
                opacity: nsf.isDisabled ? 0.4 : 1.0

                Rectangle {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    radius: 8
                    color: Qt.hsva(Theme.surface.hsvHue,
                                   Math.min(1, Theme.surface.hsvSaturation),
                                   Math.min(1, Theme.surface.hsvValue + 0.06), 1)
                    border.color: input.activeFocus
                        ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.55)
                        : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.10)
                    border.width: 1
                    Behavior on border.color { ColorAnimation { duration: 120 } }

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 10
                        anchors.rightMargin: 10
                        spacing: 6

                        TextInput {
                            id: input
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            verticalAlignment: TextInput.AlignVCenter
                            color: nsf.isDisabled ? Theme.muted : Theme.text
                            text: nsf.isInt ? Math.round(nsf.val).toString() : Number(nsf.val).toString()
                            inputMethodHints: nsf.isInt ? Qt.ImhDigitsOnly : Qt.ImhFormattedNumbersOnly
                            validator: nsf.isInt ? intVal : doubleVal
                            font { pixelSize: 12; family: "Monospace" }
                            clip: true
                            readOnly: nsf.isDisabled
                            selectionColor: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.38)
                            selectedTextColor: Theme.text

                            IntValidator {
                                id: intVal
                                bottom: nsf.minV
                                top: nsf.maxV
                            }

                            DoubleValidator {
                                id: doubleVal
                                bottom: nsf.minV
                                top: nsf.maxV
                                decimals: 3
                            }

                            onEditingFinished: {
                                if (!nsf.entry || nsf.isDisabled) return
                                var parsed = nsf.isInt ? parseInt(text, 10) : parseFloat(text)
                                if (isNaN(parsed)) {
                                    text = nsf.isInt ? Math.round(nsf.val).toString() : Number(nsf.val).toString()
                                    return
                                }
                                var clamped = Math.max(nsf.minV, Math.min(nsf.maxV, parsed))
                                ConfigRegistry.setValue(nsf.moduleId, nsf.entry.key, clamped)
                            }
                            cursorDelegate: Component {
                                Rectangle {
                                    width: 3; radius: 1.5
                                    color: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.65)
                                }
                            }
                        }

                        Text {
                            visible: nsf.entry && nsf.entry.suffix !== undefined
                            text: nsf.entry ? (nsf.entry.suffix || "") : ""
                            color: Theme.muted
                            font { pixelSize: 11; family: Theme.fontFamily }
                        }
                    }
                }

                Rectangle {
                    Layout.preferredWidth: 34
                    Layout.fillHeight: true
                    radius: 6
                    color: nsf.isDisabled ? "transparent" : (upMa.pressed ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.15) : Qt.hsva(Theme.surface.hsvHue, Math.min(1, Theme.surface.hsvSaturation), Math.min(1, Theme.surface.hsvValue + 0.06), 1))
                    border.color: nsf.isDisabled ? "transparent" : (upMa.containsMouse ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.35) : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.10))
                    border.width: 1

                    Image {
                        anchors.centerIn: parent
                        source: Theme.iconsPath + "chevron-down.svg"
                        sourceSize: Qt.size(16, 16)
                        rotation: 180
                        layer.enabled: true
                        layer.effect: MultiEffect {
                            colorization: 1.0
                            colorizationColor: nsf.isDisabled ? Theme.muted : Theme.text
                        }
                    }
                    MouseArea {
                        id: upMa
                        anchors.fill: parent
                        enabled: !nsf.isDisabled
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onPressed: {
                            repeatTimer.isIncrement = true
                            nsf.adjustValue(1)
                            delayTimer.start()
                        }
                        onReleased: {
                            delayTimer.stop()
                            repeatTimer.stop()
                        }
                    }
                }

                Rectangle {
                    Layout.preferredWidth: 34
                    Layout.fillHeight: true
                    radius: 6
                    color: nsf.isDisabled ? "transparent" : (downMa.pressed ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.15) : Qt.hsva(Theme.surface.hsvHue, Math.min(1, Theme.surface.hsvSaturation), Math.min(1, Theme.surface.hsvValue + 0.06), 1))
                    border.color: nsf.isDisabled ? "transparent" : (downMa.containsMouse ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.35) : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.10))
                    border.width: 1

                    Image {
                        anchors.centerIn: parent
                        source: Theme.iconsPath + "chevron-down.svg"
                        sourceSize: Qt.size(16, 16)
                        rotation: 0
                        layer.enabled: true
                        layer.effect: MultiEffect {
                            colorization: 1.0
                            colorizationColor: nsf.isDisabled ? Theme.muted : Theme.text
                        }
                    }
                    MouseArea {
                        id: downMa
                        anchors.fill: parent
                        enabled: !nsf.isDisabled
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onPressed: {
                            repeatTimer.isIncrement = false
                            nsf.adjustValue(-1)
                            delayTimer.start()
                        }
                        onReleased: {
                            delayTimer.stop()
                            repeatTimer.stop()
                        }
                    }
                }
            }

            Text {
                visible: text !== ""
                text: nsf.entry ? (nsf.entry.help || nsf.entry.comment || "") : ""
                color: Theme.muted
                Layout.fillWidth: true
                wrapMode: Text.WordWrap
                font { pixelSize: 11; family: Theme.fontFamily }
            }
        }
    }

    // ── ENUM: label arriba, fila de pills clicables ────────────────────
    Component {
        id: enumField
        ColumnLayout {
            id: ef
            property var entry
            property string moduleId

            width: parent ? parent.width : implicitWidth
            spacing: 6

            readonly property bool isAutoLocked: ef.moduleId === "wallpaper" && ef.entry && ef.entry.key === "direction" && WallpaperConfig.autoVertical

            readonly property string val: {
                if (!ef.entry) return ""
                if (isAutoLocked) return WallpaperConfig.effectiveAxis
                var v = ConfigRegistry.getValue(ef.moduleId, ef.entry.key)
                return v === undefined ? (ef.entry.default ?? "") : v
            }

            Text {
                text: {
                    if (!ef.entry) return ""
                    if (ef.isAutoLocked) {
                        return I18n.t("config.wallpaper.direction_auto", "Dirección automática")
                    }
                    return ef.entry.label || ef.entry.key
                }
                color: Theme.text
                font { pixelSize: 13; family: Theme.fontFamily }
            }

            Flow {
                Layout.fillWidth: true
                spacing: 6

                Repeater {
                    model: ef.entry ? (ef.entry.values || []) : []
                    delegate: Rectangle {
                        id: enumBtn
                        required property var modelData
                        required property int index
                        readonly property bool selected: modelData === ef.val
                        // Soporte para valores bloqueados (ej. position colisionante con bar)
                        readonly property bool disabled: {
                            var dv = ef.entry ? (ef.entry.disabledValues || []) : []
                            for (var i = 0; i < dv.length; i++) if (dv[i] === modelData) return true
                            return false
                        }

                        implicitWidth: pillTxt.implicitWidth + 20
                        implicitHeight: 30
                        radius: 8
                        opacity: disabled ? 0.35 : 1.0
                        color: disabled
                            ? Qt.hsva(Theme.muted.hsvHue, Theme.muted.hsvSaturation, Theme.muted.hsvValue, 0.15)
                            : enumMA.pressed
                              ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Math.min(1, Theme.accent.hsvValue + 0.18), selected ? 0.65 : 0.35)
                              : pHov.containsMouse
                                ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, selected ? 0.42 : 0.20)
                                : Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, selected ? 0.28 : 0.08)
                        scale: (!ef.isAutoLocked && !disabled && enumMA.pressed) ? 0.94 : 1.0
                        Behavior on color { ColorAnimation { duration: 80 } }
                        Behavior on scale { NumberAnimation { duration: 80; easing.type: Easing.OutCubic } }
                        Behavior on opacity { NumberAnimation { duration: 120 } }
                        HoverHandler { id: pHov; enabled: !ef.isAutoLocked && !enumBtn.disabled }

                        Text {
                            id: pillTxt
                            anchors.centerIn: parent
                            text: {
                                var lbls = ef.entry ? (ef.entry.labels || []) : []
                                return (index < lbls.length) ? lbls[index] : modelData
                            }
                            color: enumBtn.selected ? Theme.accent : Theme.muted
                            font { pixelSize: 11; bold: enumBtn.selected; family: Theme.fontFamily }
                        }
                        MouseArea {
                            id: enumMA
                            anchors.fill: parent
                            cursorShape: ef.isAutoLocked ? Qt.ArrowCursor : (enumBtn.disabled ? Qt.ForbiddenCursor : Qt.PointingHandCursor)
                            enabled: !ef.isAutoLocked && !enumBtn.disabled
                            onClicked: if (ef.entry) ConfigRegistry.setValue(ef.moduleId, ef.entry.key, modelData)
                        }
                    }
                }
            }

            Text {
                visible: text !== ""
                text: ef.entry ? (ef.entry.help || "") : ""
                color: Theme.muted
                Layout.fillWidth: true
                wrapMode: Text.WordWrap
                font { pixelSize: 11; family: Theme.fontFamily }
            }
        }
    }

    // ── STRING: label + input ───────────────────────────────────────────
    Component {
        id: stringField
        ColumnLayout {
            id: sf
            property var entry
            property string moduleId

            width: parent ? parent.width : implicitWidth
            spacing: 4

            readonly property string val: {
                if (!sf.entry) return ""
                var v = ConfigRegistry.getValue(sf.moduleId, sf.entry.key)
                return v === undefined ? (sf.entry.default ?? "") : v
            }

            // Sincroniza el TextInput cuando el valor externo cambia
            // (ej. editor externo modificó el .conf).
            onValChanged: if (input.text !== val) input.text = val

            Text {
                text: sf.entry ? (sf.entry.label || sf.entry.key) : ""
                color: Theme.muted
                font { pixelSize: 11; family: Theme.fontFamily; capitalization: Font.AllUppercase; letterSpacing: 0.8 }
            }

            Rectangle {
                Layout.fillWidth: true; implicitHeight: 34; radius: 8
                color: Qt.hsva(Theme.surface.hsvHue,
                               Math.min(1, Theme.surface.hsvSaturation),
                               Math.min(1, Theme.surface.hsvValue + 0.06), 1)
                border.color: input.activeFocus
                    ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.55)
                    : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.10)
                border.width: 1
                Behavior on border.color { ColorAnimation { duration: 120 } }

                TextInput {
                    id: input
                    anchors { fill: parent; leftMargin: 10; rightMargin: 10 }
                    verticalAlignment: TextInput.AlignVCenter
                    color: Theme.text
                    text: sf.val
                    font { pixelSize: 12; family: Theme.fontFamily }
                    clip: true
                    selectionColor: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.38)
                    selectedTextColor: Theme.text
                    onEditingFinished: if (sf.entry) ConfigRegistry.setValue(sf.moduleId, sf.entry.key, text)
                    cursorDelegate: Component {
                        Rectangle {
                            width: 3; radius: 1.5
                            color: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.65)
                        }
                    }
                }
            }

            Text {
                visible: text !== ""
                text: sf.entry ? (sf.entry.help || "") : ""
                color: Theme.muted
                Layout.fillWidth: true
                wrapMode: Text.WordWrap
                font { pixelSize: 11; family: Theme.fontFamily }
            }
        }
    }

    // ── LIST: igual que string pero join/split por separator ───────────
    Component {
        id: listField
        ColumnLayout {
            id: lf
            property var entry
            property string moduleId

            width: parent ? parent.width : implicitWidth
            spacing: 4

            readonly property string sep: lf.entry && lf.entry.separator ? lf.entry.separator : ";"
            readonly property var val: {
                if (!lf.entry) return []
                var v = ConfigRegistry.getValue(lf.moduleId, lf.entry.key)
                return v === undefined ? (lf.entry.default ?? []) : v
            }

            // Sincroniza el TextInput cuando el array cambia externamente.
            onValChanged: {
                var joined = (val || []).join(sep + " ")
                if (input.text !== joined) input.text = joined
            }

            Text {
                text: lf.entry ? (lf.entry.label || lf.entry.key) : ""
                color: Theme.muted
                font { pixelSize: 11; family: Theme.fontFamily; capitalization: Font.AllUppercase; letterSpacing: 0.8 }
            }

            Rectangle {
                Layout.fillWidth: true; implicitHeight: 34; radius: 8
                color: Qt.hsva(Theme.surface.hsvHue,
                               Math.min(1, Theme.surface.hsvSaturation),
                               Math.min(1, Theme.surface.hsvValue + 0.06), 1)
                border.color: input.activeFocus
                    ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.55)
                    : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.10)
                border.width: 1
                Behavior on border.color { ColorAnimation { duration: 120 } }

                TextInput {
                    id: input
                    anchors { fill: parent; leftMargin: 10; rightMargin: 10 }
                    verticalAlignment: TextInput.AlignVCenter
                    color: Theme.text
                    text: (lf.val || []).join(lf.sep + " ")
                    font { pixelSize: 12; family: Theme.fontFamily }
                    clip: true
                    selectionColor: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.38)
                    selectedTextColor: Theme.text
                    onEditingFinished: {
                        if (!lf.entry) return
                        var parts = text.split(lf.sep)
                        var cleaned = []
                        for (var i = 0; i < parts.length; i++) {
                            var p = parts[i].trim()
                            if (p !== "") cleaned.push(p)
                        }
                        ConfigRegistry.setValue(lf.moduleId, lf.entry.key, cleaned)
                    }
                    cursorDelegate: Component {
                        Rectangle {
                            width: 3; radius: 1.5
                            color: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.65)
                        }
                    }
                }
            }

            Text {
                visible: text !== ""
                text: (lf.entry && lf.entry.help ? lf.entry.help : "") + (lf.entry && lf.entry.help ? "  ·  " : "") + I18n.t("config.schema.separator", "Separador") + ": " + lf.sep
                color: Theme.muted
                Layout.fillWidth: true
                wrapMode: Text.WordWrap
                font { pixelSize: 11; family: Theme.fontFamily }
            }
        }
    }

    // ── Fallback ────────────────────────────────────────────────────────
    Component {
        id: unknownField
        Text {
            property var entry
            property string moduleId
            text: "Tipo no soportado: " + (entry ? entry.type : "?")
            color: Theme.warning
            font { pixelSize: 12; family: "Monospace" }
        }
    }
}
