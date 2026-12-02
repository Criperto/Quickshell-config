import QtQuick
import QtQuick.Layouts
import QtQuick.Effects
import CripertoShell 1.0
import "../controls"

ColumnLayout {
    id: root
    required property var stateRef

    Layout.fillWidth: true
    spacing: 8

    // Fuentes del sistema filtradas con carga perezosa
    property string fontSearchText: ""
    property bool fontDropdownOpen: false
    property var systemFonts: []
    function ensureSystemFontsLoaded() {
        if (!systemFonts || systemFonts.length === 0) {
            systemFonts = Qt.fontFamilies().sort()
        }
    }

    onFontDropdownOpenChanged: {
        if (fontDropdownOpen) {
            ensureSystemFontsLoaded()
        }
    }

    onFontSearchTextChanged: {
        if (fontSearchText && fontSearchText.trim() !== "") {
            ensureSystemFontsLoaded()
        }
    }

    property var filteredSystemFonts: {
        if (!systemFonts || systemFonts.length === 0) return []
        if (!fontSearchText || fontSearchText.trim() === "") {
            return systemFonts.slice(0, 100)
        }
        var q = fontSearchText.toLowerCase().trim()
        var res = []
        for (var i = 0; i < systemFonts.length; i++) {
            if (systemFonts[i].toLowerCase().indexOf(q) !== -1) {
                res.push(systemFonts[i])
                if (res.length >= 100) break
            }
        }
        return res
    }

    SectionDivider { label: I18n.t("lockscreen.editor.typo.title", "Typography & Format") }

    // Formato según tipo de elemento
    ColumnLayout {
        Layout.fillWidth: true
        spacing: 6
        visible: root.stateRef.selectedObject && root.stateRef.selectedObject.type === "clock"

        Text { text: I18n.t("lockscreen.editor.typo.time_fmt", "Time Format"); color: Theme.muted; font { family: Theme.fontFamily; pixelSize: 11; bold: true } }

        Flow {
            Layout.fillWidth: true
            spacing: 4

            component FormatBtn: Rectangle {
                id: fb
                property string label: ""
                property int formatIndex: 0
                readonly property bool isSelected: root.stateRef.timeFormat === formatIndex

                implicitWidth: fbTxt.implicitWidth + 14
                height: 26
                radius: 6
                color: isSelected ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.25) : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.05)
                border.color: isSelected ? Theme.accent : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.08)
                border.width: 1

                Text { id: fbTxt; anchors.centerIn: parent; text: fb.label; color: fb.isSelected ? Theme.accent : Theme.text; font { family: Theme.fontFamily; pixelSize: 10; bold: fb.isSelected } }
                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.stateRef.timeFormat = fb.formatIndex
                }
            }

            FormatBtn { label: I18n.t("lockscreen.editor.typo.tf_0", "24h (hh:mm)"); formatIndex: 0 }
            FormatBtn { label: I18n.t("lockscreen.editor.typo.tf_1", "24h + Sec"); formatIndex: 1 }
            FormatBtn { label: I18n.t("lockscreen.editor.typo.tf_2", "12h AM/PM"); formatIndex: 2 }
            FormatBtn { label: I18n.t("lockscreen.editor.typo.tf_3", "Hours Only"); formatIndex: 3 }
            FormatBtn { label: I18n.t("lockscreen.editor.typo.tf_4", "Minutes Only"); formatIndex: 4 }
            FormatBtn { label: I18n.t("lockscreen.editor.typo.tf_5", "Seconds Only"); formatIndex: 5 }
            FormatBtn { label: I18n.t("lockscreen.editor.typo.tf_6", "Vertical (hh/mm)"); formatIndex: 6 }
            FormatBtn { label: I18n.t("lockscreen.editor.typo.tf_7", "Hour 1st"); formatIndex: 7 }
            FormatBtn { label: I18n.t("lockscreen.editor.typo.tf_8", "Hour 2nd"); formatIndex: 8 }
            FormatBtn { label: I18n.t("lockscreen.editor.typo.tf_9", "Minute 1st"); formatIndex: 9 }
            FormatBtn { label: I18n.t("lockscreen.editor.typo.tf_10", "Minute 2nd"); formatIndex: 10 }
        }
    }

    // Formato de Fecha
    ColumnLayout {
        Layout.fillWidth: true
        spacing: 6
        visible: root.stateRef.selectedObject && root.stateRef.selectedObject.type === "date"

        Text { text: I18n.t("lockscreen.editor.typo.date_fmt", "Date Format"); color: Theme.muted; font { family: Theme.fontFamily; pixelSize: 11; bold: true } }

        Flow {
            Layout.fillWidth: true
            spacing: 4

            component DateFmtBtn: Rectangle {
                id: dfb
                property string label: ""
                property int formatIndex: 0
                readonly property bool isSelected: (root.stateRef ? root.stateRef.dateFormat : 0) === formatIndex

                implicitWidth: dfbTxt.implicitWidth + 14
                height: 26
                radius: 6
                color: isSelected ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.25) : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.05)
                border.color: isSelected ? Theme.accent : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.08)
                border.width: 1

                Text { id: dfbTxt; anchors.centerIn: parent; text: dfb.label; color: dfb.isSelected ? Theme.accent : Theme.text; font { family: Theme.fontFamily; pixelSize: 10; bold: dfb.isSelected } }
                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        if (root.stateRef) {
                            root.stateRef.dateFormat = dfb.formatIndex
                        }
                    }
                }
            }

            DateFmtBtn { label: I18n.t("lockscreen.editor.typo.df_long", "Long (Monday, Aug 31)"); formatIndex: 0 }
            DateFmtBtn { label: I18n.t("lockscreen.editor.typo.df_dmy", "DD/MM/YYYY"); formatIndex: 1 }
            DateFmtBtn { label: I18n.t("lockscreen.editor.typo.df_mdy", "Month D, YYYY"); formatIndex: 2 }
        }
    }

    // Texto Personalizado
    ColumnLayout {
        Layout.fillWidth: true
        spacing: 6
        visible: root.stateRef.selectedObject && root.stateRef.selectedObject.type === "custom_text"

        Text { text: I18n.t("lockscreen.editor.typo.custom_txt", "Text Content"); color: Theme.muted; font { family: Theme.fontFamily; pixelSize: 11; bold: true } }

        Rule9TextInput {
            text: root.stateRef ? (root.stateRef.customContent || "") : ""
            placeholder: I18n.t("lockscreen.editor.typo.custom_ph", "Type your custom text…")
            showClearBtn: true
            onTextModified: newTxt => {
                if (root.stateRef) {
                    root.stateRef.customContent = newTxt
                }
            }
        }

        Flow {
            Layout.fillWidth: true
            spacing: 4

            component TextMacroBtn: Rectangle {
                id: tmb
                property string tok: ""
                implicitWidth: tmbTxt.implicitWidth + 10
                height: 20
                radius: 4
                color: tmbHov.hovered
                    ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.20)
                    : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.06)
                border.color: tmbHov.hovered ? Theme.accent : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.10)
                border.width: 1
                HoverHandler { id: tmbHov }
                Text {
                    id: tmbTxt
                    anchors.centerIn: parent
                    text: tmb.tok
                    color: tmbHov.hovered ? Theme.accent : Theme.muted
                    font { family: "monospace"; pixelSize: 9; bold: tmbHov.hovered }
                }
                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        if (!root.stateRef) return
                        var cur = root.stateRef.customContent || ""
                        if (cur === "Quickshell Lockscreen" || cur === "") root.stateRef.customContent = tmb.tok
                        else root.stateRef.customContent = cur + " " + tmb.tok
                    }
                }
            }

            TextMacroBtn { tok: "$WRONG_PASS" }
            TextMacroBtn { tok: "$CAPSLOCK" }
            TextMacroBtn { tok: "$PAM_MSG" }
            TextMacroBtn { tok: "$POWER_ACTION" }
            TextMacroBtn { tok: "$FINGERPRINT" }
            TextMacroBtn { tok: "$KB_LAYOUT" }
            TextMacroBtn { tok: "$NOTIFS" }
            TextMacroBtn { tok: "$BATTERY" }
        }
    }

    // Selector de Fuentes y Variaciones
    ColumnLayout {
        Layout.fillWidth: true
        spacing: 8

        RowLayout {
            Layout.fillWidth: true
            Text {
                text: I18n.t("lockscreen.editor.typo.active_font", "Active Font")
                color: Theme.muted
                font { family: Theme.fontFamily; pixelSize: 11; bold: true }
                Layout.fillWidth: true
            }

            Rectangle {
                height: 24
                implicitWidth: fontDropTxt.implicitWidth + 24
                radius: 6
                color: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.15)
                border.color: Theme.accent; border.width: 1

                RowLayout {
                    anchors.centerIn: parent
                    spacing: 4
                    Text {
                        id: fontDropTxt
                        text: root.stateRef.useSystemFont ? (root.stateRef.customFontFamily || I18n.t("lockscreen.editor.typo.font_sys", "System")) : I18n.t("lockscreen.editor.typo.font_shell", "Shell Preset")
                        color: Theme.accent
                        font { family: Theme.fontFamily; pixelSize: 9; bold: true }
                    }
                    Image {
                        width: 10; height: 10
                        source: Theme.iconsPath + "chevron-down.svg"
                        sourceSize: Qt.size(10, 10)
                        layer.enabled: root.visible
                        layer.effect: MultiEffect { colorization: 1.0; colorizationColor: Theme.accent }
                    }
                }

                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.fontDropdownOpen = !root.fontDropdownOpen
                }
            }
        }

        // Presets Rápidos de Fuentes Shell y Variantes Populares
        ColumnLayout {
            Layout.fillWidth: true
            spacing: 4

            Text { text: I18n.t("lockscreen.editor.typo.shell_fonts", "Shell Fonts:"); color: Theme.muted; font { family: Theme.fontFamily; pixelSize: 10 } }

            Flow {
                Layout.fillWidth: true
                spacing: 4

                component FontPresetChip: Rectangle {
                    id: fpc
                    property string label: ""
                    property int fcIdx: 0
                    readonly property bool isSelected: !root.stateRef.useSystemFont && root.stateRef.fontChoice === fcIdx

                    implicitWidth: fpcTxt.implicitWidth + 12
                    height: 22
                    radius: 4
                    color: isSelected ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.25) : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.06)
                    border.color: isSelected ? Theme.accent : "transparent"
                    border.width: 1

                    Text { id: fpcTxt; anchors.centerIn: parent; text: fpc.label; color: fpc.isSelected ? Theme.accent : Theme.text; font { family: Theme.fontFamily; pixelSize: 9; bold: fpc.isSelected } }
                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            root.stateRef.useSystemFont = false
                            root.stateRef.fontChoice = fpc.fcIdx
                        }
                    }
                }

                FontPresetChip { label: I18n.t("lockscreen.editor.typo.f_display", "Display (Titles)"); fcIdx: 0 }
                FontPresetChip { label: I18n.t("lockscreen.editor.typo.f_body", "Main (Body)"); fcIdx: 1 }
                FontPresetChip { label: I18n.t("lockscreen.editor.typo.f_rounded", "Rounded"); fcIdx: 2 }
                FontPresetChip { label: I18n.t("lockscreen.editor.typo.f_mono", "Monospace"); fcIdx: 3 }
            }
        }

        // Campo de Entrada Directa de Nombre de Fuente / Variante
        ColumnLayout {
            Layout.fillWidth: true
            spacing: 2

            Text { text: I18n.t("lockscreen.editor.typo.custom_font_label", "Font Name / Custom Variant:"); color: Theme.muted; font { family: Theme.fontFamily; pixelSize: 10 } }

            Rule9TextInput {
                text: root.stateRef.useSystemFont ? root.stateRef.customFontFamily : ""
                placeholder: I18n.t("lockscreen.editor.typo.custom_font_ph", "e.g. SF Pro Display, SF Pro Rounded, Noto Serif…")
                showClearBtn: true
                onTextModified: newFamily => {
                    if (newFamily.trim() !== "") {
                        root.stateRef.useSystemFont = true
                        root.stateRef.customFontFamily = newFamily.trim()
                    } else {
                        root.stateRef.useSystemFont = false
                        root.stateRef.customFontFamily = ""
                    }
                }
            }
        }

        // Menú desplegable con Explorador de Todas las Fuentes del Sistema
        Rectangle {
            visible: root.fontDropdownOpen
            Layout.fillWidth: true
            height: 200
            radius: 8
            color: Qt.hsva(Theme.surface.hsvHue, Theme.surface.hsvSaturation, Theme.surface.hsvValue - 0.04, 0.95)
            border.color: Theme.accent
            border.width: 1

            ColumnLayout {
                anchors.fill: parent
                anchors.margins: 6
                spacing: 4

                RowLayout {
                    Layout.fillWidth: true
                    Rule9TextInput {
                        placeholder: I18n.t("lockscreen.editor.typo.search_fonts", "Search all system fonts…")
                        showClearBtn: true
                        Layout.fillWidth: true
                        onTextModified: t => root.fontSearchText = t
                    }
                    Rectangle {
                        width: 22; height: 22; radius: 4
                        color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.10)
                        Image {
                            anchors.centerIn: parent
                            width: 10; height: 10
                            source: Theme.iconsPath + "close.svg"
                            sourceSize: Qt.size(10, 10)
                            layer.enabled: root.visible
                            layer.effect: MultiEffect { colorization: 1.0; colorizationColor: Theme.muted }
                        }
                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.fontDropdownOpen = false
                        }
                    }
                }

                ListView {
                    id: fontListView
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    clip: true
                    rightMargin: fontVbar.reservedSpace
                    model: root.filteredSystemFonts

                    CustomScrollBar {
                        id: fontVbar
                        flickable: fontListView
                    }

                    delegate: Rectangle {
                        width: fontListView.width - fontVbar.reservedSpace
                        height: 26
                        color: fHover.hovered ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.20) : "transparent"
                        radius: 4

                        HoverHandler { id: fHover }
                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 6
                            anchors.rightMargin: 6
                            spacing: 4

                            Text {
                                Layout.fillWidth: true
                                text: modelData
                                color: (root.stateRef.useSystemFont && root.stateRef.customFontFamily === modelData) ? Theme.accent : Theme.text
                                font { family: modelData; pixelSize: 11; bold: (root.stateRef.useSystemFont && root.stateRef.customFontFamily === modelData) }
                                elide: Text.ElideRight
                            }

                            Rectangle {
                                visible: root.stateRef.useSystemFont && root.stateRef.customFontFamily === modelData
                                width: 6; height: 6; radius: 3
                                color: Theme.accent
                            }
                        }

                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                root.stateRef.useSystemFont = true
                                root.stateRef.customFontFamily = modelData
                                root.fontDropdownOpen = false
                            }
                        }
                    }
                }
            }
        }

        // Variantes de Peso Tipográfico (Thin a Black)
        ColumnLayout {
            Layout.fillWidth: true
            spacing: 4

            Text { text: I18n.t("lockscreen.editor.typo.weight", "Font Weight"); color: Theme.muted; font { family: Theme.fontFamily; pixelSize: 10 } }

            Flow {
                Layout.fillWidth: true
                spacing: 4

                component WeightChip: Rectangle {
                    id: wc
                    property string label: ""
                    property int weightVal: Font.Normal
                    readonly property bool isSelected: root.stateRef.fontWeight === weightVal

                    implicitWidth: wcTxt.implicitWidth + 12
                    height: 22
                    radius: 4
                    color: isSelected ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.25) : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.06)
                    border.color: isSelected ? Theme.accent : "transparent"
                    border.width: 1

                    Text { id: wcTxt; anchors.centerIn: parent; text: wc.label; color: wc.isSelected ? Theme.accent : Theme.text; font { family: Theme.fontFamily; pixelSize: 9; bold: wc.isSelected } }
                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.stateRef.fontWeight = wc.weightVal
                    }
                }

                WeightChip { label: "Thin"; weightVal: Font.Thin }
                WeightChip { label: "ExtraLight"; weightVal: Font.ExtraLight }
                WeightChip { label: "Light"; weightVal: Font.Light }
                WeightChip { label: "Regular"; weightVal: Font.Normal }
                WeightChip { label: "Medium"; weightVal: Font.Medium }
                WeightChip { label: "SemiBold"; weightVal: Font.DemiBold }
                WeightChip { label: "Bold"; weightVal: Font.Bold }
                WeightChip { label: "ExtraBold"; weightVal: Font.ExtraBold }
                WeightChip { label: "Black"; weightVal: Font.Black }
            }
        }

        SquishySwitch {
            label: I18n.t("lockscreen.editor.typo.italic", "Italic Style")
            checked: root.stateRef.fontItalic
            onToggled: val => root.stateRef.fontItalic = val
        }

        KitchenSinkSlider {
            label: I18n.t("lockscreen.editor.typo.size", "Base Font Size")
            propertyKey: "baseFontSize"
            stateRef: root.stateRef
            value: root.stateRef.baseFontSize
            from: 8; to: 300; stepSize: 1; suffix: " pt"
            onValueModified: val => root.stateRef.baseFontSize = val
        }

        KitchenSinkSlider {
            label: I18n.t("lockscreen.editor.typo.tracking", "Letter Spacing (Tracking)")
            propertyKey: "letterSpacing"
            stateRef: root.stateRef
            value: root.stateRef.letterSpacing
            from: -10; to: 30; stepSize: 0.5; decimals: 1; suffix: " px"
            onValueModified: val => root.stateRef.letterSpacing = val
        }

        // Alineación Horizontal del Texto
        ColumnLayout {
            Layout.fillWidth: true
            spacing: 4

            Text { text: I18n.t("lockscreen.editor.typo.align", "Text Alignment"); color: Theme.muted; font { family: Theme.fontFamily; pixelSize: 10 } }

            RowLayout {
                Layout.fillWidth: true
                spacing: 4

                component AlignBtn: Rectangle {
                    id: ab
                    property string alignMode: "center"
                    property string label: ""
                    readonly property bool isSelected: (root.stateRef.textAlign || "center") === alignMode

                    Layout.fillWidth: true
                    height: 26
                    radius: 6
                    color: isSelected ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.25) : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.05)
                    border.color: isSelected ? Theme.accent : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.08)
                    border.width: 1

                    Text {
                        anchors.centerIn: parent
                        text: ab.label
                        color: ab.isSelected ? Theme.accent : Theme.text
                        font { family: Theme.fontFamily; pixelSize: 10; bold: ab.isSelected }
                    }

                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.stateRef.textAlign = ab.alignMode
                    }
                }

                AlignBtn { label: I18n.t("lockscreen.editor.typo.al_left", "Left"); alignMode: "left" }
                AlignBtn { label: I18n.t("lockscreen.editor.typo.al_center", "Center"); alignMode: "center" }
                AlignBtn { label: I18n.t("lockscreen.editor.typo.al_right", "Right"); alignMode: "right" }
                AlignBtn { label: I18n.t("lockscreen.editor.typo.al_just", "Justify"); alignMode: "justify" }
            }
        }
    }
}
