import QtQuick
import QtQuick.Controls
import QtQuick.Effects
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import CripertoShell 1.0

ColumnLayout {
    id: fieldRoot

    property string title: ""
    property string comment: ""
    property string value: ""
    property string placeholder: ""
    property bool isDirectory: true
    property bool multiPath: false
    property string filter: ""
    property string pickerTitle: ""
    property var contextMenu: null

    signal valChanged(string newVal)

    readonly property string effectivePlaceholder: {
        if (fieldRoot.placeholder !== "") return fieldRoot.placeholder;
        if (fieldRoot.isDirectory && fieldRoot.multiPath) {
            return I18n.t("config.schema.enter_folders_multi", "Escribí rutas de carpetas separadas por \":\"...");
        }
        if (fieldRoot.isDirectory) {
            return I18n.t("config.schema.enter_folder_path", "Escribí la ruta de la carpeta...");
        }
        if (fieldRoot.multiPath) {
            return I18n.t("config.schema.enter_files_multi", "Escribí rutas de archivos separadas por \":\"...");
        }
        return I18n.t("config.schema.enter_file_path", "Escribí la ruta del archivo...");
    }

    readonly property string resolvedVal: fieldRoot.multiPath
        ? ConfigIO.resolvePaths(fieldRoot.value).join(" : ")
        : ConfigIO.resolvePath(fieldRoot.value)

    readonly property bool hasVariables: fieldRoot.value.indexOf("~") >= 0
        || fieldRoot.value.indexOf("$") >= 0
        || (fieldRoot.multiPath && fieldRoot.value.indexOf(":") >= 0 && fieldRoot.resolvedVal !== fieldRoot.value)

    width: parent ? parent.width : implicitWidth
    Layout.fillWidth: true
    spacing: 4

    Process {
        id: pickerProc
        running: false
        command: {
            var cmd = [
                Quickshell.shellDir.toString().replace("file://", "") + "/bin/qs-helper",
                "file-picker"
            ];
            if (fieldRoot.isDirectory) {
                cmd.push("--directory");
            }
            if (fieldRoot.multiPath) {
                cmd.push("--multiple");
            }
            if (fieldRoot.pickerTitle !== "") {
                cmd.push("--title", fieldRoot.pickerTitle);
            }
            if (!fieldRoot.isDirectory && fieldRoot.filter !== "") {
                cmd.push("--filter", fieldRoot.filter);
            }
            return cmd;
        }

        stdout: StdioCollector {
            onStreamFinished: {
                var merged = ConfigIO.mergePickedPaths(fieldRoot.value, text, fieldRoot.multiPath);
                if (merged !== "" && merged !== fieldRoot.value) {
                    fieldRoot.valChanged(merged);
                }
            }
        }
    }

    Component.onDestruction: {
        pickerProc.running = false;
    }

    Text {
        visible: fieldRoot.title !== ""
        text: fieldRoot.title
        color: Theme.muted
        Layout.fillWidth: true
        font {
            pixelSize: Theme.fontSizeBodySecondary
            family: Theme.fontFamily
            capitalization: Font.AllUppercase
            letterSpacing: 0.8
        }
    }

    RowLayout {
        Layout.fillWidth: true
        height: 38
        spacing: 6

        Rectangle {
            Layout.fillWidth: true
            Layout.fillHeight: true
            radius: 10
            color: Qt.hsva(
                Theme.surface.hsvHue,
                Math.min(1, Theme.surface.hsvSaturation),
                Math.min(1, Theme.surface.hsvValue + 0.04),
                0.35
            )
            border.color: pathInput.activeFocus
                ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.65)
                : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.12)
            border.width: 1

            Behavior on border.color {
                enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                ColorAnimation { duration: 150 }
            }

            TextInput {
                id: pathInput
                anchors {
                    fill: parent
                    leftMargin: 10
                    rightMargin: 10
                }
                verticalAlignment: TextInput.AlignVCenter
                color: fieldRoot.multiPath ? "transparent" : Theme.text
                text: fieldRoot.value
                clip: true
                font {
                    pixelSize: Theme.fontSizeBody
                    family: Theme.fontFamily
                }

                CustomTextCursor {
                    selectedTextColor: fieldRoot.multiPath ? "transparent" : Theme.text
                }

                onTextEdited: {
                    if (fieldRoot.value !== text) {
                        fieldRoot.valChanged(text);
                    }
                }
                onEditingFinished: {
                    if (fieldRoot.value !== text) {
                        fieldRoot.valChanged(text);
                    }
                }

                // Overlay estilizado para resaltar los separadores ':' en Theme.accent
                Text {
                    id: styledOverlay
                    visible: fieldRoot.multiPath
                    x: {
                        pathInput.text;
                        pathInput.cursorRectangle;
                        pathInput.cursorPosition;
                        pathInput.selectionStart;
                        pathInput.selectionEnd;
                        pathInput.width;
                        pathInput.contentWidth;
                        return pathInput.positionToRectangle(0).x;
                    }
                    anchors.verticalCenter: parent.verticalCenter
                    font: pathInput.font
                    color: Theme.text
                    textFormat: Text.StyledText
                    enabled: false
                    z: -1
                    text: {
                        var raw = pathInput.text;
                        if (!raw) return "";
                        var accentHex = String(Theme.accent);
                        return raw.replace(/[ &<>:;]/g, function(ch) {
                            if (ch === " ") return "&nbsp;";
                            if (ch === "&") return "&amp;";
                            if (ch === "<") return "&lt;";
                            if (ch === ">") return "&gt;";
                            return "<font color=\"" + accentHex + "\"><b>" + ch + "</b></font>";
                        });
                    }
                }

                Text {
                    text: fieldRoot.effectivePlaceholder
                    color: Theme.muted
                    verticalAlignment: Text.AlignVCenter
                    visible: pathInput.text === "" && !pathInput.activeFocus
                    elide: Text.ElideRight
                    font {
                        pixelSize: Theme.fontSizeBody
                        family: Theme.fontFamily
                        italic: true
                    }
                    anchors {
                        fill: parent
                    }
                }

                MouseArea {
                    anchors.fill: parent
                    acceptedButtons: Qt.RightButton
                    onClicked: (mouse) => {
                        if (mouse.button === Qt.RightButton && fieldRoot.contextMenu) {
                            fieldRoot.contextMenu.open(pathInput);
                        }
                    }
                }

                Connections {
                    target: fieldRoot
                    function onValueChanged() {
                        if (pathInput.text !== fieldRoot.value) {
                            pathInput.text = fieldRoot.value;
                        }
                    }
                }
            }
        }

        // Botón abrir selector de portal XDG
        Rectangle {
            Layout.preferredWidth: 34
            Layout.fillHeight: true
            radius: 8
            color: pickerMa.pressed
                ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.15)
                : (pickerHov.hovered
                    ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.08)
                    : Qt.hsva(Theme.surface.hsvHue, Math.min(1, Theme.surface.hsvSaturation), Math.min(1, Theme.surface.hsvValue + 0.03), 0.35))
            border.color: pickerHov.hovered
                ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.35)
                : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.10)
            border.width: 1

            Behavior on color {
                enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                ColorAnimation { duration: 100 }
            }
            Behavior on border.color {
                enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                ColorAnimation { duration: 100 }
            }

            HoverHandler { id: pickerHov }

            Image {
                anchors.centerIn: parent
                width: 16
                height: 16
                source: Theme.iconsPath + (fieldRoot.isDirectory ? "folder.svg" : "attach-file.svg")
                sourceSize: Qt.size(16, 16)
                layer.enabled: true
                layer.effect: MultiEffect {
                    colorization: 1.0
                    colorizationColor: pickerHov.hovered ? Theme.accent : Theme.muted
                }
            }

            MouseArea {
                id: pickerMa
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                onClicked: {
                    pickerProc.running = false;
                    pickerProc.running = true;
                }
            }
        }
    }

    // Sub-etiqueta con la(s) ruta(s) resuelta(s)
    Text {
        text: "→ " + fieldRoot.resolvedVal
        color: Theme.muted
        visible: fieldRoot.hasVariables && fieldRoot.resolvedVal !== ""
        Layout.fillWidth: true
        Layout.leftMargin: 4
        wrapMode: Text.WrapAnywhere
        font {
            pixelSize: Theme.fontSizeBodySecondary
            family: Theme.fontFamily
            italic: true
        }
    }

    Text {
        visible: fieldRoot.comment !== ""
        text: fieldRoot.comment
        color: Theme.muted
        Layout.fillWidth: true
        wrapMode: Text.WordWrap
        font {
            pixelSize: Theme.fontSizeBodySecondary
            family: Theme.fontFamily
        }
    }
}
