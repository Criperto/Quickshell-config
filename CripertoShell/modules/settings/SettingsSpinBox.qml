import QtQuick
import QtQuick.Layouts
import QtQuick.Effects
import CripertoShell 1.0

ColumnLayout {
    id: sb

    property string title: ""
    property string comment: ""
    property int value: 0
    property int minVal: 0
    property int maxVal: 100
    property int stepVal: 1
    property bool active: true
    property string suffix: ""
    property string zeroText: ""
    property int repeatInterval: 40
    property var contextMenu: null

    signal valChanged(int newVal)

    width: parent ? parent.width : implicitWidth
    Layout.fillWidth: true
    spacing: 4
    opacity: active ? 1.0 : 0.45

    function _formattedText() {
        return (sb.zeroText !== "" && sb.value === 0) ? sb.zeroText : sb.value.toString();
    }

    onValueChanged: {
        var t = _formattedText();
        if (input.text !== t && !input.activeFocus) input.text = t;
    }

    function adjustValue(delta) {
        if (!active) return;
        var newVal = sb.value + delta * sb.stepVal;
        var clamped = Math.max(sb.minVal, Math.min(sb.maxVal, newVal));
        sb.valChanged(clamped);
    }

    Timer {
        id: delayTimer
        interval: 400
        repeat: false
        onTriggered: repeatTimer.start()
    }

    Timer {
        id: repeatTimer
        interval: sb.repeatInterval
        repeat: true
        property bool isIncrement: true
        onTriggered: sb.adjustValue(isIncrement ? 1 : -1)
    }

    Text {
        visible: sb.title !== ""
        text: sb.title
        color: Theme.text
        font { pixelSize: 11; family: Theme.fontFamily; capitalization: Font.AllUppercase; letterSpacing: 0.8 }
    }

    RowLayout {
        Layout.fillWidth: true
        height: 38
        spacing: 6

        Rectangle {
            Layout.fillWidth: true
            Layout.fillHeight: true
            radius: 10
            color: Qt.hsva(Theme.surface.hsvHue,
                           Math.min(1, Theme.surface.hsvSaturation),
                           Math.min(1, Theme.surface.hsvValue + 0.04), 0.35)
            border.color: input.activeFocus
                ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.65)
                : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.12)
            border.width: 1

            Behavior on border.color {
                enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                ColorAnimation { duration: 150 }
            }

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
                    color: Theme.text
                    text: (input.activeFocus && sb.zeroText !== "" && sb.value === 0) ? "" : sb._formattedText()
                    inputMethodHints: Qt.ImhDigitsOnly
                    font { pixelSize: 12; family: Theme.fontFamilyMonospace }
                    clip: true
                    readOnly: !sb.active
                    CustomTextCursor {}

                    MouseArea {
                        anchors.fill: parent
                        acceptedButtons: Qt.RightButton
                        onClicked: mouse => {
                            if (mouse.button === Qt.RightButton && sb.contextMenu) {
                                sb.contextMenu.open(input);
                            }
                        }
                    }

                    onEditingFinished: {
                        if (!sb.active) return;
                        var parsed = parseInt(text, 10);
                        if (isNaN(parsed) || text === "") {
                            if (sb.zeroText !== "") {
                                sb.valChanged(0);
                            }
                            text = sb._formattedText();
                            return;
                        }
                        var clamped = Math.max(sb.minVal, Math.min(sb.maxVal, parsed));
                        sb.valChanged(clamped);
                        text = clamped.toString();
                    }
                }

                Text {
                    visible: sb.suffix !== "" && !(sb.zeroText !== "" && sb.value === 0)
                    text: sb.suffix
                    color: Theme.muted
                    font { pixelSize: 11; family: Theme.fontFamily }
                }
            }
        }

        Repeater {
            model: [
                { isInc: true,  rot: 180 },
                { isInc: false, rot: 0 }
            ]
            delegate: Rectangle {
                required property var modelData
                Layout.preferredWidth: 34
                Layout.fillHeight: true
                radius: 6
                opacity: sb.active ? 1.0 : 0.45
                color: !sb.active
                    ? "transparent"
                    : (stepMa.pressed
                        ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.15)
                        : Qt.hsva(Theme.surface.hsvHue, Math.min(1, Theme.surface.hsvSaturation), Math.min(1, Theme.surface.hsvValue + 0.06), 0.35))
                border.color: !sb.active
                    ? "transparent"
                    : (stepMa.containsMouse
                        ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.35)
                        : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.10))
                border.width: 1

                Image {
                    anchors.centerIn: parent
                    source: Theme.iconsPath + "chevron-down.svg"
                    sourceSize: Qt.size(16, 16)
                    rotation: modelData.rot
                    layer.enabled: !GamemodeService.gamemodeActive
                    layer.effect: MultiEffect {
                        colorization: 1.0
                        colorizationColor: sb.active ? Theme.text : Theme.muted
                    }
                }

                MouseArea {
                    id: stepMa
                    anchors.fill: parent
                    enabled: sb.active
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onPressed: {
                        repeatTimer.isIncrement = modelData.isInc;
                        sb.adjustValue(modelData.isInc ? 1 : -1);
                        delayTimer.start();
                    }
                    onReleased: {
                        delayTimer.stop();
                        repeatTimer.stop();
                    }
                    onCanceled: {
                        delayTimer.stop();
                        repeatTimer.stop();
                    }
                }
            }
        }
    }

    Text {
        visible: sb.comment !== ""
        text: sb.comment
        color: Theme.muted
        Layout.fillWidth: true
        wrapMode: Text.WordWrap
        font { pixelSize: 11; family: Theme.fontFamily }
    }
}
