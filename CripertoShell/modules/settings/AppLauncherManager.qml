// AppLauncherManager.qml — Vista de control/configuración propia para el lanzador de aplicaciones (AppLauncher).
// Mantiene los mismos elementos de la interfaz original (del SchemaForm),
// pero con un archivo QML dedicado y enlace directo a las propiedades de AppService.

import "."

import QtQuick
import QtQuick.Layouts
import QtQuick.Effects
import QtQuick.Controls
import Quickshell
import Quickshell.Io
import Quickshell.Widgets
import CripertoShell 1.0

Item {
    id: root

    // Estado Modal de Edición de Bangs
    property bool   bangEditMode:   false
    property int    bangEditIndex:  -1      // -1 = nuevo, >= 0 = editar
    property string bangEditName:   ""
    property string bangEditPrefix: ""
    property string bangEditUrl:    ""

    // Validaciones para el modal
    readonly property bool _bangPrefixValid:  bangEditPrefix.trim().length >= 1
    readonly property bool _bangUrlValid:     bangEditUrl.indexOf("{query}") >= 0
    readonly property bool _bangNameValid:    bangEditName.trim().length > 0
    readonly property bool _bangNoDuplicate: {
        if (!_bangPrefixValid) return true
        var pLow = "!" + bangEditPrefix.toLowerCase().trim()
        var list = AppService.bangsList
        for (var i = 0; i < list.length; i++) {
            if (bangEditIndex >= 0 && i === bangEditIndex) continue
            if (list[i].prefix.toLowerCase() === pLow) return false
        }
        return true
    }
    readonly property bool _bangCanSave: _bangPrefixValid && _bangUrlValid && _bangNameValid && _bangNoDuplicate

    // Componentes de Formulario Reutilizables (Estilo SchemaForm)
    component FormSwitch: Rectangle {
        id: sw
        property bool checked: false
        property string label: ""
        property string help: ""
        signal toggled()

        width: parent ? parent.width : 0
        implicitHeight: 48
        radius: 8
        color: "transparent"
        border.color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.06)
        border.width: 1

        RowLayout {
            anchors.fill: parent
            anchors.leftMargin: 12
            anchors.rightMargin: 12
            spacing: 10

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 2

                Text {
                    text: sw.label
                    color: Theme.text
                    font { pixelSize: 13; family: Theme.fontFamily }
                }

                Text {
                    visible: text !== ""
                    text: sw.help
                    color: Theme.muted
                    elide: Text.ElideRight
                    Layout.fillWidth: true
                    font { pixelSize: 11; family: Theme.fontFamily }
                }
            }

            Rectangle {
                id: swRect
                width: 40
                height: 22
                radius: 11
                Layout.alignment: Qt.AlignRight | Qt.AlignVCenter
                color: sw.checked
                    ? Qt.hsva(Theme.success.hsvHue, Theme.success.hsvSaturation, Theme.success.hsvValue, 0.7)
                    : Qt.hsva(Theme.muted.hsvHue, Theme.muted.hsvSaturation, Theme.muted.hsvValue, 0.35)

                Rectangle {
                    id: swThumb
                    width: swMouse.pressed ? 19 : 14
                    height: 14
                    radius: 7
                    color: Theme.text
                    anchors.verticalCenter: parent.verticalCenter
                    x: sw.checked ? parent.width - width - 4 : 4

                    Behavior on x {
                        enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                        NumberAnimation { duration: 250; easing.type: Easing.OutBack }
                    }
                    Behavior on width {
                        enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                        NumberAnimation { duration: 150; easing.type: Easing.OutCubic }
                    }
                }

                MouseArea {
                    id: swMouse
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: sw.toggled()
                }

                Behavior on color {
                    enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                    ColorAnimation { duration: 220 }
                }
            }
        }
    }

    component FormSlider: ColumnLayout {
        id: sl
        property string label: ""
        property string help: ""
        property real value: 0
        property real minV: 0
        property real maxV: 100
        property bool isInt: false
        property string syncFrom: ""
        property string suffix: ""
        signal moved(real v)

        width: parent ? parent.width : implicitWidth
        spacing: 6

        RowLayout {
            Layout.fillWidth: true

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 2

                Text {
                    text: sl.label
                    color: Theme.text
                    font { pixelSize: 13; family: Theme.fontFamily }
                }

                Text {
                    visible: sl.help !== ""
                    text: sl.help
                    color: Theme.muted
                    elide: Text.ElideRight
                    Layout.fillWidth: true
                    font { pixelSize: 11; family: Theme.fontFamily }
                }
            }

            Text {
                text: {
                    var currentVal = sl.isInt ? Math.round(sl.value) : sl.value
                    if (currentVal === -1 && sl.syncFrom) {
                        var sourceName = sl.syncFrom
                        var resolvedVal = ""
                        if (sourceName === "MainPanel") {
                            var mainMargin = BarStyleConfig.barStyle === "floating" ? BarStyleConfig.effectiveFloatingMargin : 0
                            resolvedVal = mainMargin + " px"
                        } else if (sourceName === "Hyprland") {
                            resolvedVal = HyprlandConfig.rounding + " px"
                        }
                        return I18n.t("config.schema.syncing_from", "sincronizando valor desde %1").replace("%1", sourceName) + (resolvedVal !== "" ? " (" + resolvedVal + ")" : "")
                    }
                    var formatted = sl.isInt ? currentVal.toString() : sl.value.toFixed(2)
                    return formatted + (sl.suffix || "")
                }
                color: Theme.accent
                font { pixelSize: 12; bold: true; family: Theme.fontFamily }
            }
        }

        Item {
            id: track
            readonly property real frac: (sl.value - sl.minV) / Math.max(0.0001, (sl.maxV - sl.minV))
            Layout.fillWidth: true
            Layout.preferredHeight: 6
            Layout.topMargin: 4
            Layout.leftMargin: 3
            Layout.rightMargin: 3

            Rectangle {
                anchors.fill: parent
                radius: 3
                color: Qt.hsva(Theme.muted.hsvHue, Theme.muted.hsvSaturation, Theme.muted.hsvValue, 0.16)
            }

            Rectangle {
                width: Math.max(height, track.frac * track.width)
                height: parent.height
                radius: 3
                color: Theme.accent
            }

            Rectangle {
                id: knob
                z: 1
                width: 8
                height: 18
                radius: 4
                anchors.verticalCenter: parent.verticalCenter
                x: track.frac * track.width - 4
                color: Theme.color2
                scale: kDrag.active ? 1.3 : (hKnob.hovered ? 1.15 : 1)

                HoverHandler { id: hKnob }
                DragHandler {
                    id: kDrag
                    target: null
                    xAxis.enabled: true
                    yAxis.enabled: false
                    onCentroidChanged: {
                        if (active) {
                            var nx = Math.max(0, Math.min(track.width, centroid.position.x + knob.x + 4));
                            var frac = nx / track.width;
                            var newVal = sl.minV + frac * (sl.maxV - sl.minV);
                            if (sl.isInt) newVal = Math.round(newVal);
                            sl.moved(newVal);
                        }
                    }
                }

                MouseArea {
                    anchors.fill: parent
                    acceptedButtons: Qt.NoButton
                    cursorShape: Qt.SizeHorCursor
                }

                Behavior on scale {
                    enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                    NumberAnimation { duration: 120; easing.type: Easing.OutBack }
                }
            }

            MouseArea {
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                onClicked: (mouse) => {
                    var frac = Math.max(0, Math.min(1, mouse.x / track.width));
                    var newVal = sl.minV + frac * (sl.maxV - sl.minV);
                    if (sl.isInt) newVal = Math.round(newVal);
                    sl.moved(newVal);
                }
            }
        }
    }

    component FormHeader: ColumnLayout {
        id: fh
        property string title: ""
        width: parent ? parent.width : implicitWidth
        spacing: 0

        Item {
            Layout.fillWidth: true
            height: 8
        }

        Text {
            text: fh.title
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

    component FormEnum: ColumnLayout {
        id: fe
        property string label: ""
        property string help: ""
        property var values: []
        property var labels: []
        property string value: ""
        signal selected(string val)

        width: parent ? parent.width : implicitWidth
        spacing: 6

        Text {
            text: fe.label
            color: Theme.text
            font { pixelSize: 13; family: Theme.fontFamily }
        }

        Rectangle {
            id: enumContainer
            property var segmentRefs: []
            readonly property int activeIndex: fe.values.indexOf(fe.value)
            property bool isLoaded: false

            Layout.fillWidth: true
            implicitHeight: 32
            radius: 10
            color: Qt.hsva(Theme.surface.hsvHue, Theme.surface.hsvSaturation, Theme.surface.hsvValue + 0.04, 0.35)
            border.color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.08)
            border.width: 1
            clip: true

            Component.onCompleted: {
                Qt.callLater(function() {
                    enumContainer.isLoaded = true;
                });
            }

            Rectangle {
                id: activeIndicator
                readonly property var activeRef: enumContainer.segmentRefs[enumContainer.activeIndex] ?? null
                property real idealX: activeRef ? activeRef.x + enumRow.x : 2
                property real idealWidth: activeRef ? activeRef.width : 0
                readonly property real leftBound: 2
                readonly property real rightBound: Math.max(leftBound, parent ? parent.width - 2 : 2)
                readonly property real visualLeft: Math.max(leftBound, idealX)
                readonly property real visualRight: Math.min(rightBound, idealX + idealWidth)

                z: 1
                height: parent.height - 4
                radius: 8
                anchors.verticalCenter: parent.verticalCenter
                color: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.14)
                border.color: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.25)
                border.width: 1
                x: visualLeft
                width: Math.max(0, visualRight - visualLeft)

                Behavior on idealX {
                    enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive && enumContainer.isLoaded
                    SpringAnimation {
                        spring: 4.5
                        damping: 0.35
                        mass: 0.65
                        epsilon: 0.25
                    }
                }
                Behavior on idealWidth {
                    enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive && enumContainer.isLoaded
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
                    model: fe.values

                    delegate: Rectangle {
                        id: segmentBtn
                        required property var modelData
                        required property int index
                        readonly property bool isSelected: modelData === fe.value

                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        color: "transparent"
                        Component.onCompleted: {
                            var refs = enumContainer.segmentRefs.slice();
                            refs[index] = segmentBtn;
                            enumContainer.segmentRefs = refs;
                        }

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
                                text: (index < fe.labels.length) ? fe.labels[index] : modelData
                                color: segmentBtn.isSelected ? Theme.accent : Theme.muted
                                onTextChanged: segmentTextClip.offset = 0
                                font {
                                    pixelSize: 11
                                    bold: segmentBtn.isSelected
                                    family: Theme.fontFamily
                                }
                                Behavior on color {
                                    enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                                    ColorAnimation { duration: 120 }
                                }
                            }
                        }

                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: fe.selected(modelData)
                        }
                    }
                }
            }
        }

        Text {
            visible: text !== ""
            text: fe.help
            color: Theme.muted
            Layout.fillWidth: true
            wrapMode: Text.WordWrap
            font { pixelSize: 11; family: Theme.fontFamily }
        }
    }

    // Estructura de la Vista de Configuración

    Flickable {
        anchors.fill: parent
        contentHeight: mainCol.implicitHeight + 24
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        ScrollBar.vertical: CustomScrollBar { id: vbar }

        ColumnLayout {
            id: mainCol
            x: 10
            width: parent.width - 20 - vbar.reservedSpace
            spacing: 14

            // Título del Módulo
            ColumnLayout {
                Layout.fillWidth: true
                Layout.topMargin: 2
                Layout.bottomMargin: 6
                spacing: 4

                Text {
                    text: I18n.t("config.modules.applauncher")
                    color: Theme.text
                    font {
                        pixelSize: 22
                        bold: true
                        family: Theme.fontFamilyDisplay
                    }
                }

                Text {
                    text: I18n.t("config.schema.preferences_of", "Preferencias de") + " " + I18n.t("config.modules.applauncher").toLowerCase()
                    color: Theme.muted
                    font {
                        pixelSize: 11
                        family: Theme.fontFamily
                    }
                }
            }

            // Búsqueda
            FormHeader {
                title: I18n.t("config.applauncher.header_search")
            }

            FormSwitch {
                checked: AppService.search_generic_name
                label: I18n.t("config.applauncher.search_generic")
                help: I18n.t("config.applauncher.search_generic_comment")
                onToggled: AppService.search_generic_name = !AppService.search_generic_name
            }

            FormSwitch {
                checked: AppService.search_categories
                label: I18n.t("config.applauncher.search_categories")
                help: I18n.t("config.applauncher.search_categories_comment")
                onToggled: AppService.search_categories = !AppService.search_categories
            }

            FormSwitch {
                checked: AppService.search_keywords
                label: I18n.t("config.applauncher.search_keywords")
                help: I18n.t("config.applauncher.search_keywords_comment")
                onToggled: AppService.search_keywords = !AppService.search_keywords
            }

            FormSwitch {
                checked: AppService.enable_calculator
                label: I18n.t("config.applauncher.enable_calculator")
                help: I18n.t("config.applauncher.enable_calculator_comment")
                onToggled: AppService.enable_calculator = !AppService.enable_calculator
            }

            // Portapapeles
            FormHeader {
                title: I18n.t("config.applauncher.header_clipboard")
            }

            FormEnum {
                label: I18n.t("config.applauncher.preview_position")
                help: I18n.t("config.applauncher.preview_position_comment")
                value: AppService.preview_position
                values: ["right", "left", "top", "bottom"]
                labels: [
                    I18n.t("config.applauncher.preview_pos_right"),
                    I18n.t("config.applauncher.preview_pos_left"),
                    I18n.t("config.applauncher.preview_pos_top"),
                    I18n.t("config.applauncher.preview_pos_bottom")
                ]
                onSelected: (val) => { AppService.preview_position = val }
            }

            FormSlider {
                label: I18n.t("config.applauncher.preview_width")
                value: AppService.preview_width
                minV: 80
                maxV: 800
                isInt: true
                onMoved: (v) => { AppService.preview_width = v }
            }

            FormSlider {
                label: I18n.t("config.applauncher.preview_height")
                value: AppService.preview_height
                minV: 60
                maxV: 600
                isInt: true
                onMoved: (v) => { AppService.preview_height = v }
            }

            FormSwitch {
                checked: AppService.show_shortcut_hint
                label: I18n.t("config.applauncher.show_hint")
                help: I18n.t("config.applauncher.show_hint_comment")
                onToggled: AppService.show_shortcut_hint = !AppService.show_shortcut_hint
            }

            // Apariencia
            FormHeader {
                title: I18n.t("config.applauncher.header_appearance")
            }

            FormSlider {
                label: I18n.t("config.applauncher.bg_opacity")
                value: AppService.bgOpacity
                minV: 0.10
                maxV: 1.0
                isInt: false
                onMoved: (v) => { AppService.bgOpacity = v }
            }

            FormSlider {
                label: I18n.t("config.applauncher.compact_radius")
                help: I18n.t("config.applauncher.compact_radius_comment")
                value: AppService.compactRadius
                minV: -1
                maxV: 36
                isInt: true
                syncFrom: "Hyprland"
                suffix: " px"
                onMoved: (v) => { AppService.compactRadius = v }
            }

            FormSlider {
                label: I18n.t("config.applauncher.expanded_radius")
                help: I18n.t("config.applauncher.expanded_radius_comment")
                value: AppService.expandedRadius
                minV: -1
                maxV: 36
                isInt: true
                syncFrom: "Hyprland"
                suffix: " px"
                onMoved: (v) => { AppService.expandedRadius = v }
            }

            FormSlider {
                label: I18n.t("config.applauncher.highlight_radius")
                help: I18n.t("config.applauncher.highlight_radius_comment")
                value: AppService.highlightRadius
                minV: -1
                maxV: 36
                isInt: true
                syncFrom: "Hyprland"
                suffix: " px"
                onMoved: (v) => { AppService.highlightRadius = v }
            }

            FormSwitch {
                checked: AppService.show_separator
                label: I18n.t("config.applauncher.show_separator")
                help: I18n.t("config.applauncher.show_separator_comment")
                onToggled: AppService.show_separator = !AppService.show_separator
            }

            FormSwitch {
                checked: AppService.show_highlight_indicator
                label: I18n.t("config.applauncher.show_highlight_indicator")
                help: I18n.t("config.applauncher.show_highlight_indicator_comment")
                onToggled: AppService.show_highlight_indicator = !AppService.show_highlight_indicator
            }

            // Bangs: Búsquedas Rápidas
            FormHeader {
                title: I18n.t("config.applauncher.header_bangs")
            }

            FormSwitch {
                checked: AppService.enable_bangs
                label: I18n.t("config.applauncher.enable_bangs")
                help: I18n.t("config.applauncher.enable_bangs_comment")
                onToggled: AppService.enable_bangs = !AppService.enable_bangs
            }

            Text {
                text: I18n.t("config.applauncher.bangs_description")
                color: Theme.muted
                font { pixelSize: 11; family: Theme.fontFamily }
                Layout.fillWidth: true
                wrapMode: Text.WordWrap
            }

            // Lista de bangs
            ColumnLayout {
                id: bangsList
                Layout.fillWidth: true
                spacing: 6

                Repeater {
                    model: AppService.bangsList

                    delegate: Rectangle {
                        id: bangCard
                        required property var modelData
                        required property int index
                        Layout.fillWidth: true
                        height: 54
                        radius: 8
                        color: Qt.hsva(Theme.surface.hsvHue, Theme.surface.hsvSaturation, Theme.surface.hsvValue + 0.02, 1.0)
                        border.color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.08)
                        border.width: 1

                        HoverHandler { id: bangCardHov }

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 12
                            anchors.rightMargin: 10
                            spacing: 10

                            // Favicon
                            ClippingRectangle {
                                width: 28; height: 28
                                radius: 6
                                color: "transparent"
                                Layout.alignment: Qt.AlignVCenter

                                Image {
                                    id: bangFavico
                                    anchors.fill: parent
                                    source: {
                                        var path = AppService.bangIconPath(modelData.prefix)
                                        return "file://" + path + "?v=" + AppService.faviconVersion
                                    }
                                    asynchronous: true
                                    cache: true
                                    smooth: true
                                    fillMode: Image.PreserveAspectCrop
                                    sourceSize: Qt.size(28, 28)
                                    visible: status === Image.Ready && paintedWidth > 0
                                }
                                Rectangle {
                                    visible: !bangFavico.visible
                                    anchors.fill: parent
                                    radius: 6
                                    color: Qt.hsva(Theme.accent.hsvHue, Math.min(1, Theme.accent.hsvSaturation * 0.55), Math.min(1, Theme.accent.hsvValue), 0.24)
                                    Text {
                                        anchors.centerIn: parent
                                        text: modelData.name ? modelData.name.charAt(0).toUpperCase() : "?"
                                        color: Theme.accent
                                        font { pixelSize: 13; bold: true; family: Theme.fontFamily }
                                    }
                                }
                            }

                            // Info: nombre + prefijo + URL
                            ColumnLayout {
                                Layout.fillWidth: true
                                spacing: 2

                                RowLayout {
                                    spacing: 6
                                    Text {
                                        text: modelData.name
                                        color: Theme.text
                                        font { pixelSize: 13; bold: true; family: Theme.fontFamily }
                                    }
                                    // Badge de prefijo
                                    Rectangle {
                                        height: 18
                                        width: prefixLbl.implicitWidth + 12
                                        radius: 4
                                        color: Qt.hsva(Theme.color2.hsvHue, Theme.color2.hsvSaturation, Theme.color2.hsvValue, 0.15)
                                        border.color: Qt.hsva(Theme.color2.hsvHue, Theme.color2.hsvSaturation, Theme.color2.hsvValue, 0.35)
                                        border.width: 1
                                        Text {
                                            id: prefixLbl
                                            anchors.centerIn: parent
                                            text: modelData.prefix
                                            color: Theme.color2
                                            font { pixelSize: 10; bold: true; family: Theme.fontFamilyMonospace }
                                        }
                                    }
                                }

                                // URL con {query} resaltado
                                Item {
                                    Layout.fillWidth: true
                                    height: urlRow.implicitHeight
                                    clip: true

                                    Row {
                                        id: urlRow
                                        spacing: 0
                                        width: parent.width

                                        property var _parts: {
                                            var url = modelData.url || ""
                                            var idx = url.indexOf("{query}")
                                            if (idx < 0) return [{ text: url, isQuery: false }]
                                            return [
                                                { text: url.slice(0, idx), isQuery: false },
                                                { text: "{query}", isQuery: true },
                                                { text: url.slice(idx + 7), isQuery: false }
                                            ]
                                        }

                                        Repeater {
                                            model: urlRow._parts
                                            delegate: Text {
                                                required property var modelData
                                                text: modelData.text
                                                color: modelData.isQuery ? Theme.accent : Theme.muted
                                                font {
                                                    pixelSize: 10
                                                    family: Theme.fontFamily
                                                    bold: modelData.isQuery
                                                }
                                                elide: Text.ElideRight
                                                width: Math.min(implicitWidth, urlRow.width)
                                            }
                                        }
                                    }
                                }
                            }

                            // Botones Editar / Eliminar (Estilo ShortcutsManager)
                            RowLayout {
                                spacing: 6
                                opacity: bangCardHov.hovered ? 1.0 : 0.45
                                Behavior on opacity { enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive; NumberAnimation { duration: 150 } }
                                // Botón editar
                                SettingsActionButton {
                                    id: editBangBtn
                                    implicitWidth: 30
                                    implicitHeight: 30
                                    iconSize: 15
                                    iconSource: Theme.iconsPath + "edit.svg"
                                    btnColor: Theme.accent
                                    tooltipText: I18n.t("config.applauncher.bang_modal_edit")
                                    onClicked: {
                                        bangEditIndex = index
                                        bangEditName = modelData.name
                                        var cleanPrefix = modelData.prefix.startsWith("!") ? modelData.prefix.slice(1) : modelData.prefix
                                        bangEditPrefix = cleanPrefix
                                        bangEditUrl = modelData.url
                                        bangEditNameInput.text = modelData.name
                                        bangEditPrefixInput.text = cleanPrefix
                                        bangEditUrlInput.text = modelData.url
                                        bangEditMode = true
                                    }
                                }

                                // Botón eliminar
                                SettingsActionButton {
                                    id: delBangBtn
                                    implicitWidth: 30
                                    implicitHeight: 30
                                    iconSize: 15
                                    iconSource: Theme.iconsPath + "delete.svg"
                                    btnColor: Theme.danger
                                    tooltipText: "Eliminar búsqueda rápida"
                                    onClicked: AppService.deleteBang(index)
                                }
                            }
                        }
                    }
                }
            }

            // Botón Añadir Bang
            SettingsActionButton {
                id: addBangBtn
                Layout.fillWidth: true
                implicitHeight: 36
                text: I18n.t("config.applauncher.bang_add")
                iconSource: Theme.iconsPath + "add.svg"
                iconSize: 14
                btnColor: Theme.accent
                fontSize: 12
                onClicked: {
                    bangEditIndex = -1
                    bangEditName = ""
                    bangEditPrefix = ""
                    bangEditUrl = ""
                    bangEditNameInput.text = ""
                    bangEditPrefixInput.text = ""
                    bangEditUrlInput.text = ""
                    bangEditMode = true
                }
            }

            // Footer: Restaurar defaults
            Item {
                Layout.fillWidth: true
                height: 8
            }

            RowLayout {
                Layout.fillWidth: true
                Layout.topMargin: 6
                spacing: 8

                Item {
                    Layout.fillWidth: true
                }

                SettingsActionButton {
                    id: resetBtn
                    implicitHeight: 32
                    fontSize: 12
                    text: I18n.t("config.schema.restore_defaults", "Restaurar valores por defecto")
                    btnColor: Theme.warning
                    onClicked: {
                        AppService.search_generic_name = true;
                        AppService.search_categories = false;
                        AppService.search_keywords = false;
                        AppService.preview_position = "right";
                        AppService.preview_width = 320;
                        AppService.preview_height = 180;
                        AppService.show_shortcut_hint = true;
                        AppService.bgOpacity = 0.75;
                        AppService.compactRadius = -1;
                        AppService.expandedRadius = -1;
                        AppService.highlightRadius = 10;
                        AppService.bangsJson = JSON.stringify([
                            {name:"YouTube",prefix:"!yt",url:"https://www.youtube.com/results?search_query={query}",icon:""},
                            {name:"X",prefix:"!x",url:"https://x.com/search?q={query}",icon:""},
                            {name:"Reddit",prefix:"!r",url:"https://www.reddit.com/search/?q={query}",icon:""},
                            {name:"DuckDuckGo",prefix:"!d",url:"https://duckduckgo.com/?q={query}",icon:""},
                            {name:"TikTok",prefix:"!tt",url:"https://www.tiktok.com/search?q={query}",icon:""}
                        ]);
                    }
                }
            }
        }
    }

    // MODAL: Crear / Editar Bang
    Rectangle {
        id: bangEditOverlay
        anchors.fill: parent
        color: "#D9050508"
        visible: root.bangEditMode
        z: 100

        MouseArea {
            anchors.fill: parent
            onClicked: root.bangEditMode = false
        }

        Rectangle {
            id: bangEditCard
            anchors.centerIn: parent
            width: 460
            height: bangEditCardCol.implicitHeight + 48
            radius: 16
            color: Qt.hsva(Theme.surface.hsvHue, Theme.surface.hsvSaturation, Theme.surface.hsvValue + 0.02, 1.0)
            border.color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.12)
            border.width: 1

            layer.enabled: bangEditOverlay.visible && !GamemodeService.gamemodeActive
            layer.effect: MultiEffect {
                shadowEnabled: true
                shadowColor: "#E0000000"
                shadowBlur: 0.8
                shadowVerticalOffset: 12
            }

            MouseArea { anchors.fill: parent }

            ColumnLayout {
                id: bangEditCardCol
                anchors {
                    top: parent.top; left: parent.left; right: parent.right
                    margins: 26
                }
                spacing: 14

                // Título
                Text {
                    text: root.bangEditIndex >= 0
                        ? I18n.t("config.applauncher.bang_modal_edit")
                        : I18n.t("config.applauncher.bang_modal_new")
                    color: Theme.accent
                    font { pixelSize: 11; bold: true; family: Theme.fontFamilyDisplay; letterSpacing: 1.0 }
                    Layout.alignment: Qt.AlignHCenter
                }

                // Campo Nombre
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 4
                    Text { text: I18n.t("config.applauncher.bang_name_label"); color: Theme.muted; font { pixelSize: 10; family: Theme.fontFamily } }
                    Rectangle {
                        Layout.fillWidth: true; height: 36; radius: 10
                        color: Qt.hsva(Theme.surface.hsvHue, Math.min(1, Theme.surface.hsvSaturation), Math.min(1, Theme.surface.hsvValue + 0.04), 0.35)
                        border.color: bangEditNameInput.activeFocus
                            ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.65)
                            : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.12)
                        border.width: 1
                        TextInput {
                            id: bangEditNameInput
                            anchors.fill: parent; anchors.leftMargin: 12; anchors.rightMargin: 12
                            color: Theme.text
                            font { pixelSize: 13; family: Theme.fontFamily }
                            verticalAlignment: TextInput.AlignVCenter
                            selectByMouse: true; clip: true
                            CustomTextCursor {}
                            onTextChanged: root.bangEditName = text
                            Text {
                                text: I18n.t("config.applauncher.bang_name_placeholder")
                                color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.35)
                                visible: parent.text === ""
                                font: parent.font
                                anchors.verticalCenter: parent.verticalCenter
                            }
                            MouseArea {
                                anchors.fill: parent
                                acceptedButtons: Qt.RightButton
                                onClicked: (mouse) => {
                                    if (mouse.button === Qt.RightButton) {
                                        sharedContextMenu.open(parent)
                                    }
                                }
                            }
                        }
                    }
                }

                // Campo Prefijo (Diseño con '!' rígido a la izquierda y el text input a la derecha)
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 4
                    Text { text: I18n.t("config.applauncher.bang_prefix_label"); color: Theme.muted; font { pixelSize: 10; family: Theme.fontFamily } }
                    Rectangle {
                        Layout.fillWidth: true; height: 36; radius: 10
                        color: Qt.hsva(Theme.surface.hsvHue, Math.min(1, Theme.surface.hsvSaturation), Math.min(1, Theme.surface.hsvValue + 0.04), 0.35)
                        border.color: {
                            if (bangEditPrefixInput.activeFocus) return Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.65)
                            if (root.bangEditPrefix.length > 0 && !root._bangPrefixValid) return Qt.hsva(Theme.danger.hsvHue, Theme.danger.hsvSaturation, Theme.danger.hsvValue, 0.65)
                            if (!root._bangNoDuplicate) return Qt.hsva(Theme.danger.hsvHue, Theme.danger.hsvSaturation, Theme.danger.hsvValue, 0.65)
                            return Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.12)
                        }
                        border.width: 1

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 12
                            anchors.rightMargin: 12
                            spacing: 2

                            Text {
                                text: "!"
                                color: Theme.accent
                                font { pixelSize: 14; bold: true; family: Theme.fontFamilyMonospace }
                                Layout.alignment: Qt.AlignVCenter
                            }

                            TextInput {
                                id: bangEditPrefixInput
                                Layout.fillWidth: true
                                color: Theme.text
                                font { pixelSize: 13; family: Theme.fontFamilyMonospace }
                                verticalAlignment: TextInput.AlignVCenter
                                selectByMouse: true; clip: true
                                CustomTextCursor {}
                                onTextChanged: root.bangEditPrefix = text
                                Text {
                                    text: "yt, ddg, gh..."
                                    color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.35)
                                    visible: parent.text === ""
                                    font: parent.font
                                    anchors.verticalCenter: parent.verticalCenter
                                }
                                MouseArea {
                                    anchors.fill: parent
                                    acceptedButtons: Qt.RightButton
                                    onClicked: (mouse) => {
                                        if (mouse.button === Qt.RightButton) {
                                            sharedContextMenu.open(parent)
                                        }
                                    }
                                }
                            }
                        }
                    }
                    Text {
                        visible: root.bangEditPrefix.length > 0 && !root._bangNoDuplicate
                        text: I18n.t("config.applauncher.bang_prefix_duplicate")
                        color: Theme.danger
                        font { pixelSize: 10; bold: true; family: Theme.fontFamily }
                    }
                }

                // Campo URL
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 4
                    Text { text: I18n.t("config.applauncher.bang_url_label"); color: Theme.muted; font { pixelSize: 10; family: Theme.fontFamily } }
                    Rectangle {
                        Layout.fillWidth: true; height: 36; radius: 10
                        color: Qt.hsva(Theme.surface.hsvHue, Math.min(1, Theme.surface.hsvSaturation), Math.min(1, Theme.surface.hsvValue + 0.04), 0.35)
                        border.color: {
                            if (bangEditUrlInput.activeFocus) return Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.65)
                            if (root.bangEditUrl.length > 0 && !root._bangUrlValid) return Qt.hsva(Theme.danger.hsvHue, Theme.danger.hsvSaturation, Theme.danger.hsvValue, 0.65)
                            return Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.12)
                        }
                        border.width: 1
                        TextInput {
                            id: bangEditUrlInput
                            anchors.fill: parent; anchors.leftMargin: 12; anchors.rightMargin: 12
                            color: Theme.text
                            font { pixelSize: 12; family: Theme.fontFamily }
                            verticalAlignment: TextInput.AlignVCenter
                            selectByMouse: true; clip: true
                            CustomTextCursor {}
                            onTextChanged: root.bangEditUrl = text
                            Text {
                                text: I18n.t("config.applauncher.bang_url_placeholder")
                                color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.35)
                                visible: parent.text === ""
                                font: parent.font
                                anchors.verticalCenter: parent.verticalCenter
                            }
                            MouseArea {
                                anchors.fill: parent
                                acceptedButtons: Qt.RightButton
                                onClicked: (mouse) => {
                                    if (mouse.button === Qt.RightButton) {
                                        sharedContextMenu.open(parent)
                                    }
                                }
                            }
                        }
                    }
                    Text {
                        visible: root.bangEditUrl.length > 0 && !root._bangUrlValid
                        text: I18n.t("config.applauncher.bang_url_missing_query")
                        color: Theme.danger
                        font { pixelSize: 10; bold: true; family: Theme.fontFamily }
                    }
                }

                // Botones
                RowLayout {
                    Layout.alignment: Qt.AlignHCenter
                    spacing: 12

                    // Guardar
                    SettingsActionButton {
                        text: I18n.t("config.applauncher.bang_save")
                        btnColor: Theme.accent
                        implicitHeight: 34
                        horizontalPadding: 28
                        fontSize: 12
                        active: root._bangCanSave
                        onClicked: {
                            var finalPrefix = "!" + root.bangEditPrefix.trim()
                            if (root.bangEditIndex >= 0)
                                AppService.editBang(root.bangEditIndex, root.bangEditName.trim(), finalPrefix, root.bangEditUrl.trim())
                            else
                                AppService.addBang(root.bangEditName.trim(), finalPrefix, root.bangEditUrl.trim())
                            root.bangEditMode = false
                        }
                    }

                    // Cancelar
                    SettingsActionButton {
                        text: I18n.t("config.applauncher.bang_cancel")
                        btnColor: Theme.color2
                        implicitHeight: 34
                        horizontalPadding: 28
                        fontSize: 12
                        onClicked: root.bangEditMode = false
                    }
                }
            }
        }
    }

    ContextMenu {
        id: sharedContextMenu
    }
}
