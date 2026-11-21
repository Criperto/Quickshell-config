import CripertoShell 1.0
import QtQuick
import Quickshell

Item {
    id: labelRoot

    property string text: ""
    property color color: Theme.text
    property bool isHovered: false
    property bool active: isHovered
    property bool bold: false
    property int fontWeight: bold ? Font.Bold : Font.Normal
    property int pixelSize: 13
    property int pointSize: -1
    property string fontFamily: Theme.fontFamily
    property int textFormat: Text.PlainText
    property real textOpacity: 1.0
    property bool elideWhenInactive: true
    property bool centerWhenFits: false
    property bool animateColor: false
    property int colorDuration: 100
    property real gap: 32
    property int pauseDuration: 1200
    property real msPerPx: 14
    property int minDuration: 1200

    implicitWidth: mainText.implicitWidth
    implicitHeight: mainText.implicitHeight
    clip: true

    readonly property bool overflows: width > 0 && mainText.implicitWidth > width
    readonly property real stride: mainText.implicitWidth + gap
    property real offset: 0

    onActiveChanged: if (!active) offset = 0
    onTextChanged: offset = 0
    onWidthChanged: if (!overflows) offset = 0
    onOverflowsChanged: if (!overflows) offset = 0

    SequentialAnimation on offset {
        running: labelRoot.overflows && labelRoot.active && Theme.animationsEnabled && !GamemodeService.gamemodeActive
        loops: GamemodeService.gamemodeActive ? 0 : Animation.Infinite
        PauseAnimation { duration: labelRoot.pauseDuration }
        NumberAnimation {
            from: 0
            to: -labelRoot.stride
            duration: Math.max(labelRoot.minDuration, Math.round(labelRoot.stride * labelRoot.msPerPx))
            easing.type: Easing.Linear
        }
        onRunningChanged: {
            if (!running) labelRoot.offset = 0
        }
    }

    Text {
        id: mainText
        x: labelRoot.overflows
            ? (labelRoot.active ? labelRoot.offset : 0)
            : (labelRoot.centerWhenFits ? (labelRoot.width - implicitWidth) / 2 : 0)
        anchors.verticalCenter: parent.verticalCenter
        text: labelRoot.text
        textFormat: labelRoot.textFormat
        color: labelRoot.color
        opacity: labelRoot.textOpacity
        font {
            weight: labelRoot.fontWeight
            family: labelRoot.fontFamily
        }
        elide: (labelRoot.elideWhenInactive && labelRoot.overflows && !labelRoot.active)
            ? Text.ElideRight
            : Text.ElideNone
        width: (labelRoot.elideWhenInactive && labelRoot.overflows && !labelRoot.active)
            ? parent.width
            : undefined

        Binding {
            target: mainText
            property: "font.pixelSize"
            value: labelRoot.pixelSize
            when: labelRoot.pointSize <= 0
        }

        Binding {
            target: mainText
            property: "font.pointSize"
            value: labelRoot.pointSize
            when: labelRoot.pointSize > 0
        }

        Behavior on color {
            enabled: labelRoot.animateColor && Theme.animationsEnabled && !GamemodeService.gamemodeActive
            ColorAnimation { duration: labelRoot.colorDuration }
        }
    }

    Text {
        id: duplicateText
        x: labelRoot.offset + labelRoot.stride
        anchors.verticalCenter: parent.verticalCenter
        visible: labelRoot.overflows && labelRoot.active
        text: mainText.text
        textFormat: mainText.textFormat
        color: mainText.color
        opacity: mainText.opacity
        font: mainText.font
    }
}
