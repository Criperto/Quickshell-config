import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import CripertoShell 1.0

ColumnLayout {
    id: sunsetRoot

    property var contextMenu: null

    Layout.fillWidth: true
    spacing: 8

    component TimeUnitBox: Rectangle {
        id: box
        property string valueText: "0"
        property int maxVal: 23
        signal edited(int parsedVal)

        function syncText(txt) {
            if (tf.text !== txt) tf.text = txt
        }

        implicitWidth: 50
        implicitHeight: 30
        radius: 8
        color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.06)
        border.color: tf.activeFocus ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.55) : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.1)
        border.width: 1

        TextField {
            id: tf
            anchors.fill: parent
            anchors.margins: 2
            horizontalAlignment: TextInput.AlignHCenter
            verticalAlignment: TextInput.AlignVCenter
            color: Theme.text
            font.pixelSize: 12
            font.family: Theme.fontFamily
            text: box.valueText
            onEditingFinished: box.edited(parseInt(text, 10) || 0)
            selectByMouse: true
            CustomTextCursor {}
            background: Item {}
            validator: IntValidator { bottom: 0; top: box.maxVal }

            MouseArea {
                anchors.fill: parent
                acceptedButtons: Qt.RightButton
                onClicked: (mouse) => {
                    if (mouse.button === Qt.RightButton && sunsetRoot.contextMenu)
                        sunsetRoot.contextMenu.open(parent);
                }
            }
        }
    }

    component TempSliderBlock: ColumnLayout {
        id: tsb
        property string label: ""
        property string valueText: ""
        property real minVal: 1000
        property real maxVal: 10000
        property real val: 3500
        property real defaultVal: 3500
        property bool showDefaultTick: false
        signal dragged(real raw)
        signal committed(real raw)

        Layout.fillWidth: true
        spacing: 6

        RowLayout {
            Layout.fillWidth: true
            Text {
                text: tsb.label
                color: Theme.muted
                font.pixelSize: 10
                font.family: Theme.fontFamily
                Layout.fillWidth: true
            }
            Text {
                text: tsb.valueText
                color: Theme.accent
                font.pixelSize: 11
                font.bold: true
                font.family: Theme.fontFamily
            }
        }

        Item {
            id: track
            readonly property real clampedVal: Math.min(tsb.val, tsb.maxVal)
            readonly property real norm: (clampedVal - tsb.minVal) / Math.max(1, tsb.maxVal - tsb.minVal)
            readonly property real defNorm: (tsb.defaultVal - tsb.minVal) / Math.max(1, tsb.maxVal - tsb.minVal)

            Layout.fillWidth: true
            Layout.preferredHeight: 6
            Layout.topMargin: 7
            Layout.bottomMargin: 7
            Layout.leftMargin: 8
            Layout.rightMargin: 8

            Rectangle {
                anchors.fill: parent
                radius: 3
                color: Qt.hsva(Theme.muted.hsvHue, Theme.muted.hsvSaturation, Theme.muted.hsvValue, 0.16)
            }

            Rectangle {
                visible: tsb.showDefaultTick
                z: 0
                width: 2
                height: 12
                radius: 1
                color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.4)
                anchors.verticalCenter: parent.verticalCenter
                x: Math.round(track.defNorm * track.width - width / 2)
            }

            Rectangle {
                width: Math.max(height, track.norm * track.width)
                height: parent.height
                radius: 3
                color: Theme.accent
            }

            Rectangle {
                id: thumb
                z: 1
                width: 8
                height: 18
                radius: 4
                anchors.verticalCenter: parent.verticalCenter
                x: track.norm * track.width - 4
                color: Theme.color2
                scale: drag.active ? 1.3 : (hov.hovered ? 1.15 : 1)

                HoverHandler { id: hov }

                DragHandler {
                    id: drag
                    target: null
                    xAxis.enabled: true
                    yAxis.enabled: false
                    onCentroidChanged: {
                        if (!active) return;
                        var nx = Math.max(0, Math.min(track.width, centroid.position.x + thumb.x + 4));
                        tsb.dragged(tsb.minVal + (nx / track.width) * (tsb.maxVal - tsb.minVal));
                    }
                    onActiveChanged: {
                        if (!active) {
                            var nx = Math.max(0, Math.min(track.width, centroid.position.x + thumb.x + 4));
                            tsb.committed(tsb.minVal + (nx / track.width) * (tsb.maxVal - tsb.minVal));
                        }
                    }
                }

                MouseArea {
                    anchors.fill: parent
                    acceptedButtons: Qt.NoButton
                    cursorShape: Qt.SizeHorCursor
                }

                Behavior on scale {
                    enabled: Theme.animationsEnabled
                    NumberAnimation { duration: 120; easing.type: Easing.OutBack }
                }
            }

            MouseArea {
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                onClicked: (mouse) => {
                    tsb.committed(tsb.minVal + (mouse.x / track.width) * (tsb.maxVal - tsb.minVal));
                }
            }
        }
    }

    RowLayout {
        Layout.fillWidth: true
        spacing: 10

        Text {
            text: I18n.t("config.displays.sunset_enable", "Filtro de Luz Azul activo")
            color: Theme.text
            font.pixelSize: 13
            font.family: Theme.fontFamily
            Layout.fillWidth: true
        }

        Rectangle {
            width: 38; height: 20; radius: 10
            color: DisplaysState.sunsetEnabled
                ? Qt.hsva(Theme.success.hsvHue, Theme.success.hsvSaturation, Theme.success.hsvValue, 0.75)
                : Qt.hsva(Theme.muted.hsvHue, Theme.muted.hsvSaturation, Theme.muted.hsvValue, 0.4)

            Rectangle {
                width: 14; height: 14; radius: 7
                color: Theme.text
                anchors.verticalCenter: parent.verticalCenter
                x: DisplaysState.sunsetEnabled ? parent.width - width - 3 : 3
                Behavior on x {
                    enabled: Theme.animationsEnabled
                    NumberAnimation { duration: 200; easing.type: Easing.OutCubic }
                }
            }

            MouseArea {
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                onClicked: DisplaysState.sunsetEnabled = !DisplaysState.sunsetEnabled
            }

            Behavior on color {
                enabled: Theme.animationsEnabled
                ColorAnimation { duration: 200 }
            }
        }
    }

    RowLayout {
        Layout.fillWidth: true
        visible: DisplaysState.sunsetEnabled
        spacing: 8

        Text {
            text: I18n.t("config.displays.sunset_mode", "Modo de funcionamiento")
            color: Theme.muted
            font.pixelSize: 10
            font.family: Theme.fontFamily
            Layout.fillWidth: true
        }

        Rectangle {
            id: modeSegmentContainer
            property var segmentRefs: []
            readonly property int activeIndex: DisplaysState.sunsetScheduled ? 1 : 0
            property bool isLoaded: false

            implicitWidth: 240
            implicitHeight: 28
            radius: 8
            color: Qt.hsva(Theme.surface.hsvHue, Theme.surface.hsvSaturation, Theme.surface.hsvValue + 0.04, 0.35)
            border.color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.08)
            border.width: 1
            clip: true

            Component.onCompleted: Qt.callLater(function() { modeSegmentContainer.isLoaded = true; })

            Rectangle {
                readonly property var activeRef: modeSegmentContainer.segmentRefs[modeSegmentContainer.activeIndex] ?? null
                property real idealX: activeRef ? activeRef.x + modeEnumRow.x : 2
                property real idealWidth: activeRef ? activeRef.width : 0
                readonly property real leftBound: 2
                readonly property real rightBound: Math.max(leftBound, parent ? parent.width - 2 : 2)
                readonly property real visualLeft: Math.max(leftBound, idealX)
                readonly property real visualRight: Math.min(rightBound, idealX + idealWidth)

                height: parent.height - 4
                radius: 6
                anchors.verticalCenter: parent.verticalCenter
                color: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.14)
                border.color: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.25)
                border.width: 1
                x: visualLeft
                width: Math.max(0, visualRight - visualLeft)

                Behavior on idealX {
                    enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive && modeSegmentContainer.isLoaded
                    SpringAnimation { spring: 4.5; damping: 0.35; mass: 0.65; epsilon: 0.25 }
                }
                Behavior on idealWidth {
                    enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive && modeSegmentContainer.isLoaded
                    SpringAnimation { spring: 4.5; damping: 0.35; mass: 0.65; epsilon: 0.25 }
                }
            }

            RowLayout {
                id: modeEnumRow
                z: 1
                anchors.fill: parent
                anchors.margins: 2
                spacing: 0

                Repeater {
                    model: [
                        { scheduled: false, lbl: I18n.t("config.displays.sunset_mode_manual", "Siempre Activo") },
                        { scheduled: true,  lbl: I18n.t("config.displays.sunset_mode_scheduled", "Programado") }
                    ]
                    delegate: Rectangle {
                        id: segBtn
                        required property var modelData
                        required property int index
                        readonly property bool selected: DisplaysState.sunsetScheduled === modelData.scheduled

                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        color: "transparent"
                        Component.onCompleted: {
                            var refs = modeSegmentContainer.segmentRefs.slice();
                            refs[index] = segBtn;
                            modeSegmentContainer.segmentRefs = refs;
                        }

                        Text {
                            anchors.centerIn: parent
                            text: segBtn.modelData.lbl
                            color: segBtn.selected ? Theme.accent : Theme.muted
                            font { pixelSize: 11; bold: segBtn.selected; family: Theme.fontFamily }
                        }

                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: DisplaysState.sunsetScheduled = segBtn.modelData.scheduled
                        }
                    }
                }
            }
        }
    }

    ColumnLayout {
        Layout.fillWidth: true
        spacing: 8
        visible: DisplaysState.sunsetEnabled && DisplaysState.sunsetScheduled

        Connections {
            target: DisplaysState
            function onSunsetStartHourChanged() { startHrInput.syncText(String(DisplaysState.sunsetStartHour)); }
            function onSunsetStartMinChanged() {
                var s = String(DisplaysState.sunsetStartMin);
                startMinInput.syncText(s.length < 2 ? "0" + s : s);
            }
            function onSunsetEndHourChanged() { endHrInput.syncText(String(DisplaysState.sunsetEndHour)); }
            function onSunsetEndMinChanged() {
                var s = String(DisplaysState.sunsetEndMin);
                endMinInput.syncText(s.length < 2 ? "0" + s : s);
            }
        }

        RowLayout {
            Layout.fillWidth: true
            spacing: 12

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 4
                Text {
                    text: I18n.t("config.displays.sunset_start", "Hora de Inicio (Noche)")
                    color: Theme.muted; font.pixelSize: 10; font.family: Theme.fontFamily
                }
                RowLayout {
                    spacing: 4
                    TimeUnitBox {
                        id: startHrInput
                        valueText: String(DisplaysState.sunsetStartHour)
                        maxVal: 23
                        onEdited: (v) => DisplaysState.sunsetStartHour = v
                    }
                    Text { font.family: Theme.fontFamily; text: ":"; color: Theme.muted; font.bold: true }
                    TimeUnitBox {
                        id: startMinInput
                        valueText: String(DisplaysState.sunsetStartMin).length < 2 ? "0" + String(DisplaysState.sunsetStartMin) : String(DisplaysState.sunsetStartMin)
                        maxVal: 59
                        onEdited: (v) => DisplaysState.sunsetStartMin = v
                    }
                }
            }

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 4
                Text {
                    text: I18n.t("config.displays.sunset_end", "Hora de Fin (Día)")
                    color: Theme.muted; font.pixelSize: 10; font.family: Theme.fontFamily
                }
                RowLayout {
                    spacing: 4
                    TimeUnitBox {
                        id: endHrInput
                        valueText: String(DisplaysState.sunsetEndHour)
                        maxVal: 23
                        onEdited: (v) => DisplaysState.sunsetEndHour = v
                    }
                    Text { font.family: Theme.fontFamily; text: ":"; color: Theme.muted; font.bold: true }
                    TimeUnitBox {
                        id: endMinInput
                        valueText: String(DisplaysState.sunsetEndMin).length < 2 ? "0" + String(DisplaysState.sunsetEndMin) : String(DisplaysState.sunsetEndMin)
                        maxVal: 59
                        onEdited: (v) => DisplaysState.sunsetEndMin = v
                    }
                }
            }
        }
    }

    TempSliderBlock {
        visible: DisplaysState.sunsetEnabled && DisplaysState.sunsetScheduled
        label: I18n.t("config.displays.sunset_temp_night", "Temperatura de Color (Noche)")
        valueText: DisplaysState.sunsetNightTemp + " K"
        minVal: 1000
        maxVal: 10000
        val: DisplaysState.sunsetNightTemp
        defaultVal: 3500
        showDefaultTick: true
        onDragged: (raw) => DisplaysState.updateNightTempLive(raw)
        onCommitted: (raw) => DisplaysState.persistNightTemp(raw)
    }

    ColumnLayout {
        Layout.fillWidth: true
        spacing: 6
        visible: DisplaysState.sunsetEnabled && !DisplaysState.sunsetScheduled

        Rectangle {
            Layout.fillWidth: true
            Layout.topMargin: 2
            Layout.bottomMargin: 2
            height: 1
            color: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.15)
        }

        Connections {
            target: DisplaysState
            function onSunsetTempChanged() {
                if (DisplaysState.sunsetFilterTemp > DisplaysState.sunsetTemp)
                    DisplaysState.persistFilterTemp(DisplaysState.sunsetTemp);
            }
        }

        TempSliderBlock {
            label: I18n.t("config.displays.sunset_filter_temp", "Temperatura del Filtro Azul")
            valueText: DisplaysState.sunsetFilterTemp + " K"
            minVal: 1000
            maxVal: DisplaysState.sunsetTemp
            val: DisplaysState.sunsetFilterTemp
            onDragged: (raw) => DisplaysState.updateFilterTempLive(raw)
            onCommitted: (raw) => DisplaysState.persistFilterTemp(raw)
        }
    }
}
