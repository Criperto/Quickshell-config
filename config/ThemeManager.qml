import "."

import QtQuick
import QtQuick.Controls
import QtQuick.Dialogs
import QtQuick.Effects
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Widgets
import quickshell 1.0

Item {
    id: root

    property var predefinedThemes: [{
        "id": "rojo",
        "name": "Rojo"
    }, {
        "id": "naranja",
        "name": "Naranja"
    }, {
        "id": "amarillo",
        "name": "Amarillo"
    }, {
        "id": "lima",
        "name": "Lima"
    }, {
        "id": "verde",
        "name": "Verde"
    }, {
        "id": "cian",
        "name": "Cian"
    }, {
        "id": "azul_claro",
        "name": "Azul Claro"
    }, {
        "id": "azul",
        "name": "Azul"
    }, {
        "id": "morado",
        "name": "Morado"
    }, {
        "id": "magenta",
        "name": "Magenta"
    }, {
        "id": "rosa",
        "name": "Rosa"
    }, {
        "id": "blanco",
        "name": "Blanco"
    }, {
        "id": "gris_claro",
        "name": "Gris Claro"
    }, {
        "id": "gris",
        "name": "Gris"
    }]
    property bool advancedOpen: false
    property var customPresets: []
    property var functionalBackends: ["matugen", "wal"]

    function refreshPresets() {
        listPresetsProc.running = false;
        listPresetsProc.running = true;
        listBackendsProc.running = false;
        listBackendsProc.running = true;
    }

    onAdvancedOpenChanged: {
        if (advancedOpen)
            refreshPresets();

    }
    Component.onCompleted: {
        refreshPresets();
    }

    Process {
        id: listBackendsProc

        property var tempBackendsList: []

        command: ["python3", "-c", "import subprocess, pywal.colors; print('\\n'.join([b for b in pywal.colors.list_backends() if subprocess.run(['python3', '-c', f'import pywal.backends.{b}'], capture_output=True).returncode == 0]))"]
        running: false
        onRunningChanged: {
            if (!running && listBackendsProc.tempBackendsList.length > 0) {
                root.functionalBackends = listBackendsProc.tempBackendsList;
                listBackendsProc.tempBackendsList = [];
            }
        }

        stdout: SplitParser {
            onRead: (line) => {
                var b = line.trim();
                if (b !== "")
                    listBackendsProc.tempBackendsList.push(b);

            }
        }

    }

    Process {
        id: listPresetsProc

        property var tempPresetsList: []

        command: ["bash", "-c", "mkdir -p \"$HOME/.config/quickshell/presets/theme\" && find \"$HOME/.config/quickshell/presets/theme\" -name \"*.json\" -printf \"%f\\n\" | sed 's/\\.json$//' | sort"]
        running: false
        onRunningChanged: {
            if (!running) {
                root.customPresets = listPresetsProc.tempPresetsList;
                listPresetsProc.tempPresetsList = [];
            }
        }

        stdout: SplitParser {
            onRead: (line) => {
                var p = line.trim();
                if (p !== "")
                    listPresetsProc.tempPresetsList.push(p);

            }
        }

    }

    Process {
        id: deletePresetProc

        property string presetToDelete: ""

        command: ["rm", "-f", Quickshell.env("HOME") + "/.config/quickshell/presets/theme/" + presetToDelete + ".json"]
        running: false
        onRunningChanged: {
            if (!running) {
                if (ThemeConfig.activePreset === presetToDelete)
                    ThemeConfig.activePreset = "";

                refreshPresets();
            }
        }
    }

    Timer {
        id: refreshTimer

        interval: 300
        repeat: false
        onTriggered: refreshPresets()
    }

    // Custom Color Picker Popup
    Item {
        id: colorPickerPopup

        property string activeColorKey: ""
        property real currentHue: 0
        property real currentSaturation: 0
        property real currentValue: 0
        property bool _syncing: false

        function open(colorKey) {
            activeColorKey = colorKey;
            var hex = ThemeConfig[colorKey] || "#ffffff";
            var c = Qt.color(hex);
            _syncing = true;
            currentHue = c.hsvHue !== -1 ? c.hsvHue : 0;
            currentSaturation = c.hsvSaturation;
            currentValue = c.hsvValue;
            hexInputText.text = hex;
            _syncing = false;
            visible = true;
        }

        function close() {
            visible = false;
            activeColorKey = "";
        }

        function updateFromHSV() {
            if (_syncing)
                return ;

            _syncing = true;
            var c = Qt.hsva(currentHue, currentSaturation, currentValue, 1);
            var hex = c.toString();
            ThemeConfig[activeColorKey] = hex;
            hexInputText.text = hex;
            _syncing = false;
        }

        function updateFromHex(hex) {
            if (_syncing)
                return ;

            var clean = hex.trim();
            if (clean.match(/^#[0-9A-Fa-f]{6}$/) || clean.match(/^#[0-9A-Fa-f]{8}$/)) {
                _syncing = true;
                var c = Qt.color(clean);
                currentHue = c.hsvHue !== -1 ? c.hsvHue : 0;
                currentSaturation = c.hsvSaturation;
                currentValue = c.hsvValue;
                ThemeConfig[activeColorKey] = clean;
                _syncing = false;
            }
        }

        anchors.fill: parent
        visible: false
        z: 9999

        // Semi-transparent overlay backdrop
        Rectangle {
            anchors.fill: parent
            color: "#E0000000" // Alpha 0.88 overlay backdrop

            MouseArea {
                anchors.fill: parent
                hoverEnabled: true
                onClicked: colorPickerPopup.close()
            }

        }

        // Centered Card Container
        Rectangle {
            id: pickerCard

            anchors.centerIn: parent
            width: 320
            height: 380
            radius: 16
            color: Qt.hsva(Theme.surface.hsvHue, Theme.surface.hsvSaturation, Theme.surface.hsvValue + 0.02, 1)
            border.color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.12)
            border.width: 1
            layer.enabled: true

            MouseArea {
                anchors.fill: parent
            }

            ColumnLayout {
                anchors.fill: parent
                anchors.margins: 18
                spacing: 16

                // Header
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 8

                    Text {
                        text: colorPickerPopup.activeColorKey !== "" ? I18n.t("config.theme.edit_color_label", "Editar Color %1").arg(colorPickerPopup.activeColorKey.replace("color", "")) : I18n.t("config.theme.edit_color", "Editar Color")
                        color: Theme.text
                        Layout.fillWidth: true

                        font {
                            pixelSize: 14
                            bold: true
                            family: Theme.fontFamily
                        }

                    }

                    // Close Button (enlarged)
                    Rectangle {
                        width: 32
                        height: 32
                        radius: 16
                        color: closeHover.hovered ? Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.1) : "transparent"

                        HoverHandler {
                            id: closeHover
                        }

                        Image {
                            anchors.centerIn: parent
                            source: Theme.iconsPath + "close.svg"
                            sourceSize: Qt.size(16, 16)
                            layer.enabled: true

                            layer.effect: MultiEffect {
                                colorization: 1
                                colorizationColor: Theme.muted
                            }

                        }

                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: colorPickerPopup.close()
                        }

                        Behavior on color {
                            enabled: Theme.animationsEnabled

                            ColorAnimation {
                                duration: 100
                            }

                        }

                    }

                }

                // Color Preview Block
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 16

                    Rectangle {
                        width: 54
                        height: 54
                        radius: 27
                        color: Qt.hsva(colorPickerPopup.currentHue, colorPickerPopup.currentSaturation, colorPickerPopup.currentValue, 1)
                        border.color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.15)
                        border.width: 1
                    }

                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 4

                        Text {
                            text: I18n.t("config.theme.hex_code", "Código Hex")
                            color: Theme.muted

                            font {
                                pixelSize: 10
                                bold: true
                                family: Theme.fontFamily
                            }

                        }

                        Rectangle {
                            Layout.fillWidth: true
                            height: 32
                            radius: 6
                            color: Qt.hsva(Theme.surface.hsvHue, Theme.surface.hsvSaturation, Theme.surface.hsvValue - 0.04, 1)
                            border.color: hexInputHover.hovered ? Theme.accent : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.1)
                            border.width: 1

                            HoverHandler {
                                id: hexInputHover
                            }

                            TextInput {
                                MouseArea {
                                    anchors.fill: parent
                                    acceptedButtons: Qt.RightButton
                                    onClicked: (mouse) => {
                                        if (mouse.button === Qt.RightButton) {
                                            sharedContextMenu.open(parent)
                                        }
                                    }
                                }
                                id: hexInputText

                                anchors.fill: parent
                                anchors.leftMargin: 10
                                anchors.rightMargin: 10
                                color: Theme.text
                                verticalAlignment: TextInput.AlignVCenter
                                selectByMouse: true
                                selectionColor: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.38)
                                selectedTextColor: Theme.text
                                onTextChanged: colorPickerPopup.updateFromHex(text)

                                font {
                                    pixelSize: 12
                                    family: Theme.fontFamilyMonospace
                                }

                                cursorDelegate: Component {
                                    Rectangle {
                                        width: 3
                                        radius: 1.5
                                        color: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.65)
                                    }

                                }

                            }

                            Behavior on border.color {
                                enabled: Theme.animationsEnabled

                                ColorAnimation {
                                    duration: 120
                                }

                            }

                        }

                    }

                }

                // Divider
                Rectangle {
                    Layout.fillWidth: true
                    height: 1
                    color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.08)
                }

                // Sliders Layout
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 12

                    // Hue Slider
                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 4

                        Text {
                            text: I18n.t("config.theme.hue", "Tono (Hue)")
                            color: Theme.muted

                            font {
                                pixelSize: 11
                                family: Theme.fontFamily
                            }

                        }

                        Item {
                            id: hueSliderTrack

                            height: 12
                            Layout.fillWidth: true

                            Rectangle {
                                anchors.fill: parent
                                radius: 6

                                gradient: Gradient {
                                    orientation: Gradient.Horizontal

                                    GradientStop {
                                        position: 0
                                        color: "#FF0000"
                                    }

                                    GradientStop {
                                        position: 0.17
                                        color: "#FFFF00"
                                    }

                                    GradientStop {
                                        position: 0.33
                                        color: "#00FF00"
                                    }

                                    GradientStop {
                                        position: 0.5
                                        color: "#00FFFF"
                                    }

                                    GradientStop {
                                        position: 0.67
                                        color: "#0000FF"
                                    }

                                    GradientStop {
                                        position: 0.83
                                        color: "#FF00FF"
                                    }

                                    GradientStop {
                                        position: 1
                                        color: "#FF0000"
                                    }

                                }

                            }

                            Rectangle {
                                x: colorPickerPopup.currentHue * (parent.width - width)
                                y: (parent.height - height) / 2
                                width: 18
                                height: 18
                                radius: 9
                                color: Qt.hsva(colorPickerPopup.currentHue, 1, 1, 1)
                                border.color: "#FFFFFF"
                                border.width: 2
                                layer.enabled: true

                                layer.effect: MultiEffect {
                                    shadowEnabled: true
                                    shadowColor: "#60000000"
                                    shadowBlur: 0.3
                                    shadowVerticalOffset: 1
                                }

                            }

                            MouseArea {
                                function updateValue(mouse) {
                                    var val = Math.max(0, Math.min(1, mouse.x / width));
                                    colorPickerPopup.currentHue = val;
                                    colorPickerPopup.updateFromHSV();
                                }

                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onPressed: updateValue(mouse)
                                onPositionChanged: {
                                    if (pressed) {
                                        updateValue(mouse);
                                    }
                                }
                            }

                        }

                    }

                    // Saturation Slider
                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 4

                        Text {
                            text: I18n.t("config.theme.saturation", "Saturación")
                            color: Theme.muted

                            font {
                                pixelSize: 11
                                family: Theme.fontFamily
                            }

                        }

                        Item {
                            id: satSliderTrack

                            height: 12
                            Layout.fillWidth: true

                            Rectangle {
                                anchors.fill: parent
                                radius: 6

                                gradient: Gradient {
                                    orientation: Gradient.Horizontal

                                    GradientStop {
                                        position: 0
                                        color: "#FFFFFF"
                                    }

                                    GradientStop {
                                        position: 1
                                        color: Qt.hsva(colorPickerPopup.currentHue, 1, 1, 1)
                                    }

                                }

                            }

                            Rectangle {
                                x: colorPickerPopup.currentSaturation * (parent.width - width)
                                y: (parent.height - height) / 2
                                width: 18
                                height: 18
                                radius: 9
                                color: Qt.hsva(colorPickerPopup.currentHue, colorPickerPopup.currentSaturation, 1, 1)
                                border.color: "#FFFFFF"
                                border.width: 2
                                layer.enabled: true

                                layer.effect: MultiEffect {
                                    shadowEnabled: true
                                    shadowColor: "#60000000"
                                    shadowBlur: 0.3
                                    shadowVerticalOffset: 1
                                }

                            }

                            MouseArea {
                                function updateValue(mouse) {
                                    var val = Math.max(0, Math.min(1, mouse.x / width));
                                    colorPickerPopup.currentSaturation = val;
                                    colorPickerPopup.updateFromHSV();
                                }

                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onPressed: updateValue(mouse)
                                onPositionChanged: {
                                    if (pressed) {
                                        updateValue(mouse);
                                    }
                                }
                            }

                        }

                    }

                    // Value/Brightness Slider
                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 4

                        Text {
                            text: I18n.t("config.theme.brightness", "Brillo")
                            color: Theme.muted

                            font {
                                pixelSize: 11
                                family: Theme.fontFamily
                            }

                        }

                        Item {
                            id: valSliderTrack

                            height: 12
                            Layout.fillWidth: true

                            Rectangle {
                                anchors.fill: parent
                                radius: 6

                                gradient: Gradient {
                                    orientation: Gradient.Horizontal

                                    GradientStop {
                                        position: 0
                                        color: "#000000"
                                    }

                                    GradientStop {
                                        position: 1
                                        color: Qt.hsva(colorPickerPopup.currentHue, colorPickerPopup.currentSaturation, 1, 1)
                                    }

                                }

                            }

                            Rectangle {
                                x: colorPickerPopup.currentValue * (parent.width - width)
                                y: (parent.height - height) / 2
                                width: 18
                                height: 18
                                radius: 9
                                color: Qt.hsva(colorPickerPopup.currentHue, colorPickerPopup.currentSaturation, colorPickerPopup.currentValue, 1)
                                border.color: "#FFFFFF"
                                border.width: 2
                                layer.enabled: true

                                layer.effect: MultiEffect {
                                    shadowEnabled: true
                                    shadowColor: "#60000000"
                                    shadowBlur: 0.3
                                    shadowVerticalOffset: 1
                                }

                            }

                            MouseArea {
                                function updateValue(mouse) {
                                    var val = Math.max(0, Math.min(1, mouse.x / width));
                                    colorPickerPopup.currentValue = val;
                                    colorPickerPopup.updateFromHSV();
                                }

                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onPressed: updateValue(mouse)
                                onPositionChanged: {
                                    if (pressed) {
                                        updateValue(mouse);
                                    }
                                }
                            }

                        }

                    }

                }

                Item {
                    Layout.fillWidth: true
                    height: 2
                }

                // Footer Button
                Rectangle {
                    Layout.fillWidth: true
                    height: 34
                    radius: 8
                    color: acceptHover.hovered ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue + 0.05, 1) : Theme.accent

                    HoverHandler {
                        id: acceptHover
                    }

                    Text {
                        anchors.centerIn: parent
                        text: I18n.t("config.theme.accept", "Aceptar")
                        color: "#FFFFFF"

                        font {
                            pixelSize: 12
                            bold: true
                            family: Theme.fontFamily
                        }

                    }

                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: colorPickerPopup.close()
                    }

                    Behavior on color {
                        enabled: Theme.animationsEnabled

                        ColorAnimation {
                            duration: 100
                        }

                    }

                }

            }

            layer.effect: MultiEffect {
                shadowEnabled: true
                shadowColor: "#80000000"
                shadowBlur: 0.6
                shadowVerticalOffset: 6
            }

        }

    }

    // Main scrollable container
    Flickable {
        anchors.fill: parent
        contentHeight: mainCol.implicitHeight + 24
        clip: true
        boundsBehavior: Flickable.StopAtBounds

        ColumnLayout {
            id: mainCol

            x: 10
            width: parent.width - 22
            spacing: 14

            // ── Header ────────────────────────────────────────────────────
            RowLayout {
                Layout.fillWidth: true
                Layout.topMargin: 2
                Layout.bottomMargin: 6
                spacing: 12

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 4

                    Text {
                        text: I18n.t("config.theme.title")
                        color: Theme.text

                        font {
                            pixelSize: 22
                            bold: true
                            family: Theme.fontFamilyDisplay
                        }

                    }

                    Text {
                        text: I18n.t("config.theme.subtitle")
                        color: Theme.muted

                        font {
                            pixelSize: 11
                            family: Theme.fontFamily
                        }

                    }

                }

                // Loading feedback
                RowLayout {
                    visible: ThemeConfig.applying
                    spacing: 6
                    Layout.rightMargin: 8

                    Image {
                        source: Theme.iconsPath + "loading.svg"
                        sourceSize: Qt.size(16, 16)
                        layer.enabled: true

                        NumberAnimation on rotation {
                            from: 0
                            to: 360
                            duration: 1000
                            loops: GamemodeService.gamemodeActive ? 0 : Animation.Infinite
                            running: ThemeConfig.applying
                        }

                        layer.effect: MultiEffect {
                            colorization: 1
                            colorizationColor: Theme.accent
                        }

                    }

                    Text {
                        text: I18n.t("config.theme.applying")
                        color: Theme.accent

                        font {
                            pixelSize: 12
                            bold: true
                            family: Theme.fontFamily
                        }

                    }

                }

            }

            // ── MAIN PALETTE SETTINGS ──────────────────────────────────────
            SectionLabel {
                label: I18n.t("config.theme.header_palette")
            }

            FormRow {
                title: I18n.t("config.theme.use_wallpaper_color")
                comment: I18n.t("config.theme.use_wallpaper_color_comment")

                FormSwitch {
                    checked: ThemeConfig.useWallpaperColor
                    onToggled: ThemeConfig.useWallpaperColor = !ThemeConfig.useWallpaperColor
                }

            }

            FormRow {
                visible: !ThemeConfig.useWallpaperColor
                title: I18n.t("config.theme.light_mode")
                comment: I18n.t("config.theme.light_mode_comment")

                FormSwitch {
                    checked: ThemeConfig.lightMode
                    onToggled: ThemeConfig.lightMode = !ThemeConfig.lightMode
                }

            }

            // ── SELECCIÓN DE PANTALLA FUENTE DE COLOR ─────────────────────
            ColumnLayout {
                visible: ThemeConfig.useWallpaperColor
                Layout.fillWidth: true
                spacing: 8

                Text {
                    text: I18n.t("config.theme.wallpaper_color_source", "Fuente de color del fondo")
                    color: Theme.text
                    font { pixelSize: 13; bold: true; family: Theme.fontFamily }
                }

                Text {
                    text: I18n.t("config.theme.wallpaper_color_source_comment", "Elige qué pantalla provee el wallpaper para generar la paleta de colores")
                    color: Theme.muted
                    font { pixelSize: 11; family: Theme.fontFamily }
                }

                Flow {
                    Layout.fillWidth: true
                    spacing: 8

                    // Tarjeta: Monitor Enfocado dinámico
                    Rectangle {
                        id: focusedCard
                        readonly property bool isSelected: ThemeConfig.wallpaperColorSource === "focused"

                        width: 140
                        height: 90
                        radius: 8
                        color: isSelected
                            ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.18)
                            : focusedMA.containsMouse ? Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.08) : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.04)
                        border.color: isSelected ? Theme.accent : "transparent"
                        border.width: isSelected ? 1 : 0

                        Behavior on color { enabled: Theme.animationsEnabled; ColorAnimation { duration: 120 } }
                        Behavior on border.color { enabled: Theme.animationsEnabled; ColorAnimation { duration: 120 } }

                        ColumnLayout {
                            anchors.fill: parent
                            anchors.margins: 8
                            spacing: 4

                            Image {
                                Layout.alignment: Qt.AlignHCenter
                                width: 24
                                height: 24
                                source: Theme.iconsPath + "monitor.svg"
                                sourceSize: Qt.size(24, 24)
                                layer.enabled: true
                                layer.effect: MultiEffect {
                                    colorization: 1
                                    colorizationColor: focusedCard.isSelected ? Theme.accent : Theme.text
                                }
                            }

                            Text {
                                text: I18n.t("config.theme.source_focused", "Monitor enfocado")
                                color: Theme.text
                                font { pixelSize: 11; bold: isSelected; family: Theme.fontFamily }
                                horizontalAlignment: Text.AlignHCenter
                                Layout.fillWidth: true
                                elide: Text.ElideRight
                            }

                            Text {
                                text: I18n.t("config.theme.source_auto", "Automático")
                                color: Theme.muted
                                font { pixelSize: 9; family: Theme.fontFamily }
                                horizontalAlignment: Text.AlignHCenter
                                Layout.fillWidth: true
                            }
                        }

                        MouseArea {
                            id: focusedMA
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: ThemeConfig.wallpaperColorSource = "focused"
                        }
                    }

                    // Tarjetas por cada monitor conectado
                    Repeater {
                        model: (typeof DisplaysState !== "undefined" && DisplaysState.monitors) ? DisplaysState.monitors : (Quickshell.screens || [])

                        delegate: Rectangle {
                            id: monSrcCard
                            required property var modelData
                            readonly property string mName: modelData.name || ""
                            readonly property bool isSelected: (ThemeConfig.wallpaperColorSource === mName) || (ThemeConfig.wallpaperColorSource === "primary" && (Quickshell.screens && Quickshell.screens.length > 0 && Quickshell.screens[0].name === mName))

                            // Resuelve el wallpaper para la miniatura
                            readonly property string wallPath: {
                                var wp = WallpaperConfig.getWallpaperForMonitor(mName);
                                if (wp) return "file://" + wp;
                                try {
                                    var raw = Quickshell.readFile(Quickshell.env("HOME") + "/.cache/qs-wallpaper/current_" + mName);
                                    if (raw && raw.trim() !== "") return "file://" + raw.trim();
                                } catch(e) {}
                                try {
                                    var gRaw = Quickshell.readFile(Quickshell.env("HOME") + "/.cache/qs-wallpaper/current");
                                    if (gRaw && gRaw.trim() !== "") return "file://" + gRaw.trim();
                                } catch(e) {}
                                return "";
                            }

                            width: 140
                            height: 90
                            radius: 8
                            color: isSelected
                                ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.18)
                                : monSrcMA.containsMouse ? Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.08) : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.04)
                            border.color: isSelected ? Theme.accent : "transparent"
                            border.width: isSelected ? 1 : 0

                            Behavior on color { enabled: Theme.animationsEnabled; ColorAnimation { duration: 120 } }
                            Behavior on border.color { enabled: Theme.animationsEnabled; ColorAnimation { duration: 120 } }

                            ColumnLayout {
                                anchors.fill: parent
                                anchors.margins: 6
                                spacing: 4

                                ClippingRectangle {
                                    Layout.fillWidth: true
                                    Layout.fillHeight: true
                                    radius: 4
                                    clip: true
                                    color: Qt.hsva(Theme.surface.hsvHue, Theme.surface.hsvSaturation, Theme.surface.hsvValue, 0.5)

                                    Image {
                                        anchors.fill: parent
                                        source: monSrcCard.wallPath
                                        fillMode: Image.PreserveAspectCrop
                                        smooth: true
                                        asynchronous: true
                                    }
                                }

                                RowLayout {
                                    Layout.fillWidth: true
                                    spacing: 4

                                    Image {
                                        width: 12; height: 12
                                        source: Theme.iconsPath + "monitor.svg"
                                        sourceSize: Qt.size(12, 12)
                                        layer.enabled: true
                                        layer.effect: MultiEffect {
                                            colorization: 1
                                            colorizationColor: monSrcCard.isSelected ? Theme.accent : Theme.text
                                        }
                                    }

                                    Text {
                                        text: monSrcCard.mName + (modelData.focused ? " •" : "")
                                        color: Theme.text
                                        font { pixelSize: 10; bold: isSelected; family: Theme.fontFamily }
                                        elide: Text.ElideRight
                                        Layout.fillWidth: true
                                    }
                                }
                            }

                            MouseArea {
                                id: monSrcMA
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: ThemeConfig.wallpaperColorSource = monSrcCard.mName
                            }
                        }
                    }
                }
            }

            ColumnLayout {
                visible: ThemeConfig.useWallpaperColor
                Layout.fillWidth: true
                spacing: 8

                Text {
                    text: I18n.t("config.theme.pywal_backend")
                    color: Theme.text

                    font {
                        pixelSize: 13
                        bold: true
                        family: Theme.fontFamily
                    }

                }

                Text {
                    text: I18n.t("config.theme.pywal_backend_comment")
                    color: Theme.muted

                    font {
                        pixelSize: 11
                        family: Theme.fontFamily
                    }

                }

                Item {
                    Layout.fillWidth: true
                    height: 4
                }

                SegmentedPicker {
                    currentValue: ThemeConfig.pywalBackend
                    options: {
                        var opts = [];
                        for (var i = 0; i < root.functionalBackends.length; i++) {
                            var b = root.functionalBackends[i];
                            opts.push({
                                "value": b,
                                "label": b
                            });
                        }
                        return opts;
                    }
                    onSelected: (val) => {
                        return ThemeConfig.pywalBackend = val;
                    }
                }

            }

            // ── PREDEFINED THEMES ───────────────────────────────────────────
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 8

                Text {
                    text: I18n.t("config.theme.custom_theme")
                    color: Theme.text

                    font {
                        pixelSize: 13
                        bold: true
                        family: Theme.fontFamily
                    }

                }

                Text {
                    text: I18n.t("config.theme.custom_theme_comment")
                    color: Theme.muted

                    font {
                        pixelSize: 11
                        family: Theme.fontFamily
                    }

                }

                Item {
                    Layout.fillWidth: true
                    height: 4
                }

                Flow {
                    id: themesFlow

                    Layout.fillWidth: true
                    Layout.leftMargin: 6
                    Layout.rightMargin: 6
                    spacing: 12

                    Repeater {
                        model: root.predefinedThemes

                        delegate: Rectangle {
                            id: themeCircle

                            required property var modelData
                            readonly property bool isSelected: !ThemeConfig.useWallpaperColor && ThemeConfig.activePreset === "" && ThemeConfig.customThemeName === modelData.id

                            width: 44
                            height: 44
                            radius: 8
                            color: isSelected ? Theme.accent : (hovCard.hovered ? Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.2) : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.08))
                            border.color: isSelected ? Theme.accent : (hovCard.hovered ? Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.4) : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.15))
                            border.width: isSelected ? 3 : 1
                            scale: isSelected ? 1.08 : (maCard.pressed ? 0.92 : 1)
                            opacity: ThemeConfig.useWallpaperColor ? 0.45 : 1
                            layer.enabled: ThemeConfig.useWallpaperColor

                            HoverHandler {
                                id: hovCard
                            }

                            ClippingRectangle {
                                anchors.fill: parent
                                anchors.margins: isSelected ? 4 : 1
                                radius: isSelected ? 5 : 7
                                color: "transparent"

                                Rectangle {
                                    anchors.fill: parent
                                    color: {
                                        var data = ThemeConfig.getPredefinedThemeColors(themeCircle.modelData.id, false);
                                        return data.colors.color1;
                                    }
                                }

                            }

                            MouseArea {
                                id: maCard

                                anchors.fill: parent
                                cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                                enabled: !ThemeConfig.useWallpaperColor
                                onClicked: {
                                    ThemeConfig.selectAndApplyTheme(themeCircle.modelData.id);
                                }
                            }

                            Behavior on color {
                                enabled: Theme.animationsEnabled

                                ColorAnimation {
                                    duration: 120
                                }

                            }

                            Behavior on border.color {
                                enabled: Theme.animationsEnabled

                                ColorAnimation {
                                    duration: 120
                                }

                            }

                            Behavior on scale {
                                enabled: Theme.animationsEnabled

                                NumberAnimation {
                                    duration: 100
                                    easing.type: Easing.OutCubic
                                }

                            }

                            Behavior on opacity {
                                enabled: Theme.animationsEnabled

                                NumberAnimation {
                                    duration: 150
                                }

                            }

                            layer.effect: MultiEffect {
                                saturation: -1
                            }

                        }

                    }

                }

            }

            // ── ADVANCED SECTION (Dropdown Collapsible) ─────────────────────
            Item {
                Layout.fillWidth: true
                height: 8
            }

            Rectangle {
                Layout.fillWidth: true
                implicitHeight: 40
                radius: 8
                color: hovAdv.containsMouse ? Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.03) : "transparent"
                border.color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.08)
                border.width: 1

                HoverHandler {
                    id: hovAdv
                }

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 12
                    anchors.rightMargin: 12

                    Text {
                        text: I18n.t("config.theme.advanced")
                        color: Theme.text

                        font {
                            pixelSize: 13
                            bold: true
                            family: Theme.fontFamily
                        }

                    }

                    Item {
                        Layout.fillWidth: true
                    }

                    Image {
                        source: Theme.iconsPath + "chevron-down.svg"
                        sourceSize: Qt.size(14, 14)
                        rotation: root.advancedOpen ? 180 : 0
                        layer.enabled: true

                        Behavior on rotation {
                            enabled: Theme.animationsEnabled

                            NumberAnimation {
                                duration: 180
                                easing.type: Easing.OutCubic
                            }

                        }

                        layer.effect: MultiEffect {
                            colorization: 1
                            colorizationColor: Theme.text
                        }

                    }

                }

                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.advancedOpen = !root.advancedOpen
                }

            }

            // 16 Custom Colors Editor
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 10
                visible: root.advancedOpen

                Item {
                    Layout.fillWidth: true
                    height: 4
                }

                GridLayout {
                    Layout.fillWidth: true
                    columns: 4
                    rowSpacing: 10
                    columnSpacing: 10

                    Repeater {
                        model: 16

                        delegate: Rectangle {
                            id: colorCell

                            required property int index
                            readonly property string colorKey: "color" + index

                            Layout.fillWidth: true
                            implicitHeight: 38
                            radius: 6
                            color: Qt.hsva(Theme.surface.hsvHue, Theme.surface.hsvSaturation, Theme.surface.hsvValue + 0.02, 1)
                            border.color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.08)
                            border.width: 1

                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: 8
                                anchors.rightMargin: 8
                                spacing: 6

                                // Label
                                Text {
                                    text: "C" + colorCell.index
                                    color: Theme.muted

                                    font {
                                        pixelSize: 10
                                        bold: true
                                        family: Theme.fontFamilyMonospace
                                    }

                                }

                                // Interactive Color Block
                                Rectangle {
                                    width: 20
                                    height: 20
                                    radius: 4
                                    color: ThemeConfig[colorCell.colorKey] || "#000000"
                                    border.color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.15)
                                    border.width: 1

                                    MouseArea {
                                        anchors.fill: parent
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: {
                                            colorPickerPopup.open(colorCell.colorKey);
                                        }
                                    }

                                }

                                // Hex Value Input
                                TextInput {
                                    MouseArea {
                                        anchors.fill: parent
                                        acceptedButtons: Qt.RightButton
                                        onClicked: (mouse) => {
                                            if (mouse.button === Qt.RightButton) {
                                                sharedContextMenu.open(parent)
                                            }
                                        }
                                    }
                                    id: hexInput

                                    Layout.fillWidth: true
                                    color: Theme.text
                                    text: ThemeConfig[colorCell.colorKey] || ""
                                    verticalAlignment: TextInput.AlignVCenter
                                    clip: true
                                    selectByMouse: true
                                    selectionColor: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.38)
                                    selectedTextColor: Theme.text
                                    onEditingFinished: {
                                        var cleanText = text.trim();
                                        // Simple hex check
                                        if (/^#[0-9A-Fa-f]{6}$/.test(cleanText))
                                            ThemeConfig[colorCell.colorKey] = cleanText;
                                        else
                                            text = ThemeConfig[colorCell.colorKey];
                                    }

                                    font {
                                        pixelSize: 11
                                        family: Theme.fontFamilyMonospace
                                    }

                                    // Keep text in sync with external updates (like theme presets)
                                    Connections {
                                        function onColor0Changed() {
                                            if (colorCell.index === 0)
                                                hexInput.text = ThemeConfig.color0;

                                        }

                                        function onColor1Changed() {
                                            if (colorCell.index === 1)
                                                hexInput.text = ThemeConfig.color1;

                                        }

                                        function onColor2Changed() {
                                            if (colorCell.index === 2)
                                                hexInput.text = ThemeConfig.color2;

                                        }

                                        function onColor3Changed() {
                                            if (colorCell.index === 3)
                                                hexInput.text = ThemeConfig.color3;

                                        }

                                        function onColor4Changed() {
                                            if (colorCell.index === 4)
                                                hexInput.text = ThemeConfig.color4;

                                        }

                                        function onColor5Changed() {
                                            if (colorCell.index === 5)
                                                hexInput.text = ThemeConfig.color5;

                                        }

                                        function onColor6Changed() {
                                            if (colorCell.index === 6)
                                                hexInput.text = ThemeConfig.color6;

                                        }

                                        function onColor7Changed() {
                                            if (colorCell.index === 7)
                                                hexInput.text = ThemeConfig.color7;

                                        }

                                        function onColor8Changed() {
                                            if (colorCell.index === 8)
                                                hexInput.text = ThemeConfig.color8;

                                        }

                                        function onColor9Changed() {
                                            if (colorCell.index === 9)
                                                hexInput.text = ThemeConfig.color9;

                                        }

                                        function onColor10Changed() {
                                            if (colorCell.index === 10)
                                                hexInput.text = ThemeConfig.color10;

                                        }

                                        function onColor11Changed() {
                                            if (colorCell.index === 11)
                                                hexInput.text = ThemeConfig.color11;

                                        }

                                        function onColor12Changed() {
                                            if (colorCell.index === 12)
                                                hexInput.text = ThemeConfig.color12;

                                        }

                                        function onColor13Changed() {
                                            if (colorCell.index === 13)
                                                hexInput.text = ThemeConfig.color13;

                                        }

                                        function onColor14Changed() {
                                            if (colorCell.index === 14)
                                                hexInput.text = ThemeConfig.color14;

                                        }

                                        function onColor15Changed() {
                                            if (colorCell.index === 15)
                                                hexInput.text = ThemeConfig.color15;

                                        }

                                        target: ThemeConfig
                                    }

                                    cursorDelegate: Component {
                                        Rectangle {
                                            width: 3
                                            radius: 1.5
                                            color: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.65)
                                        }

                                    }

                                }

                            }

                        }

                    }

                }

                Item {
                    Layout.fillWidth: true
                    height: 10
                }

                // Presets Section
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 10
                    opacity: ThemeConfig.useWallpaperColor ? 0.45 : 1
                    enabled: !ThemeConfig.useWallpaperColor

                    // Presets Section Header
                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 10

                        Text {
                            text: I18n.t("config.theme.custom_presets", "Presets Personalizados")
                            color: Theme.text

                            font {
                                pixelSize: 12
                                bold: true
                                family: Theme.fontFamily
                            }

                        }

                        Rectangle {
                            Layout.fillWidth: true
                            height: 1
                            color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.08)
                        }

                    }

                    // Preset Save Input and Button
                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 10

                        Rectangle {
                            Layout.fillWidth: true
                            implicitHeight: 36
                            radius: 6
                            color: Qt.hsva(Theme.surface.hsvHue, Theme.surface.hsvSaturation, Theme.surface.hsvValue + 0.02, 1)
                            border.color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.08)
                            border.width: 1

                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: 10
                                anchors.rightMargin: 10
                                spacing: 8

                                Image {
                                    source: Theme.iconsPath + "edit.svg" || ""
                                    sourceSize: Qt.size(14, 14)
                                    visible: source !== ""
                                    layer.enabled: true

                                    layer.effect: MultiEffect {
                                        colorization: 1
                                        colorizationColor: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.5)
                                    }

                                }

                                TextInput {
                                    MouseArea {
                                        anchors.fill: parent
                                        acceptedButtons: Qt.RightButton
                                        onClicked: (mouse) => {
                                            if (mouse.button === Qt.RightButton) {
                                                sharedContextMenu.open(parent)
                                            }
                                        }
                                    }
                                    id: presetNameInput

                                    Layout.fillWidth: true
                                    color: Theme.text
                                    verticalAlignment: TextInput.AlignVCenter
                                    clip: true
                                    selectByMouse: true
                                    selectionColor: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.38)
                                    selectedTextColor: Theme.text

                                    font {
                                        pixelSize: 12
                                        family: Theme.fontFamily
                                    }

                                    Text {
                                        text: I18n.t("config.theme.new_preset_placeholder", "Nombre del nuevo preset...")
                                        color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.4)
                                        font: parent.font
                                        visible: parent.text.length === 0
                                        verticalAlignment: parent.verticalAlignment
                                        anchors.fill: parent
                                    }

                                    cursorDelegate: Component {
                                        Rectangle {
                                            width: 3
                                            radius: 1.5
                                            color: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.65)
                                        }

                                    }

                                }

                            }

                        }

                        // Save Button
                        Rectangle {
                            id: saveBtn

                            implicitWidth: 80
                            implicitHeight: 36
                            radius: 6
                            color: hovSave.hovered ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue - 0.05, 1) : Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 1)

                            Text {
                                anchors.centerIn: parent
                                text: I18n.t("config.theme.save", "Guardar")
                                color: Theme.accentText || "#ffffff"

                                font {
                                    pixelSize: 12
                                    bold: true
                                    family: Theme.fontFamily
                                }

                            }

                            HoverHandler {
                                id: hovSave
                            }

                            MouseArea {
                                anchors.fill: parent
                                cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                                enabled: presetNameInput.text.trim() !== ""
                                onClicked: {
                                    var name = presetNameInput.text.trim();
                                    if (name !== "") {
                                        ThemeConfig.saveCustomPreset(name);
                                        presetNameInput.text = "";
                                        refreshTimer.restart();
                                    }
                                }
                            }

                            Behavior on color {
                                enabled: Theme.animationsEnabled

                                ColorAnimation {
                                    duration: 150
                                }

                            }

                        }

                        // Delete Active Preset Button
                        Rectangle {
                            id: deleteBtn

                            implicitWidth: (ThemeConfig.activePreset !== "") ? 80 : 0
                            implicitHeight: 36
                            radius: 6
                            color: hovDelete.hovered ? "#d32f2f" : "#f44336"
                            clip: true
                            visible: implicitWidth > 0.1

                            Text {
                                anchors.centerIn: parent
                                text: I18n.t("config.theme.delete", "Eliminar")
                                color: "#ffffff"
                                opacity: deleteBtn.implicitWidth > 40 ? 1 : 0

                                font {
                                    pixelSize: 12
                                    bold: true
                                    family: Theme.fontFamily
                                }

                                Behavior on opacity {
                                    enabled: Theme.animationsEnabled

                                    NumberAnimation {
                                        duration: 100
                                    }

                                }

                            }

                            HoverHandler {
                                id: hovDelete
                            }

                            MouseArea {
                                anchors.fill: parent
                                cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                                enabled: deleteBtn.implicitWidth > 70
                                onClicked: {
                                    deletePresetProc.presetToDelete = ThemeConfig.activePreset;
                                    deletePresetProc.running = false;
                                    deletePresetProc.running = true;
                                }
                            }

                            Behavior on color {
                                enabled: Theme.animationsEnabled

                                ColorAnimation {
                                    duration: 150
                                }

                            }

                            Behavior on implicitWidth {
                                enabled: Theme.animationsEnabled

                                NumberAnimation {
                                    duration: 200
                                    easing.type: Easing.OutCubic
                                }

                            }

                        }

                    }

                    // Preset Tags list
                    Flow {
                        Layout.fillWidth: true
                        spacing: 8

                        Repeater {
                            model: root.customPresets

                            delegate: Rectangle {
                                id: presetTag

                                required property string modelData
                                readonly property bool active: !ThemeConfig.useWallpaperColor && ThemeConfig.activePreset === modelData

                                implicitWidth: tagText.implicitWidth + 42
                                implicitHeight: 30
                                radius: 8
                                color: maTag.pressed ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Math.min(1, Theme.accent.hsvValue + 0.18), active ? 0.65 : 0.35) : hovTag.hovered ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, active ? 0.42 : 0.2) : Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, active ? 0.28 : 0.08)
                                scale: maTag.pressed ? 0.94 : 1

                                HoverHandler {
                                    id: hovTag
                                }

                                Text {
                                    id: tagText

                                    anchors.centerIn: parent
                                    text: modelData
                                    color: presetTag.active ? Theme.accent : Theme.muted

                                    font {
                                        pixelSize: 12
                                        bold: presetTag.active
                                        family: Theme.fontFamily
                                    }

                                }

                                // Delete (X) button
                                Item {
                                    id: deleteBtnContainer

                                    width: 14
                                    height: 14
                                    anchors.right: parent.right
                                    anchors.rightMargin: 8
                                    anchors.verticalCenter: parent.verticalCenter
                                    opacity: hovTag.hovered ? 1 : 0
                                    visible: opacity > 0.01

                                    Image {
                                        anchors.centerIn: parent
                                        source: Theme.iconsPath + "x.svg" || ""
                                        sourceSize: Qt.size(10, 10)
                                        layer.enabled: true

                                        layer.effect: MultiEffect {
                                            colorization: 1
                                            colorizationColor: Theme.red || "#ff3333"
                                        }

                                    }

                                    MouseArea {
                                        anchors.fill: parent
                                        cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                                        enabled: hovTag.hovered
                                        onClicked: {
                                            deletePresetProc.presetToDelete = modelData;
                                            deletePresetProc.running = false;
                                            deletePresetProc.running = true;
                                        }
                                    }

                                    Behavior on opacity {
                                        enabled: Theme.animationsEnabled

                                        NumberAnimation {
                                            duration: 100
                                        }

                                    }

                                }

                                MouseArea {
                                    id: maTag

                                    anchors.fill: parent
                                    acceptedButtons: Qt.LeftButton
                                    cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                                    enabled: !ThemeConfig.useWallpaperColor
                                    onClicked: {
                                        ThemeConfig.useWallpaperColor = false;
                                        ThemeConfig.loadCustomPreset(modelData);
                                    }
                                }

                                Behavior on color {
                                    enabled: Theme.animationsEnabled

                                    ColorAnimation {
                                        duration: 80
                                    }

                                }

                                Behavior on scale {
                                    enabled: Theme.animationsEnabled

                                    NumberAnimation {
                                        duration: 80
                                        easing.type: Easing.OutCubic
                                    }

                                }

                            }

                        }

                    }

                    Behavior on opacity {
                        enabled: Theme.animationsEnabled

                        NumberAnimation {
                            duration: 150
                        }

                    }

                }

            }

        }
        ScrollBar.vertical: ScrollBar {
            policy: ScrollBar.AsNeeded
            visible: !Theme.hideScrollbars && (size < 1)

            contentItem: Rectangle {
                implicitWidth: 4
                radius: 2
                color: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.45)
            }

        }

    }

    // Local components matching the rest of the Config App
    component SectionLabel: ColumnLayout {
        id: secLbl

        property string label: ""

        Layout.fillWidth: true
        spacing: 0

        Item {
            Layout.fillWidth: true
            height: 8
        }

        Text {
            text: secLbl.label
            color: Theme.accent

            font {
                pixelSize: 11
                bold: true
                family: Theme.fontFamily
                capitalization: Font.AllUppercase
                letterSpacing: 1.2
            }

        }

        Rectangle {
            Layout.fillWidth: true
            height: 1
            color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.08)
        }

        Item {
            Layout.fillWidth: true
            height: 4
        }

    }

    component FormRow: Rectangle {
        id: row

        property string title: ""
        property string comment: ""
        property bool active: true
        default property alias content: rowContent.data

        Layout.fillWidth: true
        implicitHeight: comment !== "" ? 54 : 44
        radius: 8
        color: "transparent"
        border.color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.06)
        border.width: 1
        opacity: active ? 1 : 0.45

        RowLayout {
            anchors.fill: parent
            anchors.leftMargin: 12
            anchors.rightMargin: 12
            spacing: 10

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 2

                Text {
                    text: row.title
                    color: Theme.text

                    font {
                        pixelSize: 13
                        family: Theme.fontFamily
                    }

                }

                Text {
                    visible: row.comment !== ""
                    text: row.comment
                    color: Theme.muted
                    elide: Text.ElideRight
                    Layout.fillWidth: true

                    font {
                        pixelSize: 11
                        family: Theme.fontFamily
                    }

                }

            }

            RowLayout {
                id: rowContent

                Layout.alignment: Qt.AlignRight | Qt.AlignVCenter
                spacing: 8
            }

        }

    }

    component FormSwitch: Rectangle {
        id: sw

        property bool checked: false
        property bool enabled: true

        signal toggled()

        width: 38
        height: 20
        radius: 10
        color: sw.checked ? Qt.hsva(Theme.success.hsvHue, Theme.success.hsvSaturation, Theme.success.hsvValue, 0.75) : Qt.hsva(Theme.muted.hsvHue, Theme.muted.hsvSaturation, Theme.muted.hsvValue, 0.4)

        Rectangle {
            width: 14
            height: 14
            radius: 7
            color: Theme.text
            anchors.verticalCenter: parent.verticalCenter
            x: sw.checked ? parent.width - width - 3 : 3

            Behavior on x {
                enabled: Theme.animationsEnabled

                NumberAnimation {
                    duration: 200
                    easing.type: Easing.OutCubic
                }

            }

        }

        MouseArea {
            anchors.fill: parent
            cursorShape: sw.enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
            enabled: sw.enabled
            onClicked: sw.toggled()
        }

        Behavior on color {
            enabled: Theme.animationsEnabled

            ColorAnimation {
                duration: 200
            }

        }

    }

    component SegmentedPicker: Rectangle {
        id: picker

        property var options: []
        property string currentValue: ""
        property bool active: true
        property var supportedList: []
        property var segmentRefs: []
        readonly property int activeIndex: {
            for (var i = 0; i < options.length; i++) {
                if (options[i].value === currentValue)
                    return i;

            }
            return -1;
        }
        property bool isLoaded: false

        signal selected(string value)

        Layout.fillWidth: true
        implicitHeight: 32
        radius: 10
        color: Qt.hsva(Theme.surface.hsvHue, Theme.surface.hsvSaturation, Theme.surface.hsvValue + 0.04, 1)
        border.color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.08)
        border.width: 1
        clip: true
        Component.onCompleted: {
            Qt.callLater(function() {
                picker.isLoaded = true;
            });
        }

        Rectangle {
            id: activeIndicator

            readonly property var activeRef: picker.segmentRefs[picker.activeIndex] ?? null
            // Coordenadas ideales animadas con SpringAnimation
            property real idealX: activeRef ? activeRef.x + enumRow.x : 2
            property real idealWidth: activeRef ? activeRef.width : 0
            // Clamping para simular aplastamiento (squash) contra las paredes laterales
            readonly property real leftBound: 2
            readonly property real rightBound: Math.max(leftBound, parent ? parent.width - 2 : 2)
            readonly property real visualLeft: Math.max(leftBound, idealX)
            readonly property real visualRight: Math.min(rightBound, idealX + idealWidth)

            z: 1
            height: parent.height - 4
            radius: 8
            anchors.verticalCenter: parent.verticalCenter
            color: picker.active ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.14) : Qt.hsva(Theme.muted.hsvHue, Theme.muted.hsvSaturation, Theme.muted.hsvValue, 0.08)
            border.color: picker.active ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.25) : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.1)
            border.width: 1
            x: visualLeft
            width: Math.max(0, visualRight - visualLeft)

            Behavior on idealX {
                enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive && picker.isLoaded

                SpringAnimation {
                    spring: 4.5
                    damping: 0.35
                    mass: 0.65
                    epsilon: 0.25
                }

            }

            Behavior on idealWidth {
                enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive && picker.isLoaded

                SpringAnimation {
                    spring: 4.5
                    damping: 0.35
                    mass: 0.65
                    epsilon: 0.25
                }

            }

        }

        RowLayout {
            id: enumRow

            anchors.fill: parent
            anchors.margins: 2
            spacing: 4

            Repeater {
                model: picker.options

                delegate: Rectangle {
                    id: segmentBtn

                    required property var modelData
                    required property int index
                    readonly property bool selected: modelData.value === picker.currentValue
                    readonly property bool isSupported: picker.supportedList.length === 0 || picker.supportedList.indexOf(modelData.value) !== -1

                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    color: "transparent"
                    Component.onCompleted: {
                        var refs = picker.segmentRefs.slice();
                        refs[index] = segmentBtn;
                        picker.segmentRefs = refs;
                    }
                    Component.onDestruction: {
                        var refs = picker.segmentRefs.slice();
                        if (refs[index] === segmentBtn)
                            refs[index] = null;

                        picker.segmentRefs = refs;
                    }
                    // Borde rojo sutil si no está soportado
                    border.color: !isSupported ? Qt.hsva(Theme.danger.hsvHue, Theme.danger.hsvSaturation, Theme.danger.hsvValue, 0.25) : "transparent"
                    border.width: !isSupported ? 1 : 0
                    radius: 6
                    opacity: !isSupported ? 0.35 : 1

                    Item {
                        id: segmentTextClip

                        readonly property bool overflows: segmentLbl.implicitWidth > width
                        readonly property real gap: 24
                        readonly property real stride: segmentLbl.implicitWidth + gap
                        property real offset: 0

                        height: parent.height
                        clip: true

                        anchors {
                            left: parent.left
                            right: parent.right
                            verticalCenter: parent.verticalCenter
                            leftMargin: 6
                            rightMargin: 6
                        }

                        Text {
                            id: segmentLbl

                            x: segmentTextClip.overflows ? segmentTextClip.offset : (parent.width - implicitWidth) / 2
                            anchors.verticalCenter: parent.verticalCenter
                            text: modelData.label
                            color: segmentBtn.selected ? Theme.accent : Theme.muted
                            onTextChanged: segmentTextClip.offset = 0

                            font {
                                pixelSize: 11
                                bold: segmentBtn.selected
                                family: Theme.fontFamily
                            }

                            Behavior on color {
                                enabled: Theme.animationsEnabled

                                ColorAnimation {
                                    duration: 120
                                }

                            }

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
                            running: segmentTextClip.overflows
                            loops: GamemodeService.gamemodeActive ? 0 : Animation.Infinite

                            PauseAnimation {
                                duration: 1500
                            }

                            NumberAnimation {
                                from: 0
                                to: -segmentTextClip.stride
                                duration: segmentTextClip.stride * 16
                                easing.type: Easing.Linear
                            }

                        }

                    }

                    MouseArea {
                        anchors.fill: parent
                        cursorShape: (picker.active && isSupported) ? Qt.PointingHandCursor : Qt.ArrowCursor
                        enabled: picker.active && isSupported
                        onClicked: {
                            picker.selected(modelData.value);
                        }
                    }

                }

            }

        }

    }

    ContextMenu {
        id: sharedContextMenu
    }
}
