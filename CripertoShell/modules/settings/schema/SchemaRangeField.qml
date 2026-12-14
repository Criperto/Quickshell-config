import QtQuick
import QtQuick.Layouts
import CripertoShell 1.0

ColumnLayout {
    id: rf

    property var entry
    property string moduleId: ""
    property string labelText: ""

    readonly property var val: {
        if (!rf.entry) return [0, 100];
        var v = ConfigRegistry.getValue(rf.moduleId, rf.entry.key);
        if (v === undefined) return rf.entry.default ?? [20, 80];
        if (Array.isArray(v)) return v;
        if (typeof v === "string") {
            var parts = v.split(";");
            if (parts.length >= 2) return [parseFloat(parts[0]), parseFloat(parts[1])];
        }
        return rf.entry.default ?? [20, 80];
    }
    readonly property real minV: rf.entry && rf.entry.min !== undefined ? rf.entry.min : 0
    readonly property real maxV: rf.entry && rf.entry.max !== undefined ? rf.entry.max : 100
    readonly property bool isInt: !!(rf.entry && (rf.entry.integer === true || (rf.entry.step !== undefined && rf.entry.step >= 1 && Math.floor(rf.entry.step) === rf.entry.step)))
    readonly property real stepV: rf.entry && rf.entry.step !== undefined ? rf.entry.step : 1

    function snap(v) {
        if (rf.entry && rf.entry.step !== undefined)
            return Math.round(v / stepV) * stepV;
        return v;
    }

    width: parent ? parent.width : implicitWidth
    spacing: 6

    RowLayout {
        Layout.fillWidth: true
        Text { Layout.fillWidth: true; text: rf.labelText; color: Theme.text; font { pixelSize: Theme.fontSizeSubheading; family: Theme.fontFamily } }
        Text {
            text: {
                var minShow = rf.isInt ? Math.round(rf.val[0]) : rf.val[0].toFixed(2);
                var maxShow = rf.isInt ? Math.round(rf.val[1]) : rf.val[1].toFixed(2);
                return minShow + " - " + maxShow + (rf.entry ? (rf.entry.suffix || "") : "");
            }
            color: Theme.accent
            font { pixelSize: Theme.fontSizeBody; bold: true; family: Theme.fontFamily }
        }
    }

    Item {
        id: track
        readonly property real minFrac: (rf.val[0] - rf.minV) / Math.max(0.0001, (rf.maxV - rf.minV))
        readonly property real maxFrac: (rf.val[1] - rf.minV) / Math.max(0.0001, (rf.maxV - rf.minV))

        Layout.fillWidth: true; Layout.preferredHeight: 6; Layout.topMargin: 4; Layout.leftMargin: 3; Layout.rightMargin: 3

        Rectangle { anchors.fill: parent; radius: 3; color: Qt.hsva(Theme.muted.hsvHue, Theme.muted.hsvSaturation, Theme.muted.hsvValue, 0.16) }
        Rectangle { x: track.minFrac * track.width; width: Math.max(height, (track.maxFrac - track.minFrac) * track.width); height: parent.height; radius: 3; color: Theme.accent }

        Repeater {
            model: [
                { isMin: true },
                { isMin: false }
            ]
            delegate: Rectangle {
                required property var modelData
                readonly property bool isMin: modelData.isMin
                readonly property real fracVal: isMin ? track.minFrac : track.maxFrac
                readonly property real rawVal: isMin ? rf.val[0] : rf.val[1]

                z: 1; width: 8; height: 18; radius: 4
                anchors.verticalCenter: parent.verticalCenter
                x: fracVal * track.width - 4
                color: Theme.color2
                scale: knobMa.pressed ? 1.3 : (knobHov.hovered ? 1.15 : 1)

                HoverHandler { id: knobHov }
                MouseArea {
                    id: knobMa
                    anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.SizeHorCursor
                    onPositionChanged: (mouse) => {
                        if (!pressed || !rf.entry) return;
                        var mapPos = mapToItem(track, mouse.x, mouse.y);
                        var loFrac = isMin ? 0 : track.minFrac;
                        var hiFrac = isMin ? track.maxFrac : 1;
                        var frac = Math.max(loFrac, Math.min(hiFrac, mapPos.x / track.width));
                        var newVal = rf.snap(rf.minV + frac * (rf.maxV - rf.minV));
                        if (rf.isInt) newVal = Math.round(newVal);
                        ConfigRegistry.setValue(rf.moduleId, rf.entry.key, isMin ? [newVal, rf.val[1]] : [rf.val[0], newVal]);
                    }
                }

                Rectangle {
                    visible: knobMa.pressed
                    anchors.horizontalCenter: parent.horizontalCenter; y: -24
                    implicitWidth: tipTxt.implicitWidth + 10; implicitHeight: 18; radius: 4
                    color: Qt.hsva(Theme.surface.hsvHue, Theme.surface.hsvSaturation, Theme.surface.hsvValue + 0.1, 0.9)
                    border.color: Theme.accent; border.width: 1
                    Text {
                        id: tipTxt; anchors.centerIn: parent
                        text: rf.isInt ? Math.round(rawVal).toString() : rawVal.toFixed(1)
                        color: Theme.text
                        font { pixelSize: Theme.fontSizeCaption; bold: true; family: Theme.fontFamily }
                    }
                }

                Behavior on scale {
                    enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                    NumberAnimation { duration: 120; easing.type: Easing.OutBack }
                }
            }
        }
    }

    Text {
        visible: text !== ""
        text: rf.entry ? (rf.entry.help || "") : ""
        color: Theme.muted; Layout.fillWidth: true; wrapMode: Text.WordWrap
        font { pixelSize: Theme.fontSizeBodySecondary; family: Theme.fontFamily }
    }
}
