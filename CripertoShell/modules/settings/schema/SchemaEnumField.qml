import QtQuick
import QtQuick.Layouts
import CripertoShell 1.0

ColumnLayout {
    id: ef

    property var entry
    property string moduleId: ""
    property string labelText: ""

    readonly property bool isAutoLocked: ef.moduleId === "wallpaper" && ef.entry && ef.entry.key === "direction" && WallpaperConfig.autoVertical
    readonly property var val: {
        if (!ef.entry) return "";
        if (isAutoLocked) return WallpaperConfig.effectiveAxis;
        var v = ConfigRegistry.getValue(ef.moduleId, ef.entry.key);
        return v === undefined ? (ef.entry.default ?? "") : v;
    }

    width: parent ? parent.width : implicitWidth
    spacing: 6

    Text {
        text: ef.isAutoLocked ? I18n.t("config.wallpaper.direction_auto", "Dirección automática") : ef.labelText
        color: Theme.text
        font { pixelSize: Theme.fontSizeSubheading; family: Theme.fontFamily }
    }

    Rectangle {
        id: enumContainer
        property var segmentRefs: []
        readonly property int activeIndex: {
            var vals = ef.entry ? (ef.entry.values || []) : [];
            for (var i = 0; i < vals.length; i++) {
                if (vals[i] === ef.val || String(vals[i]) === String(ef.val)) return i;
            }
            return -1;
        }
        property bool isLoaded: false

        Layout.fillWidth: true
        implicitHeight: 32
        radius: 10
        color: Qt.hsva(Theme.surface.hsvHue, Theme.surface.hsvSaturation, Theme.surface.hsvValue + 0.04, 0.35)
        border.color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.08)
        border.width: 1
        clip: true
        Component.onCompleted: Qt.callLater(function() { enumContainer.isLoaded = true; })

        Rectangle {
            readonly property var activeRef: enumContainer.segmentRefs[enumContainer.activeIndex] ?? null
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
            color: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.14)
            border.color: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.25)
            border.width: 1
            x: visualLeft
            width: Math.max(0, visualRight - visualLeft)

            Behavior on idealX {
                enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive && enumContainer.isLoaded
                SpringAnimation { spring: 4.5; damping: 0.35; mass: 0.65; epsilon: 0.25 }
            }
            Behavior on idealWidth {
                enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive && enumContainer.isLoaded
                SpringAnimation { spring: 4.5; damping: 0.35; mass: 0.65; epsilon: 0.25 }
            }
        }

        RowLayout {
            id: enumRow
            anchors.fill: parent
            anchors.margins: 2
            spacing: 4

            Repeater {
                model: ef.entry ? (ef.entry.values || []) : []
                delegate: Rectangle {
                    id: segmentBtn
                    required property var modelData
                    required property int index
                    readonly property bool selected: modelData === ef.val || String(modelData) === String(ef.val)
                    readonly property bool disabled: (ef.entry ? (ef.entry.disabledValues || []) : []).indexOf(modelData) !== -1

                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    color: "transparent"
                    Component.onCompleted: {
                        var refs = enumContainer.segmentRefs.slice();
                        refs[index] = segmentBtn;
                        enumContainer.segmentRefs = refs;
                    }

                    Item {
                        id: segmentTextClip
                        readonly property bool overflows: segmentLbl.implicitWidth > width
                        readonly property real gap: 24
                        readonly property real stride: segmentLbl.implicitWidth + gap
                        property real offset: 0

                        height: parent.height
                        clip: true
                        anchors { left: parent.left; right: parent.right; verticalCenter: parent.verticalCenter; leftMargin: 6; rightMargin: 6 }

                        Text {
                            id: segmentLbl
                            x: segmentTextClip.overflows ? segmentTextClip.offset : (parent.width - implicitWidth) / 2
                            anchors.verticalCenter: parent.verticalCenter
                            text: {
                                var lbls = ef.entry ? (ef.entry.labels || []) : [];
                                return (index < lbls.length) ? lbls[index] : modelData;
                            }
                            color: segmentBtn.selected ? Theme.accent : (segmentBtn.disabled ? Qt.hsva(Theme.muted.hsvHue, Theme.muted.hsvSaturation, Theme.muted.hsvValue, 0.45) : Theme.muted)
                            onTextChanged: segmentTextClip.offset = 0
                            font { pixelSize: Theme.fontSizeBodySecondary; bold: segmentBtn.selected; family: Theme.fontFamily }
                            Behavior on color { enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive; ColorAnimation { duration: 120 } }
                        }

                        Text {
                            x: segmentTextClip.offset + segmentTextClip.stride
                            anchors.verticalCenter: parent.verticalCenter
                            visible: segmentTextClip.overflows
                            text: segmentLbl.text
                            color: segmentLbl.color
                            font: segmentLbl.font
                        }

                        SequentialAnimation on offset {
                            running: segmentTextClip.overflows && ef.visible && segmentTextClip.visible && (segmentTextClip.Window.window ? segmentTextClip.Window.window.visible : false) && Theme.animationsEnabled && !GamemodeService.gamemodeActive
                            loops: Animation.Infinite
                            PauseAnimation { duration: 1500 }
                            NumberAnimation { from: 0; to: -segmentTextClip.stride; duration: segmentTextClip.stride * 16; easing.type: Easing.Linear }
                        }
                    }

                    MouseArea {
                        anchors.fill: parent
                        cursorShape: ef.isAutoLocked ? Qt.ArrowCursor : (segmentBtn.disabled ? Qt.ForbiddenCursor : Qt.PointingHandCursor)
                        enabled: !ef.isAutoLocked && !segmentBtn.disabled
                        onClicked: {
                            if (ef.entry) ConfigRegistry.setValue(ef.moduleId, ef.entry.key, modelData);
                        }
                    }
                }
            }
        }
    }

    Text {
        visible: text !== ""
        text: ef.entry ? (ef.entry.help || "") : ""
        color: Theme.muted
        Layout.fillWidth: true
        wrapMode: Text.WordWrap
        font { pixelSize: Theme.fontSizeBodySecondary; family: Theme.fontFamily }
    }
}
