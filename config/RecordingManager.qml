// RecordingManager.qml — Ventana de configuración de Grabación de pantalla.

import "."
import ".."
import QtQuick
import QtQuick.Controls
import QtQuick.Effects
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Widgets
import Quickshell.Services.Pipewire
import quickshell 1.0

Item {
    id: root

    // Sinks model
    property var sinkOptions: {
        var list = [];
        var nodes = Pipewire.nodes.values;
        for (var i = 0; i < nodes.length; i++) {
            var n = nodes[i];
            if (n.properties && n.properties["media.class"] === "Audio/Sink") {
                list.push({ value: n.name, label: n.description || n.name });
            }
        }
        return list;
    }

    // Sources model
    property var sourceOptions: {
        var list = [];
        var nodes = Pipewire.nodes.values;
        for (var i = 0; i < nodes.length; i++) {
            var n = nodes[i];
            if (n.properties && n.properties["media.class"] === "Audio/Source") {
                list.push({ value: n.name, label: n.description || n.name });
            }
        }
        return list;
    }

    // ── Local Components ──────────────────────────────────────────────────
    component SectionLabel: ColumnLayout {
        id: secLbl
        Layout.fillWidth: true
        property string label: ""
        spacing: 0

        Item { Layout.fillWidth: true; height: 8 }

        Text {
            text: secLbl.label
            color: Theme.accent
            font { pixelSize: 11; bold: true; family: Theme.fontFamily; capitalization: Font.AllUppercase; letterSpacing: 1.2 }
        }

        Rectangle {
            Layout.fillWidth: true; height: 1
            color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.08)
        }

        Item { Layout.fillWidth: true; height: 4 }
    }

    component FormRow: Rectangle {
        id: row
        property string title: ""
        property string comment: ""
        property bool active: true
        Layout.fillWidth: true
        implicitHeight: comment !== "" ? 54 : 44
        radius: 8
        color: "transparent"
        border.color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.06)
        border.width: 1
        opacity: active ? 1.0 : 0.45

        default property alias content: rowContent.data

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
                    font { pixelSize: 13; family: Theme.fontFamily }
                }
                Text {
                    visible: row.comment !== ""
                    text: row.comment
                    color: Theme.muted
                    elide: Text.ElideRight
                    Layout.fillWidth: true
                    font { pixelSize: 11; family: Theme.fontFamily }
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

        width: 38; height: 20; radius: 10
        color: sw.checked
            ? Qt.hsva(Theme.success.hsvHue, Theme.success.hsvSaturation, Theme.success.hsvValue, 0.75)
            : Qt.hsva(Theme.muted.hsvHue, Theme.muted.hsvSaturation, Theme.muted.hsvValue, 0.4)
        Behavior on color {
            enabled: Theme.animationsEnabled
             ColorAnimation { duration: 200 } }

        Rectangle {
            width: 14; height: 14; radius: 7; color: Theme.text
            anchors.verticalCenter: parent.verticalCenter
            x: sw.checked ? parent.width - width - 3 : 3
            Behavior on x {
                enabled: Theme.animationsEnabled
                 NumberAnimation { duration: 200; easing.type: Easing.OutCubic } }
        }

        MouseArea {
            anchors.fill: parent
            cursorShape: sw.enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
            enabled: sw.enabled
            onClicked: sw.toggled()
        }
    }

    component PathInput: ColumnLayout {
        id: pi
        property string title: ""
        property string comment: ""
        property string value: ""
        property string placeholder: ""
        signal valChanged(string newVal)

        width: parent ? parent.width : implicitWidth
        spacing: 4

        // ── XDG User Dirs Parser ─────────────────────────────────────────────
        FileView {
            id: xdgDirsFile
            path: (Quickshell.env("HOME") || "") + "/.config/user-dirs.dirs"
        }

        readonly property var xdgDirs: {
            var dirs = {}
            var home = Quickshell.env("HOME") || ""
            if (xdgDirsFile.text() !== "") {
                var lines = xdgDirsFile.text().split("\n")
                for (var i = 0; i < lines.length; i++) {
                    var line = lines[i].trim()
                    var match = line.match(/^XDG_([A-Z_]+)_DIR\s*=\s*"([^"]+)"/)
                    if (match) {
                        var val = match[2].replace("$HOME", home).replace("${HOME}", home)
                        dirs[match[1]] = val
                    }
                }
            }
            return dirs
        }

        function resolvePath(path) {
            if (!path) return ""
            var p = path.trim()
            var home = Quickshell.env("HOME") || ""
            
            if (p === "~") return home
            if (p.startsWith("~/")) {
                p = home + p.substring(1)
            }
            p = p.replace(/\$HOME/g, home).replace(/\$\{HOME\}/g, home)
            
            for (var key in pi.xdgDirs) {
                var val = pi.xdgDirs[key]
                var regex = new RegExp("\\$XDG_" + key + "_DIR", "g")
                var regexCurly = new RegExp("\\$\\{XDG_" + key + "_DIR\\}", "g")
                p = p.replace(regex, val).replace(regexCurly, val)
            }
            return p
        }

        readonly property string resolvedVal: pi.resolvePath(pi.value)
        readonly property bool hasVariables: pi.value.indexOf("~") >= 0 || pi.value.indexOf("$") >= 0

        Process {
            id: pickerProc
            property bool isDirectoryMode: true

            command: {
                var cmd = ["python3", Quickshell.shellDir.toString().replace("file://", "") + "/scripts/portal-filepicker.py"]
                if (isDirectoryMode) {
                    cmd.push("--directory")
                }
                return cmd
            }

            stdout: StdioCollector {
                onStreamFinished: {
                    var rawPath = text.trim()
                    if (rawPath === "") return
                    
                    var home = Quickshell.env("HOME") || ""
                    var savedPath = rawPath
                    if (rawPath.startsWith(home)) {
                        savedPath = "~" + rawPath.substring(home.length)
                    }
                    pi.valChanged(savedPath)
                }
            }
        }

        Text {
            text: pi.title
            color: Theme.text
            font { pixelSize: 11; family: Theme.fontFamily; capitalization: Font.AllUppercase; letterSpacing: 0.8 }
        }

        RowLayout {
            Layout.fillWidth: true
            height: 38
            spacing: 6

            Rectangle {
                Layout.fillWidth: true
                Layout.fillHeight: true
                radius: 10
                color: Qt.hsva(Theme.surface.hsvHue,
                               Math.min(1, Theme.surface.hsvSaturation),
                               Math.min(1, Theme.surface.hsvValue + 0.04), 1)
                border.color: input.activeFocus
                    ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.65)
                    : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.12)
                border.width: 1
                Behavior on border.color { ColorAnimation { duration: 150 } }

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
                    id: input
                    anchors { fill: parent; leftMargin: 10; rightMargin: 10 }
                    verticalAlignment: TextInput.AlignVCenter
                    color: Theme.text
                    text: pi.value
                    font { pixelSize: 12; family: Theme.fontFamily }
                    clip: true
                    selectionColor: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.35)
                    selectedTextColor: Theme.text
                    onTextEdited: pi.valChanged(text)
                    onEditingFinished: pi.valChanged(text)

                    Connections {
                        target: pi
                        function onValueChanged() {
                            input.text = pi.value
                        }
                    }

                    Text {
                        text: pi.placeholder
                        color: Theme.muted
                        visible: !input.text && !input.activeFocus
                        font: input.font
                        anchors.fill: parent
                        verticalAlignment: Text.AlignVCenter
                    }

                    cursorDelegate: Component {
                        Rectangle {
                            width: 2.5; radius: 1.25
                            color: Theme.accent
                        }
                    }
                }
            }

            // Botón abrir selector
            Rectangle {
                Layout.preferredWidth: 34
                Layout.fillHeight: true
                radius: 8
                color: folderMa.pressed
                    ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.15)
                    : (folderHov.hovered
                       ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.08)
                       : Qt.hsva(Theme.surface.hsvHue, Math.min(1, Theme.surface.hsvSaturation), Math.min(1, Theme.surface.hsvValue + 0.03), 1))
                border.color: folderHov.hovered
                    ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.35)
                    : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.10)
                border.width: 1
                Behavior on color { ColorAnimation { duration: 100 } }
                Behavior on border.color { ColorAnimation { duration: 100 } }

                HoverHandler { id: folderHov }

                Image {
                    anchors.centerIn: parent
                    source: Theme.iconsPath + "folder.svg"
                    sourceSize: Qt.size(16, 16)
                    layer.enabled: true
                    layer.effect: MultiEffect {
                        colorization: 1.0
                        colorizationColor: folderHov.hovered ? Theme.accent : Theme.muted
                    }
                }

                MouseArea {
                    id: folderMa
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        pickerProc.running = false
                        pickerProc.running = true
                    }
                }
            }
        }

        // Sub-etiqueta con la ruta absoluta resuelta si tiene variables
        Text {
            text: "→ " + pi.resolvedVal
            color: Theme.muted
            font { pixelSize: 11; family: Theme.fontFamily; italic: true }
            visible: pi.hasVariables && pi.resolvedVal !== ""
            Layout.leftMargin: 4
        }

        Text {
            visible: pi.comment !== ""
            text: pi.comment
            color: Theme.muted
            Layout.fillWidth: true
            wrapMode: Text.WordWrap
            font { pixelSize: 11; family: Theme.fontFamily }
        }
    }

    component SegmentedPicker: Rectangle {
        id: picker
        property var options: []
        property string currentValue: ""
        property bool active: true
        property var supportedList: []
        signal selected(string value)

        Layout.fillWidth: true
        implicitHeight: 32
        radius: 10
        color: Qt.hsva(Theme.surface.hsvHue, Theme.surface.hsvSaturation, Theme.surface.hsvValue + 0.04, 1.0)
        border.color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.08)
        border.width: 1
        clip: true

        property var segmentRefs: []

        readonly property var filteredOptions: {
            if (!options) return []
            if (supportedList.length === 0) return options
            var list = []
            for (var i = 0; i < options.length; i++) {
                var opt = options[i]
                if (supportedList.indexOf(opt.value) !== -1) {
                    list.push(opt)
                }
            }
            return list
        }

        readonly property int activeIndex: {
            for (var i = 0; i < filteredOptions.length; i++) {
                if (filteredOptions[i].value === currentValue) return i
            }
            return -1
        }

        property bool isLoaded: false
        property bool enableAnimation: false

        onActiveIndexChanged: {
            if (isLoaded) {
                enableAnimation = true
                animTimer.restart()
            }
        }

        Timer {
            id: animTimer
            interval: 350
            repeat: false
            onTriggered: picker.enableAnimation = false
        }

        Component.onCompleted: {
            Qt.callLater(function() {
                picker.isLoaded = true
            })
        }

        Rectangle {
            id: activeIndicator
            z: 1
            height: parent.height - 4
            radius: 8
            anchors.verticalCenter: parent.verticalCenter
            color: picker.active
                ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.14)
                : Qt.hsva(Theme.muted.hsvHue, Theme.muted.hsvSaturation, Theme.muted.hsvValue, 0.08)
            border.color: picker.active
                ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.25)
                : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.10)
            border.width: 1

            readonly property var activeRef: picker.segmentRefs[picker.activeIndex] ?? null

            // Coordenadas ideales animadas con Easing.OutBack (que permiten rebote)
            property real idealX: activeRef ? activeRef.x + enumRow.x : 2
            property real idealWidth: activeRef ? activeRef.width : 0

            Behavior on idealX {
                enabled: picker.enableAnimation
                NumberAnimation { duration: 240; easing.type: Easing.OutBack }
            }
            Behavior on idealWidth {
                enabled: picker.enableAnimation
                NumberAnimation { duration: 180; easing.type: Easing.OutBack }
            }

            // Clamping para simular aplastamiento (squash) contra las paredes laterales
            readonly property real leftBound: 2
            readonly property real rightBound: Math.max(leftBound, parent ? parent.width - 2 : 2)
            readonly property real visualLeft: Math.max(leftBound, idealX)
            readonly property real visualRight: Math.min(rightBound, idealX + idealWidth)

            x: visualLeft
            width: Math.max(0, visualRight - visualLeft)
        }

        RowLayout {
            id: enumRow
            anchors.fill: parent
            anchors.margins: 2
            spacing: 4

            Repeater {
                model: picker.filteredOptions
                delegate: Rectangle {
                    id: segmentBtn
                    required property var modelData
                    required property int index
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    color: "transparent"

                    readonly property bool selected: modelData.value === picker.currentValue
                    readonly property bool isSupported: picker.supportedList.length === 0 || picker.supportedList.indexOf(modelData.value) !== -1

                    Component.onCompleted: {
                        var refs = picker.segmentRefs.slice()
                        refs[index] = segmentBtn
                        picker.segmentRefs = refs
                    }

                    // Borde rojo sutil si no está soportado
                    border.color: !isSupported
                        ? Qt.hsva(Theme.danger.hsvHue, Theme.danger.hsvSaturation, Theme.danger.hsvValue, 0.25)
                        : "transparent"
                    border.width: !isSupported ? 1 : 0
                    radius: 6

                    opacity: !isSupported ? 0.35 : 1.0

                    Item {
                        id: segmentTextClip
                        anchors {
                            left: parent.left
                            right: parent.right
                            verticalCenter: parent.verticalCenter
                            leftMargin: 6
                            rightMargin: 6
                        }
                        height: parent.height
                        clip: true

                        readonly property bool overflows: segmentLbl.implicitWidth > width
                        readonly property real gap: 24
                        readonly property real stride: segmentLbl.implicitWidth + gap
                        property real offset: 0

                        SequentialAnimation on offset {
                            running: segmentTextClip.overflows
                            loops: GamemodeService.gamemodeActive ? 0 : Animation.Infinite
                            PauseAnimation { duration: 1500 }
                            NumberAnimation {
                                from: 0; to: -segmentTextClip.stride
                                duration: segmentTextClip.stride * 16
                                easing.type: Easing.Linear
                            }
                        }

                        Text {
                            id: segmentLbl
                            x: segmentTextClip.overflows ? segmentTextClip.offset : (parent.width - implicitWidth) / 2
                            anchors.verticalCenter: parent.verticalCenter
                            text: modelData.label
                            color: segmentBtn.selected
                                ? Theme.accent
                                : Theme.muted
                            font { pixelSize: 11; bold: segmentBtn.selected; family: Theme.fontFamily }
                            Behavior on color { ColorAnimation { duration: 120 } }
                            onTextChanged: segmentTextClip.offset = 0
                        }

                        Text {
                            x: segmentTextClip.offset + segmentTextClip.stride
                            anchors.verticalCenter: parent.verticalCenter
                            visible: segmentTextClip.overflows
                            text: segmentLbl.text
                            color: segmentLbl.color
                            font: segmentLbl.font
                        }
                    }

                    MouseArea {
                        anchors.fill: parent
                        cursorShape: (picker.active && isSupported) ? Qt.PointingHandCursor : Qt.ArrowCursor
                        enabled: picker.active && isSupported
                        onClicked: {
                            picker.selected(modelData.value)
                        }
                    }
                }
            }
        }
    }

    component DeviceSelector: ColumnLayout {
        id: ds
        property string title: ""
        property string comment: ""
        property string currentValue: "default"
        property var model: []
        property bool menuOpen: false
        signal selected(string value)

        spacing: 4
        Layout.fillWidth: true

        function getLabel(val) {
            if (val === "default") return I18n.t("config.recording.default_device")
            for (var i = 0; i < model.length; i++) {
                if (model[i].value === val) return model[i].label
            }
            return val
        }

        Text {
            text: ds.title
            color: Theme.text
            font { pixelSize: 11; family: Theme.fontFamily; capitalization: Font.AllUppercase; letterSpacing: 0.8 }
        }

        Rectangle {
            id: btn
            Layout.fillWidth: true
            Layout.preferredHeight: 38
            radius: 8
            color: hov.hovered
                ? Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.08)
                : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.04)
            border.color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.1)
            border.width: 1
            Behavior on color { ColorAnimation { duration: 100 } }

            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 12; anchors.rightMargin: 12
                Text {
                    Layout.fillWidth: true
                    text: ds.getLabel(ds.currentValue)
                    color: Theme.text
                    font { family: Theme.fontFamily; pixelSize: 13 }
                    elide: Text.ElideRight
                }
                Image {
                    width: 14; height: 14
                    sourceSize: Qt.size(14, 14)
                    source: Theme.iconsPath + "chevron-down.svg"
                    rotation: ds.menuOpen ? 180 : 0
                    Behavior on rotation { NumberAnimation { duration: 150; easing.type: Easing.InOutQuad } }
                    layer.enabled: true
                    layer.effect: MultiEffect { colorization: 1.0; colorizationColor: Theme.muted }
                }
            }
            HoverHandler { id: hov }
            MouseArea {
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                onClicked: {
                    ds.menuOpen = !ds.menuOpen
                }
            }
        }

        Rectangle {
            Layout.fillWidth: true
            clip: true
            Layout.preferredHeight: ds.menuOpen ? Math.min(180, dropInner.implicitHeight) : 0
            Behavior on Layout.preferredHeight { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
            radius: 8
            color: Qt.hsva(Theme.surface.hsvHue, Theme.surface.hsvSaturation, Math.min(1, Theme.surface.hsvValue + 0.05), 1)
            border.color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.1)
            border.width: ds.menuOpen ? 1 : 0

            Flickable {
                anchors.fill: parent
                clip: true
                contentHeight: dropInner.implicitHeight
                boundsBehavior: Flickable.StopAtBounds

                ScrollIndicatorOverlay {}
        ScrollBar.vertical: ScrollBar {
                    policy: ScrollBar.AlwaysOn
                    visible: !Theme.hideScrollbars && (size < 1.0)
                    contentItem: Rectangle {
                        implicitWidth: 6; radius: 3
                        color: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.6)
                    }
                }

                ColumnLayout {
                    id: dropInner
                    x: 10
                    width: parent.width - 22
                    spacing: 0

                    Item {
                        Layout.preferredHeight: 34
                        Layout.fillWidth: true

                        // GTK4 Adwaita-style hover: accent pill con margen horizontal y borde
                        Rectangle {
                            anchors {
                                fill: parent
                                leftMargin: 4
                                rightMargin: 4
                                topMargin: 2
                                bottomMargin: 2
                            }
                            radius: 6
                            color: itemMA.containsMouse
                                ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.12)
                                : "transparent"
                            border.color: itemMA.containsMouse
                                ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.4)
                                : "transparent"
                            border.width: 1

                            Behavior on color {
                                ColorAnimation { duration: 80 }
                            }
                            Behavior on border.color {
                                ColorAnimation { duration: 80 }
                            }
                        }

                        Text {
                            anchors.fill: parent
                            anchors.leftMargin: 16
                            verticalAlignment: Text.AlignVCenter
                            text: I18n.t("config.recording.default_device")
                            color: itemMA.containsMouse ? Theme.accent : Theme.text
                            font { family: Theme.fontFamily; pixelSize: 13 }
                        }

                        Rectangle {
                            anchors.right: parent.right
                            anchors.rightMargin: 16
                            anchors.verticalCenter: parent.verticalCenter
                            width: 8; height: 8
                            radius: 4
                            color: Theme.accent
                            visible: ds.currentValue === "default"
                        }

                        MouseArea {
                            id: itemMA
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                ds.selected("default")
                                ds.menuOpen = false
                            }
                        }
                    }

                    Repeater {
                        model: ds.model
                        delegate: Item {
                            Layout.preferredHeight: 34
                            Layout.fillWidth: true

                            // GTK4 Adwaita-style hover: accent pill con margen horizontal y borde
                            Rectangle {
                                anchors {
                                    fill: parent
                                    leftMargin: 4
                                    rightMargin: 4
                                    topMargin: 2
                                    bottomMargin: 2
                                }
                                radius: 6
                                color: itemMA2.containsMouse
                                    ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.12)
                                    : "transparent"
                                border.color: itemMA2.containsMouse
                                    ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.4)
                                    : "transparent"
                                border.width: 1

                                Behavior on color {
                                    ColorAnimation { duration: 80 }
                                }
                                Behavior on border.color {
                                    ColorAnimation { duration: 80 }
                                }
                            }

                            Text {
                                anchors.fill: parent
                                anchors.leftMargin: 16
                                verticalAlignment: Text.AlignVCenter
                                text: modelData.label
                                color: itemMA2.containsMouse ? Theme.accent : Theme.text
                                font { family: Theme.fontFamily; pixelSize: 13 }
                                elide: Text.ElideRight
                            }

                            Rectangle {
                                anchors.right: parent.right
                                anchors.rightMargin: 16
                                anchors.verticalCenter: parent.verticalCenter
                                width: 8; height: 8
                                radius: 4
                                color: Theme.accent
                                visible: ds.currentValue === modelData.value
                            }

                            MouseArea {
                                id: itemMA2
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    ds.selected(modelData.value)
                                    ds.menuOpen = false
                                }
                            }
                        }
                    }
                }
            }
        }

        Text {
            visible: ds.comment !== ""
            text: ds.comment
            color: Theme.muted
            Layout.fillWidth: true
            wrapMode: Text.WordWrap
            font { pixelSize: 11; family: Theme.fontFamily }
        }
    }

    component FormSpinBox: ColumnLayout {
        id: sb
        property string title: ""
        property string comment: ""
        property int value: 0
        property int minVal: 0
        property int maxVal: 100
        property int stepVal: 5
        property bool active: true
        property string suffix: " Mbps"
        signal valChanged(int newVal)

        width: parent ? parent.width : implicitWidth
        spacing: 4
        opacity: active ? 1.0 : 0.45

        onValueChanged: {
            var t = value === 0 ? I18n.t("config.recording.automatic", "Automático") : value.toString()
            if (input.text !== t) input.text = t
        }

        Timer {
            id: delayTimer
            interval: 400
            repeat: false
            onTriggered: repeatTimer.start()
        }

        Timer {
            id: repeatTimer
            interval: 50
            repeat: true
            property bool isIncrement: true
            onTriggered: sb.adjustValue(isIncrement ? 1 : -1)
        }

        function adjustValue(delta) {
            if (!active) return
            var newVal = sb.value + delta * sb.stepVal
            var clamped = Math.max(sb.minVal, Math.min(sb.maxVal, newVal))
            sb.valChanged(clamped)
        }

        Text {
            text: sb.title
            color: Theme.text
            font { pixelSize: 11; family: Theme.fontFamily; capitalization: Font.AllUppercase; letterSpacing: 0.8 }
        }

        RowLayout {
            width: parent ? parent.width : implicitWidth
            height: 38
            spacing: 6

            Rectangle {
                Layout.fillWidth: true
                Layout.fillHeight: true
                radius: 10
                color: Qt.hsva(Theme.surface.hsvHue,
                               Math.min(1, Theme.surface.hsvSaturation),
                               Math.min(1, Theme.surface.hsvValue + 0.04), 1)
                border.color: input.activeFocus
                    ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.65)
                    : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.12)
                border.width: 1
                Behavior on border.color { ColorAnimation { duration: 150 } }

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 10
                    anchors.rightMargin: 10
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
                        id: input
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        verticalAlignment: TextInput.AlignVCenter
                        color: Theme.text
                        text: (input.activeFocus && sb.value === 0) ? "" : (sb.value === 0 ? I18n.t("config.recording.automatic", "Automático") : sb.value.toString())
                        inputMethodHints: Qt.ImhDigitsOnly
                        font { pixelSize: 12; family: Theme.fontFamilyMonospace }
                        clip: true
                        readOnly: !sb.active
                        selectionColor: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.35)
                        selectedTextColor: Theme.text

                        onEditingFinished: {
                            if (!sb.active) return
                            var parsed = parseInt(text, 10)
                            if (isNaN(parsed) || text === "") {
                                sb.valChanged(0)
                                text = sb.value === 0 ? I18n.t("config.recording.automatic", "Automático") : sb.value.toString()
                                return
                            }
                            var clamped = Math.max(sb.minVal, Math.min(sb.maxVal, parsed))
                            sb.valChanged(clamped)
                        }

                        cursorDelegate: Component {
                            Rectangle {
                                width: 2.5; radius: 1.25
                                color: Theme.accent
                            }
                        }
                    }

                    Text {
                        visible: sb.suffix !== "" && sb.value !== 0
                        text: sb.suffix
                        color: Theme.muted
                        font { pixelSize: 11; family: Theme.fontFamily }
                    }
                }
            }

            Rectangle {
                Layout.preferredWidth: 34
                Layout.fillHeight: true
                radius: 6
                color: !sb.active ? "transparent" : (upMa.pressed ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.15) : Qt.hsva(Theme.surface.hsvHue, Math.min(1, Theme.surface.hsvSaturation), Math.min(1, Theme.surface.hsvValue + 0.06), 1))
                border.color: !sb.active ? "transparent" : (upMa.containsMouse ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.35) : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.10))
                border.width: 1

                Image {
                    anchors.centerIn: parent
                    source: Theme.iconsPath + "chevron-down.svg"
                    sourceSize: Qt.size(16, 16)
                    rotation: 180
                    layer.enabled: true
                    layer.effect: MultiEffect {
                        colorization: 1.0
                        colorizationColor: sb.active ? Theme.text : Theme.muted
                    }
                }
                MouseArea {
                    id: upMa
                    anchors.fill: parent
                    enabled: sb.active
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onPressed: {
                        repeatTimer.isIncrement = true
                        sb.adjustValue(1)
                        delayTimer.start()
                    }
                    onReleased: {
                        delayTimer.stop()
                        repeatTimer.stop()
                    }
                }
            }

            Rectangle {
                Layout.preferredWidth: 34
                Layout.fillHeight: true
                radius: 6
                color: !sb.active ? "transparent" : (downMa.pressed ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.15) : Qt.hsva(Theme.surface.hsvHue, Math.min(1, Theme.surface.hsvSaturation), Math.min(1, Theme.surface.hsvValue + 0.06), 1))
                border.color: !sb.active ? "transparent" : (downMa.containsMouse ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.35) : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.10))
                border.width: 1

                Image {
                    anchors.centerIn: parent
                    source: Theme.iconsPath + "chevron-down.svg"
                    sourceSize: Qt.size(16, 16)
                    rotation: 0
                    layer.enabled: true
                    layer.effect: MultiEffect {
                        colorization: 1.0
                        colorizationColor: sb.active ? Theme.text : Theme.muted
                    }
                }
                MouseArea {
                    id: downMa
                    anchors.fill: parent
                    enabled: sb.active
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onPressed: {
                        repeatTimer.isIncrement = false
                        sb.adjustValue(-1)
                        delayTimer.start()
                    }
                    onReleased: {
                        delayTimer.stop()
                        repeatTimer.stop()
                    }
                }
            }
        }

        Text {
            visible: sb.comment !== ""
            text: sb.comment
            color: Theme.muted
            Layout.fillWidth: true
            wrapMode: Text.WordWrap
            font { pixelSize: 11; family: Theme.fontFamily }
        }
    }

    component FormFpsSlider: ColumnLayout {
        id: sl
        property string title: ""
        property string comment: ""
        property int value: 60
        property int minVal: 10
        property int maxVal: 144
        property bool active: true
        property string suffix: " FPS"
        readonly property var snapValues: [60, 120, 144, 165, 240]
        signal valChanged(int newVal)

        width: parent ? parent.width : implicitWidth
        spacing: 6
        opacity: active ? 1.0 : 0.45

        function getSnappedValue(rawVal) {
            var rounded = Math.round(rawVal)
            for (var i = 0; i < snapValues.length; i++) {
                var snap = snapValues[i]
                if (snap >= minVal && snap <= maxVal) {
                    if (Math.abs(rounded - snap) <= 5) {
                        return snap
                    }
                }
            }
            return rounded
        }

        RowLayout {
            width: parent ? parent.width : implicitWidth
            Text {
                Layout.fillWidth: true
                text: sl.title
                color: Theme.text
                font { pixelSize: 13; family: Theme.fontFamily }
            }
            Text {
                text: sl.value + sl.suffix
                color: sl.active ? Theme.accent : Theme.muted
                font { pixelSize: 12; bold: true; family: Theme.fontFamily }
            }
        }

        Item {
            id: track
            readonly property real frac: (sl.value - sl.minVal) / Math.max(1, (sl.maxVal - sl.minVal))
            Layout.fillWidth: true
            Layout.preferredHeight: 32
            Layout.topMargin: 4
            Layout.leftMargin: 8
            Layout.rightMargin: 8

            Rectangle {
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                height: 6
                radius: 3
                color: Qt.hsva(Theme.muted.hsvHue, Theme.muted.hsvSaturation, Theme.muted.hsvValue, 0.16)
            }

            Rectangle {
                anchors.left: parent.left
                width: Math.max(6, track.frac * track.width)
                anchors.verticalCenter: parent.verticalCenter
                height: 6
                radius: 3
                color: sl.active ? Theme.accent : Theme.muted
            }

            Repeater {
                model: sl.snapValues.filter(v => v >= sl.minVal && v <= sl.maxVal)
                delegate: Item {
                    readonly property real valFrac: (modelData - sl.minVal) / Math.max(1, (sl.maxVal - sl.minVal))
                    x: valFrac * track.width - width/2
                    width: 24
                    height: parent.height

                    Rectangle {
                        anchors.horizontalCenter: parent.horizontalCenter
                        anchors.verticalCenter: parent.verticalCenter
                        width: 2
                        height: 14
                        radius: 1
                        color: sl.value === modelData
                            ? (sl.active ? Theme.accent : Theme.muted)
                            : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.15)
                    }

                    Text {
                        anchors.horizontalCenter: parent.horizontalCenter
                        anchors.bottom: parent.bottom
                        anchors.bottomMargin: -2
                        text: modelData.toString()
                        color: sl.value === modelData
                            ? (sl.active ? Theme.accent : Theme.muted)
                            : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.35)
                        font { pixelSize: 9; family: Theme.fontFamily; bold: sl.value === modelData }
                    }
                }
            }

            Rectangle {
                id: knob
                z: 2
                width: 8; height: 18; radius: 4
                anchors.verticalCenter: parent.verticalCenter
                x: track.frac * track.width - width/2
                color: sl.active ? Theme.color2 : Theme.muted
                scale: kDrag.active ? 1.3 : (hKnob.hovered ? 1.15 : 1.0)
                Behavior on scale { NumberAnimation { duration: 120; easing.type: Easing.OutBack } }

                HoverHandler { id: hKnob }
                DragHandler {
                    id: kDrag
                    target: null
                    xAxis.enabled: true
                    yAxis.enabled: false
                    enabled: sl.active
                    onCentroidChanged: {
                        if (active) {
                            var nx = Math.max(0, Math.min(track.width, centroid.position.x + knob.x + knob.width/2))
                            var frac = nx / track.width
                            var rawVal = sl.minVal + frac * (sl.maxVal - sl.minVal)
                            var snappedVal = sl.getSnappedValue(rawVal)
                            sl.valChanged(snappedVal)
                        }
                    }
                }
                MouseArea {
                    anchors.fill: parent
                    acceptedButtons: Qt.NoButton
                    cursorShape: sl.active ? Qt.SizeHorCursor : Qt.ArrowCursor
                }
            }

            MouseArea {
                anchors.fill: parent
                z: 1
                cursorShape: sl.active ? Qt.PointingHandCursor : Qt.ArrowCursor
                enabled: sl.active
                onClicked: mouse => {
                    var frac = Math.max(0, Math.min(1, mouse.x / track.width))
                    var rawVal = sl.minVal + frac * (sl.maxVal - sl.minVal)
                    var snappedVal = sl.getSnappedValue(rawVal)
                    sl.valChanged(snappedVal)
                }
            }
        }

        Text {
            visible: sl.comment !== ""
            text: sl.comment
            color: Theme.muted
            Layout.fillWidth: true
            wrapMode: Text.WordWrap
            font { pixelSize: 11; family: Theme.fontFamily }
        }
    }

    // ── Main UI Layout ────────────────────────────────────────────────────
    Flickable {
        anchors.fill: parent
        contentHeight: mainCol.implicitHeight + 24
        clip: true
        boundsBehavior: Flickable.StopAtBounds

        ScrollBar.vertical: ScrollBar {
            policy: ScrollBar.AsNeeded
            visible: !Theme.hideScrollbars && (size < 1.0)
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

            // ── Header ────────────────────────────────────────────────────
            ColumnLayout {
                Layout.fillWidth: true
                Layout.topMargin: 2
                Layout.bottomMargin: 6
                spacing: 4

                Text {
                    text: I18n.t("config.recording.title")
                    color: Theme.text
                    font { pixelSize: 22; bold: true; family: Theme.fontFamilyDisplay }
                }
                Text {
                    text: I18n.t("config.recording.subtitle")
                    color: Theme.muted
                    font { pixelSize: 11; family: Theme.fontFamily }
                }
            }

            // ── GENERAL PREFERENCES SECTION ───────────────────────────────
            SectionLabel { label: I18n.t("config.schema.header_general", "General") }

            FormRow {
                title: I18n.t("config.recording.high_quality")
                comment: I18n.t("config.recording.high_quality_comment")
                FormSwitch {
                    checked: RecordingConfig.highQuality
                    onToggled: RecordingConfig.highQuality = !RecordingConfig.highQuality
                }
            }

            FormRow {
                title: I18n.t("config.recording.no_audio")
                comment: I18n.t("config.recording.no_audio_comment")
                FormSwitch {
                    checked: RecordingConfig.noAudio
                    onToggled: RecordingConfig.noAudio = !RecordingConfig.noAudio
                }
            }

            FormRow {
                title: I18n.t("config.recording.use_mic")
                comment: I18n.t("config.recording.use_mic_comment")
                FormSwitch {
                    checked: RecordingConfig.useMic
                    onToggled: RecordingConfig.useMic = !RecordingConfig.useMic
                }
            }

            FormRow {
                title: I18n.t("config.recording.show_notification")
                comment: I18n.t("config.recording.show_notification_comment")
                FormSwitch {
                    checked: RecordingConfig.showNotification
                    onToggled: RecordingConfig.showNotification = !RecordingConfig.showNotification
                }
            }

            FormRow {
                title: I18n.t("config.recording.copy_path")
                comment: I18n.t("config.recording.copy_path_comment")
                FormSwitch {
                    checked: RecordingConfig.copyPath
                    onToggled: RecordingConfig.copyPath = !RecordingConfig.copyPath
                }
            }

            PathInput {
                title: I18n.t("config.recording.output_dir")
                comment: I18n.t("config.recording.output_dir_comment")
                value: RecordingConfig.outputDir
                placeholder: "$XDG_VIDEOS_DIR/screenrecord"
                onValChanged: newVal => RecordingConfig.outputDir = newVal
            }

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 6

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 2
                    Text {
                        text: I18n.t("config.recording.recorder_normal")
                        color: Theme.text
                        font { pixelSize: 13; family: Theme.fontFamily }
                    }
                    Text {
                        visible: text !== ""
                        text: I18n.t("config.recording.recorder_normal_comment")
                        color: Theme.muted
                        Layout.fillWidth: true
                        font { pixelSize: 11; family: Theme.fontFamily }
                    }
                }

                SegmentedPicker {
                    currentValue: RecordingConfig.recorderNormal
                    supportedList: {
                        var list = [];
                        if (RecordingState.hasWfRecorder) list.push("wf-recorder");
                        if (RecordingState.hasGpuScreenRecorder) list.push("gpu-screen-recorder");
                        return list.length > 0 ? list : ["wf-recorder"];
                    }
                    options: [
                        { value: "wf-recorder", label: "wf-recorder" },
                        { value: "gpu-screen-recorder", label: "gpu-screen-recorder" }
                    ]
                    onSelected: val => {
                        RecordingConfig.recorderNormal = val;
                        if (val === "gpu-screen-recorder") {
                            RecordingConfig.videoCodecNormal = "auto";
                        } else {
                            RecordingConfig.videoCodecNormal = "h264_vaapi";
                        }
                    }
                }
            }

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 6

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 2
                    Text {
                        text: I18n.t("config.recording.recorder_hd")
                        color: Theme.text
                        font { pixelSize: 13; family: Theme.fontFamily }
                    }
                    Text {
                        visible: text !== ""
                        text: I18n.t("config.recording.recorder_hd_comment")
                        color: Theme.muted
                        Layout.fillWidth: true
                        font { pixelSize: 11; family: Theme.fontFamily }
                    }
                }

                SegmentedPicker {
                    currentValue: RecordingConfig.recorderHd
                    supportedList: {
                        var list = [];
                        if (RecordingState.hasWfRecorder) list.push("wf-recorder");
                        if (RecordingState.hasGpuScreenRecorder) list.push("gpu-screen-recorder");
                        return list.length > 0 ? list : ["wf-recorder"];
                    }
                    options: [
                        { value: "wf-recorder", label: "wf-recorder" },
                        { value: "gpu-screen-recorder", label: "gpu-screen-recorder" }
                    ]
                    onSelected: val => {
                        RecordingConfig.recorderHd = val;
                        if (val === "gpu-screen-recorder") {
                            RecordingConfig.videoCodecHd = "auto";
                        } else {
                            RecordingConfig.videoCodecHd = "h264_vaapi";
                        }
                    }
                }
            }

            // ── CODECS SECTION ────────────────────────────────────────────
            SectionLabel { label: I18n.t("config.recording.codecs_section") }

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 6

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 2
                    Text {
                        text: I18n.t("config.recording.codec_normal")
                        color: Theme.text
                        font { pixelSize: 13; family: Theme.fontFamily }
                    }
                    Text {
                        visible: text !== ""
                        text: I18n.t("config.recording.codec_normal_comment")
                        color: Theme.muted
                        Layout.fillWidth: true
                        font { pixelSize: 11; family: Theme.fontFamily }
                    }
                }

                SegmentedPicker {
                    currentValue: RecordingConfig.codecNormal
                    options: [
                        { value: "aac", label: "AAC" },
                        { value: "mp3", label: "MP3" },
                        { value: "ac3", label: "AC3" },
                        { value: "flac", label: "FLAC" }
                    ]
                    onSelected: val => RecordingConfig.codecNormal = val
                }
            }

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 6

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 2
                    Text {
                        text: I18n.t("config.recording.codec_hd")
                        color: Theme.text
                        font { pixelSize: 13; family: Theme.fontFamily }
                    }
                    Text {
                        visible: text !== ""
                        text: I18n.t("config.recording.codec_hd_comment")
                        color: Theme.muted
                        Layout.fillWidth: true
                        font { pixelSize: 11; family: Theme.fontFamily }
                    }
                }

                SegmentedPicker {
                    currentValue: RecordingConfig.codecHd
                    options: [
                        { value: "libopus", label: "Opus (libopus)" },
                        { value: "opus", label: "Opus" },
                        { value: "flac", label: "FLAC" },
                        { value: "aac", label: "AAC" }
                    ]
                    onSelected: val => RecordingConfig.codecHd = val
                }
            }

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 6

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 2
                    Text {
                        text: I18n.t("config.recording.video_codec_normal")
                        color: Theme.text
                        font { pixelSize: 13; family: Theme.fontFamily }
                    }
                    Text {
                        visible: text !== ""
                        text: I18n.t("config.recording.video_codec_normal_comment")
                        color: Theme.muted
                        Layout.fillWidth: true
                        font { pixelSize: 11; family: Theme.fontFamily }
                    }
                }

                SegmentedPicker {
                    currentValue: RecordingConfig.videoCodecNormal
                    supportedList: RecordingConfig.recorderNormal === "gpu-screen-recorder"
                        ? RecordingState.supportedGsrCodecs
                        : RecordingState.supportedVideoCodecs
                    options: RecordingConfig.recorderNormal === "gpu-screen-recorder"
                        ? [
                            { value: "auto", label: "Auto" },
                            { value: "h264", label: "H.264" },
                            { value: "hevc", label: "HEVC" },
                            { value: "av1", label: "AV1" },
                            { value: "h264_nvidia", label: "H.264 (NVIDIA)" },
                            { value: "hevc_nvidia", label: "HEVC (NVIDIA)" },
                            { value: "av1_nvidia", label: "AV1 (NVIDIA)" },
                            { value: "h264_vulkan", label: "H.264 (Vulkan)" },
                            { value: "hevc_vulkan", label: "HEVC (Vulkan)" },
                            { value: "av1_vulkan", label: "AV1 (Vulkan)" },
                            { value: "vp8", label: "VP8" },
                            { value: "vp9", label: "VP9" },
                            { value: "hevc_hdr", label: "HEVC HDR" },
                            { value: "av1_hdr", label: "AV1 HDR" },
                            { value: "hevc_10bit", label: "HEVC 10bit" },
                            { value: "av1_10bit", label: "AV1 10bit" }
                        ]
                        : [
                            { value: "h264_vaapi", label: "H.264 (VA-API)" },
                            { value: "hevc_vaapi", label: "HEVC (VA-API)" },
                            { value: "av1_vaapi", label: "AV1 (VA-API)" },
                            { value: "libx264", label: "x264 (CPU)" },
                            { value: "libx265", label: "x265 (CPU)" }
                        ]
                    onSelected: val => RecordingConfig.videoCodecNormal = val
                }
            }

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 6

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 2
                    Text {
                        text: I18n.t("config.recording.video_codec_hd")
                        color: Theme.text
                        font { pixelSize: 13; family: Theme.fontFamily }
                    }
                    Text {
                        visible: text !== ""
                        text: I18n.t("config.recording.video_codec_hd_comment")
                        color: Theme.muted
                        Layout.fillWidth: true
                        font { pixelSize: 11; family: Theme.fontFamily }
                    }
                }

                SegmentedPicker {
                    currentValue: RecordingConfig.videoCodecHd
                    supportedList: RecordingConfig.recorderHd === "gpu-screen-recorder"
                        ? RecordingState.supportedGsrCodecs
                        : RecordingState.supportedVideoCodecs
                    options: RecordingConfig.recorderHd === "gpu-screen-recorder"
                        ? [
                            { value: "auto", label: "Auto" },
                            { value: "h264", label: "H.264" },
                            { value: "hevc", label: "HEVC" },
                            { value: "av1", label: "AV1" },
                            { value: "h264_nvidia", label: "H.264 (NVIDIA)" },
                            { value: "hevc_nvidia", label: "HEVC (NVIDIA)" },
                            { value: "av1_nvidia", label: "AV1 (NVIDIA)" },
                            { value: "h264_vulkan", label: "H.264 (Vulkan)" },
                            { value: "hevc_vulkan", label: "HEVC (Vulkan)" },
                            { value: "av1_vulkan", label: "AV1 (Vulkan)" },
                            { value: "vp8", label: "VP8" },
                            { value: "vp9", label: "VP9" },
                            { value: "hevc_hdr", label: "HEVC HDR" },
                            { value: "av1_hdr", label: "AV1 HDR" },
                            { value: "hevc_10bit", label: "HEVC 10bit" },
                            { value: "av1_10bit", label: "AV1 10bit" }
                        ]
                        : [
                            { value: "h264_vaapi", label: "H.264 (VA-API)" },
                            { value: "hevc_vaapi", label: "HEVC (VA-API)" },
                            { value: "av1_vaapi", label: "AV1 (VA-API)" },
                            { value: "libx264", label: "x264 (CPU)" },
                            { value: "libx265", label: "x265 (CPU)" }
                        ]
                    onSelected: val => RecordingConfig.videoCodecHd = val
                }
            }

            FormSpinBox {
                title: I18n.t("config.recording.video_bitrate_hd")
                comment: I18n.t("config.recording.video_bitrate_hd_comment")
                value: RecordingConfig.videoBitrateHd
                minVal: 0
                maxVal: 100
                stepVal: 5
                suffix: " Mbps"
                onValChanged: val => RecordingConfig.videoBitrateHd = val
            }

            // ── FPS SECTION ───────────────────────────────────────────────
            SectionLabel { label: I18n.t("config.recording.fps_section") }

            FormRow {
                title: I18n.t("config.recording.fps_auto")
                comment: I18n.t("config.recording.fps_auto_comment")
                FormSwitch {
                    checked: RecordingConfig.fpsAuto
                    onToggled: RecordingConfig.fpsAuto = !RecordingConfig.fpsAuto
                }
            }

            FormFpsSlider {
                title: I18n.t("config.recording.fps_value")
                comment: I18n.t("config.recording.fps_value_comment")
                value: RecordingConfig.fpsValue
                minVal: 10
                maxVal: RecordingState.monitorFps
                active: !RecordingConfig.fpsAuto
                onValChanged: val => RecordingConfig.fpsValue = val
            }

            // ── AUDIO DEVICES SECTION ─────────────────────────────────────
            SectionLabel { label: I18n.t("config.recording.audio_devices_section") }

            DeviceSelector {
                title: I18n.t("config.recording.audio_sink")
                comment: I18n.t("config.recording.audio_sink_comment")
                currentValue: RecordingConfig.audioSink
                model: root.sinkOptions
                onSelected: val => RecordingConfig.audioSink = val
            }

            DeviceSelector {
                title: I18n.t("config.recording.audio_source")
                comment: I18n.t("config.recording.audio_source_comment")
                currentValue: RecordingConfig.audioSource
                model: root.sourceOptions
                onSelected: val => RecordingConfig.audioSource = val
            }

            // ── Footer: Restaurar defaults ──────────────────────────────
            Item { Layout.fillWidth: true; height: 16 }

            RowLayout {
                Layout.fillWidth: true
                Layout.bottomMargin: 10

                Item { Layout.fillWidth: true } // spacer

                Rectangle {
                    id: restoreBtn
                    implicitWidth: restoreTxt.implicitWidth + 32
                    implicitHeight: 32
                    radius: 8
                    color: restoreMA.pressed
                        ? Qt.hsva(Theme.warning.hsvHue, Theme.warning.hsvSaturation, Theme.warning.hsvValue, 0.22)
                        : restoreHov.containsMouse
                          ? Qt.hsva(Theme.warning.hsvHue, Theme.warning.hsvSaturation, Theme.warning.hsvValue, 0.14)
                          : Qt.hsva(Theme.warning.hsvHue, Theme.warning.hsvSaturation, Theme.warning.hsvValue, 0.08)

                    scale: restoreMA.pressed ? 0.94 : 1.0
                    Behavior on color { ColorAnimation { duration: 80 } }
                    Behavior on scale { NumberAnimation { duration: 80; easing.type: Easing.OutCubic } }

                    HoverHandler { id: restoreHov }

                    Text {
                        id: restoreTxt
                        anchors.centerIn: parent
                        text: I18n.t("config.schema.restore_defaults", "Restaurar valores por defecto")
                        color: Theme.warning
                        font { pixelSize: 12; bold: true; family: Theme.fontFamily }
                    }

                    MouseArea {
                        id: restoreMA
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: ConfigRegistry.resetModule("recording")
                    }
                }
            }
        }
    }

    ContextMenu {
        id: sharedContextMenu
    }
}
