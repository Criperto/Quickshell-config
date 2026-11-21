import QtQuick
import QtQuick.Layouts
import CripertoShell 1.0

ColumnLayout {
    id: root

    property string title: ""
    property string comment: ""
    property var options: []
    property var values: []
    property var labels: []
    property string currentValue: ""
    property bool active: true
    property var supportedList: []
    property int labelPixelSize: 11
    property color unselectedColor: Theme.muted
    property color unselectedHoverColor: Theme.muted
    property color containerColor: Qt.hsva(Theme.surface.hsvHue, Theme.surface.hsvSaturation, Theme.surface.hsvValue + 0.04, 0.35)
    property color containerBorderColor: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.08)
    property color indicatorColor: active
        ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.14)
        : Qt.hsva(Theme.muted.hsvHue, Theme.muted.hsvSaturation, Theme.muted.hsvValue, 0.08)
    property color indicatorBorderColor: active
        ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.25)
        : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.10)

    signal selected(string value)

    Layout.fillWidth: true
    spacing: 6

    readonly property var resolvedOptions: {
        var base = [];
        if (options && options.length > 0) {
            base = options;
        } else if (values && values.length > 0) {
            for (var i = 0; i < values.length; i++) {
                base.push({
                    "value": String(values[i]),
                    "label": (labels && i < labels.length) ? String(labels[i]) : String(values[i])
                });
            }
        }
        if (!supportedList || supportedList.length === 0) return base;
        var filtered = [];
        for (var j = 0; j < base.length; j++) {
            if (supportedList.indexOf(base[j].value) !== -1) {
                filtered.push(base[j]);
            }
        }
        return filtered;
    }

    Text {
        visible: root.title !== ""
        text: root.title
        color: Theme.text
        font { pixelSize: Theme.fontSizeSubheading; family: Theme.fontFamily }
    }

    Rectangle {
        id: picker
        property var segmentRefs: []
        property bool isLoaded: false

        readonly property int activeIndex: {
            for (var i = 0; i < root.resolvedOptions.length; i++) {
                if (String(root.resolvedOptions[i].value) === String(root.currentValue)) return i;
            }
            return -1;
        }

        Layout.fillWidth: true
        implicitHeight: 32
        radius: 10
        color: root.containerColor
        border.color: root.containerBorderColor
        border.width: 1
        clip: true

        Component.onCompleted: {
            Qt.callLater(function() {
                picker.isLoaded = true;
            });
        }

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
            color: root.indicatorColor
            border.color: root.indicatorBorderColor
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
                model: root.resolvedOptions

                delegate: Rectangle {
                    id: segmentBtn
                    required property var modelData
                    required property int index
                    readonly property bool isSelected: String(modelData.value) === String(root.currentValue)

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
                    Component.onDestruction: {
                        var refs = picker.segmentRefs.slice();
                        if (refs[index] === segmentBtn) refs[index] = null;
                        picker.segmentRefs = refs;
                    }

                    MenuMarqueeText {
                        anchors {
                            left: parent.left
                            right: parent.right
                            verticalCenter: parent.verticalCenter
                            leftMargin: 6
                            rightMargin: 6
                        }
                        height: parent.height
                        text: modelData.label || ""
                        color: segmentBtn.isSelected
                            ? Theme.accent
                            : (segHov.hovered ? root.unselectedHoverColor : root.unselectedColor)
                        pixelSize: root.labelPixelSize
                        bold: segmentBtn.isSelected
                        gap: 24
                        active: root.visible
                        pauseDuration: 1500
                        msPerPx: 16
                        minDuration: 200
                        centerWhenFits: true
                        elideWhenInactive: false
                        animateColor: true
                        colorDuration: 120
                    }

                    MouseArea {
                        anchors.fill: parent
                        cursorShape: root.active ? Qt.PointingHandCursor : Qt.ArrowCursor
                        enabled: root.active
                        onClicked: root.selected(String(segmentBtn.modelData.value))
                    }
                }
            }
        }
    }

    Text {
        visible: root.comment !== ""
        text: root.comment
        color: Theme.muted
        Layout.fillWidth: true
        wrapMode: Text.WordWrap
        font { pixelSize: Theme.fontSizeBodySecondary; family: Theme.fontFamily }
    }
}
