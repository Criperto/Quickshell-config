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

    component SegmentedBar: Rectangle {
        id: segBar
        property var values: []
        property var labels: []
        property var currentValue: null
        property bool useMarquee: false
        property real springVal: 4.5
        property real dampingVal: 0.35
        property real massVal: 0.65
        property real epsilonVal: 0.25
        property int _animVersion: 0
        property var segmentRefs: []
        property bool isLoaded: false

        signal selectedValue(var value)

        readonly property int activeIndex: values.indexOf(currentValue)

        Layout.fillWidth: true
        implicitHeight: 32
        radius: 10
        color: Qt.hsva(Theme.surface.hsvHue, Theme.surface.hsvSaturation, Theme.surface.hsvValue + 0.04, 0.35)
        border.color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.08)
        border.width: 1
        clip: true

        Component.onCompleted: Qt.callLater(function() { segBar.isLoaded = true; })

        Rectangle {
            readonly property var activeRef: segBar.segmentRefs[segBar.activeIndex] ?? null
            property real idealX: activeRef ? activeRef.x + segRow.x : 2
            property real idealWidth: activeRef ? activeRef.width : 0
            readonly property real leftBound: 2
            readonly property real rightBound: Math.max(leftBound, parent ? parent.width - 2 : 2)
            readonly property real visualLeft: Math.max(leftBound, idealX)
            readonly property real visualRight: Math.min(rightBound, idealX + idealWidth)

            height: parent.height - 4
            radius: 8
            anchors.verticalCenter: parent.verticalCenter
            color: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.14)
            border.color: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.25)
            border.width: 1
            x: visualLeft
            width: Math.max(0, visualRight - visualLeft)

            Behavior on idealX {
                enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive && segBar.isLoaded
                SpringAnimation { spring: segBar.springVal; damping: segBar.dampingVal; mass: segBar.massVal; epsilon: segBar.epsilonVal }
            }
            Behavior on idealWidth {
                enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive && segBar.isLoaded
                SpringAnimation { spring: segBar.springVal; damping: segBar.dampingVal; mass: segBar.massVal; epsilon: segBar.epsilonVal }
            }
        }

        RowLayout {
            id: segRow
            z: 1
            anchors.fill: parent
            anchors.margins: 2
            spacing: 4

            Repeater {
                model: segBar.values
                delegate: Rectangle {
                    id: segBtn
                    required property var modelData
                    required property int index
                    readonly property bool selected: segBar.currentValue === modelData

                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    color: "transparent"
                    Component.onCompleted: {
                        var refs = segBar.segmentRefs.slice();
                        refs[index] = segBtn;
                        segBar.segmentRefs = refs;
                    }

                    Item {
                        id: segClip
                        readonly property bool overflows: segBar.useMarquee && segLbl.implicitWidth > width
                        readonly property real gap: 24
                        readonly property real stride: segLbl.implicitWidth + gap
                        property real offset: 0

                        anchors.fill: parent
                        anchors.leftMargin: segBar.useMarquee ? 6 : 0
                        anchors.rightMargin: segBar.useMarquee ? 6 : 0
                        clip: segBar.useMarquee

                        Text {
                            id: segLbl
                            x: segClip.overflows ? segClip.offset : (parent.width - implicitWidth) / 2
                            anchors.verticalCenter: parent.verticalCenter
                            text: segBar.labels[segBtn.index] !== undefined ? segBar.labels[segBtn.index] : String(segBtn.modelData)
                            color: segBtn.selected ? Theme.accent : Theme.muted
                            onTextChanged: segClip.offset = 0
                            font { pixelSize: 11; bold: segBtn.selected; family: Theme.fontFamily }
                            Behavior on color { enabled: Theme.animationsEnabled; ColorAnimation { duration: 120 } }
                        }

                        Text {
                            x: segClip.offset + segClip.stride
                            anchors.verticalCenter: parent.verticalCenter
                            visible: segClip.overflows
                            text: segLbl.text
                            color: segLbl.color
                            font: segLbl.font
                        }

                        SequentialAnimation on offset {
                            running: segClip.overflows && formRoot.visible && segClip.visible && (segClip.Window.window ? segClip.Window.window.visible : false) && Theme.animationsEnabled && !GamemodeService.gamemodeActive
                            loops: Animation.Infinite
                            PauseAnimation { duration: 1500 }
                            NumberAnimation { from: 0; to: -segClip.stride; duration: segClip.stride * 16; easing.type: Easing.Linear }
                        }
                    }

                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            segBar.selectedValue(segBtn.modelData);
                            segBar._animVersion++;
                        }
                    }
                }
            }
        }
    }

    component FormSliderBlock: ColumnLayout {
        id: fsb
        property string label: ""
        property string valueText: ""
        property real minVal: 0
        property real maxVal: 2
        property real val: 1
        property real topPad: 4
        property int labelSpacing: 4
        signal changedVal(real raw)

        Layout.fillWidth: true
        spacing: fsb.labelSpacing

        RowLayout {
            Layout.fillWidth: true
            Text { text: fsb.label; color: Theme.muted; font.pixelSize: 10; font.family: Theme.fontFamily; Layout.fillWidth: true }
            Text { text: fsb.valueText; color: Theme.accent; font.pixelSize: 11; font.bold: true; font.family: Theme.fontFamily }
        }

        Item {
            id: fTrack
            readonly property real norm: Math.max(0, Math.min(1, (fsb.val - fsb.minVal) / Math.max(0.0001, fsb.maxVal - fsb.minVal)))
            Layout.fillWidth: true
            Layout.preferredHeight: 6
            Layout.topMargin: fsb.topPad
            Layout.bottomMargin: fsb.topPad
            Layout.leftMargin: 8
            Layout.rightMargin: 8

            Rectangle { anchors.fill: parent; radius: 3; color: Qt.hsva(Theme.muted.hsvHue, Theme.muted.hsvSaturation, Theme.muted.hsvValue, 0.16) }
            Rectangle { width: Math.max(height, fTrack.norm * fTrack.width); height: parent.height; radius: 3; color: Theme.accent }
            Rectangle {
                id: fThumb
                z: 1; width: 8; height: 18; radius: 4; anchors.verticalCenter: parent.verticalCenter
                x: fTrack.norm * fTrack.width - 4; color: Theme.color2
                scale: fDrag.active ? 1.3 : (fHov.hovered ? 1.15 : 1)

                HoverHandler { id: fHov }
                DragHandler {
                    id: fDrag
                    target: null; xAxis.enabled: true; yAxis.enabled: false
                    onCentroidChanged: {
                        if (!active || fTrack.width <= 0 || !isFinite(centroid.position.x)) return;
                        var nx = Math.max(0, Math.min(fTrack.width, centroid.position.x + fThumb.x + 4));
                        fsb.changedVal(fsb.minVal + (nx / fTrack.width) * (fsb.maxVal - fsb.minVal));
                    }
                }
                MouseArea { anchors.fill: parent; acceptedButtons: Qt.NoButton; cursorShape: Qt.SizeHorCursor }
                Behavior on scale { enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive; NumberAnimation { duration: 120; easing.type: Easing.OutBack } }
            }
            MouseArea {
                anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                onClicked: (mouse) => {
                    if (fTrack.width <= 0 || !isFinite(mouse.x)) return;
                    fsb.changedVal(fsb.minVal + (mouse.x / fTrack.width) * (fsb.maxVal - fsb.minVal));
                }
            }
        }
    }

    RowLayout {
        Layout.fillWidth: true
        spacing: 10

        Text {
            text: I18n.t("config.displays.enabled", "Habilitada")
            color: Theme.text; font.pixelSize: 13; font.family: Theme.fontFamily
            Layout.fillWidth: true
        }

        Rectangle {
            width: 38; height: 20; radius: 10
            color: sel && !sel.disabled ? Qt.hsva(Theme.success.hsvHue, Theme.success.hsvSaturation, Theme.success.hsvValue, 0.75) : Qt.hsva(Theme.muted.hsvHue, Theme.muted.hsvSaturation, Theme.muted.hsvValue, 0.4)
            Rectangle {
                width: 14; height: 14; radius: 7; color: Theme.text
                anchors.verticalCenter: parent.verticalCenter
                x: (sel && !sel.disabled) ? parent.width - width - 3 : 3
                Behavior on x { enabled: Theme.animationsEnabled; NumberAnimation { duration: 200; easing.type: Easing.OutCubic } }
            }
            MouseArea {
                anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                onClicked: { if (sel) formRoot._set("disabled", !sel.disabled); }
            }
            Behavior on color { enabled: Theme.animationsEnabled; ColorAnimation { duration: 200 } }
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

        Rectangle {
            width: 38; height: 20; radius: 10
            color: sel && sel.identifyByDescription ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.75) : Qt.hsva(Theme.muted.hsvHue, Theme.muted.hsvSaturation, Theme.muted.hsvValue, 0.4)
            Rectangle {
                width: 14; height: 14; radius: 7; color: Theme.text
                anchors.verticalCenter: parent.verticalCenter
                x: (sel && sel.identifyByDescription) ? parent.width - width - 3 : 3
                Behavior on x { enabled: Theme.animationsEnabled; NumberAnimation { duration: 200; easing.type: Easing.OutCubic } }
            }
            MouseArea {
                anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                onClicked: { if (sel) formRoot._set("identifyByDescription", !sel.identifyByDescription); }
            }
            Behavior on color { enabled: Theme.animationsEnabled; ColorAnimation { duration: 200 } }
        }
    }

    ColumnLayout {
        id: modeSec
        property bool dropOpen: false
        Layout.fillWidth: true
        spacing: 4
        visible: sel && !sel.disabled

        Text {
            text: I18n.t("config.displays.mode", "Modo")
            color: Theme.muted
            font { pixelSize: 11; family: Theme.fontFamily; capitalization: Font.AllUppercase; letterSpacing: 0.8 }
        }

        Rectangle {
            Layout.fillWidth: true; implicitHeight: 38; radius: 8
            color: modeTriggerHov.hovered ? Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.08) : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.04)
            border.color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.1)
            border.width: 1

            RowLayout {
                anchors.fill: parent; anchors.leftMargin: 12; anchors.rightMargin: 12
                Text {
                    Layout.fillWidth: true
                    text: sel ? (sel.width + "×" + sel.height + " @ " + sel.refresh.toFixed(2) + " Hz") : "—"
                    color: Theme.text; elide: Text.ElideRight
                    font { family: Theme.fontFamily; pixelSize: 13 }
                }
                Image {
                    width: 14; height: 14; sourceSize: Qt.size(14, 14)
                    source: Theme.iconsPath + "chevron-down.svg"
                    rotation: modeSec.dropOpen ? 180 : 0
                    layer.enabled: true
                    Behavior on rotation { enabled: Theme.animationsEnabled; NumberAnimation { duration: 150; easing.type: Easing.InOutQuad } }
                    layer.effect: MultiEffect { colorization: 1; colorizationColor: Theme.muted }
                }
            }

            HoverHandler { id: modeTriggerHov }
            MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: modeSec.dropOpen = !modeSec.dropOpen }
            Behavior on color { enabled: Theme.animationsEnabled; ColorAnimation { duration: 100 } }
        }

        Rectangle {
            Layout.fillWidth: true; clip: true
            Layout.preferredHeight: (modeSec.dropOpen && !!sel && (sel.availableModes || []).length > 0) ? Math.min(180, modeListCol.implicitHeight) : 0
            radius: 8
            color: Qt.hsva(Theme.surface.hsvHue, Theme.surface.hsvSaturation, Math.min(1, Theme.surface.hsvValue + 0.05), 1)
            border.color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.1)
            border.width: modeSec.dropOpen ? 1 : 0
            z: 10

            Flickable {
                anchors.fill: parent; clip: true
                contentHeight: modeListCol.implicitHeight
                boundsBehavior: Flickable.StopAtBounds
                ScrollBar.vertical: CustomScrollBar { id: dropSb; thickness: 6; alwaysOn: true; thumbOpacity: 0.6 }

                ColumnLayout {
                    id: modeListCol
                    x: 10; width: parent.width - 16 - dropSb.reservedSpace; spacing: 0

                    Repeater {
                        model: sel ? sel.availableModes : []
                        delegate: Item {
                            required property var modelData
                            readonly property bool active: sel && modelData.w === sel.width && modelData.h === sel.height && Math.abs(modelData.r - sel.refresh) < 0.05
                            Layout.preferredHeight: 34; Layout.fillWidth: true

                            Rectangle {
                                radius: 6
                                color: modeItemMA.containsMouse ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.12) : "transparent"
                                border.color: modeItemMA.containsMouse ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.4) : "transparent"
                                border.width: 1
                                anchors { fill: parent; leftMargin: 4; rightMargin: 4; topMargin: 2; bottomMargin: 2 }
                                Behavior on color { enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive; ColorAnimation { duration: 80 } }
                                Behavior on border.color { enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive; ColorAnimation { duration: 80 } }
                            }

                            Text {
                                anchors.fill: parent; anchors.leftMargin: 16; verticalAlignment: Text.AlignVCenter
                                text: modelData.w + "×" + modelData.h + " @ " + modelData.r.toFixed(2) + " Hz"
                                color: modeItemMA.containsMouse ? Theme.accent : Theme.text; elide: Text.ElideRight
                                font { family: Theme.fontFamily; pixelSize: 13 }
                            }

                            Rectangle {
                                anchors.right: parent.right; anchors.rightMargin: 16; anchors.verticalCenter: parent.verticalCenter
                                width: 8; height: 8; radius: 4; color: Theme.accent; visible: active
                            }

                            MouseArea {
                                id: modeItemMA
                                anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    formRoot._set("width", modelData.w);
                                    formRoot._set("height", modelData.h);
                                    formRoot._set("refresh", modelData.r);
                                    modeSec.dropOpen = false;
                                }
                            }
                        }
                    }
                }
            }

            Behavior on Layout.preferredHeight { enabled: Theme.animationsEnabled; NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
        }
    }

    FormSliderBlock {
        visible: sel && !sel.disabled
        label: I18n.t("config.displays.scale", "Escala")
        valueText: sel ? sel.scale.toFixed(2) : ""
        minVal: 0.5; maxVal: 3
        val: sel ? sel.scale : 1
        topPad: 7; labelSpacing: 6
        onChangedVal: (raw) => formRoot._set("scale", Math.round(raw * 20) / 20)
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

                    Behavior on border.color { enabled: Theme.animationsEnabled; ColorAnimation { duration: 120 } }
                }
            }
        }
    }

    ColumnLayout {
        Layout.fillWidth: true; spacing: 4; visible: sel && !sel.disabled
        Text { text: I18n.t("config.displays.transform", "Transformación"); color: Theme.muted; font.pixelSize: 10; font.family: Theme.fontFamily }
        SegmentedBar {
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
            useMarquee: true
            springVal: 4.5; dampingVal: 0.35; massVal: 0.65; epsilonVal: 0.25
            onSelectedValue: (v) => formRoot._set("transform", v)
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
                Behavior on color { enabled: Theme.animationsEnabled; ColorAnimation { duration: 80 } }
                Behavior on scale { enabled: Theme.animationsEnabled; NumberAnimation { duration: 80; easing.type: Easing.OutCubic } }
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
                    Behavior on color { enabled: Theme.animationsEnabled; ColorAnimation { duration: 80 } }
                    Behavior on scale { enabled: Theme.animationsEnabled; NumberAnimation { duration: 80; easing.type: Easing.OutCubic } }
                }
            }
        }
    }

    ColumnLayout {
        Layout.fillWidth: true; spacing: 4; visible: sel && !sel.disabled
        Text { text: I18n.t("config.displays.vrr_title", "VRR (Adaptive Sync)"); color: Theme.muted; font.pixelSize: 10; font.family: Theme.fontFamily }
        SegmentedBar {
            values: [0, 1, 2, 3]
            labels: [
                I18n.t("config.displays.vrr_off", "Desactivado"),
                I18n.t("config.displays.vrr_on", "Activado"),
                I18n.t("config.displays.vrr_fullscreen", "Fullscreen"),
                I18n.t("config.displays.vrr_gaming", "Gaming")
            ]
            currentValue: !sel ? 0 : ((typeof sel.vrrMode === "number") ? sel.vrrMode : (sel.vrr ? 1 : 0))
            onSelectedValue: (v) => formRoot._set("vrrMode", v)
        }
    }

    RowLayout {
        Layout.fillWidth: true; spacing: 16; visible: sel && !sel.disabled

        ColumnLayout {
            Layout.fillWidth: true; spacing: 4
            Text { text: I18n.t("config.displays.bitdepth_title", "Profundidad de Color"); color: Theme.muted; font.pixelSize: 10; font.family: Theme.fontFamily }
            SegmentedBar {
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
                onSelectedValue: (v) => formRoot._set("bitdepth", v)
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
                    text: (sel && sel.colorManagement) ? String(sel.colorManagement).toUpperCase() : "AUTO"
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
                                { val: "", lbl: "Auto" },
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
                                Behavior on color { enabled: Theme.animationsEnabled; ColorAnimation { duration: 80 } }
                                Behavior on scale { enabled: Theme.animationsEnabled; NumberAnimation { duration: 80; easing.type: Easing.OutCubic } }
                            }
                        }
                    }
                }

                FormSliderBlock {
                    label: I18n.t("config.displays.sdr_brightness", "Brillo SDR en HDR")
                    valueText: sel ? (typeof sel.sdrBrightness === "number" ? sel.sdrBrightness.toFixed(2) : "1.00") : "1.00"
                    minVal: 0.0; maxVal: 2.0
                    val: sel ? (typeof sel.sdrBrightness === "number" ? sel.sdrBrightness : 1.0) : 1.0
                    onChangedVal: (raw) => formRoot._set("sdrBrightness", Math.round(raw * 20) / 20)
                }

                FormSliderBlock {
                    label: I18n.t("config.displays.sdr_saturation", "Saturación SDR en HDR")
                    valueText: sel ? (typeof sel.sdrSaturation === "number" ? sel.sdrSaturation.toFixed(2) : "1.00") : "1.00"
                    minVal: 0.0; maxVal: 2.0
                    val: sel ? (typeof sel.sdrSaturation === "number" ? sel.sdrSaturation : 1.0) : 1.0
                    onChangedVal: (raw) => formRoot._set("sdrSaturation", Math.round(raw * 20) / 20)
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
