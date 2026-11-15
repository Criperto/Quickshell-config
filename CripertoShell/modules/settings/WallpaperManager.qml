// WallpaperManager.qml — Custom Wallpaper settings view for Config App.
// Replaces the generic SchemaForm.qml for the "wallpaper" module.

import "."

import QtQuick
import QtQuick.Controls
import QtQuick.Effects
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Widgets
import CripertoShell 1.0

Item {
    id: root

    property string selectedMonitorName: "all"

    readonly property string wallpaperScript: (Quickshell.shellDir ?? ((Quickshell.env("XDG_CONFIG_HOME") || (Quickshell.env("HOME") + "/.config")) + "/quickshell/CripertoShell")) + "/scripts/wallpaper.sh"

    // ── Processes and State ──────────────────────────────────────────────
    Process {
        id: applyProcess
        command: [root.wallpaperScript]
        running: false
    }

    Process {
        id: customImagePickerProc
        command: [
            Quickshell.shellDir.toString().replace("file://", "") + "/bin/qs-helper", "file-picker",
            "--title", I18n.t("config.wallpaper.select_image_title", "Seleccionar fondo de pantalla"),
            "--filter", "Imágenes:*.png:*.jpg:*.jpeg:*.webp:*.bmp:*.gif"
        ]
        running: false
        stdout: StdioCollector {
            onStreamFinished: {
                var rawPath = text.trim()
                if (rawPath === "") return
                root.applyRecentWallpaper(rawPath)
            }
        }
    }

    FileView {
        id: currentWallpaperFile
        path: root.selectedMonitorName !== "all"
            ? (Quickshell.env("HOME") + "/.cache/qs-wallpaper/current_" + root.selectedMonitorName)
            : (Quickshell.env("HOME") + "/.cache/qs-wallpaper/current")
        preload: true
        watchChanges: true
        printErrors: false
        property string currentPath: ""
        onLoaded: {
            var raw = text() || ""
            currentPath = raw.trim()
        }
        onFileChanged: reload()
    }

    function getFileName(path) {
        if (!path) return ""
        var parts = path.split("/")
        return parts[parts.length - 1]
    }

    function applyRecentWallpaper(path) {
        if (root.selectedMonitorName && root.selectedMonitorName !== "all") {
            applyProcess.command = [
                root.wallpaperScript,
                "-m", root.selectedMonitorName,
                path
            ]
            WallpaperConfig.setMonitorWallpaper(root.selectedMonitorName, path)
        } else {
            applyProcess.command = [
                root.wallpaperScript,
                "--all",
                path
            ]
        }
        applyProcess.running = false
        applyProcess.running = true

        // Move to the beginning of the list, limit to 15
        var updated = [path]
        for (var i = 0; i < WallpaperConfig.recents.length && updated.length < 15; i++) {
            if (WallpaperConfig.recents[i] !== path) {
                updated.push(WallpaperConfig.recents[i])
            }
        }
        WallpaperConfig.recents = updated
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

    component FormSlider: ColumnLayout {
        id: sl
        property string title: ""
        property string comment: ""
        property int value: 100
        property int minVal: 100
        property int maxVal: 200
        property bool active: true
        property string suffix: "%"
        signal valChanged(int newVal)

        width: parent ? parent.width : implicitWidth
        spacing: 6
        opacity: active ? 1.0 : 0.45

        RowLayout {
            Layout.fillWidth: true
            Text {
                Layout.fillWidth: true
                text: sl.title
                color: Theme.text
                font { pixelSize: 13; family: Theme.fontFamily }
            }
            Text {
                text: sl.value + sl.suffix
                color: Theme.accent
                font { pixelSize: 12; bold: true; family: Theme.fontFamily }
            }
        }

        Item {
            id: track
            readonly property real frac: (sl.value - sl.minVal) / Math.max(1, (sl.maxVal - sl.minVal))
            Layout.fillWidth: true
            Layout.preferredHeight: 6
            Layout.topMargin: 4
            Layout.leftMargin: 3
            Layout.rightMargin: 3

            Rectangle {
                anchors.fill: parent; radius: 3
                color: Qt.hsva(Theme.muted.hsvHue, Theme.muted.hsvSaturation, Theme.muted.hsvValue, 0.16)
            }
            Rectangle {
                width: Math.max(height, track.frac * track.width)
                height: parent.height; radius: 3
                color: Theme.accent
            }
            Rectangle {
                id: knob
                z: 1
                width: 8; height: 18; radius: 4
                anchors.verticalCenter: parent.verticalCenter
                x: track.frac * track.width - 4
                color: Theme.color2
                scale: kDrag.active ? 1.3 : (hKnob.hovered ? 1.15 : 1.0)
                Behavior on scale {
                    enabled: Theme.animationsEnabled
                     NumberAnimation { duration: 120; easing.type: Easing.OutBack } }

                HoverHandler { id: hKnob }
                DragHandler {
                    id: kDrag
                    target: null
                    xAxis.enabled: true
                    yAxis.enabled: false
                    enabled: sl.active
                    onCentroidChanged: {
                        if (active) {
                            var nx = Math.max(0, Math.min(track.width, centroid.position.x + knob.x + 4))
                            var frac = nx / track.width
                            var newVal = Math.round(sl.minVal + frac * (sl.maxVal - sl.minVal))
                            sl.valChanged(newVal)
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
                cursorShape: sl.active ? Qt.PointingHandCursor : Qt.ArrowCursor
                enabled: sl.active
                onClicked: mouse => {
                    var frac = Math.max(0, Math.min(1, mouse.x / track.width))
                    var newVal = Math.round(sl.minVal + frac * (sl.maxVal - sl.minVal))
                    sl.valChanged(newVal)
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

    component SegmentedPicker: Rectangle {
        id: picker
        property var options: []
        property string currentValue: ""
        property bool active: true
        signal selected(string value)

        Layout.fillWidth: true
        implicitHeight: 32
        radius: 10
        color: Qt.hsva(Theme.surface.hsvHue, Theme.surface.hsvSaturation, Theme.surface.hsvValue + 0.04, 0.35)
        border.color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.08)
        border.width: 1
        clip: true

        property var segmentRefs: []

        readonly property int activeIndex: {
            for (var i = 0; i < options.length; i++) {
                if (options[i].value === currentValue) return i
            }
            return -1
        }

        property bool isLoaded: false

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

            // Coordenadas ideales animadas con SpringAnimation
            property real idealX: activeRef ? activeRef.x + enumRow.x : 2
            property real idealWidth: activeRef ? activeRef.width : 0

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
                model: picker.options
                delegate: Rectangle {
                    id: segmentBtn
                    required property var modelData
                    required property int index
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    color: "transparent"

                    readonly property bool selected: modelData.value === picker.currentValue

                    Component.onCompleted: {
                        var refs = picker.segmentRefs.slice()
                        refs[index] = segmentBtn
                        picker.segmentRefs = refs
                    }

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
                            Behavior on color {
                                enabled: Theme.animationsEnabled
                                 ColorAnimation { duration: 120 } }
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
                        cursorShape: picker.active ? Qt.PointingHandCursor : Qt.ArrowCursor
                        enabled: picker.active
                        onClicked: {
                            picker.selected(modelData.value)
                        }
                    }
                }
            }
        }
    }

    component FormComboBox: ColumnLayout {
        id: cb
        property var options: []
        property string currentValue: ""
        property bool active: true
        property bool menuOpen: false
        signal selected(string value)

        spacing: 4
        Layout.fillWidth: true

        function getActiveLabel() {
            for (var i = 0; i < options.length; i++) {
                if (options[i].value === currentValue)
                    return options[i].label
            }
            return currentValue
        }

        Rectangle {
            id: mainBtn
            Layout.fillWidth: true
            implicitHeight: 38
            radius: 8
            color: hov.hovered
                ? Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.08)
                : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.04)
            border.color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.1)
            border.width: 1
            Behavior on color {
                enabled: Theme.animationsEnabled
                 ColorAnimation { duration: 100 } }
            HoverHandler { id: hov }

            RowLayout {
                anchors { fill: parent; leftMargin: 12; rightMargin: 12 }
                spacing: 6
                Text {
                    Layout.fillWidth: true
                    text: cb.getActiveLabel()
                    color: Theme.text
                    font { pixelSize: 13; family: Theme.fontFamily }
                    elide: Text.ElideRight
                }
                Image {
                    width: 14; height: 14
                    sourceSize: Qt.size(14, 14)
                    source: Theme.iconsPath + "chevron-down.svg"
                    rotation: cb.menuOpen ? 180 : 0
                    Behavior on rotation {
                        enabled: Theme.animationsEnabled
                         NumberAnimation { duration: 150; easing.type: Easing.InOutQuad } }
                    layer.enabled: true
                    layer.effect: MultiEffect { colorization: 1.0; colorizationColor: Theme.muted }
                }
            }
            MouseArea {
                anchors.fill: parent
                cursorShape: cb.active ? Qt.PointingHandCursor : Qt.ArrowCursor
                enabled: cb.active
                onClicked: cb.menuOpen = !cb.menuOpen
            }
        }

        Rectangle {
            Layout.fillWidth: true
            clip: true
            Layout.preferredHeight: cb.menuOpen ? Math.min(180, listContent.implicitHeight) : 0
            Behavior on Layout.preferredHeight {
                enabled: Theme.animationsEnabled
                 NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
            radius: 8
            color: Qt.hsva(Theme.surface.hsvHue, Theme.surface.hsvSaturation, Math.min(1, Theme.surface.hsvValue + 0.05), 1)
            border.color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.1)
            border.width: cb.menuOpen ? 1 : 0
            z: 10

            Flickable {
                anchors.fill: parent
                clip: true
                contentHeight: listContent.implicitHeight
                boundsBehavior: Flickable.StopAtBounds
                ScrollBar.vertical: CustomScrollBar { id: dropSb; thickness: 6; alwaysOn: true; thumbOpacity: 0.6 }

                ColumnLayout {
                    id: listContent
                    x: 10
                    width: parent.width - 16 - dropSb.reservedSpace
                    spacing: 0

                    Repeater {
                        model: cb.options
                        delegate: Item {
                            Layout.preferredHeight: 34
                            Layout.fillWidth: true

                            readonly property bool isCurrent: modelData.value === cb.currentValue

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
                                    enabled: Theme.animationsEnabled
                                    ColorAnimation { duration: 80 }
                                }
                                Behavior on border.color {
                                    enabled: Theme.animationsEnabled
                                    ColorAnimation { duration: 80 }
                                }
                            }

                            Text {
                                anchors.fill: parent
                                anchors.leftMargin: 16
                                verticalAlignment: Text.AlignVCenter
                                text: modelData.label
                                color: itemMA.containsMouse ? Theme.accent : Theme.text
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
                                visible: isCurrent
                            }

                            MouseArea {
                                id: itemMA
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    if (!isCurrent) {
                                        cb.selected(modelData.value)
                                    }
                                    cb.menuOpen = false
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    component FolderInput: ColumnLayout {
        id: fi
        property string title: ""
        property string comment: ""
        property string value: ""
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
            
            for (var key in fi.xdgDirs) {
                var val = fi.xdgDirs[key]
                var regex = new RegExp("\\$XDG_" + key + "_DIR", "g")
                var regexCurly = new RegExp("\\$\\{XDG_" + key + "_DIR\\}", "g")
                p = p.replace(regex, val).replace(regexCurly, val)
            }
            p = p.replace(/\$([A-Za-z0-9_]+)/g, function(match, name) {
                var envVal = Quickshell.env(name)
                return envVal ? envVal : match
            })
            if (p.length > 1) {
                p = p.replace(/\/+$/, "")
            }
            return p
        }

        function resolvePaths(rawDirs) {
            if (!rawDirs) return []
            var parts = String(rawDirs).split(/[:;]/)
            var out = []
            for (var i = 0; i < parts.length; i++) {
                var resolved = fi.resolvePath(parts[i])
                if (resolved && resolved.trim() !== "") {
                    out.push(resolved.trim())
                }
            }
            return out
        }

        readonly property string resolvedVal: fi.resolvePaths(fi.value).join(" : ")
        readonly property bool hasVariables: fi.value.indexOf("~") >= 0 || fi.value.indexOf("$") >= 0

        Process {
            id: pickerProc
            property bool isDirectoryMode: true

            command: {
                var cmd = [Quickshell.shellDir.toString().replace("file://", "") + "/bin/qs-helper", "file-picker"]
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
                    var matchedXdg = false
                    for (var key in fi.xdgDirs) {
                        var xdgPath = fi.xdgDirs[key]
                        if (xdgPath && rawPath.startsWith(xdgPath)) {
                            savedPath = "$XDG_" + key + "_DIR" + rawPath.substring(xdgPath.length)
                            matchedXdg = true
                            break
                        }
                    }
                    if (!matchedXdg && rawPath.startsWith(home)) {
                        savedPath = "~" + rawPath.substring(home.length)
                    }
                    var currentVal = fi.value.trim()
                    if (currentVal !== "") {
                        var parts = currentVal.split(/[:;]/)
                        var normalizedRaw = rawPath.length > 1 ? rawPath.replace(/\/+$/, "") : rawPath
                        for (var i = 0; i < parts.length; i++) {
                            var trimmedPart = parts[i].trim()
                            if (trimmedPart === savedPath || fi.resolvePath(trimmedPart) === normalizedRaw) {
                                return
                            }
                        }
                        var baseVal = currentVal.replace(/[:;]+$/, "")
                        fi.valChanged(baseVal !== "" ? (baseVal + ":" + savedPath) : savedPath)
                    } else {
                        fi.valChanged(savedPath)
                    }
                }
            }
        }

        Text {
            text: fi.title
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
                               Math.min(1, Theme.surface.hsvValue + 0.04), 0.35)
                border.color: input.activeFocus
                    ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.65)
                    : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.12)
                border.width: 1
                Behavior on border.color {
                    enabled: Theme.animationsEnabled
                    ColorAnimation { duration: 150 }
                }

                TextInput {
                    id: input
                    anchors { fill: parent; leftMargin: 10; rightMargin: 10 }
                    verticalAlignment: TextInput.AlignVCenter
                    color: "transparent"
                    text: fi.value
                    font { pixelSize: 12; family: Theme.fontFamily }
                    clip: true
                    CustomTextCursor { selectedTextColor: "transparent" }
                    onTextEdited: fi.valChanged(text)
                    onEditingFinished: fi.valChanged(text)

                    Text {
                        id: styledOverlay
                        x: {
                            input.text
                            input.cursorRectangle
                            input.cursorPosition
                            input.selectionStart
                            input.selectionEnd
                            input.width
                            input.contentWidth
                            return input.positionToRectangle(0).x
                        }
                        anchors.verticalCenter: parent.verticalCenter
                        font: input.font
                        color: Theme.text
                        textFormat: Text.StyledText
                        enabled: false
                        z: -1
                        text: {
                            var raw = input.text
                            if (!raw) return ""
                            var accentHex = String(Theme.accent)
                            return raw.replace(/[ &<>:;]/g, function(ch) {
                                if (ch === " ") return "&nbsp;"
                                if (ch === "&") return "&amp;"
                                if (ch === "<") return "&lt;"
                                if (ch === ">") return "&gt;"
                                return "<font color=\"" + accentHex + "\"><b>" + ch + "</b></font>"
                            })
                        }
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

                    Connections {
                        target: fi
                        function onValueChanged() {
                            if (input.text !== fi.value) {
                                input.text = fi.value
                            }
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
                       : Qt.hsva(Theme.surface.hsvHue, Math.min(1, Theme.surface.hsvSaturation), Math.min(1, Theme.surface.hsvValue + 0.03), 0.35))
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
            text: "→ " + fi.resolvedVal
            color: Theme.muted
            font { pixelSize: 11; family: Theme.fontFamily; italic: true }
            visible: fi.hasVariables && fi.resolvedVal !== ""
            Layout.fillWidth: true
            Layout.leftMargin: 4
            wrapMode: Text.WrapAnywhere
        }

        Text {
            visible: fi.comment !== ""
            text: fi.comment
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
        property int value: 250
        property int minVal: 0
        property int maxVal: 5000
        property int stepVal: 50
        property bool active: true
        property string suffix: " ms"
        signal valChanged(int newVal)

        width: parent ? parent.width : implicitWidth
        spacing: 4
        opacity: active ? 1.0 : 0.45

        onValueChanged: {
            var t = value.toString()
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
            interval: 40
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
                               Math.min(1, Theme.surface.hsvValue + 0.04), 0.35)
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
                        text: sb.value.toString()
                        inputMethodHints: Qt.ImhDigitsOnly
                        validator: IntValidator { bottom: sb.minVal; top: sb.maxVal }
                        font { pixelSize: 12; family: Theme.fontFamilyMonospace }
                        clip: true
                        readOnly: !sb.active
                        CustomTextCursor {}

                        onEditingFinished: {
                            if (!sb.active) return
                            var parsed = parseInt(text, 10)
                            if (isNaN(parsed)) {
                                text = sb.value.toString()
                                return
                            }
                            var clamped = Math.max(sb.minVal, Math.min(sb.maxVal, parsed))
                            sb.valChanged(clamped)
                        }
                    }

                    Text {
                        visible: sb.suffix !== ""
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
                color: !sb.active ? "transparent" : (upMa.pressed ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.15) : Qt.hsva(Theme.surface.hsvHue, Math.min(1, Theme.surface.hsvSaturation), Math.min(1, Theme.surface.hsvValue + 0.06), 0.35))
                border.color: !sb.active ? "transparent" : (upMa.containsMouse ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.35) : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.10))
                border.width: 1
                opacity: sb.active ? 1.0 : 0.45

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
                color: !sb.active ? "transparent" : (downMa.pressed ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.15) : Qt.hsva(Theme.surface.hsvHue, Math.min(1, Theme.surface.hsvSaturation), Math.min(1, Theme.surface.hsvValue + 0.06), 0.35))
                border.color: !sb.active ? "transparent" : (downMa.containsMouse ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.35) : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.10))
                border.width: 1
                opacity: sb.active ? 1.0 : 0.45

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

    // ── Main UI Layout ────────────────────────────────────────────────────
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

            // ── Header ────────────────────────────────────────────────────
            ColumnLayout {
                Layout.fillWidth: true
                Layout.topMargin: 2
                Layout.bottomMargin: 6
                spacing: 4

                Text {
                    text: I18n.t("config.modules.wallpaper")
                    color: Theme.text
                    font { pixelSize: 22; bold: true; family: Theme.fontFamilyDisplay }
                }
                Text {
                    text: I18n.t("config.schema.preferences_of", "Preferencias de") + " " + I18n.t("config.modules.wallpaper").toLowerCase()
                    color: Theme.muted
                    font { pixelSize: 11; family: Theme.fontFamily }
                }
            }

            // ── RECENT WALLPAPERS SECTION ─────────────────────────────────
            SectionLabel {
                label: root.selectedMonitorName === "all"
                    ? I18n.t("config.wallpaper.header_recents", "Recientes")
                    : (I18n.t("config.wallpaper.header_recents", "Recientes") + " — " + I18n.t("config.wallpaper.apply_to", "Aplicar a") + " " + root.selectedMonitorName)
            }

            Text {
                visible: WallpaperConfig.recents.length === 0
                text: I18n.t("config.wallpaper.no_recents", "No hay imágenes recientes")
                color: Theme.muted
                font { pixelSize: 12; family: Theme.fontFamily }
                Layout.topMargin: 4
                Layout.bottomMargin: 4
            }

            Flow {
                Layout.fillWidth: true
                spacing: 6

                Repeater {
                    model: WallpaperConfig.recents
                    delegate: Item {
                        required property string modelData
                        required property int index

                        width: 178
                        height: 132

                        readonly property bool isCurrent: modelData === currentWallpaperFile.currentPath

                        Rectangle {
                            anchors.centerIn: parent
                            width: 172
                            height: 126
                            radius: 10
                            z: isCurrent ? 10 : 0
                            color: isCurrent
                                ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.18)
                                : cardHov.containsMouse
                                  ? Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.06)
                                  : "transparent"
                            border.color: isCurrent ? Theme.accent : "transparent"
                            border.width: 2

                            scale: isCurrent ? 1.05 : cardHov.containsMouse ? 1.02 : 1.0
                            Behavior on scale { NumberAnimation { duration: 150; easing.type: Easing.OutQuad } }
                            Behavior on color { ColorAnimation { duration: 130 } }
                            Behavior on border.color { ColorAnimation { duration: 130 } }

                            HoverHandler { id: cardHov }

                            ColumnLayout {
                                anchors { fill: parent; margins: 7 }
                                spacing: 6

                                ClippingRectangle {
                                    Layout.fillWidth: true
                                    Layout.fillHeight: true
                                    radius: 7
                                    clip: true

                                    Image {
                                        id: img
                                        anchors.fill: parent
                                        source: "file://" + modelData
                                        fillMode: Image.PreserveAspectCrop
                                        asynchronous: true
                                        smooth: true
                                    }

                                    Rectangle {
                                        anchors.fill: parent
                                        radius: 7
                                        color: isCurrent ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.12) : "transparent"
                                        Behavior on color {
                                            enabled: Theme.animationsEnabled
                                             ColorAnimation { duration: 130 } }
                                    }
                                }

                                Text {
                                    Layout.fillWidth: true
                                    text: root.getFileName(modelData)
                                    color: isCurrent ? Theme.accent : Theme.muted
                                    font { pixelSize: 11; family: Theme.fontFamily; bold: isCurrent }
                                    elide: Text.ElideRight
                                    horizontalAlignment: Text.AlignHCenter
                                    Behavior on color {
                                        enabled: Theme.animationsEnabled
                                         ColorAnimation { duration: 130 } }
                                }
                            }

                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: root.applyRecentWallpaper(modelData)
                            }
                        }
                    }
                }
            }

            // ── Elegir cualquier imagen con File Picker ────────────────────
            RowLayout {
                Layout.fillWidth: true
                Layout.topMargin: 2
                Layout.bottomMargin: 4

                Rectangle {
                    id: customImageBtn
                    implicitWidth: customImageRow.implicitWidth + 24
                    implicitHeight: 32
                    radius: 8
                    color: customImageMA.pressed
                        ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Math.min(1, Theme.accent.hsvValue + 0.15), 0.60)
                        : customImageHov.containsMouse
                            ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.42)
                            : Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.28)
                    scale: customImageMA.pressed ? 0.94 : 1.0
                    Behavior on color {
                        enabled: Theme.animationsEnabled
                        ColorAnimation { duration: 80 }
                    }
                    Behavior on scale {
                        enabled: Theme.animationsEnabled
                        NumberAnimation { duration: 80; easing.type: Easing.OutCubic }
                    }

                    HoverHandler { id: customImageHov }

                    RowLayout {
                        id: customImageRow
                        anchors.centerIn: parent
                        spacing: 8

                        Image {
                            width: 14
                            height: 14
                            source: Theme.iconsPath + "image.svg"
                            sourceSize: Qt.size(14, 14)
                            layer.enabled: true
                            layer.effect: MultiEffect {
                                colorization: 1.0
                                colorizationColor: Theme.accent
                            }
                        }

                        Text {
                            text: I18n.t("config.wallpaper.choose_image_file", "Elegir cualquier imagen...")
                            color: Theme.accent
                            font { pixelSize: 12; bold: true; family: Theme.fontFamily }
                        }
                    }

                    MouseArea {
                        id: customImageMA
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            customImagePickerProc.running = false
                            customImagePickerProc.running = true
                        }
                    }
                }

                Item { Layout.fillWidth: true }
            }

            // ── MONITORES SECTION ──────────────────────────────────────────
            SectionLabel { label: I18n.t("config.displays.monitors", "MONITORES") }

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 6

                // Tarjeta: Todas las pantallas
                Rectangle {
                    id: allMonCard
                    readonly property bool isSelected: root.selectedMonitorName === "all"

                    Layout.fillWidth: true
                    implicitHeight: 46
                    radius: 10
                    color: isSelected
                        ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.18)
                        : allMA.containsMouse ? Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.08) : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.04)
                    border.color: isSelected ? Theme.accent : "transparent"
                    border.width: isSelected ? 1 : 0

                    Behavior on color {
                        enabled: Theme.animationsEnabled
                        ColorAnimation { duration: 120 }
                    }
                    Behavior on border.color {
                        enabled: Theme.animationsEnabled
                        ColorAnimation { duration: 120 }
                    }

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 12
                        anchors.rightMargin: 12
                        spacing: 10

                        Image {
                            Layout.alignment: Qt.AlignVCenter
                            width: 20
                            height: 20
                            source: Theme.iconsPath + "monitor.svg"
                            sourceSize: Qt.size(20, 20)
                            layer.enabled: true
                            layer.effect: MultiEffect {
                                colorization: 1
                                colorizationColor: allMonCard.isSelected ? Theme.accent : Theme.text
                            }
                        }

                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 1

                            Text {
                                text: I18n.t("config.wallpaper.all_monitors", "Todas las pantallas")
                                color: Theme.text
                                font.pixelSize: 13
                                font.bold: true
                                font.family: Theme.fontFamily
                                elide: Text.ElideRight
                                Layout.fillWidth: true
                            }

                            Text {
                                text: I18n.t("config.wallpaper.all_monitors_comment", "Aplica cambios a todas las pantallas simultáneamente")
                                color: Theme.muted
                                font.pixelSize: 10
                                font.family: Theme.fontFamily
                                elide: Text.ElideRight
                                Layout.fillWidth: true
                            }
                        }
                    }

                    MouseArea {
                        id: allMA
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.selectedMonitorName = "all"
                    }
                }

                // Tarjetas de monitores individuales
                Repeater {
                    model: (typeof DisplaysState !== "undefined" && DisplaysState.monitors) ? DisplaysState.monitors : []

                    delegate: Rectangle {
                        id: monCard
                        required property var modelData
                        readonly property bool isSelected: modelData.name === root.selectedMonitorName

                        readonly property bool isThemeSource: (typeof ThemeConfig !== "undefined") && (ThemeConfig.wallpaperColorSource === modelData.name || (ThemeConfig.wallpaperColorSource === "primary" && Quickshell.screens && Quickshell.screens.length > 0 && Quickshell.screens[0].name === modelData.name))

                        Layout.fillWidth: true
                        implicitHeight: 50
                        radius: 10
                        color: isSelected
                            ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.18)
                            : itemMA.containsMouse ? Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.08) : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.04)
                        border.color: isSelected ? Theme.accent : "transparent"
                        border.width: isSelected ? 1 : 0

                        Behavior on color {
                            enabled: Theme.animationsEnabled
                            ColorAnimation { duration: 120 }
                        }
                        Behavior on border.color {
                            enabled: Theme.animationsEnabled
                            ColorAnimation { duration: 120 }
                        }

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 12
                            anchors.rightMargin: 12
                            spacing: 10

                            Image {
                                Layout.alignment: Qt.AlignVCenter
                                width: 20
                                height: 20
                                source: Theme.iconsPath + "monitor.svg"
                                sourceSize: Qt.size(20, 20)
                                layer.enabled: true
                                layer.effect: MultiEffect {
                                    colorization: 1
                                    colorizationColor: modelData.disabled ? Theme.muted : (modelData.focused ? Theme.success : (monCard.isSelected ? Theme.accent : Theme.text))
                                }
                            }

                            ColumnLayout {
                                Layout.fillWidth: true
                                spacing: 1

                                RowLayout {
                                    Layout.fillWidth: true
                                    spacing: 6

                                    Text {
                                        text: modelData.name + (modelData.focused ? "  •  " + I18n.t("config.displays.focused", "enfocada") : "")
                                        color: modelData.disabled ? Theme.muted : Theme.text
                                        font.pixelSize: 13
                                        font.bold: true
                                        font.family: Theme.fontFamily
                                        elide: Text.ElideRight
                                    }

                                    Rectangle {
                                        visible: monCard.isThemeSource
                                        implicitHeight: 16
                                        implicitWidth: themeSrcLabel.implicitWidth + 8
                                        radius: 4
                                        color: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.25)
                                        border.color: Theme.accent
                                        border.width: 1

                                        Text {
                                            id: themeSrcLabel
                                            anchors.centerIn: parent
                                            text: "🎨 " + I18n.t("config.theme.theme_palette", "Paleta del tema")
                                            color: Theme.accent
                                            font { pixelSize: 9; bold: true; family: Theme.fontFamily }
                                        }
                                    }

                                    Item { Layout.fillWidth: true }
                                }

                                Text {
                                    text: modelData.description || (modelData.make + " " + modelData.model)
                                    color: Theme.muted
                                    font.pixelSize: 10
                                    font.family: Theme.fontFamily
                                    elide: Text.ElideRight
                                    Layout.fillWidth: true
                                }
                            }

                            Text {
                                text: modelData.width + "x" + modelData.height + " @ " + (Math.round(modelData.refresh * 100) / 100) + "Hz"
                                color: Theme.muted
                                font.pixelSize: 11
                                font.family: Theme.fontFamily
                                Layout.alignment: Qt.AlignRight | Qt.AlignVCenter
                            }
                        }

                        MouseArea {
                            id: itemMA
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.selectedMonitorName = modelData.name
                        }
                    }
                }

                // Botón de acción rápida: Establecer como fuente de tema
                Rectangle {
                    visible: root.selectedMonitorName !== "all" && (typeof ThemeConfig !== "undefined") && ThemeConfig.useWallpaperColor && (ThemeConfig.wallpaperColorSource !== root.selectedMonitorName)
                    Layout.fillWidth: true
                    implicitHeight: 32
                    radius: 8
                    color: setSrcHov.containsMouse ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.22) : Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.12)
                    border.color: Theme.accent
                    border.width: 1

                    Behavior on color { enabled: Theme.animationsEnabled; ColorAnimation { duration: 100 } }

                    HoverHandler { id: setSrcHov }

                    RowLayout {
                        anchors.centerIn: parent
                        spacing: 6

                        Image {
                            width: 14; height: 14
                            source: Theme.iconsPath + "photo.svg"
                            sourceSize: Qt.size(14, 14)
                            layer.enabled: true
                            layer.effect: MultiEffect {
                                colorization: 1
                                colorizationColor: Theme.accent
                            }
                        }

                        Text {
                            text: I18n.t("config.theme.set_as_color_source", "Generar colores del tema desde esta pantalla") + " (" + root.selectedMonitorName + ")"
                            color: Theme.accent
                            font { pixelSize: 11; bold: true; family: Theme.fontFamily }
                        }
                    }

                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            if (typeof ThemeConfig !== "undefined") {
                                ThemeConfig.wallpaperColorSource = root.selectedMonitorName
                            }
                        }
                    }
                }
            }

            // ── PARALLAX SECTION ──────────────────────────────────────────
            SectionLabel {
                label: root.selectedMonitorName === "all"
                    ? I18n.t("config.wallpaper.header_parallax")
                    : (I18n.t("config.wallpaper.header_parallax") + " — " + root.selectedMonitorName)
            }

            FormRow {
                title: root.selectedMonitorName === "all"
                    ? I18n.t("config.wallpaper.enable_parallax")
                    : (I18n.t("config.wallpaper.enable_parallax") + " (" + root.selectedMonitorName + ")")
                comment: I18n.t("config.wallpaper.enable_parallax_comment")
                FormSwitch {
                    checked: root.selectedMonitorName === "all"
                        ? WallpaperConfig.enableParallax
                        : WallpaperConfig.isParallaxEnabledFor(root.selectedMonitorName)
                    onToggled: {
                        if (root.selectedMonitorName === "all") {
                            WallpaperConfig.enableParallax = !WallpaperConfig.enableParallax
                        } else {
                            var cur = WallpaperConfig.isParallaxEnabledFor(root.selectedMonitorName)
                            WallpaperConfig.setMonitorParallax(root.selectedMonitorName, !cur)
                        }
                    }
                }
            }

            FormSlider {
                title: root.selectedMonitorName === "all"
                    ? I18n.t("config.wallpaper.zoom_percent")
                    : (I18n.t("config.wallpaper.zoom_percent") + " (" + root.selectedMonitorName + ")")
                comment: I18n.t("config.wallpaper.zoom_percent_comment")
                active: root.selectedMonitorName === "all"
                    ? WallpaperConfig.enableParallax
                    : WallpaperConfig.isParallaxEnabledFor(root.selectedMonitorName)
                value: root.selectedMonitorName === "all"
                    ? WallpaperConfig.zoomPercent
                    : WallpaperConfig.getZoomForMonitor(root.selectedMonitorName)
                onValChanged: newVal => {
                    if (root.selectedMonitorName === "all") {
                        WallpaperConfig.zoomPercent = newVal
                    } else {
                        WallpaperConfig.setMonitorZoom(root.selectedMonitorName, newVal)
                    }
                }
            }

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 6
                opacity: WallpaperConfig.enableParallax ? 1.0 : 0.45

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 2
                    Text {
                        text: WallpaperConfig.autoVertical ? I18n.t("config.wallpaper.direction_auto") : I18n.t("config.wallpaper.direction")
                        color: Theme.text
                        font { pixelSize: 13; family: Theme.fontFamily }
                    }
                    Text {
                        visible: text !== ""
                        text: I18n.t("config.wallpaper.direction_comment")
                        color: Theme.muted
                        Layout.fillWidth: true
                        font { pixelSize: 11; family: Theme.fontFamily }
                    }
                }

                SegmentedPicker {
                    active: WallpaperConfig.enableParallax && !WallpaperConfig.autoVertical
                    currentValue: WallpaperConfig.autoVertical ? WallpaperConfig.effectiveAxis : WallpaperConfig.direction
                    options: [
                        { value: "horizontal", label: I18n.t("config.wallpaper.direction_horizontal") },
                        { value: "vertical", label: I18n.t("config.wallpaper.direction_vertical") }
                    ]
                    onSelected: val => WallpaperConfig.direction = val
                }
            }

            FormRow {
                title: I18n.t("config.wallpaper.auto_vertical")
                comment: I18n.t("config.wallpaper.auto_vertical_comment")
                active: WallpaperConfig.enableParallax
                FormSwitch {
                    enabled: WallpaperConfig.enableParallax
                    checked: WallpaperConfig.autoVertical
                    onToggled: WallpaperConfig.autoVertical = !WallpaperConfig.autoVertical
                }
            }

            FormRow {
                title: I18n.t("config.wallpaper.reverse_direction")
                comment: I18n.t("config.wallpaper.reverse_direction_comment")
                active: WallpaperConfig.enableParallax
                FormSwitch {
                    enabled: WallpaperConfig.enableParallax
                    checked: WallpaperConfig.reverseDirection
                    onToggled: WallpaperConfig.reverseDirection = !WallpaperConfig.reverseDirection
                }
            }

            // ── FOLDER AND SORTING SECTION ────────────────────────────────
            SectionLabel { label: I18n.t("config.wallpaper.header_folder") }

            FolderInput {
                title: I18n.t("config.wallpaper.wallpaper_dir")
                comment: I18n.t("config.wallpaper.wallpaper_dir_comment")
                value: WallpaperConfig.wallpaperDir
                onValChanged: newVal => WallpaperConfig.wallpaperDir = newVal
            }

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 6

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 2
                    Text {
                        text: I18n.t("config.wallpaper.sort_order")
                        color: Theme.text
                        font { pixelSize: 13; family: Theme.fontFamily }
                    }
                    Text {
                        visible: text !== ""
                        text: I18n.t("config.wallpaper.sort_order_comment")
                        color: Theme.muted
                        Layout.fillWidth: true
                        font { pixelSize: 11; family: Theme.fontFamily }
                    }
                }

                SegmentedPicker {
                    currentValue: WallpaperConfig.sortOrder
                    options: [
                        { value: "name_asc", label: I18n.t("wallpaper.sort.name_asc") },
                        { value: "name_desc", label: I18n.t("wallpaper.sort.name_desc") },
                        { value: "date_desc", label: I18n.t("wallpaper.sort.date_desc") },
                        { value: "date_asc", label: I18n.t("wallpaper.sort.date_asc") },
                        { value: "random", label: I18n.t("wallpaper.sort.random") }
                    ]
                    onSelected: val => WallpaperConfig.sortOrder = val
                }
            }

            // ── TRANSITION SECTION ────────────────────────────────────────
            SectionLabel { label: I18n.t("config.wallpaper.header_transition", "Efecto de transición") }

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 6

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 2
                    Text {
                        text: I18n.t("config.wallpaper.transition_type")
                        color: Theme.text
                        font { pixelSize: 13; family: Theme.fontFamily }
                    }
                    Text {
                        visible: text !== ""
                        text: I18n.t("config.wallpaper.transition_type_comment")
                        color: Theme.muted
                        Layout.fillWidth: true
                        font { pixelSize: 11; family: Theme.fontFamily }
                    }
                }

                FormComboBox {
                    currentValue: WallpaperConfig.transitionType
                    options: [
                        { value: "simple", label: I18n.t("config.wallpaper.transition_simple") },
                        { value: "fade", label: I18n.t("config.wallpaper.transition_fade") },
                        { value: "slide_left", label: I18n.t("config.wallpaper.transition_slide_left") },
                        { value: "slide_right", label: I18n.t("config.wallpaper.transition_slide_right") },
                        { value: "slide_up", label: I18n.t("config.wallpaper.transition_slide_up") },
                        { value: "slide_down", label: I18n.t("config.wallpaper.transition_slide_down") },
                        { value: "wipe_left", label: I18n.t("config.wallpaper.transition_wipe_left") },
                        { value: "wipe_right", label: I18n.t("config.wallpaper.transition_wipe_right") },
                        { value: "wipe_up", label: I18n.t("config.wallpaper.transition_wipe_up") },
                        { value: "wipe_down", label: I18n.t("config.wallpaper.transition_wipe_down") },
                        { value: "grow", label: I18n.t("config.wallpaper.transition_grow") }
                    ]
                    onSelected: val => WallpaperConfig.transitionType = val
                }
            }

            FormSpinBox {
                title: I18n.t("config.wallpaper.transition_duration")
                comment: I18n.t("config.wallpaper.transition_duration_comment")
                value: WallpaperConfig.transitionDuration
                minVal: 0
                maxVal: 5000
                stepVal: 50
                suffix: " ms"
                onValChanged: newVal => WallpaperConfig.transitionDuration = newVal
            }

            FormSlider {
                title: I18n.t("config.wallpaper.transition_fps")
                comment: I18n.t("config.wallpaper.transition_fps_comment")
                value: WallpaperConfig.transitionFps
                minVal: 0
                maxVal: 240
                suffix: WallpaperConfig.transitionFps === 0 ? " (VSync)" : ""
                onValChanged: newVal => WallpaperConfig.transitionFps = newVal
            }

            // ── Footer: Restore Defaults ─────────────────────────────────
            RowLayout {
                Layout.fillWidth: true
                Layout.topMargin: 20
                Layout.bottomMargin: 8

                Item { Layout.fillWidth: true }

                Rectangle {
                    id: restoreBtn
                    implicitWidth: restoreTxt.implicitWidth + 24
                    implicitHeight: 32
                    radius: 8
                    color: restoreMA.pressed
                        ? Qt.hsva(Theme.warning.hsvHue, Theme.warning.hsvSaturation, Math.min(1, Theme.warning.hsvValue + 0.15), 0.60)
                        : restoreHov.containsMouse
                            ? Qt.hsva(Theme.warning.hsvHue, Theme.warning.hsvSaturation, Theme.warning.hsvValue, 0.42)
                            : Qt.hsva(Theme.warning.hsvHue, Theme.warning.hsvSaturation, Theme.warning.hsvValue, 0.28)
                    scale: restoreMA.pressed ? 0.94 : 1.0
                    Behavior on color {
                        enabled: Theme.animationsEnabled
                         ColorAnimation { duration: 80 } }
                    Behavior on scale {
                        enabled: Theme.animationsEnabled
                         NumberAnimation { duration: 80; easing.type: Easing.OutCubic } }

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
                        onClicked: ConfigRegistry.resetModule("wallpaper")
                    }
                }
            }
        }
    }

    ContextMenu {
        id: sharedContextMenu
    }
}
