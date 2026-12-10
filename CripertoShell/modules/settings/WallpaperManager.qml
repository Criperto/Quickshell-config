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

    readonly property string wallpaperScript: (Quickshell.shellDir ?? ((Quickshell.env("XDG_CONFIG_HOME") || (Quickshell.env("HOME") + "/.config")) + "/quickshell/CripertoShell")) + "/scripts/runtime/wallpaper.sh"

    Process {
        id: customImagePickerProc
        command: [
            ConfigIO.qsHelperBin, "file-picker",
            "--title", I18n.t("config.wallpaper.select_image_title", "Select wallpaper"),
            "--filter", I18n.t("config.wallpaper.filter_images", "Images:*.png:*.jpg:*.jpeg:*.webp:*.bmp:*.gif")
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

    ListModel {
        id: recentsModel
    }

    function _syncRecentsModel() {
        var list = WallpaperConfig.recents || []
        if (list.length === 0) {
            recentsModel.clear()
            return
        }
        if (recentsModel.count === 0) {
            for (var i = 0; i < list.length; i++) {
                recentsModel.append({ "path": list[i] })
            }
            return
        }

        // Mantener orden e ítems existentes intactos mientras el menú esté abierto;
        // solo insertar al inicio imágenes nuevas (ej. elegidas con el file picker).
        var existing = {}
        for (var j = 0; j < recentsModel.count; j++) {
            existing[recentsModel.get(j).path] = true
        }
        var toPrepend = []
        for (var k = 0; k < list.length; k++) {
            if (!existing[list[k]]) {
                toPrepend.push(list[k])
                existing[list[k]] = true
            }
        }
        for (var m = toPrepend.length - 1; m >= 0; m--) {
            recentsModel.insert(0, { "path": toPrepend[m] })
        }
        while (recentsModel.count > 15) {
            recentsModel.remove(recentsModel.count - 1)
        }
    }

    Component.onCompleted: _syncRecentsModel()

    Connections {
        target: WallpaperConfig
        function onRecentsChanged() {
            root._syncRecentsModel()
        }
    }

    function getFileName(path) {
        if (!path) return ""
        var parts = path.split("/")
        return parts[parts.length - 1]
    }

    function applyRecentWallpaper(path) {
        if (root.selectedMonitorName && root.selectedMonitorName !== "all") {
            Quickshell.execDetached([
                root.wallpaperScript,
                "-m", root.selectedMonitorName,
                path
            ])
            WallpaperConfig.setMonitorWallpaper(root.selectedMonitorName, path)
        } else {
            Quickshell.execDetached([
                root.wallpaperScript,
                "--all",
                path
            ])
        }

        // Move to the beginning of the list, limit to 15
        var updated = [path]
        for (var i = 0; i < WallpaperConfig.recents.length && updated.length < 15; i++) {
            if (WallpaperConfig.recents[i] !== path) {
                updated.push(WallpaperConfig.recents[i])
            }
        }
        WallpaperConfig.recents = updated
    }

    // Main UI Layout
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

            // Header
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

            // Recent wallpapers section
            SettingsHeader {
                title: root.selectedMonitorName === "all"
                    ? I18n.t("config.wallpaper.header_recents", "Recientes")
                    : (I18n.t("config.wallpaper.header_recents", "Recientes") + " — " + I18n.t("config.wallpaper.apply_to", "Aplicar a") + " " + root.selectedMonitorName)
            }

            Text {
                visible: recentsModel.count === 0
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
                    model: recentsModel
                    delegate: Item {
                        required property string path
                        required property int index

                        width: 178
                        height: 132

                        readonly property bool isCurrent: path === currentWallpaperFile.currentPath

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
                            Behavior on scale { enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive; NumberAnimation { duration: 150; easing.type: Easing.OutQuad } }
                            Behavior on color { enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive; ColorAnimation { duration: 130 } }
                            Behavior on border.color { enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive; ColorAnimation { duration: 130 } }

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
                                        source: "file://" + path
                                        fillMode: Image.PreserveAspectCrop
                                        asynchronous: true
                                        cache: false
                                        smooth: true
                                        sourceSize: Qt.size(206, 150)
                                    }

                                    Rectangle {
                                        anchors.fill: parent
                                        radius: 7
                                        color: isCurrent ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.12) : "transparent"
                                        Behavior on color {
                                            enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                                             ColorAnimation { duration: 130 } }
                                    }
                                }

                                Text {
                                    Layout.fillWidth: true
                                    text: root.getFileName(path)
                                    color: isCurrent ? Theme.accent : Theme.muted
                                    font { pixelSize: 11; family: Theme.fontFamily; bold: isCurrent }
                                    elide: Text.ElideRight
                                    horizontalAlignment: Text.AlignHCenter
                                    Behavior on color {
                                        enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                                         ColorAnimation { duration: 130 } }
                                }
                            }

                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: root.applyRecentWallpaper(path)
                            }
                        }
                    }
                }
            }

            // Elegir cualquier imagen con File Picker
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
                        enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                        ColorAnimation { duration: 80 }
                    }
                    Behavior on scale {
                        enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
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

            // Monitores section
            SettingsHeader { title: I18n.t("config.displays.monitors", "MONITORES") }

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
                        enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                        ColorAnimation { duration: 120 }
                    }
                    Behavior on border.color {
                        enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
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
                            enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                            ColorAnimation { duration: 120 }
                        }
                        Behavior on border.color {
                            enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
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

                    Behavior on color { enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive; ColorAnimation { duration: 100 } }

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

            // Parallax section
            SettingsHeader {
                title: root.selectedMonitorName === "all"
                    ? I18n.t("config.wallpaper.header_parallax")
                    : (I18n.t("config.wallpaper.header_parallax") + " — " + root.selectedMonitorName)
            }

            SettingsRow {
                title: root.selectedMonitorName === "all"
                    ? I18n.t("config.wallpaper.enable_parallax")
                    : (I18n.t("config.wallpaper.enable_parallax") + " (" + root.selectedMonitorName + ")")
                comment: I18n.t("config.wallpaper.enable_parallax_comment")
                SettingsSwitch {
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

            SettingsSlider {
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
                minVal: 100
                maxVal: 200
                suffix: "%"
                onMoved: newVal => {
                    var rounded = Math.round(newVal)
                    if (root.selectedMonitorName === "all") {
                        WallpaperConfig.zoomPercent = rounded
                    } else {
                        WallpaperConfig.setMonitorZoom(root.selectedMonitorName, rounded)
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

                SettingsSegmentedPicker {
                    active: WallpaperConfig.enableParallax && !WallpaperConfig.autoVertical
                    currentValue: WallpaperConfig.autoVertical ? WallpaperConfig.effectiveAxis : WallpaperConfig.direction
                    options: [
                        { value: "horizontal", label: I18n.t("config.wallpaper.direction_horizontal") },
                        { value: "vertical", label: I18n.t("config.wallpaper.direction_vertical") }
                    ]
                    onSelected: val => WallpaperConfig.direction = val
                }
            }

            SettingsRow {
                title: I18n.t("config.wallpaper.auto_vertical")
                comment: I18n.t("config.wallpaper.auto_vertical_comment")
                active: WallpaperConfig.enableParallax
                SettingsSwitch {
                    enabled: WallpaperConfig.enableParallax
                    checked: WallpaperConfig.autoVertical
                    onToggled: WallpaperConfig.autoVertical = !WallpaperConfig.autoVertical
                }
            }

            SettingsRow {
                title: I18n.t("config.wallpaper.reverse_direction")
                comment: I18n.t("config.wallpaper.reverse_direction_comment")
                active: WallpaperConfig.enableParallax
                SettingsSwitch {
                    enabled: WallpaperConfig.enableParallax
                    checked: WallpaperConfig.reverseDirection
                    onToggled: WallpaperConfig.reverseDirection = !WallpaperConfig.reverseDirection
                }
            }

            // Folder and sorting section
            SettingsHeader { title: I18n.t("config.wallpaper.header_folder") }

            PathPickerField {
                title: I18n.t("config.wallpaper.wallpaper_dir")
                comment: I18n.t("config.wallpaper.wallpaper_dir_comment")
                value: WallpaperConfig.wallpaperDir
                isDirectory: true
                multiPath: true
                pickerTitle: I18n.t("config.wallpaper.wallpaper_dir")
                contextMenu: sharedContextMenu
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

                SettingsSegmentedPicker {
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

            // Transition section
            SettingsHeader { title: I18n.t("config.wallpaper.header_transition", "Efecto de transición") }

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

                SettingsComboBox {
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
                        { value: "grow", label: I18n.t("config.wallpaper.transition_grow") },
                        { value: "shrink", label: I18n.t("config.wallpaper.transition_shrink") },
                        { value: "grow_rect", label: I18n.t("config.wallpaper.transition_grow_rect") },
                        { value: "shrink_rect", label: I18n.t("config.wallpaper.transition_shrink_rect") }
                    ]
                    onSelected: val => WallpaperConfig.transitionType = String(val)
                }
            }

            SettingsSpinBox {
                title: I18n.t("config.wallpaper.transition_duration")
                comment: I18n.t("config.wallpaper.transition_duration_comment")
                value: WallpaperConfig.transitionDuration
                minVal: 0
                maxVal: 5000
                stepVal: 50
                suffix: " ms"
                contextMenu: sharedContextMenu
                onValChanged: newVal => WallpaperConfig.transitionDuration = newVal
            }

            SettingsSlider {
                title: I18n.t("config.wallpaper.transition_fps")
                comment: I18n.t("config.wallpaper.transition_fps_comment")
                value: WallpaperConfig.transitionFps
                minVal: 0
                maxVal: 240
                suffix: WallpaperConfig.transitionFps === 0 ? " (VSync)" : ""
                onMoved: newVal => WallpaperConfig.transitionFps = Math.round(newVal)
            }

            // Footer: Restore Defaults
            RowLayout {
                Layout.fillWidth: true
                Layout.topMargin: 20
                Layout.bottomMargin: 8

                Item { Layout.fillWidth: true }

                SettingsActionButton {
                    id: restoreBtn
                    text: I18n.t("config.schema.restore_defaults", "Restaurar valores por defecto")
                    btnColor: Theme.warning
                    implicitHeight: 32
                    fontSize: Theme.fontSizeBody
                    onClicked: ConfigRegistry.resetModule("wallpaper")
                }
            }
        }
    }

    ContextMenu {
        id: sharedContextMenu
    }

    Component.onDestruction: {
        if (customImagePickerProc.running) customImagePickerProc.running = false
    }
}
