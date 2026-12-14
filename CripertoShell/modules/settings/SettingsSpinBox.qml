import QtQuick
import QtQuick.Layouts
import QtQuick.Effects
import CripertoShell 1.0

ColumnLayout {
    id: sb

    property string title: ""
    property string comment: ""
    property real value: 0
    property real minVal: 0
    property real maxVal: 100
    property real stepVal: 1
    property bool isInt: true
    property int decimals: isInt ? 0 : 2
    property bool active: true
    property string suffix: ""
    property string zeroText: ""
    property int repeatInterval: 40
    property var contextMenu: null

    signal valChanged(real newVal)

    width: parent ? parent.width : implicitWidth
    Layout.fillWidth: true
    spacing: 4
    opacity: active ? 1.0 : 0.45

    function _formattedText() {
        if (sb.zeroText !== "" && sb.value === 0) return sb.zeroText;
        return sb.isInt ? Math.round(sb.value).toString() : sb.value.toFixed(sb.decimals);
    }

    onValueChanged: {
        var t = _formattedText();
        if (input.text !== t && !input.activeFocus) input.text = t;
    }

    function adjustValue(delta) {
        if (!active) return;
        var currentVal = sb.isInt ? Math.round(sb.value) : sb.value;
        var clamped = Math.max(sb.minVal, Math.min(sb.maxVal, currentVal + delta * sb.stepVal));
        if (sb.isInt) clamped = Math.round(clamped);
        else clamped = parseFloat(clamped.toFixed(sb.decimals));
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
        color: sb.active ? Theme.text : Theme.muted
        font { pixelSize: Theme.fontSizeBodySecondary; family: Theme.fontFamily; capitalization: Font.AllUppercase; letterSpacing: 0.8 }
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
                    color: sb.active ? Theme.text : Theme.muted
                    text: (input.activeFocus && sb.zeroText !== "" && sb.value === 0) ? "" : sb._formattedText()
                    inputMethodHints: sb.isInt ? Qt.ImhDigitsOnly : Qt.ImhFormattedNumbersOnly
                    validator: sb.isInt ? intVal : doubleVal
                    font { pixelSize: Theme.fontSizeBody; family: Theme.fontFamilyMonospace }
                    clip: true
                    readOnly: !sb.active
                    CustomTextCursor {}

                    IntValidator {
                        id: intVal
                        bottom: Math.max(-2147483647, Math.round(sb.minVal))
                        top: Math.min(2147483647, Math.round(sb.maxVal))
                    }
                    DoubleValidator { id: doubleVal; bottom: sb.minVal; top: sb.maxVal; decimals: sb.decimals; locale: "C" }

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
                        var cleanText = text.replace(",", ".");
                        var parsed = sb.isInt ? parseInt(cleanText, 10) : parseFloat(cleanText);
                        if (isNaN(parsed) || cleanText === "") {
                            if (sb.zeroText !== "") {
                                sb.valChanged(0);
                            }
                            text = sb._formattedText();
                            return;
                        }
                        var clamped = Math.max(sb.minVal, Math.min(sb.maxVal, parsed));
                        if (sb.isInt) clamped = Math.round(clamped);
                        else clamped = parseFloat(clamped.toFixed(sb.decimals));
                        sb.valChanged(clamped);
                        text = sb.isInt ? clamped.toString() : clamped.toFixed(sb.decimals);
                    }
                }

                Text {
                    visible: sb.suffix !== "" && !(sb.zeroText !== "" && sb.value === 0)
                    text: sb.suffix
                    color: Theme.muted
                    font { pixelSize: Theme.fontSizeBodySecondary; family: Theme.fontFamily }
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
                    layer.enabled: true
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
        font { pixelSize: Theme.fontSizeBodySecondary; family: Theme.fontFamily }
    }

    Component.onDestruction: {
        delayTimer.stop();
        repeatTimer.stop();
    }
}
