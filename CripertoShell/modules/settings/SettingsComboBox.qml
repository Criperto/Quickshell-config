import QtQuick
import QtQuick.Controls
import QtQuick.Effects
import QtQuick.Layouts
import CripertoShell 1.0

ColumnLayout {
    id: root

    property string title: ""
    property string subtitle: ""
    property string comment: ""
    property var options: []
    property var values: []
    property var labels: []
    property var currentValue: ""
    property string placeholder: ""
    property bool active: true
    property bool menuOpen: false
    property bool titleBold: false
    property bool uppercaseTitle: true
    property int maxDropHeight: 180
    property bool searchable: false
    property string searchPlaceholder: ""
    property string searchText: ""
    property var contextMenu: null

    signal selected(var value)

    readonly property var resolvedOptions: {
        if (options && options.length > 0) return options;
        var out = [];
        if (values && values.length > 0) {
            for (var i = 0; i < values.length; i++) {
                out.push({
                    "value": values[i],
                    "label": (labels && i < labels.length) ? String(labels[i]) : String(values[i])
                });
            }
        }
        return out;
    }

    readonly property var filteredOptions: {
        if (!searchable) return resolvedOptions;
        var q = searchText.trim().toLowerCase();
        if (q === "") return resolvedOptions;
        var out = [];
        for (var i = 0; i < resolvedOptions.length; i++) {
            var opt = resolvedOptions[i];
            var lbl = String(opt.label || "").toLowerCase();
            var val = String(opt.value || "").toLowerCase();
            var extra = String(opt.search || "").toLowerCase();
            if (lbl.indexOf(q) !== -1 || val.indexOf(q) !== -1 || (extra !== "" && extra.indexOf(q) !== -1)) {
                out.push(opt);
            }
        }
        return out;
    }

    function getActiveLabel() {
        for (var i = 0; i < resolvedOptions.length; i++) {
            var optVal = resolvedOptions[i].value;
            if (optVal === currentValue || String(optVal) === String(currentValue)) {
                return String(resolvedOptions[i].label || optVal);
            }
        }
        if (currentValue !== undefined && currentValue !== null && String(currentValue) !== "")
            return String(currentValue);
        return placeholder !== "" ? placeholder : "—";
    }

    onMenuOpenChanged: {
        if (!menuOpen && searchable) {
            searchInput.text = "";
            root.searchText = "";
        }
    }

    Layout.fillWidth: true
    width: parent ? parent.width : implicitWidth
    spacing: 4
    opacity: active ? 1.0 : 0.45

    Text {
        visible: root.title !== ""
        text: root.title
        color: root.titleBold ? Theme.text : Theme.muted
        Layout.fillWidth: true
        elide: Text.ElideRight
        font {
            pixelSize: root.titleBold ? Theme.fontSizeSubheading : Theme.fontSizeBodySecondary
            bold: root.titleBold
            family: Theme.fontFamily
            capitalization: (root.uppercaseTitle && !root.titleBold) ? Font.AllUppercase : Font.MixedCase
            letterSpacing: (root.uppercaseTitle && !root.titleBold) ? 0.8 : 0
        }
    }

    Rectangle {
        Layout.fillWidth: true
        implicitHeight: root.subtitle !== "" ? 46 : 38
        radius: 8
        color: hov.hovered
            ? Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.08)
            : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.04)
        border.color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.1)
        border.width: 1

        RowLayout {
            anchors.fill: parent
            anchors.leftMargin: 12
            anchors.rightMargin: 12
            spacing: 8

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 2

                Text {
                    Layout.fillWidth: true
                    text: root.subtitle !== "" ? root.getActiveLabel() : root.getActiveLabel()
                    color: Theme.text
                    elide: Text.ElideRight
                    font { family: Theme.fontFamily; pixelSize: Theme.fontSizeSubheading }
                }

                Text {
                    visible: root.subtitle !== ""
                    Layout.fillWidth: true
                    text: root.subtitle
                    color: Theme.muted
                    elide: Text.ElideRight
                    font { family: Theme.fontFamily; pixelSize: Theme.fontSizeBodySecondary }
                }
            }

            Image {
                width: 14
                height: 14
                sourceSize: Qt.size(14, 14)
                source: Theme.iconsPath + "chevron-down.svg"
                rotation: root.menuOpen ? 180 : 0
                layer.enabled: true
                Behavior on rotation {
                    enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                    NumberAnimation { duration: 150; easing.type: Easing.InOutQuad }
                }
                layer.effect: MultiEffect {
                    colorization: 1
                    colorizationColor: Theme.muted
                }
            }
        }

        HoverHandler { id: hov }
        MouseArea {
            anchors.fill: parent
            enabled: root.active
            cursorShape: root.active ? Qt.PointingHandCursor : Qt.ArrowCursor
            onClicked: root.menuOpen = !root.menuOpen
        }
        Behavior on color {
            enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
            ColorAnimation { duration: 100 }
        }
    }

    Rectangle {
        visible: root.searchable && root.menuOpen
        Layout.fillWidth: true
        Layout.preferredHeight: 36
        radius: 10
        color: Qt.hsva(Theme.surface.hsvHue < 0 ? 0 : Theme.surface.hsvHue,
                       Math.min(1, Theme.surface.hsvSaturation),
                       Math.min(1, Theme.surface.hsvValue + 0.04), 0.35)
        border.color: searchInput.activeFocus
            ? Qt.hsva(Theme.accent.hsvHue < 0 ? 0 : Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.65)
            : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.12)
        border.width: 1
        Behavior on border.color {
            enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
            ColorAnimation { duration: 150 }
        }

        TextInput {
            id: searchInput
            anchors { fill: parent; leftMargin: 10; rightMargin: 10 }
            verticalAlignment: TextInput.AlignVCenter
            color: Theme.text
            font { family: Theme.fontFamily; pixelSize: Theme.fontSizeBody }
            clip: true
            selectByMouse: true
            CustomTextCursor {}
            onTextChanged: root.searchText = text

            MouseArea {
                anchors.fill: parent
                acceptedButtons: Qt.RightButton
                onClicked: mouse => {
                    if (mouse.button === Qt.RightButton && root.contextMenu) {
                        root.contextMenu.open(parent);
                    }
                }
            }
        }

        Text {
            text: root.searchPlaceholder
            color: Theme.muted
            font { family: Theme.fontFamily; pixelSize: Theme.fontSizeBody; italic: true }
            anchors { fill: parent; leftMargin: 10; rightMargin: 10 }
            verticalAlignment: Text.AlignVCenter
            visible: searchInput.text === "" && !searchInput.activeFocus
        }
    }

    Rectangle {
        Layout.fillWidth: true
        clip: true
        Layout.preferredHeight: (root.menuOpen && root.filteredOptions.length > 0)
            ? Math.min(root.maxDropHeight, listContent.implicitHeight)
            : 0
        radius: 8
        color: Theme.elevatedSurface(Theme.surface, 0.05, -0.05, 1.0)
        border.color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.1)
        border.width: root.menuOpen ? 1 : 0
        z: 10

        Flickable {
            anchors.fill: parent
            clip: true
            interactive: root.menuOpen
            contentHeight: listContent.implicitHeight
            boundsBehavior: Flickable.StopAtBounds
            ScrollBar.vertical: CustomScrollBar { id: dropSb; thickness: 6; alwaysOn: true; thumbOpacity: 0.6 }

            ColumnLayout {
                id: listContent
                x: 10
                width: parent.width - 16 - dropSb.reservedSpace
                spacing: 0

                Repeater {
                    model: root.filteredOptions

                    delegate: Item {
                        required property var modelData
                        required property int index
                        readonly property bool isCurrent: modelData.value === root.currentValue || String(modelData.value) === String(root.currentValue)

                        Layout.preferredHeight: 34
                        Layout.fillWidth: true

                        Rectangle {
                            radius: 6
                            color: itemMA.containsMouse
                                ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.12)
                                : "transparent"
                            border.color: itemMA.containsMouse
                                ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.4)
                                : "transparent"
                            border.width: 1
                            anchors { fill: parent; leftMargin: 4; rightMargin: 4; topMargin: 2; bottomMargin: 2 }
                            Behavior on color {
                                enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                                ColorAnimation { duration: 80 }
                            }
                            Behavior on border.color {
                                enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                                ColorAnimation { duration: 80 }
                            }
                        }

                        Text {
                            anchors.fill: parent
                            anchors.leftMargin: 16
                            anchors.rightMargin: 32
                            verticalAlignment: Text.AlignVCenter
                            text: modelData.label !== undefined ? String(modelData.label) : String(modelData.value)
                            color: itemMA.containsMouse ? Theme.accent : Theme.text
                            elide: Text.ElideRight
                            font { family: Theme.fontFamily; pixelSize: Theme.fontSizeSubheading }
                        }

                        Rectangle {
                            anchors.right: parent.right
                            anchors.rightMargin: 16
                            anchors.verticalCenter: parent.verticalCenter
                            width: 8
                            height: 8
                            radius: 4
                            color: Theme.accent
                            visible: isCurrent
                        }

                        MouseArea {
                            id: itemMA
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                root.selected(modelData.value);
                                root.menuOpen = false;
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
        visible: root.comment !== ""
        text: root.comment
        color: Theme.muted
        Layout.fillWidth: true
        wrapMode: Text.WordWrap
        font { pixelSize: Theme.fontSizeBodySecondary; family: Theme.fontFamily }
    }
}
