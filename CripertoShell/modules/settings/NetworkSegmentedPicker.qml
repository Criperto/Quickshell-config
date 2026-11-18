import QtQuick
import QtQuick.Layouts
import CripertoShell 1.0

Rectangle {
    id: picker

    property var options: []
    property string currentValue: ""
    property bool active: true
    property var segmentRefs: []
    property bool isLoaded: false

    readonly property int activeIndex: {
        for (var i = 0; i < options.length; i++) {
            if (options[i].value === currentValue) return i;
        }
        return -1;
    }

    readonly property real _h2: Theme.color2.hsvHue >= 0 ? Theme.color2.hsvHue : 0.0
    readonly property color unselectedColor: Qt.hsva(
        _h2,
        Math.min(1, Theme.color2.hsvSaturation * 0.70),
        Math.min(1, Math.max(0.78, Theme.color2.hsvValue + 0.12)),
        0.86
    )
    readonly property color unselectedHoverColor: Qt.hsva(
        _h2,
        Theme.color2.hsvSaturation,
        Math.min(1, Theme.color2.hsvValue + 0.15),
        1.0
    )

    signal selected(string value)

    Layout.fillWidth: true
    implicitHeight: 32
    radius: 10
    color: Qt.hsva(
        _h2,
        Math.min(1, Theme.color2.hsvSaturation * 0.55),
        Math.max(0.05, Theme.color2.hsvValue * 0.35),
        0.16
    )
    border.color: Qt.hsva(_h2, Math.min(1, Theme.color2.hsvSaturation * 0.70), Theme.color2.hsvValue, 0.24)
    border.width: 1
    clip: true

    Component.onCompleted: {
        Qt.callLater(function() {
            picker.isLoaded = true;
        });
    }

    // Cápsula activa flotante con SpringAnimation elástica y squash en bordes (patrón SchemaForm/WallpaperManager)
    Rectangle {
        id: activeIndicator

        readonly property var activeRef: picker.segmentRefs[picker.activeIndex] ?? null
        property real idealX: activeRef ? activeRef.x + enumRow.x : 2
        property real idealWidth: activeRef ? activeRef.width : 0

        readonly property real leftBound: 2
        readonly property real rightBound: Math.max(leftBound, parent ? parent.width - 2 : 2)
        readonly property real visualLeft: Math.max(leftBound, idealX)
        readonly property real visualRight: Math.min(rightBound, idealX + idealWidth)

        z: 1
        height: parent.height - 4
        radius: 8
        anchors.verticalCenter: parent.verticalCenter
        color: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.22)
        border.color: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.42)
        border.width: 1
        x: visualLeft
        width: Math.max(0, visualRight - visualLeft)

        Behavior on idealX {
            enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive && picker.isLoaded
            SpringAnimation {
                spring: 4.5
                damping: 0.35
                mass: 0.65
                epsilon: 0.25
            }
        }
        Behavior on idealWidth {
            enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive && picker.isLoaded
            SpringAnimation {
                spring: 4.5
                damping: 0.35
                mass: 0.65
                epsilon: 0.25
            }
        }
    }

    RowLayout {
        id: enumRow
        anchors.fill: parent
        anchors.margins: 2
        spacing: 4

        Repeater {
            model: picker.options

            delegate: Rectangle {
                id: segmentBtn
                required property var modelData
                required property int index
                readonly property bool isSelected: modelData.value === picker.currentValue

                Layout.fillWidth: true
                Layout.fillHeight: true
                color: "transparent"
                z: 2

                HoverHandler { id: segHov }

                Component.onCompleted: {
                    var refs = picker.segmentRefs.slice();
                    refs[index] = segmentBtn;
                    picker.segmentRefs = refs;
                }

                Item {
                    id: segmentTextClip
                    anchors {
                        left: parent.left
                        right: parent.right
                        verticalCenter: parent.verticalCenter
                        leftMargin: 6
                        rightMargin: 6
                    }
                    height: parent.height
                    clip: true

                    readonly property bool overflows: segmentLbl.implicitWidth > width
                    readonly property real gap: 24
                    readonly property real stride: segmentLbl.implicitWidth + gap
                    property real offset: 0

                    SequentialAnimation on offset {
                        running: segmentTextClip.overflows && Theme.animationsEnabled && !GamemodeService.gamemodeActive
                        loops: GamemodeService.gamemodeActive ? 0 : Animation.Infinite
                        PauseAnimation { duration: 1500 }
                        NumberAnimation {
                            from: 0
                            to: -segmentTextClip.stride
                            duration: Math.max(200, segmentTextClip.stride * 16)
                            easing.type: Easing.Linear
                        }
                    }

                    Text {
                        id: segmentLbl
                        x: segmentTextClip.overflows ? segmentTextClip.offset : (parent.width - implicitWidth) / 2
                        anchors.verticalCenter: parent.verticalCenter
                        text: modelData.label
                        color: segmentBtn.isSelected
                            ? Theme.accent
                            : (segHov.hovered ? picker.unselectedHoverColor : picker.unselectedColor)
                        font {
                            pixelSize: Theme.fontSizeBodySecondary
                            bold: segmentBtn.isSelected
                            family: Theme.fontFamily
                        }
                        Behavior on color {
                            enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                            ColorAnimation { duration: 120 }
                        }
                        onTextChanged: segmentTextClip.offset = 0
                    }

                    Text {
                        x: segmentTextClip.offset + segmentTextClip.stride
                        anchors.verticalCenter: parent.verticalCenter
                        visible: segmentTextClip.overflows
                        text: segmentLbl.text
                        color: segmentLbl.color
                        font: segmentLbl.font
                    }
                }

                MouseArea {
                    anchors.fill: parent
                    cursorShape: picker.active ? Qt.PointingHandCursor : Qt.ArrowCursor
                    enabled: picker.active
                    onClicked: picker.selected(segmentBtn.modelData.value)
                }
            }
        }
    }
}
