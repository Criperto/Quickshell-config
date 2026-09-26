import "."

import QtQuick
import QtQuick.Controls
import QtQuick.Effects
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Widgets
import quickshell 1.0

Item {
    id: root

    property int activeTab: 0 // 0 = Quickshell, 1 = Sistema
    property int activeSlot: 0 // For Quickshell: 0=Principal, 1=Títulos, 2=Redondeada. For Sistema: 0=General, 1=Mono.
    property string searchText: ""

    // List of system font families
    readonly property var allFonts: Qt.fontFamilies().sort()
    readonly property var filteredFonts: {
        if (searchText.trim() === "") return allFonts;
        return allFonts.filter(function(family) {
            return family.toLowerCase().indexOf(searchText.toLowerCase()) !== -1;
        });
    }

    // Temporary variables for Quickshell changes before applying
    property string pendingFamily: FontConfig.fontFamily
    property string pendingFamilyDisplay: FontConfig.fontFamilyDisplay
    property string pendingFamilyRounded: FontConfig.fontFamilyRounded
    property real pendingSizeScale: FontConfig.fontSizeScale

    readonly property bool hasQuickshellChanges: {
        return pendingFamily !== FontConfig.fontFamily ||
               pendingFamilyDisplay !== FontConfig.fontFamilyDisplay ||
               pendingFamilyRounded !== FontConfig.fontFamilyRounded ||
               Math.abs(pendingSizeScale - FontConfig.fontSizeScale) > 0.001;
    }

    // Temporary variables for System changes before applying
    property string pendingSystemFamily: FontConfig.systemFontFamily
    property int pendingSystemSize: FontConfig.systemFontSize
    property string pendingSystemMonoFamily: FontConfig.systemMonospaceFontFamily
    property int pendingSystemMonoSize: FontConfig.systemMonospaceFontSize

    readonly property bool hasSystemChanges: {
        return pendingSystemFamily !== FontConfig.systemFontFamily ||
               pendingSystemSize !== FontConfig.systemFontSize ||
               pendingSystemMonoFamily !== FontConfig.systemMonospaceFontFamily ||
               pendingSystemMonoSize !== FontConfig.systemMonospaceFontSize;
    }

    readonly property bool hasChanges: root.activeTab === 0 ? root.hasQuickshellChanges : root.hasSystemChanges

    // Active selections based on slots
    readonly property string currentSelectedFont: {
        if (activeTab === 0) {
            if (activeSlot === 0) return root.pendingFamily;
            if (activeSlot === 1) return root.pendingFamilyDisplay;
            return root.pendingFamilyRounded;
        } else {
            if (activeSlot === 0) return root.pendingSystemFamily;
            return root.pendingSystemMonoFamily;
        }
    }

    onActiveTabChanged: {
        activeSlot = 0;
        searchText = "";
        // Sync pending changes with current saved state on tab switch
        pendingFamily = FontConfig.fontFamily;
        pendingFamilyDisplay = FontConfig.fontFamilyDisplay;
        pendingFamilyRounded = FontConfig.fontFamilyRounded;
        pendingSizeScale = FontConfig.fontSizeScale;

        pendingSystemFamily = FontConfig.systemFontFamily;
        pendingSystemSize = FontConfig.systemFontSize;
        pendingSystemMonoFamily = FontConfig.systemMonospaceFontFamily;
        pendingSystemMonoSize = FontConfig.systemMonospaceFontSize;
    }

    function selectFontFamily(family) {
        if (activeTab === 0) {
            if (activeSlot === 0) pendingFamily = family;
            else if (activeSlot === 1) pendingFamilyDisplay = family;
            else pendingFamilyRounded = family;
        } else {
            if (activeSlot === 0) pendingSystemFamily = family;
            else pendingSystemMonoFamily = family;
        }
    }

    // Connect to external changes to sync pending variables
    Connections {
        target: FontConfig
        function onFontFamilyChanged() { pendingFamily = FontConfig.fontFamily }
        function onFontFamilyDisplayChanged() { pendingFamilyDisplay = FontConfig.fontFamilyDisplay }
        function onFontFamilyRoundedChanged() { pendingFamilyRounded = FontConfig.fontFamilyRounded }
        function onFontSizeScaleChanged() { pendingSizeScale = FontConfig.fontSizeScale }

        function onSystemFontFamilyChanged() { pendingSystemFamily = FontConfig.systemFontFamily }
        function onSystemFontSizeChanged() { pendingSystemSize = FontConfig.systemFontSize }
        function onSystemMonospaceFontFamilyChanged() { pendingSystemMonoFamily = FontConfig.systemMonospaceFontFamily }
        function onSystemMonospaceFontSizeChanged() { pendingSystemMonoSize = FontConfig.systemMonospaceFontSize }
    }

    // ── Layout principal ──────────────────────────────────────────────────
    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 4
        spacing: 10

        // ── Título y descripción ──────────────────────────────────────────
        ColumnLayout {
            Layout.fillWidth: true
            Layout.topMargin: 2
            Layout.bottomMargin: 6
            spacing: 4
            Text {
                text: I18n.t("config.font.title", "Fuentes")
                color: Theme.text
                font { pixelSize: Theme.fontSizeDisplay; bold: true; family: Theme.fontFamilyDisplay }
            }
            Text {
                text: I18n.t("config.font.subtitle", "Personaliza las tipografías del shell y del sistema")
                color: Theme.muted
                font { pixelSize: Theme.fontSizeBodySecondary; family: Theme.fontFamily }
            }
        }

        // Pestañas
        RowLayout {
            Layout.fillWidth: true
            spacing: 8
            TabPill {
                Layout.fillWidth: true
                label: I18n.t("config.font.tab_quickshell", "Quickshell")
                active: root.activeTab === 0
                onClicked: root.activeTab = 0
            }
            TabPill {
                Layout.fillWidth: true
                label: I18n.t("config.font.tab_system", "Sistema (Qt / GTK)")
                active: root.activeTab === 1
                onClicked: root.activeTab = 1
            }
        }

        // Separador horizontal
        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: 1
            Layout.topMargin: 2
            Layout.bottomMargin: 2
            color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.12)
        }

        // Slots de Fuente Activos
        RowLayout {
            Layout.fillWidth: true
            spacing: 10

            // Render slots dynamically depending on activeTab
            Repeater {
                model: root.activeTab === 0 ? 3 : 2
                delegate: Rectangle {
                    id: slotCard
                    required property int index
                    readonly property bool isActive: root.activeSlot === index
                    readonly property string titleText: {
                        if (root.activeTab === 0) {
                            if (index === 0) return I18n.t("config.font.family", "Fuente principal");
                            if (index === 1) return I18n.t("config.font.family_display", "Fuente de títulos");
                            return I18n.t("config.font.family_rounded", "Fuente redondeada");
                        } else {
                            if (index === 0) return I18n.t("config.font.system_family", "Fuente del sistema");
                            return I18n.t("config.font.system_monospace", "Fuente monoespaciada");
                        }
                    }
                    readonly property string valueText: {
                        if (root.activeTab === 0) {
                            if (index === 0) return root.pendingFamily;
                            if (index === 1) return root.pendingFamilyDisplay;
                            return root.pendingFamilyRounded;
                        } else {
                            if (index === 0) return root.pendingSystemFamily + " (" + root.pendingSystemSize + "px)";
                            return root.pendingSystemMonoFamily + " (" + root.pendingSystemMonoSize + "px)";
                        }
                    }

                    Layout.fillWidth: true
                    Layout.preferredHeight: 56
                    radius: 12
                    color: isActive
                        ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.18)
                        : slotCardMA.containsMouse
                            ? Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.06)
                            : "transparent"
                    border.color: isActive
                        ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.55)
                        : slotCardMA.containsMouse
                            ? Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.10)
                            : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.06)
                    border.width: 1
                    scale: slotCardMA.pressed ? 0.97 : (slotCardMA.containsMouse ? 1.01 : 1.0)

                    Behavior on scale {
                        enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                        NumberAnimation { duration: 120; easing.type: Easing.OutQuad }
                    }
                    Behavior on color {
                        enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                        ColorAnimation { duration: 120 }
                    }
                    Behavior on border.color {
                        enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                        ColorAnimation { duration: 120 }
                    }

                    ColumnLayout {
                        anchors.fill: parent
                        anchors.margins: 10
                        spacing: 2
                        Text {
                            text: slotCard.titleText
                            color: slotCard.isActive ? Theme.accent : Theme.muted
                            font.pixelSize: Theme.fontSizeSmall
                            font.bold: true
                            font.family: Theme.fontFamily
                            font.capitalization: Font.AllUppercase
                            font.letterSpacing: 0.8
                        }
                        Text {
                            text: slotCard.valueText
                            color: Theme.text
                            font.pixelSize: Theme.fontSizeSubheading
                            font.bold: slotCard.isActive
                            font.family: Theme.fontFamily
                            elide: Text.ElideRight
                            Layout.fillWidth: true
                        }
                    }

                    MouseArea {
                        id: slotCardMA
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            root.activeSlot = slotCard.index;
                        }
                    }
                }
            }
        }

        // Cuerpo: Lista de familias + Previsualizador
        RowLayout {
            Layout.fillWidth: true
            Layout.fillHeight: true
            spacing: 12

            // Lado Izquierdo: Buscador y Lista de fuentes (suelto)
            Item {
                Layout.preferredWidth: 280
                Layout.fillHeight: true
                clip: true

                ColumnLayout {
                    anchors.fill: parent
                    spacing: 8

                    // Campo de búsqueda
                    Rectangle {
                        Layout.fillWidth: true
                        Layout.preferredHeight: 34
                        radius: 8
                        color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.05)
                        border.color: searchInput.activeFocus
                            ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.65)
                            : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.10)
                        border.width: 1

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 8
                            anchors.rightMargin: 8
                            spacing: 6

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
                                id: searchInput
                                Layout.fillWidth: true
                                verticalAlignment: TextInput.AlignVCenter
                                color: Theme.text
                                font.pixelSize: Theme.fontSizeBody
                                font.family: Theme.fontFamily
                                selectionColor: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.35)
                                selectedTextColor: Theme.text
                                cursorDelegate: Component {
                                    Rectangle { width: 2; color: Theme.accent }
                                }
                                text: root.searchText
                                onTextChanged: root.searchText = text

                                Text {
                                    anchors.fill: parent
                                    verticalAlignment: Text.AlignVCenter
                                    text: I18n.t("config.font.search_font", "Buscar fuente...")
                                    color: Theme.muted
                                    font.pixelSize: Theme.fontSizeBody
                                    font.family: Theme.fontFamily
                                    font.italic: true
                                    visible: parent.text === "" && !parent.activeFocus
                                }
                            }

                            Image {
                                source: Theme.iconsPath + "search.svg"
                                sourceSize: Qt.size(14, 14)
                                layer.enabled: true
                                layer.effect: MultiEffect {
                                    colorization: 1
                                    colorizationColor: searchInput.activeFocus ? Theme.accent : Theme.muted
                                }
                            }
                        }
                    }

                    // Lista de fuentes
                    ListView {
                        id: fontListView
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        clip: true
                        model: root.filteredFonts
                        spacing: 2
                        boundsBehavior: Flickable.StopAtBounds
        ScrollBar.vertical: ScrollBar {
                            policy: ScrollBar.AsNeeded
                            visible: !Theme.hideScrollbars && (size < 1.0)
                            contentItem: Rectangle {
                                implicitWidth: 4
                                radius: 2
                                color: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.45)
                            }
                        }

                        delegate: Rectangle {
                            id: fontRow
                            required property string modelData
                            required property int index
                            readonly property bool isSelected: modelData === root.currentSelectedFont

                            anchors.left: parent ? parent.left : undefined
                            width: fontListView.width - 6
                            height: 32
                            radius: 8
                            color: isSelected
                                ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.30)
                                : fontRowMA.containsMouse
                                    ? Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.08)
                                    : "transparent"

                            Behavior on color {
                                enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                                ColorAnimation { duration: 100 }
                            }

                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: 10
                                anchors.rightMargin: 8
                                spacing: 6

                                Text {
                                    Layout.fillWidth: true
                                    text: fontRow.modelData
                                    color: Theme.text
                                    font.pixelSize: Theme.fontSizeBody
                                    font.family: fontRow.modelData
                                    elide: Text.ElideRight
                                }

                                Rectangle {
                                    visible: fontRow.isSelected
                                    implicitWidth: 8
                                    implicitHeight: 8
                                    radius: 4
                                    color: Theme.accent
                                }
                            }

                            MouseArea {
                                id: fontRowMA
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    root.selectFontFamily(fontRow.modelData);
                                }
                            }
                        }
                    }
                }
            }

            // Separador vertical
            Rectangle {
                Layout.fillHeight: true
                Layout.topMargin: 4
                Layout.bottomMargin: 4
                implicitWidth: 1
                color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.08)
            }

            // Lado Derecho: Previsualizador (suelto)
            Item {
                Layout.fillWidth: true
                Layout.fillHeight: true
                clip: true

                ColumnLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 8
                    anchors.rightMargin: 4
                    spacing: 10

                    // Cabecera Vista Previa
                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 8
                        Text {
                            text: I18n.t("config.font.preview", "Previsualización")
                            color: Theme.text
                            font.pixelSize: Theme.fontSizeTitle
                            font.bold: true
                            font.family: Theme.fontFamily
                        }
                         Item {
                             id: fontTitleClip
                             Layout.fillWidth: true
                             height: fontTitleText.implicitHeight
                             clip: true

                             readonly property bool overflows: fontTitleText.implicitWidth > fontTitleClip.width
                             readonly property real gap: 48
                             readonly property var stride: fontTitleText.implicitWidth + gap
                             property real offset: 0

                             SequentialAnimation on offset {
                                 running: fontTitleClip.overflows
                                 loops: GamemodeService.gamemodeActive ? 0 : Animation.Infinite
                                 PauseAnimation { duration: 1500 }
                                 NumberAnimation {
                                     from: 0
                                     to: -fontTitleClip.stride
                                     duration: fontTitleClip.stride * 16
                                     easing.type: Easing.Linear
                                 }
                             }

                             Text {
                                 id: fontTitleText
                                 x: fontTitleClip.overflows ? fontTitleClip.offset : fontTitleClip.width - implicitWidth
                                 text: root.currentSelectedFont
                                 color: Theme.accent
                                 font { pixelSize: Theme.fontSizeBody; bold: true; family: Theme.fontFamily }
                                 onTextChanged: fontTitleClip.offset = 0
                             }

                             Text {
                                 x: fontTitleClip.offset + fontTitleClip.stride
                                 visible: fontTitleClip.overflows
                                 text: fontTitleText.text
                                 color: fontTitleText.color
                                 font: fontTitleText.font
                             }
                         }
                    }

                    // Pizarra de texto previsualizado (suelto)
                    Item {
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        clip: true

                        Flickable {
                            anchors.fill: parent
                            contentHeight: previewContent.implicitHeight
                            clip: true
                            boundsBehavior: Flickable.StopAtBounds

                            ColumnLayout {
                                id: previewContent
                                width: parent.width - 6
                                spacing: 14

                                ColumnLayout {
                                    spacing: 4
                                    Text {
                                        text: "ESPAÑOL (Ñ, ACENTOS)"
                                        color: Theme.muted
                                        font.pixelSize: Theme.fontSizeCaption
                                        font.bold: true
                                        font.family: Theme.fontFamily
                                    }
                                    Text {
                                        Layout.fillWidth: true
                                        wrapMode: Text.WordWrap
                                        text: "El veloz murciélago hindú comía feliz cardo y trigo. La cigüeña tocaba el saxofón detrás del palenque de paja."
                                        color: Theme.text
                                        font.pixelSize: root.activeTab === 0 ? Math.round(13 * root.pendingSizeScale) : (root.activeSlot === 0 ? root.pendingSystemSize : Theme.fontSizeSubheading)
                                        font.family: root.currentSelectedFont
                                    }
                                }

                                ColumnLayout {
                                    spacing: 4
                                    Text {
                                        text: "ENGLISH (STANDARD SENTENCE)"
                                        color: Theme.muted
                                        font.pixelSize: Theme.fontSizeCaption
                                        font.bold: true
                                        font.family: Theme.fontFamily
                                    }
                                    Text {
                                        Layout.fillWidth: true
                                        wrapMode: Text.WordWrap
                                        text: "The quick brown fox jumps over the lazy dog."
                                        color: Theme.text
                                        font.pixelSize: root.activeTab === 0 ? Math.round(13 * root.pendingSizeScale) : (root.activeSlot === 0 ? root.pendingSystemSize : Theme.fontSizeSubheading)
                                        font.family: root.currentSelectedFont
                                    }
                                }

                                ColumnLayout {
                                    spacing: 4
                                    Text {
                                        text: "NÚMEROS Y SÍMBOLOS DE CÓDIGO"
                                        color: Theme.muted
                                        font.pixelSize: Theme.fontSizeCaption
                                        font.bold: true
                                        font.family: Theme.fontFamily
                                    }
                                    Text {
                                        Layout.fillWidth: true
                                        wrapMode: Text.WordWrap
                                        text: "0123456789\n() [] {} <> == != += -= -> =>\n+ - * / = % & | ! ? @ _ ~"
                                        color: Theme.text
                                        font.pixelSize: root.activeTab === 0 ? Math.round(13 * root.pendingSizeScale) : (root.activeSlot === 0 ? root.pendingSystemSize : root.pendingSystemMonoSize)
                                        font.family: root.currentSelectedFont
                                    }
                                }
                            }
                        }
                    }

                    // Separador horizontal antes del control de tamaño
                    Rectangle {
                        Layout.fillWidth: true
                        Layout.preferredHeight: 1
                        Layout.topMargin: 2
                        Layout.bottomMargin: 2
                        color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.08)
                    }

                    // Ajustador de escala del shell (pestaña Quickshell)
                    RowLayout {
                        visible: root.activeTab === 0
                        Layout.fillWidth: true
                        spacing: 10
                        Layout.topMargin: 4

                        Text {
                            text: I18n.t("config.font.shell_size", "Tamaño de fuente del shell")
                            color: Theme.text
                            font.pixelSize: Theme.fontSizeSubheading
                            font.family: Theme.fontFamily
                            Layout.fillWidth: true
                            elide: Text.ElideRight
                        }

                        StepBtn {
                            label: "−"
                            onClicked: {
                                var s = Math.max(0.70, Math.round((root.pendingSizeScale - 0.05) * 100) / 100);
                                root.pendingSizeScale = s;
                            }
                        }

                        Rectangle {
                            Layout.preferredWidth: 60
                            Layout.preferredHeight: 30
                            radius: 8
                            color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.06)
                            border.color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.10)
                            border.width: 1

                            TextField {
                                MouseArea {
                                    anchors.fill: parent
                                    acceptedButtons: Qt.RightButton
                                    onClicked: (mouse) => {
                                        if (mouse.button === Qt.RightButton) {
                                            sharedContextMenu.open(parent)
                                        }
                                    }
                                }
                                anchors.fill: parent
                                anchors.margins: 2
                                background: Item {}
                                horizontalAlignment: TextInput.AlignHCenter
                                verticalAlignment: TextInput.AlignVCenter
                                color: Theme.text
                                font.pixelSize: Theme.fontSizeSubheading
                                font.family: Theme.fontFamily
                                validator: IntValidator { bottom: 70; top: 140 }
                                selectByMouse: true
                                selectionColor: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.38)
                                selectedTextColor: Theme.text
                                cursorDelegate: Component {
                                    Rectangle { width: 2; color: Theme.accent }
                                }
                                text: String(Math.round(root.pendingSizeScale * 100))
                                onEditingFinished: {
                                    var v = parseInt(text, 10);
                                    if (isNaN(v)) v = Math.round(root.pendingSizeScale * 100);
                                    v = Math.max(70, Math.min(140, v));
                                    root.pendingSizeScale = Math.round(v) / 100;
                                    text = String(v);
                                }
                            }
                        }

                        StepBtn {
                            label: "+"
                            onClicked: {
                                var s = Math.min(1.40, Math.round((root.pendingSizeScale + 0.05) * 100) / 100);
                                root.pendingSizeScale = s;
                            }
                        }

                        Text {
                            text: "%"
                            color: Theme.muted
                            font.pixelSize: Theme.fontSizeBody
                            font.family: Theme.fontFamily
                        }
                    }

                    // Ajustador de tamaño (solo en la pestaña de Sistema)
                    RowLayout {
                        visible: root.activeTab === 1
                        Layout.fillWidth: true
                        spacing: 10
                        Layout.topMargin: 4

                        Text {
                            text: I18n.t("config.font.system_size", "Tamaño de fuente")
                            color: Theme.text
                            font.pixelSize: Theme.fontSizeSubheading
                            font.family: Theme.fontFamily
                            Layout.fillWidth: true
                            elide: Text.ElideRight
                        }

                        StepBtn {
                            label: "−"
                            onClicked: {
                                if (root.activeSlot === 0)
                                    root.pendingSystemSize = Math.max(6, root.pendingSystemSize - 1);
                                else
                                    root.pendingSystemMonoSize = Math.max(6, root.pendingSystemMonoSize - 1);
                            }
                        }

                        Rectangle {
                            Layout.preferredWidth: 60
                            Layout.preferredHeight: 30
                            radius: 8
                            color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.06)
                            border.color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.10)
                            border.width: 1

                            TextField {
                                MouseArea {
                                    anchors.fill: parent
                                    acceptedButtons: Qt.RightButton
                                    onClicked: (mouse) => {
                                        if (mouse.button === Qt.RightButton) {
                                            sharedContextMenu.open(parent)
                                        }
                                    }
                                }
                                anchors.fill: parent
                                anchors.margins: 2
                                background: Item {}
                                horizontalAlignment: TextInput.AlignHCenter
                                verticalAlignment: TextInput.AlignVCenter
                                color: Theme.text
                                font.pixelSize: Theme.fontSizeSubheading
                                font.family: Theme.fontFamily
                                validator: IntValidator { bottom: 6; top: 32 }
                                selectByMouse: true
                                selectionColor: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.38)
                                selectedTextColor: Theme.text
                                cursorDelegate: Component {
                                    Rectangle { width: 2; color: Theme.accent }
                                }
                                text: String(root.activeSlot === 0 ? root.pendingSystemSize : root.pendingSystemMonoSize)
                                onEditingFinished: {
                                    var v = parseInt(text, 10);
                                    if (isNaN(v)) v = (root.activeSlot === 0 ? root.pendingSystemSize : root.pendingSystemMonoSize);
                                    v = Math.max(6, Math.min(32, v));
                                    if (root.activeSlot === 0) root.pendingSystemSize = v;
                                    else root.pendingSystemMonoSize = v;
                                    text = String(v);
                                }
                            }
                        }

                        StepBtn {
                            label: "+"
                            onClicked: {
                                if (root.activeSlot === 0)
                                    root.pendingSystemSize = Math.min(32, root.pendingSystemSize + 1);
                                else
                                    root.pendingSystemMonoSize = Math.min(32, root.pendingSystemMonoSize + 1);
                            }
                        }

                        Text {
                            text: "px"
                            color: Theme.muted
                            font.pixelSize: Theme.fontSizeBody
                            font.family: Theme.fontFamily
                        }
                    }
                }
            }
        }

        // ── Botonera inferior ───────────────────────────────────────────────
        RowLayout {
            Layout.fillWidth: true
            Layout.topMargin: 4
            Layout.bottomMargin: 4

            Text {
                visible: FontConfig.busyApplying
                text: I18n.t("config.font.applying", "Aplicando…")
                color: Theme.muted
                font.pixelSize: Theme.fontSizeBodySecondary
                font.family: Theme.fontFamily
                Layout.alignment: Qt.AlignVCenter
            }

            Item { Layout.fillWidth: true }

            Rectangle {
                id: applyBtn
                readonly property bool enabledNow: root.hasChanges && !FontConfig.busyApplying
                implicitWidth: applyTxt.implicitWidth + 32
                implicitHeight: 34
                radius: 8
                opacity: enabledNow ? 1.0 : 0.5
                color: applyMA.pressed
                    ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Math.min(1, Theme.accent.hsvValue + 0.18), 0.65)
                    : applyHov.hovered && enabledNow
                        ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.42)
                        : Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.28)
                scale: applyMA.pressed ? 0.94 : (applyHov.hovered && enabledNow ? 1.02 : 1.0)

                Behavior on color {
                    enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                    ColorAnimation { duration: 80 }
                }
                Behavior on scale {
                    enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                    NumberAnimation { duration: 80; easing.type: Easing.OutCubic }
                }

                HoverHandler { id: applyHov }
                Text {
                    id: applyTxt
                    anchors.centerIn: parent
                    text: I18n.t("config.font.apply", "Aplicar")
                    color: Theme.accent
                    font.pixelSize: Theme.fontSizeSubheading
                    font.bold: true
                    font.family: Theme.fontFamily
                }
                MouseArea {
                    id: applyMA
                    anchors.fill: parent
                    enabled: applyBtn.enabledNow
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        if (root.activeTab === 0) {
                            FontConfig.fontFamily = root.pendingFamily;
                            FontConfig.fontFamilyDisplay = root.pendingFamilyDisplay;
                            FontConfig.fontFamilyRounded = root.pendingFamilyRounded;
                            FontConfig.fontSizeScale = root.pendingSizeScale;
                        } else {
                            FontConfig.systemFontFamily = root.pendingSystemFamily;
                            FontConfig.systemFontSize = root.pendingSystemSize;
                            FontConfig.systemMonospaceFontFamily = root.pendingSystemMonoFamily;
                            FontConfig.systemMonospaceFontSize = root.pendingSystemMonoSize;
                            FontConfig.applySystemSettings();
                        }
                    }
                }
            }
        }
    }

    // ── Componentes auxiliares ──────────────────────────────────────────
    component TabPill: Rectangle {
        id: tab
        property string label: ""
        property bool active: false
        signal clicked()

        implicitHeight: 36
        radius: 10
        color: active
            ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.32)
            : tabMA.containsMouse
                ? Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.08)
                : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.04)
        border.color: active
            ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.55)
            : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.08)
        border.width: 1
        scale: tabMA.pressed ? 0.96 : (tabMA.containsMouse ? 1.02 : 1.0)

        Behavior on scale {
            enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
            NumberAnimation { duration: 120; easing.type: Easing.OutQuad }
        }
        Behavior on color {
            enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
            ColorAnimation { duration: 100 }
        }

        Text {
            anchors.centerIn: parent
            text: tab.label
            color: tab.active ? Theme.text : Theme.muted
            font.pixelSize: Theme.fontSizeBody
            font.family: Theme.fontFamily
            font.bold: tab.active
        }
        MouseArea {
            id: tabMA
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: tab.clicked()
        }
    }

    component StepBtn: Rectangle {
        id: stp
        property string label: ""
        signal clicked()

        implicitWidth: 30
        implicitHeight: 30
        radius: 8
        color: stpMA.pressed
            ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.40)
            : stpHov.hovered
                ? Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.10)
                : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.06)
        border.color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.10)
        border.width: 1
        scale: stpMA.pressed ? 0.92 : (stpHov.hovered ? 1.08 : 1.0)

        Behavior on scale {
            enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
            NumberAnimation { duration: 120; easing.type: Easing.OutQuad }
        }
        HoverHandler { id: stpHov }

        Behavior on color {
            enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
            ColorAnimation { duration: 80 }
        }

        // Hold-repeat: 400ms pausa inicial → dispara cada 80ms mientras se mantiene
        Timer {
            id: holdDelayTimer
            interval: 400
            repeat: false
            onTriggered: holdRepeatTimer.start()
        }
        Timer {
            id: holdRepeatTimer
            interval: 80
            repeat: true
            onTriggered: stp.clicked()
        }

        Text {
            anchors.centerIn: parent
            text: stp.label
            color: Theme.text
            font.pixelSize: Theme.fontSizeTitleLarge
            font.bold: true
            font.family: Theme.fontFamily
        }
        MouseArea {
            id: stpMA
            anchors.fill: parent
            cursorShape: Qt.PointingHandCursor
            onPressed: {
                stp.clicked()          // disparo inmediato
                holdDelayTimer.restart()
            }
            onReleased: { holdDelayTimer.stop(); holdRepeatTimer.stop() }
            onCanceled: { holdDelayTimer.stop(); holdRepeatTimer.stop() }
        }
    }

    ContextMenu {
        id: sharedContextMenu
    }
}
