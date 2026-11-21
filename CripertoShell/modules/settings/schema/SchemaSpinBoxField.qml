import QtQuick
import QtQuick.Effects
import QtQuick.Layouts
import CripertoShell 1.0

ColumnLayout {
    id: nsf

    property var entry
    property string moduleId: ""
    property string labelText: ""
    property var contextMenu: null

    readonly property real val: {
        if (!nsf.entry) return 0;
        var v = ConfigRegistry.getValue(nsf.moduleId, nsf.entry.key);
        return v === undefined ? (nsf.entry.default ?? 0) : v;
    }
    readonly property real minV: nsf.entry && nsf.entry.min !== undefined ? nsf.entry.min : -Number.MAX_VALUE
    readonly property real maxV: nsf.entry && nsf.entry.max !== undefined ? nsf.entry.max : Number.MAX_VALUE
    readonly property bool isInt: !!(nsf.entry && nsf.entry.type === "int")
    readonly property real stepV: nsf.entry && nsf.entry.step !== undefined ? nsf.entry.step : 1
    readonly property int decimals: nsf.entry && nsf.entry.decimals !== undefined ? nsf.entry.decimals : (nsf.isInt ? 0 : 2)
    readonly property bool isDisabled: {
        if (!nsf.entry || !nsf.entry.disabledWhen) return false;
        var dw = nsf.entry.disabledWhen;
        return ConfigRegistry.getValue(nsf.moduleId, dw.key) === dw.equals;
    }

    function adjustValue(delta) {
        if (isDisabled || !nsf.entry) return;
        var currentVal = isInt ? Math.round(val) : val;
        var clamped = Math.max(nsf.minV, Math.min(nsf.maxV, currentVal + delta * stepV));
        if (nsf.isInt) clamped = Math.round(clamped);
        ConfigRegistry.setValue(nsf.moduleId, nsf.entry.key, clamped);
    }

    width: parent ? parent.width : implicitWidth
    spacing: 4
    onValChanged: {
        var t = val.toFixed(decimals);
        if (input.text !== t) input.text = t;
    }

    Timer { id: delayTimer; interval: 400; repeat: false; onTriggered: repeatTimer.start() }
    Timer {
        id: repeatTimer
        property bool isIncrement: true
        interval: 50; repeat: true
        onTriggered: nsf.adjustValue(isIncrement ? 1 : -1)
    }

    Text {
        text: nsf.labelText
        color: nsf.isDisabled ? Theme.muted : Theme.text
        opacity: nsf.isDisabled ? 0.5 : 1
        font { pixelSize: Theme.fontSizeBodySecondary; family: Theme.fontFamily; capitalization: Font.AllUppercase; letterSpacing: 0.8 }
    }

    RowLayout {
        width: parent ? parent.width : implicitWidth
        height: 38
        spacing: 6
        opacity: nsf.isDisabled ? 0.4 : 1

        Rectangle {
            Layout.fillWidth: true
            Layout.fillHeight: true
            radius: 10
            color: Qt.hsva(Theme.surface.hsvHue, Math.min(1, Theme.surface.hsvSaturation), Math.min(1, Theme.surface.hsvValue + 0.04), 0.35)
            border.color: input.activeFocus ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.65) : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.12)
            border.width: 1

            RowLayout {
                anchors.fill: parent; anchors.leftMargin: 10; anchors.rightMargin: 10; spacing: 6

                TextInput {
                    id: input
                    Layout.fillWidth: true; Layout.fillHeight: true
                    verticalAlignment: TextInput.AlignVCenter
                    color: nsf.isDisabled ? Theme.muted : Theme.text
                    text: nsf.val.toFixed(nsf.decimals)
                    inputMethodHints: nsf.isInt ? Qt.ImhDigitsOnly : Qt.ImhFormattedNumbersOnly
                    validator: nsf.isInt ? intVal : doubleVal
                    clip: true
                    readOnly: nsf.isDisabled
                    CustomTextCursor {}
                    onEditingFinished: {
                        if (!nsf.entry || nsf.isDisabled) return;
                        var cleanText = text.replace(",", ".");
                        var parsed = nsf.isInt ? parseInt(cleanText, 10) : parseFloat(cleanText);
                        if (isNaN(parsed)) {
                            text = nsf.val.toFixed(nsf.decimals);
                            return;
                        }
                        var clamped = Math.max(nsf.minV, Math.min(nsf.maxV, parsed));
                        ConfigRegistry.setValue(nsf.moduleId, nsf.entry.key, clamped);
                        text = clamped.toFixed(nsf.decimals);
                    }
                    font { pixelSize: Theme.fontSizeBody; family: Theme.fontFamilyMonospace }

                    MouseArea {
                        anchors.fill: parent
                        acceptedButtons: Qt.RightButton
                        onClicked: (mouse) => {
                            if (mouse.button === Qt.RightButton && nsf.contextMenu)
                                nsf.contextMenu.open(parent);
                        }
                    }

                    IntValidator { id: intVal; bottom: nsf.minV; top: nsf.maxV }
                    DoubleValidator { id: doubleVal; bottom: nsf.minV; top: nsf.maxV; decimals: nsf.decimals; locale: "C" }
                }

                Text {
                    visible: nsf.entry && nsf.entry.suffix !== undefined
                    text: nsf.entry ? (nsf.entry.suffix || "") : ""
                    color: Theme.muted
                    font { pixelSize: Theme.fontSizeBodySecondary; family: Theme.fontFamily }
                }
            }

            Behavior on border.color { enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive; ColorAnimation { duration: 150 } }
        }

        Repeater {
            model: [
                { inc: true, rot: 180 },
                { inc: false, rot: 0 }
            ]
            delegate: Rectangle {
                required property var modelData
                Layout.preferredWidth: 34; Layout.fillHeight: true; radius: 6
                color: nsf.isDisabled ? "transparent" : (stepMa.pressed ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.15) : Qt.hsva(Theme.surface.hsvHue, Math.min(1, Theme.surface.hsvSaturation), Math.min(1, Theme.surface.hsvValue + 0.06), 0.35))
                border.color: nsf.isDisabled ? "transparent" : (stepMa.containsMouse ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.35) : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.1))
                border.width: 1

                Image {
                    anchors.centerIn: parent
                    source: Theme.iconsPath + "chevron-down.svg"
                    sourceSize: Qt.size(16, 16)
                    rotation: parent.modelData.rot
                    layer.enabled: true
                    layer.effect: MultiEffect { colorization: 1; colorizationColor: nsf.isDisabled ? Theme.muted : Theme.text }
                }

                MouseArea {
                    id: stepMa
                    anchors.fill: parent
                    enabled: !nsf.isDisabled
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onPressed: {
                        repeatTimer.isIncrement = parent.modelData.inc;
                        nsf.adjustValue(parent.modelData.inc ? 1 : -1);
                        delayTimer.start();
                    }
                    onReleased: {
                        delayTimer.stop();
                        repeatTimer.stop();
                    }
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
        font { pixelSize: Theme.fontSizeBodySecondary; family: Theme.fontFamily }
    }
}
