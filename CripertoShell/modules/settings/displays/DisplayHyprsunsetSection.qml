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

        SettingsSwitch {
            checked: DisplaysState.sunsetEnabled
            onToggled: DisplaysState.sunsetEnabled = !DisplaysState.sunsetEnabled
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

        SettingsSegmentedPicker {
            Layout.fillWidth: false
            Layout.preferredWidth: 240
            barHeight: 28
            barRadius: 8
            indicatorRadius: 6
            labelPixelSize: Theme.fontSizeSmall
            currentValue: DisplaysState.sunsetScheduled ? "scheduled" : "manual"
            options: [
                { value: "manual",    label: I18n.t("config.displays.sunset_mode_manual", "Siempre Activo") },
                { value: "scheduled", label: I18n.t("config.displays.sunset_mode_scheduled", "Programado") }
            ]
            onSelected: val => DisplaysState.sunsetScheduled = (val === "scheduled")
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

    SettingsSlider {
        visible: DisplaysState.sunsetEnabled && DisplaysState.sunsetScheduled
        title: I18n.t("config.displays.sunset_temp_night", "Temperatura de Color (Noche)")
        customValueText: DisplaysState.sunsetNightTemp + " K"
        minVal: 1000
        maxVal: 10000
        isInt: true
        value: DisplaysState.sunsetNightTemp
        defaultVal: 3500
        showDefaultTick: true
        onMoved: raw => DisplaysState.updateNightTempLive(raw)
        onCommitted: raw => DisplaysState.persistNightTemp(raw)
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

        SettingsSlider {
            title: I18n.t("config.displays.sunset_filter_temp", "Temperatura del Filtro Azul")
            customValueText: DisplaysState.sunsetFilterTemp + " K"
            minVal: 1000
            maxVal: DisplaysState.sunsetTemp
            isInt: true
            value: DisplaysState.sunsetFilterTemp
            onMoved: raw => DisplaysState.updateFilterTempLive(raw)
            onCommitted: raw => DisplaysState.persistFilterTemp(raw)
        }
    }
}
