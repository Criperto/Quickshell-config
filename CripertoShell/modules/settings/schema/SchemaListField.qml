import QtQuick
import QtQuick.Effects
import QtQuick.Layouts
import CripertoShell 1.0

ColumnLayout {
    id: lf

    property var entry
    property string moduleId: ""
    property string labelText: ""
    property var contextMenu: null
    property int draggingIndex: -1
    property real draggedYOffset: 0
    readonly property int rowHeight: 34
    readonly property int rowSpacing: 4
    readonly property int rowTotalHeight: rowHeight + rowSpacing

    signal draggingActiveChanged(bool active)

    readonly property var val: {
        if (!lf.entry) return [];
        var v = ConfigRegistry.getValue(lf.moduleId, lf.entry.key);
        return v === undefined ? (lf.entry.default ?? []) : v;
    }

    function addItem() {
        var txt = input.text.trim();
        if (txt === "" || !lf.entry) return;
        var currentVal = Array.from(lf.val);
        currentVal.push(txt);
        ConfigRegistry.setValue(lf.moduleId, lf.entry.key, currentVal);
        input.text = "";
    }

    width: parent ? parent.width : implicitWidth
    spacing: 6

    Text {
        text: lf.labelText
        color: Theme.muted
        font { pixelSize: Theme.fontSizeBodySecondary; family: Theme.fontFamily; capitalization: Font.AllUppercase; letterSpacing: 0.8 }
    }

    RowLayout {
        Layout.fillWidth: true
        height: 38
        spacing: 6

        Rectangle {
            Layout.fillWidth: true; Layout.fillHeight: true; radius: 8
            color: Qt.hsva(Theme.surface.hsvHue, Math.min(1, Theme.surface.hsvSaturation), Math.min(1, Theme.surface.hsvValue + 0.04), 0.35)
            border.color: input.activeFocus ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.55) : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.1)
            border.width: 1

            TextInput {
                id: input
                verticalAlignment: TextInput.AlignVCenter
                color: Theme.text
                clip: true
                CustomTextCursor {}
                onAccepted: lf.addItem()
                anchors { fill: parent; leftMargin: 10; rightMargin: 10 }
                font { pixelSize: Theme.fontSizeBody; family: Theme.fontFamily }

                MouseArea {
                    anchors.fill: parent
                    acceptedButtons: Qt.RightButton
                    onClicked: (mouse) => {
                        if (mouse.button === Qt.RightButton && lf.contextMenu)
                            lf.contextMenu.open(parent);
                    }
                }
            }

            Text {
                text: I18n.t("config.schema.enter_list_item", "Escribe un elemento y presiona +...")
                color: Theme.muted; verticalAlignment: Text.AlignVCenter
                visible: input.text === "" && !input.activeFocus
                font { pixelSize: Theme.fontSizeBody; family: Theme.fontFamily; italic: true }
                anchors { fill: parent; leftMargin: 10; rightMargin: 10 }
            }

            Behavior on border.color { enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive; ColorAnimation { duration: 120 } }
        }

        Rectangle {
            Layout.preferredWidth: 34; Layout.fillHeight: true; radius: 8
            color: addMa.pressed ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.15) : (addHov.hovered ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.08) : Qt.hsva(Theme.surface.hsvHue, Math.min(1, Theme.surface.hsvSaturation), Math.min(1, Theme.surface.hsvValue + 0.03), 0.35))
            border.color: addHov.hovered ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.35) : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.1)
            border.width: 1

            HoverHandler { id: addHov }
            Image {
                anchors.centerIn: parent; source: Theme.iconsPath + "add.svg"; sourceSize: Qt.size(16, 16)
                layer.enabled: true
                layer.effect: MultiEffect { colorization: 1; colorizationColor: addHov.hovered ? Theme.accent : Theme.muted }
            }
            MouseArea { id: addMa; anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: lf.addItem() }
            Behavior on color { enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive; ColorAnimation { duration: 100 } }
            Behavior on border.color { enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive; ColorAnimation { duration: 100 } }
        }
    }

    ColumnLayout {
        id: listContainer
        Layout.fillWidth: true
        spacing: lf.rowSpacing

        Repeater {
            model: lf.val

            RowLayout {
                required property var modelData
                required property int index
                Layout.fillWidth: true
                height: lf.rowHeight
                spacing: 6
                z: lf.draggingIndex === index ? 100 : 1
                opacity: lf.draggingIndex === index ? 0.85 : 1

                Component.onDestruction: {
                    if (lf.draggingIndex === index) {
                        lf.draggingIndex = -1;
                        lf.draggingActiveChanged(false);
                    }
                }

                Rectangle {
                    Layout.fillWidth: true; Layout.fillHeight: true; radius: 8
                    color: Qt.hsva(Theme.surface.hsvHue, Math.min(1, Theme.surface.hsvSaturation), Math.min(1, Theme.surface.hsvValue + 0.03), 0.35)
                    border.color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.08)
                    border.width: 1

                    RowLayout {
                        anchors.fill: parent; anchors.leftMargin: 10; anchors.rightMargin: 10; spacing: 8

                        Image {
                            source: Theme.iconsPath + "drag-indicator.svg"
                            sourceSize: Qt.size(16, 16)
                            Layout.alignment: Qt.AlignVCenter
                            layer.enabled: true

                            MouseArea {
                                id: dragMa
                                property real pressYInContainer: 0
                                anchors.centerIn: parent; width: 30; height: 30; cursorShape: Qt.SizeAllCursor
                                onPressed: (mouse) => {
                                    pressYInContainer = mapToItem(listContainer, mouse.x, mouse.y).y;
                                    lf.draggingIndex = index;
                                    lf.draggedYOffset = 0;
                                    lf.draggingActiveChanged(true);
                                }
                                onPositionChanged: (mouse) => {
                                    if (lf.draggingIndex === index) {
                                        var currentY = mapToItem(listContainer, mouse.x, mouse.y).y;
                                        lf.draggedYOffset = currentY - pressYInContainer;
                                    }
                                }
                                onReleased: {
                                    if (lf.draggingIndex === index) {
                                        var targetIdx = lf.draggingIndex + Math.round(lf.draggedYOffset / lf.rowTotalHeight);
                                        targetIdx = Math.max(0, Math.min(lf.val.length - 1, targetIdx));
                                        if (targetIdx !== lf.draggingIndex) {
                                            var currentVal = Array.from(lf.val);
                                            var element = currentVal.splice(lf.draggingIndex, 1)[0];
                                            currentVal.splice(targetIdx, 0, element);
                                            ConfigRegistry.setValue(lf.moduleId, lf.entry.key, currentVal);
                                        }
                                        lf.draggingIndex = -1;
                                        lf.draggedYOffset = 0;
                                        lf.draggingActiveChanged(false);
                                    }
                                }
                                onCanceled: {
                                    if (lf.draggingIndex === index) {
                                        lf.draggingIndex = -1;
                                        lf.draggedYOffset = 0;
                                        lf.draggingActiveChanged(false);
                                    }
                                }
                            }

                            layer.effect: MultiEffect { colorization: 1; colorizationColor: dragMa.pressed ? Theme.accent : Theme.muted }
                        }

                        Text {
                            text: modelData
                            color: Theme.text
                            Layout.fillWidth: true
                            verticalAlignment: Text.AlignVCenter
                            elide: Text.ElideRight
                            font { pixelSize: Theme.fontSizeBody; family: Theme.fontFamily }
                        }
                    }
                }

                Rectangle {
                    Layout.preferredWidth: 34; Layout.fillHeight: true; radius: 8
                    color: delMa.pressed ? Qt.hsva(Theme.error.hsvHue, Theme.error.hsvSaturation, Theme.error.hsvValue, 0.15) : (delHov.hovered ? Qt.hsva(Theme.error.hsvHue, Theme.error.hsvSaturation, Theme.error.hsvValue, 0.08) : Qt.hsva(Theme.surface.hsvHue, Math.min(1, Theme.surface.hsvSaturation), Math.min(1, Theme.surface.hsvValue + 0.03), 0.35))
                    border.color: delHov.hovered ? Qt.hsva(Theme.error.hsvHue, Theme.error.hsvSaturation, Theme.error.hsvValue, 0.35) : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.1)
                    border.width: 1

                    HoverHandler { id: delHov }
                    Image {
                        anchors.centerIn: parent; source: Theme.iconsPath + "close.svg"; sourceSize: Qt.size(16, 16)
                        layer.enabled: true
                        layer.effect: MultiEffect { colorization: 1; colorizationColor: delHov.hovered ? Theme.error : Theme.muted }
                    }
                    MouseArea {
                        id: delMa
                        anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            var currentVal = Array.from(lf.val);
                            currentVal.splice(index, 1);
                            ConfigRegistry.setValue(lf.moduleId, lf.entry.key, currentVal);
                        }
                    }
                    Behavior on color { enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive; ColorAnimation { duration: 100 } }
                    Behavior on border.color { enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive; ColorAnimation { duration: 100 } }
                }

                transform: Translate {
                    y: {
                        if (lf.draggingIndex === -1) return 0;
                        if (index === lf.draggingIndex) return lf.draggedYOffset;
                        var targetIdx = lf.draggingIndex + Math.round(lf.draggedYOffset / lf.rowTotalHeight);
                        targetIdx = Math.max(0, Math.min(lf.val.length - 1, targetIdx));
                        if (lf.draggedYOffset > 0) {
                            if (index > lf.draggingIndex && index <= targetIdx) return -lf.rowTotalHeight;
                        } else if (lf.draggedYOffset < 0) {
                            if (index < lf.draggingIndex && index >= targetIdx) return lf.rowTotalHeight;
                        }
                        return 0;
                    }
                    Behavior on y {
                        enabled: lf.draggingIndex !== -1 && index !== lf.draggingIndex && Theme.animationsEnabled && !GamemodeService.gamemodeActive
                        NumberAnimation { duration: 150; easing.type: Easing.OutQuad }
                    }
                }
            }
        }
    }

    Text {
        visible: text !== ""
        text: lf.entry && lf.entry.help ? lf.entry.help : ""
        color: Theme.muted; Layout.fillWidth: true; wrapMode: Text.WordWrap
        font { pixelSize: Theme.fontSizeBodySecondary; family: Theme.fontFamily }
    }
}
