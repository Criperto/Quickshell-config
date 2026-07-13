// AppLauncherManager.qml — Vista de control/configuración propia para el lanzador de aplicaciones (AppLauncher).
// Mantiene los mismos elementos de la interfaz original (del SchemaForm),
// pero con un archivo QML dedicado y enlace directo a las propiedades de AppService.

import "."
import ".."
import QtQuick
import QtQuick.Layouts
import QtQuick.Effects
import QtQuick.Controls
import Quickshell
import Quickshell.Io
import Quickshell.Widgets
import quickshell 1.0

Item {
    id: root

    // ── Componentes de Formulario Reutilizables (Estilo SchemaForm) ─────────────────────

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
                        NumberAnimation { duration: 250; easing.type: Easing.OutBack }
                    }
                    Behavior on width {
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
                    ColorAnimation { duration: 220 }
                }
            }
        }
    }

    component FormSlider: ColumnLayout {
        id: sl
        property string label: ""
        property real value: 0
        property real minV: 0
        property real maxV: 100
        property bool isInt: false
        signal moved(real v)

        width: parent ? parent.width : implicitWidth
        spacing: 6

        RowLayout {
            Layout.fillWidth: true

            Text {
                Layout.fillWidth: true
                text: sl.label
                color: Theme.text
                font { pixelSize: 13; family: Theme.fontFamily }
            }

            Text {
                text: sl.isInt ? Math.round(sl.value).toString() : sl.value.toFixed(2)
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
            property bool enableAnimation: false

            Layout.fillWidth: true
            implicitHeight: 32
            radius: 10
            color: Qt.hsva(Theme.surface.hsvHue, Theme.surface.hsvSaturation, Theme.surface.hsvValue + 0.04, 1)
            border.color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.08)
            border.width: 1
            clip: true

            onActiveIndexChanged: {
                if (isLoaded) {
                    enableAnimation = true;
                    animTimer.restart();
                }
            }
            Component.onCompleted: {
                Qt.callLater(function() {
                    enumContainer.isLoaded = true;
                });
            }

            Timer {
                id: animTimer
                interval: 350
                repeat: false
                onTriggered: enumContainer.enableAnimation = false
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
                    enabled: enumContainer.enableAnimation
                    NumberAnimation { duration: 240; easing.type: Easing.OutBack }
                }
                Behavior on idealWidth {
                    enabled: enumContainer.enableAnimation
                    NumberAnimation { duration: 180; easing.type: Easing.OutBack }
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

    // ── Estructura de la Vista de Configuración ──────────────────────────────────────────

    Flickable {
        anchors.fill: parent
        contentHeight: mainCol.implicitHeight + 24
        clip: true
        boundsBehavior: Flickable.StopAtBounds

        ScrollBar.vertical: ScrollBar {
            policy: ScrollBar.AsNeeded
            visible: size < 1.0
            contentItem: Rectangle {
                implicitWidth: 4; radius: 2
                color: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.45)
            }
        }

        ColumnLayout {
            id: mainCol
            x: 10
            width: parent.width - 22
            spacing: 14

            // ── Título del Módulo ───────────────────────────────────────────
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

            // ── Búsqueda ────────────────────────────────────────────────────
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

            // ── Portapapeles ────────────────────────────────────────────────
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

            // ── Apariencia ──────────────────────────────────────────────────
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

            // ── Footer: Restaurar defaults ──────────────────────────────────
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

                Rectangle {
                    id: resetBtn
                    implicitWidth: resetLbl.implicitWidth + 24
                    implicitHeight: 32
                    radius: 8
                    color: resetMa.pressed 
                        ? Qt.hsva(Theme.warning.hsvHue, Theme.warning.hsvSaturation, Math.min(1, Theme.warning.hsvValue + 0.15), 0.6) 
                        : (resetHov.containsMouse ? Qt.hsva(Theme.warning.hsvHue, Theme.warning.hsvSaturation, Theme.warning.hsvValue, 0.42) : Qt.hsva(Theme.warning.hsvHue, Theme.warning.hsvSaturation, Theme.warning.hsvValue, 0.28))
                    scale: resetMa.pressed ? 0.94 : 1

                    HoverHandler {
                        id: resetHov
                    }

                    Text {
                        id: resetLbl
                        anchors.centerIn: parent
                        text: I18n.t("config.schema.restore_defaults", "Restaurar valores por defecto")
                        color: Theme.warning
                        font {
                            pixelSize: 12
                            bold: true
                            family: Theme.fontFamily
                        }
                    }

                    MouseArea {
                        id: resetMa
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            AppService.search_generic_name = true;
                            AppService.search_categories = false;
                            AppService.search_keywords = false;
                            AppService.preview_position = "right";
                            AppService.preview_width = 320;
                            AppService.preview_height = 180;
                            AppService.show_shortcut_hint = true;
                            AppService.bgOpacity = 0.75;
                        }
                    }

                    Behavior on scale {
                        NumberAnimation {
                            duration: 80
                            easing.type: Easing.OutQuad
                        }
                    }

                    Behavior on color {
                        ColorAnimation {
                            duration: 150
                        }
                    }
                }
            }
        }
    }
}
