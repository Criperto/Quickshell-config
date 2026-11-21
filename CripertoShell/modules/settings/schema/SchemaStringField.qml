import QtQuick
import QtQuick.Layouts
import CripertoShell 1.0

ColumnLayout {
    id: sf

    property var entry
    property string moduleId: ""
    property string labelText: ""
    property var contextMenu: null

    readonly property string val: {
        if (!sf.entry) return "";
        var v = ConfigRegistry.getValue(sf.moduleId, sf.entry.key);
        return v === undefined ? (sf.entry.default ?? "") : v;
    }
    readonly property bool isDisabled: {
        if (!sf.entry || !sf.entry.disabledWhen) return false;
        var dw = sf.entry.disabledWhen;
        return ConfigRegistry.getValue(sf.moduleId, dw.key) === dw.equals;
    }

    width: parent ? parent.width : implicitWidth
    spacing: 4
    onValChanged: {
        if (input.text !== val) input.text = val;
    }

    Text {
        text: sf.labelText
        color: Theme.muted
        opacity: sf.isDisabled ? 0.5 : 1
        font { pixelSize: Theme.fontSizeBodySecondary; family: Theme.fontFamily; capitalization: Font.AllUppercase; letterSpacing: 0.8 }
    }

    Rectangle {
        Layout.fillWidth: true
        implicitHeight: 36
        radius: 10
        opacity: sf.isDisabled ? 0.45 : 1
        color: Qt.hsva(Theme.surface.hsvHue, Math.min(1, Theme.surface.hsvSaturation), Math.min(1, Theme.surface.hsvValue + 0.04), 0.35)
        border.color: input.activeFocus ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.65) : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.12)
        border.width: 1

        RowLayout {
            anchors.fill: parent; anchors.leftMargin: 10; anchors.rightMargin: 8; spacing: 8

            TextInput {
                id: input
                Layout.fillWidth: true; Layout.fillHeight: true
                verticalAlignment: TextInput.AlignVCenter
                color: sf.isDisabled ? Theme.muted : Theme.text
                text: sf.val
                clip: true
                readOnly: sf.isDisabled
                selectByMouse: !sf.isDisabled
                CustomTextCursor {}
                onEditingFinished: {
                    if (sf.entry && !sf.isDisabled)
                        ConfigRegistry.setValue(sf.moduleId, sf.entry.key, text);
                }
                font { pixelSize: Theme.fontSizeBody; family: Theme.fontFamily }

                MouseArea {
                    anchors.fill: parent
                    acceptedButtons: Qt.RightButton
                    onClicked: (mouse) => {
                        if (mouse.button === Qt.RightButton && sf.contextMenu)
                            sf.contextMenu.open(parent);
                    }
                }
            }

            Rectangle {
                visible: input.text !== ""
                width: 18; height: 18; radius: 9
                color: xHov.containsMouse ? Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.15) : "transparent"
                HoverHandler { id: xHov }
                Text { font.family: Theme.fontFamily; anchors.centerIn: parent; text: "✕"; color: Theme.muted; font.pixelSize: Theme.fontSizeSmall }
                MouseArea {
                    anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        input.text = "";
                        if (sf.entry) ConfigRegistry.setValue(sf.moduleId, sf.entry.key, "");
                    }
                }
                Behavior on color { enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive; ColorAnimation { duration: 100 } }
            }
        }

        Behavior on border.color { enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive; ColorAnimation { duration: 150 } }
    }

    Text {
        visible: text !== ""
        text: sf.entry ? (sf.entry.help || "") : ""
        color: Theme.muted; Layout.fillWidth: true; wrapMode: Text.WordWrap
        font { pixelSize: Theme.fontSizeBodySecondary; family: Theme.fontFamily }
    }
}
