import QtQuick
import QtQuick.Effects
import QtQuick.Layouts
import CripertoShell 1.0

ColumnLayout {
    id: pf

    property var entry
    property string moduleId: ""
    property string labelText: ""
    property var contextMenu: null
    property bool showPassword: false

    readonly property string val: {
        if (!pf.entry) return "";
        var v = ConfigRegistry.getValue(pf.moduleId, pf.entry.key);
        return v === undefined ? (pf.entry.default ?? "") : v;
    }

    width: parent ? parent.width : implicitWidth
    spacing: 4
    onValChanged: {
        if (input.text !== val) input.text = val;
    }

    Text {
        text: pf.labelText
        color: Theme.muted
        font { pixelSize: Theme.fontSizeBodySecondary; family: Theme.fontFamily; capitalization: Font.AllUppercase; letterSpacing: 0.8 }
    }

    Rectangle {
        Layout.fillWidth: true; implicitHeight: 36; radius: 10
        color: Qt.hsva(Theme.surface.hsvHue, Math.min(1, Theme.surface.hsvSaturation), Math.min(1, Theme.surface.hsvValue + 0.04), 0.35)
        border.color: input.activeFocus ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.65) : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.12)
        border.width: 1

        RowLayout {
            anchors.fill: parent; anchors.leftMargin: 10; anchors.rightMargin: 8; spacing: 8

            TextInput {
                id: input
                Layout.fillWidth: true; Layout.fillHeight: true
                verticalAlignment: TextInput.AlignVCenter
                color: Theme.text
                text: pf.val
                echoMode: pf.showPassword ? TextInput.Normal : TextInput.Password
                clip: true
                CustomTextCursor {}
                onEditingFinished: {
                    if (pf.entry) ConfigRegistry.setValue(pf.moduleId, pf.entry.key, text);
                }
                font { pixelSize: Theme.fontSizeBody; family: pf.showPassword ? Theme.fontFamily : Theme.fontFamilyMonospace }

                MouseArea {
                    anchors.fill: parent
                    acceptedButtons: Qt.RightButton
                    onClicked: (mouse) => {
                        if (mouse.button === Qt.RightButton && pf.contextMenu)
                            pf.contextMenu.open(parent);
                    }
                }
            }

            Rectangle {
                implicitWidth: tglLbl.implicitWidth + 14; implicitHeight: 22; radius: 6
                color: tglHov.containsMouse ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.25) : Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.12)
                HoverHandler { id: tglHov }
                Text {
                    id: tglLbl; anchors.centerIn: parent
                    text: pf.showPassword ? I18n.t("config.wifi.hide", "Ocultar") : I18n.t("config.wifi.show", "Mostrar")
                    color: Theme.accent
                    font { pixelSize: Theme.fontSizeSmall; bold: true; family: Theme.fontFamily }
                }
                MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: pf.showPassword = !pf.showPassword }
                Behavior on color { enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive; ColorAnimation { duration: 100 } }
            }
        }

        Behavior on border.color { enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive; ColorAnimation { duration: 150 } }
    }

    RowLayout {
        Layout.fillWidth: true; Layout.leftMargin: 2; spacing: 4
        Image {
            source: Theme.iconsPath + (ConfigIO.secretToolAvailable ? "shield-lock.svg" : "alert.svg")
            sourceSize: Qt.size(12, 12); Layout.alignment: Qt.AlignVCenter; layer.enabled: true
            layer.effect: MultiEffect { colorization: 1; colorizationColor: ConfigIO.secretToolAvailable ? Theme.success : Theme.warning }
        }
        Text {
            text: ConfigIO.secretToolAvailable ? I18n.t("config.password.stored_in_keyring", "Almacenada en el llavero del sistema") : I18n.t("config.password.stored_encrypted", "Cifrado local (instalar libsecret para mayor seguridad)")
            color: ConfigIO.secretToolAvailable ? Theme.success : Theme.warning
            Layout.fillWidth: true; wrapMode: Text.WordWrap
            font { pixelSize: Theme.fontSizeSmall; family: Theme.fontFamily; italic: true }
        }
    }

    Text {
        visible: pf.entry ? (pf.entry.help || "") !== "" : false
        text: pf.entry ? (pf.entry.help || "") : ""
        color: Theme.muted; Layout.fillWidth: true; wrapMode: Text.WordWrap
        font { pixelSize: Theme.fontSizeBodySecondary; family: Theme.fontFamily }
    }
}
