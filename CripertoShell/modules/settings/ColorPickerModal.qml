// ColorPickerModal.qml — selector de color HSV 2D + sliders con píldora vertical.
// Reutilizable desde SchemaForm.qml y vistas custom (ThemeManager.qml).

import "."
import CripertoShell 1.0
import QtQuick
import QtQuick.Controls
import QtQuick.Effects
import QtQuick.Layouts
import Quickshell
import Quickshell.Widgets

Item {
    id: root

    property string modalTitle: I18n.t("config.theme.edit_color", "Editar Color")
    property real currentHue: 0
    property real currentSaturation: 0
    property real currentValue: 0
    property real currentAlpha: 1.0
    property bool alphaEnabled: false
    property bool _syncing: false

    signal colorSelected(string hex)
    signal closed()

    function _safeHue(c) {
        return (c && c.hsvHue >= 0) ? c.hsvHue : 0;
    }

    function _toHexColor(c, withAlpha) {
        if (!withAlpha) {
            var r = Math.round(c.r * 255).toString(16).padStart(2, "0");
            var g = Math.round(c.g * 255).toString(16).padStart(2, "0");
            var b = Math.round(c.b * 255).toString(16).padStart(2, "0");
            return ("#" + r + g + b).toLowerCase();
        }
        var a = Math.round(c.a * 255).toString(16).padStart(2, "0");
        var r8 = Math.round(c.r * 255).toString(16).padStart(2, "0");
        var g8 = Math.round(c.g * 255).toString(16).padStart(2, "0");
        var b8 = Math.round(c.b * 255).toString(16).padStart(2, "0");
        return ("#" + a + r8 + g8 + b8).toLowerCase();
    }

    function openColor(titleText, initialHex, useAlpha) {
        modalTitle = titleText || I18n.t("config.theme.edit_color", "Editar Color");
        alphaEnabled = !!useAlpha;
        var fallback = alphaEnabled ? "#ffffffff" : "#ffffff";
        var hex = (initialHex && String(initialHex).trim() !== "") ? String(initialHex).trim() : fallback;
        var c = Qt.color(hex);
        if (!c || !c.valid) {
            hex = fallback;
            c = Qt.color(hex);
        }

        _syncing = true;
        currentHue = c.hsvHue !== -1 ? c.hsvHue : 0;
        currentSaturation = c.hsvSaturation;
        currentValue = c.hsvValue;
        currentAlpha = c.a !== undefined ? c.a : 1.0;
        hexInputText.text = hex;
        hexInputText.focus = false;
        _syncing = false;

        visible = true;
        root.forceActiveFocus();
    }

    function close() {
        if (!visible)
            return;
        hexInputText.focus = false;
        visible = false;
        closed();
    }

    function updateFromHSV() {
        if (_syncing)
            return;

        _syncing = true;
        var c = Qt.hsva(currentHue, currentSaturation, currentValue, alphaEnabled ? currentAlpha : 1);
        var hex = _toHexColor(c, alphaEnabled);
        hexInputText.text = hex;
        _syncing = false;
        colorSelected(hex);
    }

    function updateFromHex(hex) {
        if (_syncing)
            return;

        var clean = String(hex).trim();
        var validHex = clean.match(/^#[0-9A-Fa-f]{6}$/) || (alphaEnabled && clean.match(/^#[0-9A-Fa-f]{8}$/));
        if (!validHex)
            return;

        var c = Qt.color(clean);
        if (!c || !c.valid)
            return;

        _syncing = true;
        currentHue = c.hsvHue !== -1 ? c.hsvHue : 0;
        currentSaturation = c.hsvSaturation;
        currentValue = c.hsvValue;
        if (alphaEnabled && c.a !== undefined)
            currentAlpha = c.a;
        _syncing = false;
        colorSelected(clean.toLowerCase());
    }

    visible: false
    focus: visible
    Keys.onEscapePressed: root.close()

    // Slider reutilizable con track degradado y píldora vertical
    component ColorSlider: ColumnLayout {
        id: sliderRoot

        property string label: ""
        property string valueText: ""
        property real value: 0
        property bool isHue: false
        property bool isAlpha: false
        property color startColor: "#000000"
        property color endColor: "#FFFFFF"
        property color knobColor: "#FFFFFF"

        signal sliderMoved(real newValue)

        Layout.fillWidth: true
        spacing: 5

        RowLayout {
            Layout.fillWidth: true

            Text {
                text: sliderRoot.label
                color: Theme.muted
                Layout.fillWidth: true

                font {
                    pixelSize: Theme.fontSizeBodySecondary
                    family: Theme.fontFamily
                }
            }

            Text {
                visible: sliderRoot.valueText !== ""
                text: sliderRoot.valueText
                color: Theme.accent

                font {
                    pixelSize: Theme.fontSizeSmall
                    bold: true
                    family: Theme.fontFamilyMonospace
                }
            }
        }

        Item {
            id: trackArea

            height: 20
            Layout.fillWidth: true

            // Fondo base neutro (visible para canal alpha)
            Rectangle {
                visible: sliderRoot.isAlpha
                anchors.verticalCenter: parent.verticalCenter
                anchors.left: parent.left
                anchors.right: parent.right
                height: 12
                radius: 6
                color: Qt.hsva(root._safeHue(Theme.muted), Theme.muted.hsvSaturation, Theme.muted.hsvValue, 0.25)
            }

            // Track arcoíris para Tono (Hue)
            Rectangle {
                visible: sliderRoot.isHue
                anchors.verticalCenter: parent.verticalCenter
                anchors.left: parent.left
                anchors.right: parent.right
                height: 12
                radius: 6
                border.width: 1
                border.color: (sliderHover.hovered || sliderMouse.pressed)
                    ? Qt.hsva(root._safeHue(Theme.accent), Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.55)
                    : Qt.hsva(root._safeHue(Theme.text), Theme.text.hsvSaturation, Theme.text.hsvValue, 0.10)

                gradient: Gradient {
                    orientation: Gradient.Horizontal
                    GradientStop { position: 0.00; color: "#FF0000" }
                    GradientStop { position: 0.17; color: "#FFFF00" }
                    GradientStop { position: 0.33; color: "#00FF00" }
                    GradientStop { position: 0.50; color: "#00FFFF" }
                    GradientStop { position: 0.67; color: "#0000FF" }
                    GradientStop { position: 0.83; color: "#FF00FF" }
                    GradientStop { position: 1.00; color: "#FF0000" }
                }

                Behavior on border.color {
                    enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                    ColorAnimation { duration: 100 }
                }
            }

            // Track lineal de 2 paradas para Saturación / Brillo / Alpha
            Rectangle {
                visible: !sliderRoot.isHue
                anchors.verticalCenter: parent.verticalCenter
                anchors.left: parent.left
                anchors.right: parent.right
                height: 12
                radius: 6
                border.width: 1
                border.color: (sliderHover.hovered || sliderMouse.pressed)
                    ? Qt.hsva(root._safeHue(Theme.accent), Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.55)
                    : Qt.hsva(root._safeHue(Theme.text), Theme.text.hsvSaturation, Theme.text.hsvValue, 0.10)

                gradient: Gradient {
                    orientation: Gradient.Horizontal
                    GradientStop { position: 0.0; color: sliderRoot.startColor }
                    GradientStop { position: 1.0; color: sliderRoot.endColor }
                }

                Behavior on border.color {
                    enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                    ColorAnimation { duration: 100 }
                }
            }

            // Píldora vertical (coherente con el resto del setup)
            Rectangle {
                id: pillKnob

                width: 9
                height: 20
                radius: 4.5
                anchors.verticalCenter: parent.verticalCenter
                x: Math.max(0, Math.min(1, sliderRoot.value)) * Math.max(0, trackArea.width - width)
                color: sliderRoot.knobColor
                border.color: "#FFFFFF"
                border.width: 2
                scale: sliderMouse.pressed ? 1.22 : (sliderHover.hovered ? 1.12 : 1.0)
                layer.enabled: true

                layer.effect: MultiEffect {
                    shadowEnabled: true
                    shadowColor: "#70000000"
                    shadowBlur: 0.35
                    shadowVerticalOffset: 1
                }

                Behavior on scale {
                    enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                    NumberAnimation { duration: 100; easing.type: Easing.OutCubic }
                }
            }

            HoverHandler {
                id: sliderHover
            }

            MouseArea {
                id: sliderMouse

                function updateValue(mouse) {
                    var usable = Math.max(1, width - pillKnob.width);
                    var clamped = Math.max(0, Math.min(1, (mouse.x - pillKnob.width / 2) / usable));
                    sliderRoot.sliderMoved(clamped);
                }

                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                onPressed: (mouse) => updateValue(mouse)
                onPositionChanged: (mouse) => {
                    if (pressed)
                        updateValue(mouse);
                }
            }
        }
    }

    // Backdrop transparente (el desenfoque ocurre sobre el contenido subyacente)
    MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.AllButtons
        hoverEnabled: true
        onWheel: (wheel) => { wheel.accepted = true; }
        onClicked: root.close()
    }

    // Tarjeta flotante centrada
    Rectangle {
        id: pickerCard

        anchors.centerIn: parent
        width: Math.min(320, Math.max(240, parent.width - 24))
        height: cardCol.implicitHeight + 32
        radius: 16
        color: Qt.hsva(root._safeHue(Theme.surface), Theme.surface.hsvSaturation, Math.min(1, Theme.surface.hsvValue + 0.02), 0.96)
        border.color: Qt.hsva(root._safeHue(Theme.text), Theme.text.hsvSaturation, Theme.text.hsvValue, 0.12)
        border.width: 1
        layer.enabled: true

        // Consumir clics y scroll dentro de la tarjeta
        MouseArea {
            anchors.fill: parent
            acceptedButtons: Qt.AllButtons
            onWheel: (wheel) => { wheel.accepted = true; }
        }

        ColumnLayout {
            id: cardCol

            anchors {
                top: parent.top
                left: parent.left
                right: parent.right
                margins: 16
            }
            spacing: 12

            // Cabecera: Título + Botón de Cerrar
            RowLayout {
                Layout.fillWidth: true
                spacing: 8

                Text {
                    text: root.modalTitle
                    color: Theme.text
                    elide: Text.ElideRight
                    Layout.fillWidth: true

                    font {
                        pixelSize: Theme.fontSizeTitle
                        bold: true
                        family: Theme.fontFamily
                    }
                }

                Rectangle {
                    id: closeBtn

                    width: 30
                    height: 30
                    radius: 15
                    color: closeMa.pressed
                        ? Qt.hsva(root._safeHue(Theme.accent), Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.30)
                        : closeHover.hovered
                            ? Qt.hsva(root._safeHue(Theme.accent), Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.16)
                            : "transparent"
                    scale: closeMa.pressed ? 0.92 : 1.0

                    HoverHandler {
                        id: closeHover
                    }

                    Image {
                        anchors.centerIn: parent
                        source: Theme.iconsPath + "close.svg"
                        sourceSize: Qt.size(18, 18)
                        layer.enabled: true

                        layer.effect: MultiEffect {
                            colorization: 1
                            colorizationColor: closeHover.hovered ? Theme.accent : Theme.text
                        }
                    }

                    MouseArea {
                        id: closeMa

                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.close()
                    }

                    Behavior on color {
                        enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                        ColorAnimation { duration: 100 }
                    }

                    Behavior on scale {
                        enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                        NumberAnimation { duration: 100; easing.type: Easing.OutCubic }
                    }
                }
            }

            // Área 2D Saturación / Brillo (S horizontal, V vertical)
            Item {
                id: svContainer

                Layout.fillWidth: true
                Layout.preferredHeight: root.alphaEnabled ? 112 : 136

                ClippingRectangle {
                    id: svClip

                    anchors.fill: parent
                    radius: 10
                    color: Qt.hsva(root.currentHue, 1, 1, 1)

                    // Saturación: Blanco (izq) -> Transparente (der)
                    Rectangle {
                        anchors.fill: parent

                        gradient: Gradient {
                            orientation: Gradient.Horizontal
                            GradientStop { position: 0.0; color: "#FFFFFFFF" }
                            GradientStop { position: 1.0; color: "#00FFFFFF" }
                        }
                    }

                    // Brillo: Transparente (arriba) -> Negro (abajo)
                    Rectangle {
                        anchors.fill: parent

                        gradient: Gradient {
                            orientation: Gradient.Vertical
                            GradientStop { position: 0.0; color: "#00000000" }
                            GradientStop { position: 1.0; color: "#FF000000" }
                        }
                    }
                }

                // Borde interactivo estilo GTK/Qt al hacer hover o arrastrar
                Rectangle {
                    anchors.fill: parent
                    radius: 10
                    color: "transparent"
                    border.width: 1
                    border.color: (svMouse.containsMouse || svMouse.pressed)
                        ? Theme.accent
                        : Qt.hsva(root._safeHue(Theme.text), Theme.text.hsvSaturation, Theme.text.hsvValue, 0.12)

                    Behavior on border.color {
                        enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                        ColorAnimation { duration: 100 }
                    }
                }

                // Indicador 2D de selección
                Rectangle {
                    id: svKnob

                    width: 12
                    height: 12
                    radius: 6
                    x: root.currentSaturation * svContainer.width - width / 2
                    y: (1.0 - root.currentValue) * svContainer.height - height / 2
                    color: Qt.hsva(root.currentHue, root.currentSaturation, root.currentValue, 1)
                    border.color: (svMouse.containsMouse || svMouse.pressed) ? Theme.accent : "#FFFFFF"
                    border.width: 1.5
                    scale: svMouse.pressed ? 1.25 : (svMouse.containsMouse ? 1.12 : 1.0)
                    layer.enabled: true

                    layer.effect: MultiEffect {
                        shadowEnabled: true
                        shadowColor: "#80000000"
                        shadowBlur: 0.35
                        shadowVerticalOffset: 1
                    }

                    Behavior on scale {
                        enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                        NumberAnimation { duration: 100; easing.type: Easing.OutCubic }
                    }

                    Behavior on border.color {
                        enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                        ColorAnimation { duration: 100 }
                    }
                }

                MouseArea {
                    id: svMouse

                    function updateSV(mouse) {
                        root.currentSaturation = Math.max(0, Math.min(1, mouse.x / Math.max(1, width)));
                        root.currentValue = Math.max(0, Math.min(1, 1.0 - (mouse.y / Math.max(1, height))));
                        root.updateFromHSV();
                    }

                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.CrossCursor
                    onPressed: (mouse) => updateSV(mouse)
                    onPositionChanged: (mouse) => {
                        if (pressed)
                            updateSV(mouse);
                    }
                }
            }

            // Código Hex
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 5

                Text {
                    text: I18n.t("config.theme.hex_code", "Código Hex")
                    color: Theme.muted

                    font {
                        pixelSize: Theme.fontSizeBodySecondary
                        family: Theme.fontFamily
                    }
                }

                Rectangle {
                    Layout.fillWidth: true
                    height: 34
                    radius: 8
                    color: Qt.hsva(root._safeHue(Theme.surface), Theme.surface.hsvSaturation, Math.max(0, Theme.surface.hsvValue - 0.04), 1)
                    border.color: (hexInputText.activeFocus || hexInputHover.hovered)
                        ? Theme.accent
                        : Qt.hsva(root._safeHue(Theme.text), Theme.text.hsvSaturation, Theme.text.hsvValue, 0.12)
                    border.width: 1

                    HoverHandler {
                        id: hexInputHover
                    }

                    TextInput {
                        id: hexInputText

                        anchors.fill: parent
                        anchors.leftMargin: 10
                        anchors.rightMargin: 10
                        color: Theme.text
                        verticalAlignment: TextInput.AlignVCenter
                        selectByMouse: true
                        CustomTextCursor {}
                        onTextChanged: root.updateFromHex(text)
                        onEditingFinished: {
                            var c = Qt.hsva(root.currentHue, root.currentSaturation, root.currentValue, root.alphaEnabled ? root.currentAlpha : 1);
                            var normalized = root._toHexColor(c, root.alphaEnabled);
                            if (text.trim().toLowerCase() !== normalized) {
                                root._syncing = true;
                                text = normalized;
                                root._syncing = false;
                            }
                        }

                        font {
                            pixelSize: Theme.fontSizeBody
                            family: Theme.fontFamilyMonospace
                        }

                        MouseArea {
                            anchors.fill: parent
                            acceptedButtons: Qt.RightButton
                            onClicked: (mouse) => {
                                if (mouse.button === Qt.RightButton)
                                    hexContextMenu.open(parent);
                            }
                        }
                    }

                    Behavior on border.color {
                        enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                        ColorAnimation { duration: 120 }
                    }
                }
            }

            // Sliders de control (Tono, Saturación, Brillo, Opacidad)
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 8

                ColorSlider {
                    label: I18n.t("config.theme.hue", "Tono (Hue)")
                    value: root.currentHue
                    isHue: true
                    knobColor: Qt.hsva(root.currentHue, 1, 1, 1)
                    onSliderMoved: (v) => {
                        root.currentHue = v;
                        root.updateFromHSV();
                    }
                }

                ColorSlider {
                    label: I18n.t("config.theme.saturation", "Saturación")
                    value: root.currentSaturation
                    startColor: "#FFFFFF"
                    endColor: Qt.hsva(root.currentHue, 1, 1, 1)
                    knobColor: Qt.hsva(root.currentHue, root.currentSaturation, 1, 1)
                    onSliderMoved: (v) => {
                        root.currentSaturation = v;
                        root.updateFromHSV();
                    }
                }

                ColorSlider {
                    label: I18n.t("config.theme.brightness", "Brillo")
                    value: root.currentValue
                    startColor: "#000000"
                    endColor: Qt.hsva(root.currentHue, root.currentSaturation, 1, 1)
                    knobColor: Qt.hsva(root.currentHue, root.currentSaturation, root.currentValue, 1)
                    onSliderMoved: (v) => {
                        root.currentValue = v;
                        root.updateFromHSV();
                    }
                }

                ColorSlider {
                    visible: root.alphaEnabled
                    label: I18n.t("config.theme.alpha", "Opacidad (Alpha)")
                    valueText: Math.round(root.currentAlpha * 100) + "%"
                    value: root.currentAlpha
                    isAlpha: true
                    startColor: Qt.hsva(root.currentHue, root.currentSaturation, root.currentValue, 0)
                    endColor: Qt.hsva(root.currentHue, root.currentSaturation, root.currentValue, 1)
                    knobColor: Qt.hsva(root.currentHue, root.currentSaturation, root.currentValue, root.currentAlpha)
                    onSliderMoved: (v) => {
                        root.currentAlpha = v;
                        root.updateFromHSV();
                    }
                }
            }

            // Botón Aceptar (estilo de botones y hover del tema GTK/Qt local)
            Rectangle {
                Layout.fillWidth: true
                Layout.topMargin: 2
                height: 36
                radius: 10
                color: acceptMA.pressed
                    ? Qt.hsva(root._safeHue(Theme.accent), Theme.accent.hsvSaturation, Math.min(1, Theme.accent.hsvValue + 0.18), 0.55)
                    : acceptHover.hovered
                        ? Qt.hsva(root._safeHue(Theme.accent), Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.40)
                        : Qt.hsva(root._safeHue(Theme.accent), Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.22)
                border.width: 1
                border.color: acceptMA.pressed
                    ? Qt.hsva(root._safeHue(Theme.accent), Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.65)
                    : acceptHover.hovered
                        ? Qt.hsva(root._safeHue(Theme.accent), Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.45)
                        : Qt.hsva(root._safeHue(Theme.accent), Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.24)
                scale: acceptMA.pressed ? 0.97 : 1.0

                HoverHandler {
                    id: acceptHover
                }

                Text {
                    anchors.centerIn: parent
                    text: I18n.t("config.theme.accept", "Aceptar")
                    color: Theme.accent

                    font {
                        pixelSize: Theme.fontSizeBody
                        bold: true
                        family: Theme.fontFamily
                    }
                }

                MouseArea {
                    id: acceptMA

                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.close()
                }

                Behavior on color {
                    enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                    ColorAnimation { duration: 100 }
                }

                Behavior on border.color {
                    enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                    ColorAnimation { duration: 100 }
                }

                Behavior on scale {
                    enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                    NumberAnimation { duration: 100; easing.type: Easing.OutCubic }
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

    ContextMenu {
        id: hexContextMenu
    }
}
