import CripertoShell 1.0
import QtQuick
import Quickshell

Item {
    id: labelRoot
    property string text: ""
    property color color: Theme.text
    property bool isHovered: false
    property bool bold: false
    property int pixelSize: 13

    anchors.fill: parent
    anchors.leftMargin: 12
    anchors.rightMargin: 10
    clip: true

    readonly property bool overflows: mainText.implicitWidth > width
    readonly property real gap: 32
    readonly property real stride: mainText.implicitWidth + gap
    property real offset: 0

    onIsHoveredChanged: {
        if (!isHovered) offset = 0
    }
    onTextChanged: offset = 0
    onWidthChanged: if (!overflows) offset = 0

    SequentialAnimation on offset {
        running: labelRoot.overflows && labelRoot.isHovered && Theme.animationsEnabled && !GamemodeService.gamemodeActive
        loops: Animation.Infinite
        PauseAnimation { duration: 1200 }
        NumberAnimation {
            from: 0; to: -labelRoot.stride
            duration: Math.max(1200, labelRoot.stride * 14)
            easing.type: Easing.Linear
        }
    }

    Text {
        id: mainText
        x: (labelRoot.overflows && labelRoot.isHovered) ? labelRoot.offset : 0
        anchors.verticalCenter: parent.verticalCenter
        text: labelRoot.text
        color: labelRoot.color
        font {
            pixelSize: labelRoot.pixelSize
            bold: labelRoot.bold
            family: Theme.fontFamily
        }
        elide: (labelRoot.overflows && labelRoot.isHovered) ? Text.ElideNone : Text.ElideRight
        width: (labelRoot.overflows && labelRoot.isHovered) ? undefined : parent.width
    }

    Text {
        id: duplicateText
        x: labelRoot.offset + labelRoot.stride
        anchors.verticalCenter: parent.verticalCenter
        visible: labelRoot.overflows && labelRoot.isHovered
        text: mainText.text
        color: mainText.color
        font: mainText.font
    }
}
