import QtQuick
import QtQuick.Layouts
import CripertoShell 1.0

ColumnLayout {
    id: nf

    property var entry
    property string moduleId: ""
    property string labelText: ""

    readonly property real val: {
        if (!nf.entry) return 0;
        var v = ConfigRegistry.getValue(nf.moduleId, nf.entry.key);
        return v === undefined ? (nf.entry.default ?? 0) : v;
    }
    readonly property real minV: {
        if (!nf.entry) return 0;
        if (nf.entry.dynamicMinKey) {
            var dynVal = ConfigRegistry.getValue(nf.moduleId, nf.entry.dynamicMinKey);
            if (dynVal !== undefined) return dynVal;
        }
        return nf.entry.min !== undefined ? nf.entry.min : 0;
    }
    readonly property real maxV: nf.entry && nf.entry.max !== undefined ? nf.entry.max : 100
    readonly property bool isInt: !!(nf.entry && nf.entry.type === "int")

    width: parent ? parent.width : implicitWidth
    spacing: 6

    RowLayout {
        Layout.fillWidth: true

        Text {
            Layout.fillWidth: true
            text: nf.labelText
            color: Theme.text
            font { pixelSize: Theme.fontSizeSubheading; family: Theme.fontFamily }
        }

        Text {
            text: {
                if (!nf.entry) return "";
                var currentVal = nf.isInt ? Math.round(nf.val) : nf.val;
                if (currentVal === -1 && nf.entry.syncFrom) {
                    var sourceName = nf.entry.syncFrom;
                    var resolvedVal = "";
                    if (sourceName === "MainPanel") {
                        var mainMargin = BarStyleConfig.barStyle === "floating" ? BarStyleConfig.effectiveFloatingMargin : 0;
                        resolvedVal = mainMargin + " px";
                    } else if (sourceName === "Hyprland") {
                        var rawHyprVal = (nf.entry.key === "customMargin" || nf.entry.key === "edgeGap" || nf.entry.key === "osdEdgeGap" || nf.entry.key === "floatingMargin")
                            ? HyprlandConfig.gapsOut
                            : HyprlandConfig.rounding;
                        var clampedHyprVal = (nf.entry.max !== undefined)
                            ? Math.min(nf.entry.max, Math.max(0, rawHyprVal))
                            : Math.max(0, rawHyprVal);
                        resolvedVal = clampedHyprVal + " px";
                    }
                    return I18n.t("config.schema.syncing_from", "sincronizando valor desde %1").replace("%1", sourceName) + (resolvedVal !== "" ? " (" + resolvedVal + ")" : "");
                }
                var formatted = nf.isInt ? currentVal.toString() : nf.val.toFixed(2);
                return formatted + (nf.entry.suffix || "");
            }
            color: Theme.accent
            font { pixelSize: Theme.fontSizeBody; bold: true; family: Theme.fontFamily }
        }
    }

    Item {
        id: track
        readonly property real frac: (nf.val - nf.minV) / Math.max(0.0001, (nf.maxV - nf.minV))

        Layout.fillWidth: true
        Layout.preferredHeight: 6
        Layout.topMargin: 4
        Layout.leftMargin: 3
        Layout.rightMargin: 3

        Rectangle {
            anchors.fill: parent
            radius: 3
            color: Qt.hsva(Theme.muted.hsvHue, Theme.muted.hsvSaturation, Theme.muted.hsvValue, 0.16)
        }

        Rectangle {
            width: Math.max(height, track.frac * track.width)
            height: parent.height
            radius: 3
            color: Theme.accent
        }

        Rectangle {
            id: knob
            z: 1
            width: 8
            height: 18
            radius: 4
            anchors.verticalCenter: parent.verticalCenter
            x: track.frac * track.width - 4
            color: Theme.color2
            scale: kDrag.active ? 1.3 : (hKnob.hovered ? 1.15 : 1)

            HoverHandler { id: hKnob }

            DragHandler {
                id: kDrag
                target: null
                xAxis.enabled: true
                yAxis.enabled: false
                onCentroidChanged: {
                    if (active && nf.entry && track.width > 0) {
                        var localX = track.mapFromItem(null, centroid.scenePosition.x, centroid.scenePosition.y).x;
                        var frac = Math.max(0, Math.min(1, localX / track.width));
                        var newVal = nf.minV + frac * (nf.maxV - nf.minV);
                        if (nf.isInt) newVal = Math.round(newVal);
                        ConfigRegistry.setValue(nf.moduleId, nf.entry.key, newVal);
                    }
                }
            }

            MouseArea { anchors.fill: parent; acceptedButtons: Qt.NoButton; cursorShape: Qt.SizeHorCursor }

            Behavior on scale {
                enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                NumberAnimation { duration: 120; easing.type: Easing.OutBack }
            }
        }

        MouseArea {
            anchors.fill: parent
            cursorShape: Qt.PointingHandCursor
            onClicked: (mouse) => {
                if (!nf.entry) return;
                var frac = Math.max(0, Math.min(1, mouse.x / track.width));
                var newVal = nf.minV + frac * (nf.maxV - nf.minV);
                if (nf.isInt) newVal = Math.round(newVal);
                ConfigRegistry.setValue(nf.moduleId, nf.entry.key, newVal);
            }
        }
    }

    Text {
        visible: text !== ""
        text: nf.entry ? (nf.entry.help || "") : ""
        color: Theme.muted
        Layout.fillWidth: true
        wrapMode: Text.WordWrap
        font { pixelSize: Theme.fontSizeBodySecondary; family: Theme.fontFamily }
    }
}
