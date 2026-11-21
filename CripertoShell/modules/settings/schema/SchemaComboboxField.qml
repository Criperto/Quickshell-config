import QtQuick
import QtQuick.Controls
import QtQuick.Effects
import QtQuick.Layouts
import CripertoShell 1.0

ColumnLayout {
    id: cbf

    property var entry
    property string moduleId: ""
    property string labelText: ""
    property bool menuOpen: false

    readonly property var val: {
        if (!cbf.entry) return "";
        var v = ConfigRegistry.getValue(cbf.moduleId, cbf.entry.key);
        return v === undefined ? (cbf.entry.default ?? "") : v;
    }
    readonly property var values: cbf.entry ? (cbf.entry.values || []) : []
    readonly property var labels: cbf.entry ? (cbf.entry.labels || []) : []

    function getActiveLabel() {
        for (var i = 0; i < values.length; i++) {
            if (values[i] === val || String(values[i]) === String(val))
                return (i < labels.length) ? labels[i] : String(values[i]);
        }
        return val !== undefined ? String(val) : "";
    }

    width: parent ? parent.width : implicitWidth
    spacing: 4

    Text {
        text: cbf.labelText
        color: Theme.muted
        font { pixelSize: Theme.fontSizeBodySecondary; family: Theme.fontFamily; capitalization: Font.AllUppercase; letterSpacing: 0.8 }
    }

    Rectangle {
        Layout.fillWidth: true; implicitHeight: 38; radius: 8
        color: hov.hovered ? Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.08) : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.04)
        border.color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.1)
        border.width: 1

        RowLayout {
            anchors.fill: parent; anchors.leftMargin: 12; anchors.rightMargin: 12
            Text {
                Layout.fillWidth: true; text: cbf.getActiveLabel(); color: Theme.text; elide: Text.ElideRight
                font { family: Theme.fontFamily; pixelSize: Theme.fontSizeSubheading }
            }
            Image {
                width: 14; height: 14; sourceSize: Qt.size(14, 14)
                source: Theme.iconsPath + "chevron-down.svg"
                rotation: cbf.menuOpen ? 180 : 0
                layer.enabled: true
                Behavior on rotation { enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive; NumberAnimation { duration: 150; easing.type: Easing.InOutQuad } }
                layer.effect: MultiEffect { colorization: 1; colorizationColor: Theme.muted }
            }
        }

        HoverHandler { id: hov }
        MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: cbf.menuOpen = !cbf.menuOpen }
        Behavior on color { enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive; ColorAnimation { duration: 100 } }
    }

    Rectangle {
        Layout.fillWidth: true; clip: true
        Layout.preferredHeight: cbf.menuOpen ? Math.min(180, listContent.implicitHeight) : 0
        radius: 8
        color: Qt.hsva(Theme.surface.hsvHue, Theme.surface.hsvSaturation, Math.min(1, Theme.surface.hsvValue + 0.05), 1)
        border.color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.1)
        border.width: cbf.menuOpen ? 1 : 0
        z: 10

        Flickable {
            anchors.fill: parent; clip: true
            contentHeight: listContent.implicitHeight
            boundsBehavior: Flickable.StopAtBounds
            ScrollBar.vertical: CustomScrollBar { id: dropSb; thickness: 6; alwaysOn: true; thumbOpacity: 0.6 }

            ColumnLayout {
                id: listContent
                x: 10; width: parent.width - 16 - dropSb.reservedSpace; spacing: 0

                Repeater {
                    model: cbf.values
                    delegate: Item {
                        required property var modelData
                        required property int index
                        Layout.preferredHeight: 34; Layout.fillWidth: true

                        Rectangle {
                            radius: 6
                            color: itemMA.containsMouse ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.12) : "transparent"
                            border.color: itemMA.containsMouse ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.4) : "transparent"
                            border.width: 1
                            anchors { fill: parent; leftMargin: 4; rightMargin: 4; topMargin: 2; bottomMargin: 2 }
                            Behavior on color { enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive; ColorAnimation { duration: 80 } }
                            Behavior on border.color { enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive; ColorAnimation { duration: 80 } }
                        }

                        Text {
                            anchors.fill: parent; anchors.leftMargin: 16; verticalAlignment: Text.AlignVCenter
                            text: (parent.index < cbf.labels.length) ? cbf.labels[parent.index] : parent.modelData
                            color: itemMA.containsMouse ? Theme.accent : Theme.text
                            elide: Text.ElideRight
                            font { family: Theme.fontFamily; pixelSize: Theme.fontSizeSubheading }
                        }

                        Rectangle {
                            anchors.right: parent.right; anchors.rightMargin: 16; anchors.verticalCenter: parent.verticalCenter
                            width: 8; height: 8; radius: 4; color: Theme.accent
                            visible: cbf.val === parent.modelData || String(cbf.val) === String(parent.modelData)
                        }

                        MouseArea {
                            id: itemMA
                            anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                ConfigRegistry.setValue(cbf.moduleId, cbf.entry.key, parent.modelData);
                                cbf.menuOpen = false;
                            }
                        }
                    }
                }
            }
        }

        Behavior on Layout.preferredHeight {
            enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
            NumberAnimation { duration: 180; easing.type: Easing.OutCubic }
        }
    }

    Text {
        visible: text !== ""
        text: cbf.entry ? (cbf.entry.help || cbf.entry.comment || "") : ""
        color: Theme.muted; Layout.fillWidth: true; wrapMode: Text.WordWrap
        font { pixelSize: Theme.fontSizeBodySecondary; family: Theme.fontFamily }
    }
}
