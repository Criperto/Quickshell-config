import QtQuick
import QtQuick.Layouts
import CripertoShell 1.0

ColumnLayout {
    id: sl

    property string title: ""
    property string comment: ""
    property real value: 0
    property real minVal: 0
    property real maxVal: 100
    property real stepSize: 0
    property bool isInt: true
    property bool active: true
    property string suffix: ""
    property string customValueText: ""
    property string syncFrom: ""
    property int decimals: 2
    property var snapValues: []
    property int snapThreshold: 5
    property real defaultVal: -1
    property bool showDefaultTick: false

    signal moved(real newValue)
    signal committed(real newValue)

    width: parent ? parent.width : implicitWidth
    Layout.fillWidth: true
    spacing: 6
    opacity: active ? 1.0 : 0.45

    function _computeValue(frac) {
        if (!isFinite(frac)) return sl.value;
        var clampedFrac = Math.max(0, Math.min(1, frac));
        var rawVal = sl.minVal + clampedFrac * (sl.maxVal - sl.minVal);
        if (sl.snapValues && sl.snapValues.length > 0) {
            var rounded = Math.round(rawVal);
            for (var i = 0; i < sl.snapValues.length; i++) {
                var snap = sl.snapValues[i];
                if (snap >= sl.minVal && snap <= sl.maxVal && Math.abs(rounded - snap) <= sl.snapThreshold) {
                    return snap;
                }
            }
            return rounded;
        }
        if (sl.stepSize > 0) {
            var steps = Math.round((rawVal - sl.minVal) / sl.stepSize);
            var stepped = sl.minVal + steps * sl.stepSize;
            return Math.max(sl.minVal, Math.min(sl.maxVal, stepped));
        }
        return sl.isInt ? Math.round(rawVal) : rawVal;
    }

    RowLayout {
        Layout.fillWidth: true
        ColumnLayout {
            Layout.fillWidth: true
            spacing: 2
            Text {
                text: sl.title
                color: Theme.text
                font { pixelSize: Theme.fontSizeSubheading; family: Theme.fontFamily }
            }
            Text {
                visible: sl.comment !== "" && sl.snapValues.length === 0
                text: sl.comment
                color: Theme.muted
                elide: Text.ElideRight
                Layout.fillWidth: true
                font { pixelSize: Theme.fontSizeBodySecondary; family: Theme.fontFamily }
            }
        }
        Text {
            text: {
                if (sl.customValueText !== "") return sl.customValueText;
                var currentVal = sl.isInt ? Math.round(sl.value) : sl.value;
                if (currentVal === -1 && sl.syncFrom !== "") {
                    var resolvedVal = "";
                    if (sl.syncFrom === "MainPanel") {
                        var mainMargin = BarStyleConfig.barStyle === "floating" ? BarStyleConfig.effectiveFloatingMargin : 0;
                        resolvedVal = mainMargin + " px";
                    } else if (sl.syncFrom === "Hyprland") {
                        resolvedVal = HyprlandConfig.rounding + " px";
                    }
                    return I18n.t("config.schema.syncing_from", "sincronizando valor desde %1").replace("%1", sl.syncFrom) + (resolvedVal !== "" ? " (" + resolvedVal + ")" : "");
                }
                return (sl.isInt ? currentVal.toString() : sl.value.toFixed(sl.decimals)) + sl.suffix;
            }
            color: sl.active ? Theme.accent : Theme.muted
            font { pixelSize: Theme.fontSizeBody; bold: true; family: Theme.fontFamily }
        }
    }

    Item {
        id: track
        readonly property real frac: Math.max(0, Math.min(1, (sl.value - sl.minVal) / Math.max(0.0001, (sl.maxVal - sl.minVal))))
        readonly property real defFrac: Math.max(0, Math.min(1, (sl.defaultVal - sl.minVal) / Math.max(0.0001, (sl.maxVal - sl.minVal))))
        readonly property bool hasSnaps: sl.snapValues && sl.snapValues.length > 0

        Layout.fillWidth: true
        Layout.preferredHeight: hasSnaps ? 32 : 6
        Layout.topMargin: 4
        Layout.leftMargin: (hasSnaps || sl.showDefaultTick) ? 8 : 3
        Layout.rightMargin: (hasSnaps || sl.showDefaultTick) ? 8 : 3

        Rectangle {
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            height: 6
            radius: 3
            color: Theme.tint(Theme.muted, 0.16)
        }

        Rectangle {
            visible: sl.showDefaultTick
            z: 0
            width: 2
            height: 12
            radius: 1
            color: Theme.tint(Theme.text, 0.4)
            anchors.verticalCenter: parent.verticalCenter
            x: Math.round(track.defFrac * track.width - width / 2)
        }

        Rectangle {
            anchors.left: parent.left
            anchors.verticalCenter: parent.verticalCenter
            width: Math.max(6, track.frac * track.width)
            height: 6
            radius: 3
            color: sl.active ? Theme.accent : Theme.muted
        }

        Repeater {
            model: track.hasSnaps ? sl.snapValues.filter(v => v >= sl.minVal && v <= sl.maxVal) : []
            delegate: Item {
                required property var modelData
                readonly property real valFrac: (modelData - sl.minVal) / Math.max(1, (sl.maxVal - sl.minVal))
                x: valFrac * track.width - width / 2
                width: 24
                height: parent.height

                Rectangle {
                    anchors.centerIn: parent
                    width: 2
                    height: 14
                    radius: 1
                    color: sl.value === modelData
                        ? (sl.active ? Theme.accent : Theme.muted)
                        : Theme.tint(Theme.text, 0.15)
                }

                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    anchors.bottom: parent.bottom
                    anchors.bottomMargin: -2
                    text: modelData.toString()
                    color: sl.value === modelData
                        ? (sl.active ? Theme.accent : Theme.muted)
                        : Theme.tint(Theme.text, 0.35)
                    font { pixelSize: Theme.fontSizeCaption; family: Theme.fontFamily; bold: sl.value === modelData }
                }
            }
        }

        Rectangle {
            id: knob
            z: 2
            width: 8
            height: 18
            radius: 4
            anchors.verticalCenter: parent.verticalCenter
            x: track.frac * track.width - 4
            color: sl.active ? Theme.accent : Theme.muted
            scale: kDrag.active ? 1.3 : (hKnob.hovered ? 1.15 : 1.0)

            Behavior on scale {
                enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                NumberAnimation { duration: 120; easing.type: Easing.OutBack }
            }

            HoverHandler { id: hKnob }
            DragHandler {
                id: kDrag
                target: null
                xAxis.enabled: true
                yAxis.enabled: false
                enabled: sl.active
                onActiveChanged: {
                    if (!active && sl.active) {
                        sl.committed(sl.value);
                    }
                }
                onCentroidChanged: {
                    if (active && track.width > 0 && isFinite(centroid.position.x)) {
                        var nx = Math.max(0, Math.min(track.width, centroid.position.x + knob.x + 4));
                        sl.moved(sl._computeValue(nx / track.width));
                    }
                }
            }
            MouseArea {
                anchors.fill: parent
                acceptedButtons: Qt.NoButton
                cursorShape: sl.active ? Qt.SizeHorCursor : Qt.ArrowCursor
            }
        }

        MouseArea {
            anchors.fill: parent
            anchors.topMargin: -6
            anchors.bottomMargin: -6
            z: 1
            cursorShape: sl.active ? Qt.PointingHandCursor : Qt.ArrowCursor
            enabled: sl.active
            onClicked: mouse => {
                if (track.width > 0 && isFinite(mouse.x)) {
                    var val = sl._computeValue(mouse.x / track.width);
                    sl.moved(val);
                    sl.committed(val);
                }
            }
        }
    }

    Text {
        visible: sl.comment !== "" && track.hasSnaps
        text: sl.comment
        color: Theme.muted
        Layout.fillWidth: true
        wrapMode: Text.WordWrap
        font { pixelSize: Theme.fontSizeBodySecondary; family: Theme.fontFamily }
    }
}
