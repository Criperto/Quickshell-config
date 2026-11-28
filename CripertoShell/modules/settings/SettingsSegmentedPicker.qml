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
    property var disabledValues: []
    property var currentValue: ""
    property bool active: true
    property bool locked: false
    property var supportedList: []
    property int barHeight: 32
    property int barRadius: 10
    property int indicatorRadius: 8
    property real labelPixelSize: Theme.fontSizeBodySecondary
    property color unselectedColor: Theme.muted
    property color unselectedHoverColor: Theme.muted
    property color containerColor: Qt.hsva(Theme.surface.hsvHue, Theme.surface.hsvSaturation, Math.min(1, Theme.surface.hsvValue + 0.04), 0.35)
    property color containerBorderColor: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.08)
    property color indicatorColor: active
        ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.14)
        : Theme.tint(Theme.muted, 0.08)
    property color indicatorBorderColor: active
        ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.25)
        : Theme.tint(Theme.text, 0.10)

    signal selected(string value)
    signal selectedValue(var value)

    Layout.fillWidth: true
    spacing: 6

    readonly property var resolvedOptions: {
        var base = [];
        if (options && options.length > 0) {
            base = options;
        } else if (values && values.length > 0) {
            for (var i = 0; i < values.length; i++) {
                base.push({
                    "value": values[i],
                    "label": (labels && i < labels.length) ? String(labels[i]) : String(values[i])
                });
            }
        }
        if (!supportedList || supportedList.length === 0) return base;
        var filtered = [];
        for (var j = 0; j < base.length; j++) {
            if (supportedList.indexOf(base[j].value) !== -1 || supportedList.indexOf(String(base[j].value)) !== -1) {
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
        property int _refsRev: 0
        property bool isLoaded: false

        readonly property int activeIndex: {
            for (var i = 0; i < root.resolvedOptions.length; i++) {
                var optVal = root.resolvedOptions[i].value;
                if (optVal === root.currentValue || String(optVal) === String(root.currentValue)) return i;
            }
            return -1;
        }

        Layout.fillWidth: true
        implicitHeight: root.barHeight
        radius: root.barRadius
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

            readonly property var activeRef: {
                picker._refsRev;
                return (picker.activeIndex >= 0 && picker.activeIndex < segRepeater.count)
                    ? segRepeater.itemAt(picker.activeIndex)
                    : null;
            }
            property real idealX: activeRef ? activeRef.x + enumRow.x : 2
            property real idealWidth: activeRef ? activeRef.width : 0

            readonly property real leftBound: 2
            readonly property real rightBound: Math.max(leftBound, parent ? parent.width - 2 : 2)
            readonly property real visualLeft: Math.max(leftBound, idealX)
            readonly property real visualRight: Math.min(rightBound, idealX + idealWidth)

            z: 1
            height: parent.height - 4
            radius: root.indicatorRadius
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
                id: segRepeater
                model: root.resolvedOptions

                onItemAdded: picker._refsRev++
                onItemRemoved: picker._refsRev++

                delegate: Rectangle {
                    id: segmentBtn
                    required property var modelData
                    required property int index
                    readonly property bool isSelected: modelData.value === root.currentValue || String(modelData.value) === String(root.currentValue)
                    readonly property bool isDisabled: {
                        var dv = root.disabledValues || [];
                        return dv.indexOf(modelData.value) !== -1 || dv.indexOf(String(modelData.value)) !== -1;
                    }

                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    color: "transparent"

                    HoverHandler { id: segHov }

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
                            : (segmentBtn.isDisabled
                                ? Qt.hsva(Theme.muted.hsvHue, Theme.muted.hsvSaturation, Theme.muted.hsvValue, 0.45)
                                : (segHov.hovered ? root.unselectedHoverColor : root.unselectedColor))
                        pixelSize: root.labelPixelSize
                        bold: segmentBtn.isSelected
                        gap: 24
                        active: root.visible && (root.Window.window ? root.Window.window.visible : false)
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
                        cursorShape: root.locked || !root.active
                            ? Qt.ArrowCursor
                            : (segmentBtn.isDisabled ? Qt.ForbiddenCursor : Qt.PointingHandCursor)
                        enabled: root.active && !root.locked && !segmentBtn.isDisabled
                        onClicked: {
                            var raw = segmentBtn.modelData.value;
                            root.selected(String(raw));
                            root.selectedValue(raw);
                        }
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
