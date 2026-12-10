import QtQuick
import QtQuick.Controls
import QtQuick.Effects
import QtQuick.Layouts
import CripertoShell 1.0

ColumnLayout {
    id: formRoot

    property string selectedName: ""
    property bool isDraggingMonitor: false
    property int liveDragX: 0
    property int liveDragY: 0
    property var contextMenu: null

    readonly property var sel: {
        DisplaysState.monitorsVersion;
        for (var i = 0; i < DisplaysState.monitors.length; i++) {
            if (DisplaysState.monitors[i].name === formRoot.selectedName)
                return Object.assign({}, DisplaysState.monitors[i]);
        }
        return null;
    }

    function _set(key, value) {
        if (sel)
            DisplaysState.setField(sel.name, key, value);
    }

    spacing: 8

    component TogglePill: RowLayout {
        id: tp
        property string label: ""
        property bool checked: false
        signal toggled()

        spacing: 6
        Text { text: tp.label; color: Theme.text; font.pixelSize: 11; font.family: Theme.fontFamily }
        SettingsSwitch { pillWidth: 32; pillHeight: 18; checked: tp.checked; onToggled: tp.toggled() }
    }

    RowLayout {
        Layout.fillWidth: true
        spacing: 10

        Text {
            text: I18n.t("config.displays.enabled", "Habilitada")
            color: Theme.text; font.pixelSize: 13; font.family: Theme.fontFamily
            Layout.fillWidth: true
        }

        SettingsSwitch {
            checked: !!(sel && !sel.disabled)
            onToggled: { if (sel) formRoot._set("disabled", !sel.disabled); }
        }
    }

    RowLayout {
        Layout.fillWidth: true
        spacing: 10
        visible: sel && !sel.disabled && !!sel.description

        ColumnLayout {
            Layout.fillWidth: true; spacing: 1
            Text {
                text: I18n.t("config.displays.identify_by_desc", "Identificar por descripción (EDID)")
                color: Theme.text; font.pixelSize: 12; font.family: Theme.fontFamily
            }
            Text {
                text: sel ? sel.description : ""
                color: Theme.muted; font.pixelSize: 10; font.family: Theme.fontFamily
                elide: Text.ElideRight; Layout.fillWidth: true
            }
        }

        SettingsSwitch {
            checked: !!(sel && sel.identifyByDescription)
            onToggled: { if (sel) formRoot._set("identifyByDescription", !sel.identifyByDescription); }
        }
    }

    SettingsComboBox {
        visible: sel && !sel.disabled
        title: I18n.t("config.displays.mode", "Modo")
        placeholder: sel ? (sel.width + "×" + sel.height + " @ " + sel.refresh.toFixed(2) + " Hz") : "—"
        options: {
            var modes = (sel && sel.availableModes) ? sel.availableModes : [];
            var out = [];
            for (var i = 0; i < modes.length; i++) {
                var m = modes[i];
                out.push({
                    value: m.w + "x" + m.h + "@" + m.r.toFixed(2),
                    label: m.w + "×" + m.h + " @ " + m.r.toFixed(2) + " Hz",
                    mode: m
                });
            }
            return out;
        }
        currentValue: sel ? (sel.width + "x" + sel.height + "@" + sel.refresh.toFixed(2)) : ""
        onSelected: val => {
            var modes = (sel && sel.availableModes) ? sel.availableModes : [];
            for (var i = 0; i < modes.length; i++) {
                var m = modes[i];
                if ((m.w + "x" + m.h + "@" + m.r.toFixed(2)) === String(val)) {
                    formRoot._set("width", m.w);
                    formRoot._set("height", m.h);
                    formRoot._set("refresh", m.r);
                    break;
                }
            }
        }
    }

    SettingsSlider {
        visible: sel && !sel.disabled
        title: I18n.t("config.displays.scale", "Escala")
        customValueText: sel ? sel.scale.toFixed(2) : ""
        minVal: 0.5
        maxVal: 3
        isInt: false
        stepSize: 0.05
        value: sel ? sel.scale : 1
        onMoved: raw => formRoot._set("scale", Math.round(raw * 20) / 20)
    }

    RowLayout {
        Layout.fillWidth: true
        spacing: 6
        visible: sel && !sel.disabled

        Text {
            text: I18n.t("config.displays.position", "Posición")
            color: Theme.muted; font.pixelSize: 10; font.family: Theme.fontFamily; Layout.preferredWidth: 70
        }

        Repeater {
            model: [
                { axis: "X", key: "x" },
                { axis: "Y", key: "y" }
            ]
            delegate: RowLayout {
                required property var modelData
                spacing: 6
                Text { font.family: Theme.fontFamily; text: modelData.axis; color: Theme.muted; font.pixelSize: 10 }
                Rectangle {
                    Layout.preferredWidth: 80; Layout.preferredHeight: 30; radius: 8
                    color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.06)
                    border.color: posTf.activeFocus ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.55) : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.1)
                    border.width: 1

                    TextField {
                        id: posTf
                        anchors.fill: parent; anchors.margins: 2
                        horizontalAlignment: TextInput.AlignHCenter; verticalAlignment: TextInput.AlignVCenter
                        color: Theme.text; font.pixelSize: 12; font.family: Theme.fontFamily
                        text: (formRoot.isDraggingMonitor && sel && sel.name === formRoot.selectedName)
                            ? String(parent.parent.modelData.key === "x" ? formRoot.liveDragX : formRoot.liveDragY)
                            : (sel ? String(sel[parent.parent.modelData.key]) : "0")
                        onEditingFinished: formRoot._set(parent.parent.modelData.key, parseInt(text, 10) || 0)
                        selectByMouse: true
                        CustomTextCursor {}
                        background: Item {}
                        validator: IntValidator { bottom: -10000; top: 10000 }

                        MouseArea {
                            anchors.fill: parent; acceptedButtons: Qt.RightButton
                            onClicked: (mouse) => {
                                if (mouse.button === Qt.RightButton && formRoot.contextMenu)
                                    formRoot.contextMenu.open(parent);
                            }
                        }
                    }

                    Behavior on border.color { enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive; ColorAnimation { duration: 120 } }
                }
            }
        }
    }

    ColumnLayout {
        Layout.fillWidth: true; spacing: 4; visible: sel && !sel.disabled
        Text { text: I18n.t("config.displays.transform", "Transformación"); color: Theme.muted; font.pixelSize: 10; font.family: Theme.fontFamily }
        SettingsSegmentedPicker {
            values: ["normal", "90", "180", "270", "flipped", "flipped-90", "flipped-180", "flipped-270"]
            labels: [
                I18n.t("config.displays.transform_normal", "Normal"),
                I18n.t("config.displays.transform_90", "90°"),
                I18n.t("config.displays.transform_180", "180°"),
                I18n.t("config.displays.transform_270", "270°"),
                I18n.t("config.displays.transform_flipped", "Volteado"),
                I18n.t("config.displays.transform_flipped_90", "Volteado 90°"),
                I18n.t("config.displays.transform_flipped_180", "Volteado 180°"),
                I18n.t("config.displays.transform_flipped_270", "Volteado 270°")
            ]
            currentValue: sel ? sel.transform : ""
            labelPixelSize: Theme.fontSizeSmall
            onSelectedValue: v => formRoot._set("transform", v)
        }
    }

    ColumnLayout {
        Layout.fillWidth: true; spacing: 4
        visible: sel && !sel.disabled && DisplaysState.monitors.length > 1

        Text { text: I18n.t("config.displays.mirror", "Espejo de"); color: Theme.muted; font.pixelSize: 10; font.family: Theme.fontFamily }

        Flow {
            Layout.fillWidth: true; spacing: 6

            Rectangle {
                id: mNoneBtn
                readonly property bool active: sel && !sel.mirror
                implicitWidth: mNoneTxt.implicitWidth + 20; implicitHeight: 30; radius: 8
                color: mNoneMA.pressed ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Math.min(1, Theme.accent.hsvValue + 0.18), active ? 0.65 : 0.35) : mNoneHov.containsMouse ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, active ? 0.42 : 0.2) : Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, active ? 0.28 : 0.08)
                scale: mNoneMA.pressed ? 0.94 : 1
                HoverHandler { id: mNoneHov }
                Text {
                    id: mNoneTxt; anchors.centerIn: parent
                    text: I18n.t("config.displays.none", "ninguno")
                    color: mNoneBtn.active ? Theme.accent : Theme.muted
                    font.pixelSize: 10; font.bold: mNoneBtn.active; font.family: Theme.fontFamily
                }
                MouseArea { id: mNoneMA; anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: formRoot._set("mirror", "") }
                Behavior on color { enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive; ColorAnimation { duration: 80 } }
                Behavior on scale { enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive; NumberAnimation { duration: 80; easing.type: Easing.OutCubic } }
            }

            Repeater {
                model: DisplaysState.monitors.filter((m) => m.name !== (sel ? sel.name : ""))
                delegate: Rectangle {
                    id: mirrorMonBtn
                    required property var modelData
                    readonly property bool active: sel && sel.mirror === modelData.name
                    implicitWidth: mTxt.implicitWidth + 20; implicitHeight: 30; radius: 8
                    color: mirrorMonMA.pressed ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Math.min(1, Theme.accent.hsvValue + 0.18), active ? 0.65 : 0.35) : mirrorMonHov.containsMouse ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, active ? 0.42 : 0.2) : Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, active ? 0.28 : 0.08)
                    scale: mirrorMonMA.pressed ? 0.94 : 1
                    HoverHandler { id: mirrorMonHov }
                    Text {
                        id: mTxt; anchors.centerIn: parent; text: modelData.name
                        color: mirrorMonBtn.active ? Theme.accent : Theme.muted
                        font.pixelSize: 10; font.bold: mirrorMonBtn.active; font.family: Theme.fontFamily
                    }
                    MouseArea { id: mirrorMonMA; anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: formRoot._set("mirror", modelData.name) }
                    Behavior on color { enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive; ColorAnimation { duration: 80 } }
                    Behavior on scale { enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive; NumberAnimation { duration: 80; easing.type: Easing.OutCubic } }
                }
            }
        }
    }

    ColumnLayout {
        Layout.fillWidth: true; spacing: 4; visible: sel && !sel.disabled
        Text { text: I18n.t("config.displays.vrr_title", "VRR (Adaptive Sync)"); color: Theme.muted; font.pixelSize: 10; font.family: Theme.fontFamily }
        SettingsSegmentedPicker {
            values: [0, 1, 2, 3]
            labels: [
                I18n.t("config.displays.vrr_off", "Desactivado"),
                I18n.t("config.displays.vrr_on", "Activado"),
                I18n.t("config.displays.vrr_fullscreen", "Fullscreen"),
                I18n.t("config.displays.vrr_gaming", "Gaming")
            ]
            currentValue: !sel ? 0 : ((typeof sel.vrrMode === "number") ? sel.vrrMode : (sel.vrr ? 1 : 0))
            labelPixelSize: Theme.fontSizeSmall
            onSelectedValue: v => formRoot._set("vrrMode", v)
        }
    }

    RowLayout {
        Layout.fillWidth: true; spacing: 16; visible: sel && !sel.disabled

        ColumnLayout {
            Layout.fillWidth: true; spacing: 4
            Text { text: I18n.t("config.displays.bitdepth_title", "Profundidad de Color"); color: Theme.muted; font.pixelSize: 10; font.family: Theme.fontFamily }
            SettingsSegmentedPicker {
                values: ["auto", "8", "10"]
                labels: [
                    I18n.t("config.displays.bitdepth_auto", "Auto"),
                    I18n.t("config.displays.bitdepth_8", "8-bit"),
                    I18n.t("config.displays.bitdepth_10", "10-bit")
                ]
                currentValue: {
                    if (!sel) return "auto";
                    var cur = String(sel.bitdepth || "auto");
                    if (cur === "true" || cur === "10") return "10";
                    if (cur === "8") return "8";
                    return "auto";
                }
                labelPixelSize: Theme.fontSizeSmall
                onSelectedValue: v => formRoot._set("bitdepth", v)
            }
        }

        TogglePill {
            Layout.alignment: Qt.AlignBottom
            label: "DPMS"
            checked: sel ? sel.dpms : true
            onToggled: formRoot._set("dpms", !checked)
        }
    }

    ColumnLayout {
        id: hdrExpanderSec
        property bool expanded: false
        Layout.fillWidth: true
        spacing: 8
        visible: sel && !sel.disabled

        Rectangle {
            Layout.fillWidth: true; implicitHeight: 34; radius: 8
            color: hdrExpMA.containsMouse ? Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.08) : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.04)
            border.color: hdrExpanderSec.expanded ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.35) : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.1)
            border.width: 1

            RowLayout {
                anchors.fill: parent; anchors.leftMargin: 12; anchors.rightMargin: 12
                Text {
                    text: I18n.t("config.displays.color_hdr_section", "Gestión de Color y HDR")
                    color: hdrExpanderSec.expanded ? Theme.accent : Theme.text
                    font.pixelSize: 12; font.bold: true; font.family: Theme.fontFamily
                    Layout.fillWidth: true
                }
                Text {
                    text: (sel && sel.colorManagement) ? String(sel.colorManagement).toUpperCase() : I18n.t("config.displays.bitdepth_auto", "Auto").toUpperCase()
                    color: Theme.muted; font.pixelSize: 10; font.bold: true; font.family: Theme.fontFamily
                }
                Image {
                    width: 12; height: 12; sourceSize: Qt.size(12, 12)
                    source: Theme.iconsPath + "chevron-down.svg"
                    rotation: hdrExpanderSec.expanded ? 180 : 0
                    layer.enabled: true
                    Behavior on rotation { enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive; NumberAnimation { duration: 150; easing.type: Easing.InOutQuad } }
                    layer.effect: MultiEffect { colorization: 1; colorizationColor: hdrExpanderSec.expanded ? Theme.accent : Theme.muted }
                }
            }

            MouseArea {
                id: hdrExpMA
                anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                onClicked: hdrExpanderSec.expanded = !hdrExpanderSec.expanded
            }
        }

        Item {
            Layout.fillWidth: true
            implicitHeight: hdrExpanderSec.expanded ? hdrContentCol.implicitHeight : 0
            clip: true
            Behavior on implicitHeight { enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive; NumberAnimation { duration: 200; easing.type: Easing.OutCubic } }

            ColumnLayout {
                id: hdrContentCol
                width: parent.width
                spacing: 12

                ColumnLayout {
                    Layout.fillWidth: true; spacing: 4
                    Text { text: I18n.t("config.displays.cm_mode", "Espacio de Color"); color: Theme.muted; font.pixelSize: 10; font.family: Theme.fontFamily }

                    Flow {
                        Layout.fillWidth: true; spacing: 6
                        Repeater {
                            model: [
                                { val: "", lbl: I18n.t("config.displays.bitdepth_auto", "Auto") },
                                { val: "srgb", lbl: "sRGB" },
                                { val: "adobe", lbl: "Adobe" },
                                { val: "wide", lbl: "Wide" },
                                { val: "edid", lbl: "EDID" },
                                { val: "hdr", lbl: "HDR" },
                                { val: "hdredid", lbl: "HDR (EDID)" }
                            ]
                            delegate: Rectangle {
                                id: cmPillBtn
                                required property var modelData
                                readonly property bool active: (sel ? (sel.colorManagement || "") : "") === modelData.val
                                implicitWidth: cmPillTxt.implicitWidth + 18; implicitHeight: 28; radius: 7
                                color: cmPillMA.pressed ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Math.min(1, Theme.accent.hsvValue + 0.18), active ? 0.65 : 0.35) : cmPillHov.containsMouse ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, active ? 0.42 : 0.2) : Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, active ? 0.28 : 0.08)
                                scale: cmPillMA.pressed ? 0.94 : 1
                                HoverHandler { id: cmPillHov }
                                Text {
                                    id: cmPillTxt; anchors.centerIn: parent; text: parent.modelData.lbl
                                    color: cmPillBtn.active ? Theme.accent : Theme.muted
                                    font.pixelSize: 10; font.bold: cmPillBtn.active; font.family: Theme.fontFamily
                                }
                                MouseArea { id: cmPillMA; anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: formRoot._set("colorManagement", parent.modelData.val) }
                                Behavior on color { enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive; ColorAnimation { duration: 80 } }
                                Behavior on scale { enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive; NumberAnimation { duration: 80; easing.type: Easing.OutCubic } }
                            }
                        }
                    }
                }

                SettingsSlider {
                    title: I18n.t("config.displays.sdr_brightness", "Brillo SDR en HDR")
                    customValueText: sel ? (typeof sel.sdrBrightness === "number" ? sel.sdrBrightness.toFixed(2) : "1.00") : "1.00"
                    minVal: 0.0
                    maxVal: 2.0
                    isInt: false
                    stepSize: 0.05
                    value: sel ? (typeof sel.sdrBrightness === "number" ? sel.sdrBrightness : 1.0) : 1.0
                    onMoved: raw => formRoot._set("sdrBrightness", Math.round(raw * 20) / 20)
                }

                SettingsSlider {
                    title: I18n.t("config.displays.sdr_saturation", "Saturación SDR en HDR")
                    customValueText: sel ? (typeof sel.sdrSaturation === "number" ? sel.sdrSaturation.toFixed(2) : "1.00") : "1.00"
                    minVal: 0.0
                    maxVal: 2.0
                    isInt: false
                    stepSize: 0.05
                    value: sel ? (typeof sel.sdrSaturation === "number" ? sel.sdrSaturation : 1.0) : 1.0
                    onMoved: raw => formRoot._set("sdrSaturation", Math.round(raw * 20) / 20)
                }

                Rectangle {
                    Layout.alignment: Qt.AlignRight
                    implicitWidth: safeDefTxt.implicitWidth + 20; implicitHeight: 28; radius: 7
                    color: safeDefMA.pressed ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.3) : safeDefHov.containsMouse ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.18) : Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.08)
                    border.color: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.25); border.width: 1
                    HoverHandler { id: safeDefHov }
                    Text { id: safeDefTxt; anchors.centerIn: parent; text: I18n.t("config.displays.safe_defaults", "Valores seguros"); color: Theme.accent; font.pixelSize: 10; font.bold: true; font.family: Theme.fontFamily }
                    MouseArea {
                        id: safeDefMA; anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            formRoot._set("sdrBrightness", 0.5);
                            formRoot._set("sdrSaturation", 1.0);
                        }
                    }
                }
            }
        }
    }
}
