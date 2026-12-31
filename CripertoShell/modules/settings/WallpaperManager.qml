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
    property bool _destroyed: false
    readonly property var supportedMediaExtensions: ["png", "jpg", "jpeg", "webp", "bmp", "gif", "mp4", "webm", "mkv", "mov", "m4v", "avi"]
    readonly property string currentWallpaperClean: WallpaperConfig.cleanPath(currentWallpaperFile.currentPath)
    readonly property bool isCurrentVideo: WallpaperConfig.isVideoFile(currentWallpaperClean)
    readonly property var currentVideoMeta: {
        var _v = WallpaperConfig.videoMetaVersion
        if (!isCurrentVideo || currentWallpaperClean === "") return null
        return WallpaperConfig.videoMetaByPath[currentWallpaperClean] || null
    }
    readonly property bool isCurrentCodecSlowSw: {
        var m = currentVideoMeta
        if (!m || !m.codec) return false
        var c = String(m.codec).toLowerCase()
        return c !== "h264" && c !== "hevc"
    }
    property bool dragActive: false
    property int dragValidCount: 0
    property string dragPreviewName: ""
    property string feedbackMessage: ""
    property bool feedbackIsError: false
    property var _pendingDropPaths: []

    readonly property string wallpaperScript: (Quickshell.shellDir ?? ((Quickshell.env("XDG_CONFIG_HOME") || (Quickshell.env("HOME") + "/.config")) + "/quickshell/CripertoShell")) + "/scripts/runtime/wallpaper.sh"

    Process {
        id: customImagePickerProc
        command: [
            ConfigIO.qsHelperBin, "file-picker",
            "--title", I18n.t("config.wallpaper.select_image_title", "Select wallpaper"),
            "--filter", I18n.t("config.wallpaper.filter_media", "Images & Videos:*.png:*.jpg:*.jpeg:*.webp:*.bmp:*.gif:*.mp4:*.webm:*.mkv:*.mov:*.m4v:*.avi"),
            "--filter", I18n.t("config.wallpaper.filter_images", "Images:*.png:*.jpg:*.jpeg:*.webp:*.bmp:*.gif"),
            "--filter", I18n.t("config.wallpaper.filter_videos", "Videos:*.mp4:*.webm:*.mkv:*.mov:*.m4v:*.avi")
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
            if (root.visible && WallpaperConfig.isVideoFile(currentPath)) {
                WallpaperConfig.probeVideoMeta(currentPath)
            }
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

    function _resetDragState() {
        if (root.dragActive) root.dragActive = false
        if (root.dragValidCount !== 0) root.dragValidCount = 0
        if (root.dragPreviewName !== "") root.dragPreviewName = ""
    }

    function _showFeedback(msg, isError) {
        var nextMsg = String(msg || "")
        var nextErr = Boolean(isError)
        if (root.feedbackMessage !== nextMsg) root.feedbackMessage = nextMsg
        if (root.feedbackIsError !== nextErr) root.feedbackIsError = nextErr
        if (nextMsg !== "") {
            feedbackTimer.restart()
        } else {
            feedbackTimer.stop()
        }
    }

    function _parseLocalFileUrl(rawUrl) {
        var s = String(rawUrl || "").trim()
        if (s === "" || s.charAt(0) === "#") return ""
        var lower = s.toLowerCase()
        var rest = ""
        if (lower.indexOf("file:///") === 0) {
            rest = s.slice(7)
        } else if (lower.indexOf("file://localhost/") === 0) {
            rest = s.slice(16)
        } else {
            return ""
        }
        try {
            rest = decodeURIComponent(rest)
        } catch (e) {
            // Preserve raw path if percent-encoding is malformed
        }
        while (rest.length > 1 && rest.charAt(rest.length - 1) === "/") {
            rest = rest.slice(0, -1)
        }
        return rest
    }

    function _isSupportedMediaPath(path) {
        if (!path || typeof path !== "string") return false
        if (path.indexOf("|") !== -1 || path.indexOf("\n") !== -1 || path.indexOf("\r") !== -1) return false
        var slashIdx = path.lastIndexOf("/")
        var fileName = slashIdx >= 0 ? path.slice(slashIdx + 1) : path
        var dotIdx = fileName.lastIndexOf(".")
        if (dotIdx <= 0 || dotIdx === fileName.length - 1) return false
        var ext = fileName.slice(dotIdx + 1).toLowerCase()
        return root.supportedMediaExtensions.indexOf(ext) !== -1
    }

    function _extractDroppedImages(dragEvent) {
        var rawList = []
        if (dragEvent && dragEvent.hasUrls && dragEvent.urls && dragEvent.urls.length > 0) {
            for (var i = 0; i < dragEvent.urls.length; i++) {
                rawList.push(String(dragEvent.urls[i]))
            }
        } else if (dragEvent && dragEvent.formats && dragEvent.formats.indexOf("text/uri-list") !== -1 && typeof dragEvent.getDataAsString === "function") {
            var uriData = String(dragEvent.getDataAsString("text/uri-list") || "")
            var uriLines = uriData.split(/\r?\n/)
            for (var u = 0; u < uriLines.length; u++) {
                var line = uriLines[u].trim()
                if (line !== "" && line.charAt(0) !== "#") rawList.push(line)
            }
        } else if (dragEvent && dragEvent.hasText && dragEvent.text) {
            var txtLines = String(dragEvent.text).split(/\r?\n/)
            for (var t = 0; t < txtLines.length; t++) {
                var tLine = txtLines[t].trim()
                if (tLine.toLowerCase().indexOf("file://") === 0) rawList.push(tLine)
            }
        }

        var validPaths = []
        var seen = {}
        for (var k = 0; k < rawList.length; k++) {
            var localPath = root._parseLocalFileUrl(rawList[k])
            if (localPath !== "" && root._isSupportedMediaPath(localPath) && !seen[localPath]) {
                seen[localPath] = true
                validPaths.push(localPath)
            }
        }
        return {
            validPaths: validPaths,
            totalUrls: rawList.length
        }
    }

    function _enqueueDropValidation(paths) {
        if (root._destroyed || !paths || paths.length === 0) return
        var queue = root._pendingDropPaths ? root._pendingDropPaths.slice() : []
        var seen = {}
        for (var i = 0; i < queue.length; i++) seen[queue[i]] = true
        for (var j = 0; j < paths.length; j++) {
            if (!seen[paths[j]]) {
                seen[paths[j]] = true
                queue.push(paths[j])
            }
        }
        root._pendingDropPaths = queue
        if (!validateDropProc.running) {
            root._flushPendingDrops()
        }
    }

    function _flushPendingDrops() {
        if (root._destroyed || validateDropProc.running) return
        if (!root._pendingDropPaths || root._pendingDropPaths.length === 0) return
        var batch = root._pendingDropPaths.slice(0, 15)
        root._pendingDropPaths = root._pendingDropPaths.slice(15)
        validateDropProc.command = [
            "/bin/sh", "-c",
            "for p in \"$@\"; do [ -f \"$p\" ] && [ -r \"$p\" ] && [ -s \"$p\" ] && printf '%s\\n' \"$p\"; done",
            "sh"
        ].concat(batch)
        validateDropProc.running = false
        validateDropProc.running = true
    }

    function _importValidatedWallpapers(validPaths) {
        if (root._destroyed || !validPaths || validPaths.length === 0) return
        for (var i = validPaths.length - 1; i >= 0; i--) {
            var p = validPaths[i]
            WallpaperConfig.addToRecents(p)
            for (var j = 0; j < recentsModel.count; j++) {
                if (recentsModel.get(j).path === p) {
                    if (j > 0) recentsModel.move(j, 0, 1)
                    break
                }
            }
        }

        if (mainFlickable.contentY > 80) {
            if (Theme.animationsEnabled && !GamemodeService.gamemodeActive) {
                dropScrollAnim.from = mainFlickable.contentY
                dropScrollAnim.to = 0
                dropScrollAnim.restart()
            } else {
                dropScrollAnim.stop()
                mainFlickable.contentY = 0
            }
        }

        if (validPaths.length === 1) {
            root._showFeedback(
                I18n.t("config.wallpaper.drop_imported_single", "Importada a Recientes: %1").replace("%1", root.getFileName(validPaths[0])),
                false
            )
        } else {
            root._showFeedback(
                I18n.t("config.wallpaper.drop_imported_multi", "%1 imágenes importadas a Recientes").replace("%1", String(validPaths.length)),
                false
            )
        }
    }

    onVisibleChanged: {
        if (!visible) {
            root._resetDragState()
        } else if (root.isCurrentVideo && root.currentWallpaperClean !== "") {
            WallpaperConfig.probeVideoMeta(root.currentWallpaperClean)
        }
    }

    Timer {
        id: feedbackTimer
        interval: 4000
        repeat: false
        onTriggered: {
            if (root.feedbackMessage !== "") root.feedbackMessage = ""
        }
    }

    Process {
        id: validateDropProc
        property var collectedValid: []
        command: ["/bin/sh", "-c", "true"]
        running: false
        onStarted: collectedValid = []
        stdout: SplitParser {
            onRead: line => {
                var p = line.trim()
                if (p !== "") validateDropProc.collectedValid.push(p)
            }
        }
        onExited: exitCode => {
            if (root._destroyed) return
            var valid = validateDropProc.collectedValid.slice()
            if (exitCode === 0 && valid.length > 0) {
                root._importValidatedWallpapers(valid)
            } else {
                root._showFeedback(
                    I18n.t("config.wallpaper.drop_invalid", "Formato no compatible o ilegible (PNG, JPG, WEBP, BMP, GIF, MP4, WEBM, MKV, MOV, M4V, AVI)"),
                    true
                )
            }
            if (root._pendingDropPaths.length > 0) {
                root._flushPendingDrops()
            }
        }
    }

    NumberAnimation {
        id: dropScrollAnim
        target: mainFlickable
        property: "contentY"
        duration: 240
        easing.type: Easing.OutCubic
    }

    // Main UI Layout
    Flickable {
        id: mainFlickable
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
                                : cardHov.hovered
                                  ? Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.06)
                                  : "transparent"
                            border.color: isCurrent ? Theme.accent : "transparent"
                            border.width: 2

                            scale: isCurrent ? 1.05 : cardHov.hovered ? 1.02 : 1.0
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
                                        source: WallpaperConfig.getPosterUrl(path)
                                        fillMode: Image.PreserveAspectCrop
                                        asynchronous: true
                                        cache: false
                                        smooth: true
                                        sourceSize: Qt.size(206, 150)

                                        onStatusChanged: {
                                            if (status === Image.Error && WallpaperConfig.isVideoFile(path)) {
                                                WallpaperConfig.ensureVideoPoster(path)
                                            }
                                        }
                                    }

                                    Rectangle {
                                        visible: WallpaperConfig.isVideoFile(path)
                                        anchors {
                                            top: parent.top
                                            right: parent.right
                                            margins: 5
                                        }
                                        width: recVidRow.implicitWidth + 10
                                        height: 18
                                        radius: 5
                                        color: Qt.rgba(0, 0, 0, 0.72)

                                        FontMetrics {
                                            id: recVidFm
                                            font: recVidText.font
                                        }

                                        Row {
                                            id: recVidRow
                                            anchors.centerIn: parent
                                            spacing: 2

                                            Image {
                                                width: 11; height: 11
                                                anchors.verticalCenter: parent.verticalCenter
                                                source: Theme.iconsPath + "play.svg"
                                                sourceSize: Qt.size(11, 11)
                                            }

                                            Text {
                                                id: recVidText
                                                anchors.verticalCenter: parent.verticalCenter
                                                anchors.verticalCenterOffset: Math.round((recVidFm.descent + recVidFm.capHeight - recVidFm.ascent) / 2)
                                                text: WallpaperConfig.getFileExtension(path) || "VIDEO"
                                                color: "#ffffff"
                                                verticalAlignment: Text.AlignVCenter
                                                font { pixelSize: 9; bold: true; family: Theme.fontFamily }
                                            }
                                        }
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
                        : customImageHov.hovered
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
                            text: I18n.t("config.wallpaper.choose_media_file", "Elegir imagen o video...")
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

                Text {
                    Layout.fillWidth: true
                    Layout.leftMargin: 6
                    opacity: 0.85
                    text: I18n.t("config.wallpaper.drop_hint", "o arrastra imágenes o videos aquí para añadir a recientes")
                    color: Theme.muted
                    font { pixelSize: Theme.fontSizeBodySecondary; family: Theme.fontFamily }
                    elide: Text.ElideRight
                }
            }

            // Banner compacto de feedback para importación por drag & drop
            Rectangle {
                id: dropFeedbackBanner
                visible: root.feedbackMessage !== ""
                Layout.fillWidth: true
                implicitHeight: dropFeedbackRow.implicitHeight + 16
                radius: Theme.radiusMd
                color: root.feedbackIsError
                    ? Theme.tint(Theme.danger, 0.14)
                    : Theme.tint(Theme.success, 0.14)
                border.width: 1
                border.color: root.feedbackIsError
                    ? Theme.tint(Theme.danger, 0.45)
                    : Theme.tint(Theme.success, 0.45)

                RowLayout {
                    id: dropFeedbackRow
                    anchors {
                        top: parent.top
                        left: parent.left
                        right: parent.right
                        margins: 8
                    }
                    spacing: 8

                    Image {
                        Layout.alignment: Qt.AlignVCenter
                        width: 15
                        height: 15
                        source: Theme.iconsPath + (root.feedbackIsError ? "error.svg" : "check.svg")
                        sourceSize: Qt.size(15, 15)
                        fillMode: Image.PreserveAspectFit
                        layer.enabled: dropFeedbackBanner.visible
                        layer.effect: MultiEffect {
                            colorization: 1.0
                            colorizationColor: root.feedbackIsError ? Theme.danger : Theme.success
                        }
                    }

                    Text {
                        Layout.fillWidth: true
                        text: root.feedbackMessage
                        color: root.feedbackIsError ? Theme.danger : Theme.success
                        font { family: Theme.fontFamily; pixelSize: Theme.fontSizeBodySecondary; bold: true }
                        wrapMode: Text.WordWrap
                    }
                }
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
                    color: setSrcHov.hovered ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.22) : Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.12)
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

            // Live video wallpapers section (audio always muted by design)
            SettingsHeader {
                title: I18n.t("config.wallpaper.header_video", "Videos en vivo")
            }

            SettingsRow {
                title: I18n.t("config.wallpaper.video_enabled", "Reproducir fondos de video")
                comment: I18n.t("config.wallpaper.video_enabled_comment", "Si está desactivado, los videos se muestran usando su frame de portada estático.")
                SettingsSwitch {
                    checked: WallpaperConfig.videoEnabled
                    onToggled: WallpaperConfig.videoEnabled = !WallpaperConfig.videoEnabled
                }
            }

            // Estado rápido + pausa manual + nota de audio silenciado
            Rectangle {
                Layout.fillWidth: true
                implicitHeight: videoInfoCol.implicitHeight + 20
                radius: 10
                color: Qt.hsva(Theme.surface.hsvHue, Theme.surface.hsvSaturation, Theme.surface.hsvValue, 0.16)
                border.width: 1
                border.color: root.isCurrentCodecSlowSw
                    ? Qt.hsva(Theme.warning.hsvHue, Theme.warning.hsvSaturation, Theme.warning.hsvValue, 0.45)
                    : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.10)

                ColumnLayout {
                    id: videoInfoCol
                    anchors {
                        top: parent.top
                        left: parent.left
                        right: parent.right
                        margins: 10
                    }
                    spacing: 8

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 8

                        Image {
                            width: 16; height: 16
                            source: Theme.iconsPath + "audio-volume-muted.svg"
                            sourceSize: Qt.size(16, 16)
                            layer.enabled: true
                            layer.effect: MultiEffect {
                                colorization: 1.0
                                colorizationColor: Theme.muted
                            }
                        }

                        Text {
                            Layout.fillWidth: true
                            text: I18n.t("config.wallpaper.video_muted_note", "El audio de los fondos de video se mantiene siempre silenciado.")
                            color: Theme.muted
                            wrapMode: Text.WordWrap
                            font { pixelSize: Theme.fontSizeBodySecondary; family: Theme.fontFamily }
                        }

                        SettingsActionButton {
                            visible: WallpaperConfig.videoEnabled
                            implicitHeight: 28
                            fontSize: Theme.fontSizeSmall
                            horizontalPadding: 12
                            btnColor: WallpaperConfig.videoManualPaused ? Theme.success : Theme.accent
                            text: WallpaperConfig.videoManualPaused
                                ? I18n.t("config.wallpaper.video_resume", "Reanudar")
                                : I18n.t("config.wallpaper.video_pause", "Pausar")
                            onClicked: WallpaperConfig.toggleVideoPause()
                        }
                    }

                    RowLayout {
                        visible: root.isCurrentVideo
                        Layout.fillWidth: true
                        spacing: 8

                        Text {
                            Layout.fillWidth: true
                            color: root.isCurrentCodecSlowSw ? Theme.warning : Theme.text
                            wrapMode: Text.WordWrap
                            font { pixelSize: Theme.fontSizeSmall; family: Theme.fontFamily; bold: root.isCurrentCodecSlowSw }
                            text: {
                                var m = root.currentVideoMeta
                                if (!m) return root.getFileName(root.currentWallpaperClean)
                                var summary = String(m.codec || "?").toUpperCase() + " · " + (m.width || "?") + "×" + (m.height || "?") + " @ " + (m.fps || "?") + " FPS"
                                if (root.isCurrentCodecSlowSw) {
                                    return summary + " — " + I18n.t("config.wallpaper.video_codec_sw_warn", "Puede usar CPU en GPUs sin decodificación HW; recomendá optimizar a H.264.")
                                }
                                return summary
                            }
                        }

                        SettingsActionButton {
                            implicitHeight: 28
                            fontSize: Theme.fontSizeSmall
                            horizontalPadding: 12
                            btnColor: Theme.accent
                            opacity: WallpaperConfig.videoOptimizing ? 0.55 : 1.0
                            text: WallpaperConfig.videoOptimizing
                                ? I18n.t("config.wallpaper.video_optimizing", "Optimizando…")
                                : I18n.t("config.wallpaper.video_optimize_now", "Optimizar ahora")
                            onClicked: {
                                if (!WallpaperConfig.videoOptimizing) {
                                    WallpaperConfig.optimizeVideoNow(root.currentWallpaperClean)
                                }
                            }
                        }
                    }

                    Text {
                        visible: WallpaperConfig.videoOptimizeError !== ""
                        Layout.fillWidth: true
                        text: WallpaperConfig.videoOptimizeError
                        color: Theme.danger
                        wrapMode: Text.WordWrap
                        font {
                            family: Theme.fontFamily
                            pixelSize: Theme.fontSizeSmall
                        }
                    }
                }
            }

            // Preset rápido: Modo ahorro VRAM
            Rectangle {
                id: lowVramCard
                readonly property bool isLowVramActive: WallpaperConfig.videoUnloadWhenPaused
                    && (typeof LockscreenConfig !== "undefined" && LockscreenConfig.lockscreenVideoGlass === "poster")
                    && WallpaperConfig.videoOptimizeMode === "auto_hw"
                    && String(WallpaperConfig.videoMaxHeight) === "1080"
                    && String(WallpaperConfig.videoMaxFps) === "30"

                Layout.fillWidth: true
                implicitHeight: lowVramRow.implicitHeight + 20
                radius: 10
                color: Qt.hsva(Theme.surface.hsvHue, Theme.surface.hsvSaturation, Theme.surface.hsvValue, 0.14)
                border.width: 1
                border.color: lowVramCard.isLowVramActive
                    ? Qt.hsva(Theme.success.hsvHue, Theme.success.hsvSaturation, Theme.success.hsvValue, 0.45)
                    : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.08)

                RowLayout {
                    id: lowVramRow
                    anchors {
                        top: parent.top
                        left: parent.left
                        right: parent.right
                        margins: 10
                    }
                    spacing: 10

                    Text {
                        Layout.fillWidth: true
                        text: I18n.t("config.wallpaper.video_low_vram_tip", "Activa descarga al pausar, portada en Liquid Glass y optimización 1080p/30 FPS.")
                        color: Theme.muted
                        wrapMode: Text.WordWrap
                        font { pixelSize: Theme.fontSizeSmall; family: Theme.fontFamily }
                    }

                    SettingsActionButton {
                        implicitHeight: 28
                        fontSize: Theme.fontSizeSmall
                        horizontalPadding: 12
                        btnColor: lowVramCard.isLowVramActive ? Theme.success : Theme.accent
                        text: I18n.t("config.wallpaper.video_low_vram_btn", "Ahorro VRAM")
                        onClicked: {
                            WallpaperConfig.videoUnloadWhenPaused = true
                            if (typeof LockscreenConfig !== "undefined") {
                                LockscreenConfig.lockscreenVideoGlass = "poster"
                            }
                            WallpaperConfig.videoOptimizeMode = "auto_hw"
                            WallpaperConfig.videoMaxHeight = "1080"
                            WallpaperConfig.videoMaxFps = "30"
                        }
                    }
                }
            }

            SettingsSlider {
                title: I18n.t("config.wallpaper.video_playback_rate", "Velocidad de reproducción")
                comment: I18n.t("config.wallpaper.video_playback_rate_comment", "Multiplicador de velocidad para los fondos de video (25% a 200%).")
                active: WallpaperConfig.videoEnabled
                value: Math.round(WallpaperConfig.videoPlaybackRate * 100)
                minVal: 25
                maxVal: 200
                suffix: "%"
                onMoved: newVal => WallpaperConfig.videoPlaybackRate = Math.round(newVal) / 100.0
            }

            SettingsRow {
                title: I18n.t("config.wallpaper.video_pause_fullscreen", "Pausar en pantalla completa")
                comment: I18n.t("config.wallpaper.video_pause_fullscreen_comment", "Pausa la decodificación mientras haya juegos o videos en pantalla completa.")
                active: WallpaperConfig.videoEnabled
                SettingsSwitch {
                    enabled: WallpaperConfig.videoEnabled
                    checked: WallpaperConfig.videoPauseOnFullscreen
                    onToggled: WallpaperConfig.videoPauseOnFullscreen = !WallpaperConfig.videoPauseOnFullscreen
                }
            }

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 6
                opacity: (WallpaperConfig.videoEnabled && WallpaperConfig.videoPauseOnFullscreen) ? 1.0 : 0.45

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 2
                    Text {
                        text: I18n.t("config.wallpaper.video_fs_scope", "Alcance de pausa fullscreen")
                        color: Theme.text
                        font { pixelSize: 13; family: Theme.fontFamily }
                    }
                    Text {
                        text: I18n.t("config.wallpaper.video_fs_scope_comment", "Pausa únicamente el monitor con pantalla completa o todos a la vez.")
                        color: Theme.muted
                        Layout.fillWidth: true
                        wrapMode: Text.WordWrap
                        font { pixelSize: 11; family: Theme.fontFamily }
                    }
                }

                SettingsSegmentedPicker {
                    active: WallpaperConfig.videoEnabled && WallpaperConfig.videoPauseOnFullscreen
                    currentValue: WallpaperConfig.videoFullscreenScope
                    options: [
                        { value: "monitor", label: I18n.t("config.wallpaper.video_fs_scope_monitor", "Solo esa pantalla") },
                        { value: "any", label: I18n.t("config.wallpaper.video_fs_scope_any", "Todas las pantallas") }
                    ]
                    onSelected: val => WallpaperConfig.videoFullscreenScope = val
                }
            }

            SettingsRow {
                title: I18n.t("config.wallpaper.video_pause_battery", "Pausar con batería")
                comment: I18n.t("config.wallpaper.video_pause_battery_comment", "Pausa automáticamente los videos cuando la laptop está descargando.")
                active: WallpaperConfig.videoEnabled
                SettingsSwitch {
                    enabled: WallpaperConfig.videoEnabled
                    checked: WallpaperConfig.videoPauseOnBattery
                    onToggled: WallpaperConfig.videoPauseOnBattery = !WallpaperConfig.videoPauseOnBattery
                }
            }

            SettingsRow {
                title: I18n.t("config.wallpaper.video_unload_paused", "Liberar VRAM al pausar")
                comment: I18n.t("config.wallpaper.video_unload_paused_comment", "Tras 2 s pausado descarga el decodificador y muestra la portada para liberar memoria de GPU.")
                active: WallpaperConfig.videoEnabled
                SettingsSwitch {
                    enabled: WallpaperConfig.videoEnabled
                    checked: WallpaperConfig.videoUnloadWhenPaused
                    onToggled: WallpaperConfig.videoUnloadWhenPaused = !WallpaperConfig.videoUnloadWhenPaused
                }
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: 10

                SettingsSlider {
                    Layout.fillWidth: true
                    title: I18n.t("config.wallpaper.video_poster_percent", "Frame de portada y Matugen")
                    comment: I18n.t("config.wallpaper.video_poster_percent_comment", "Porcentaje de duración usado para extraer la portada, miniaturas, blur y colores del tema.")
                    value: WallpaperConfig.videoPosterPercent
                    minVal: 0
                    maxVal: 90
                    suffix: "%"
                    onMoved: newVal => WallpaperConfig.videoPosterPercent = Math.round(newVal)
                }

                SettingsActionButton {
                    visible: root.isCurrentVideo
                    Layout.alignment: Qt.AlignVCenter
                    implicitHeight: 30
                    fontSize: Theme.fontSizeSmall
                    horizontalPadding: 12
                    btnColor: Theme.accent
                    text: I18n.t("config.wallpaper.video_regen_poster", "Regenerar portada")
                    onClicked: {
                        WallpaperConfig.regenerateVideoPoster(root.currentWallpaperClean, true)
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
                        text: I18n.t("config.wallpaper.video_optimize_mode", "Optimización automática")
                        color: Theme.text
                        font { pixelSize: 13; family: Theme.fontFamily }
                    }
                    Text {
                        text: I18n.t("config.wallpaper.video_optimize_mode_comment", "Transcodifica en caché videos incompatibles con VA-API (ej. VP9/AV1) o mayores al límite.")
                        color: Theme.muted
                        Layout.fillWidth: true
                        wrapMode: Text.WordWrap
                        font { pixelSize: 11; family: Theme.fontFamily }
                    }
                }

                SettingsSegmentedPicker {
                    currentValue: WallpaperConfig.videoOptimizeMode
                    options: [
                        { value: "off", label: I18n.t("config.wallpaper.video_opt_off", "Desactivado") },
                        { value: "auto_hw", label: I18n.t("config.wallpaper.video_opt_auto_hw", "Compatible HW (H.264)") }
                    ]
                    onSelected: val => WallpaperConfig.videoOptimizeMode = val
                }
            }

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 6

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 2
                    Text {
                        text: I18n.t("config.wallpaper.video_max_height", "Resolución máxima (optimización)")
                        color: Theme.text
                        font { pixelSize: 13; family: Theme.fontFamily }
                    }
                    Text {
                        text: I18n.t("config.wallpaper.video_max_height_comment", "Limita la altura del video al optimizar en caché.")
                        color: Theme.muted
                        Layout.fillWidth: true
                        font { pixelSize: 11; family: Theme.fontFamily }
                    }
                }

                SettingsSegmentedPicker {
                    currentValue: String(WallpaperConfig.videoMaxHeight)
                    options: [
                        { value: "0", label: I18n.t("config.wallpaper.video_native", "Nativo") },
                        { value: "720", label: "720p" },
                        { value: "1080", label: "1080p" },
                        { value: "1440", label: "1440p" },
                        { value: "2160", label: "2160p" }
                    ]
                    onSelected: val => WallpaperConfig.videoMaxHeight = String(val)
                }
            }

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 6

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 2
                    Text {
                        text: I18n.t("config.wallpaper.video_max_fps", "FPS máximos (optimización)")
                        color: Theme.text
                        font { pixelSize: 13; family: Theme.fontFamily }
                    }
                    Text {
                        text: I18n.t("config.wallpaper.video_max_fps_comment", "Limita los cuadros por segundo al optimizar en caché.")
                        color: Theme.muted
                        Layout.fillWidth: true
                        font { pixelSize: 11; family: Theme.fontFamily }
                    }
                }

                SettingsSegmentedPicker {
                    currentValue: String(WallpaperConfig.videoMaxFps)
                    options: [
                        { value: "0", label: I18n.t("config.wallpaper.video_native", "Nativo") },
                        { value: "24", label: "24 FPS" },
                        { value: "30", label: "30 FPS" },
                        { value: "60", label: "60 FPS" }
                    ]
                    onSelected: val => WallpaperConfig.videoMaxFps = String(val)
                }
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

    // Full-window drag & drop layer active while WallpaperManager is open
    Item {
        id: windowDropLayer
        parent: (root.Window.window && root.Window.window.contentItem) ? root.Window.window.contentItem : root
        anchors.fill: parent
        z: 9999
        visible: root.visible

        DropArea {
            id: windowDropArea
            anchors.fill: parent
            enabled: root.visible && !root._destroyed && (root.Window.window ? root.Window.window.visible : true)

            onContainsDragChanged: {
                if (!containsDrag && root.dragActive) {
                    root._resetDragState()
                }
            }

            onEntered: drag => {
                var res = root._extractDroppedImages(drag)
                if (res.validPaths.length > 0) {
                    drag.accepted = true
                    if (!root.dragActive) root.dragActive = true
                    if (root.dragValidCount !== res.validPaths.length) root.dragValidCount = res.validPaths.length
                    var firstName = root.getFileName(res.validPaths[0])
                    if (root.dragPreviewName !== firstName) root.dragPreviewName = firstName
                    return
                }
                var hasDeferredUriOffer = res.totalUrls === 0 && (
                    drag.hasUrls || (drag.formats && drag.formats.indexOf("text/uri-list") !== -1)
                )
                if (hasDeferredUriOffer) {
                    drag.accepted = true
                    if (!root.dragActive) root.dragActive = true
                    if (root.dragValidCount !== 0) root.dragValidCount = 0
                    if (root.dragPreviewName !== "") root.dragPreviewName = ""
                    return
                }
                drag.accepted = false
                root._resetDragState()
            }

            onExited: root._resetDragState()

            onDropped: drop => {
                root._resetDragState()
                var res = root._extractDroppedImages(drop)
                if (res.validPaths.length === 0) {
                    drop.accepted = false
                    root._showFeedback(
                        I18n.t("config.wallpaper.drop_invalid", "Formato no compatible o ilegible (PNG, JPG, WEBP, BMP, GIF, MP4, WEBM, MKV, MOV, M4V, AVI)"),
                        true
                    )
                    return
                }
                drop.accept(Qt.CopyAction)
                root._enqueueDropValidation(res.validPaths)
            }
        }

        Item {
            id: dropOverlay
            anchors.fill: parent
            opacity: root.dragActive ? 1.0 : 0.0
            visible: opacity > 0.01

            Behavior on opacity {
                enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                NumberAnimation { duration: 150; easing.type: Easing.OutCubic }
            }

            Rectangle {
                anchors.fill: parent
                color: Theme.tint(Theme.surface, 0.82)
            }

            Canvas {
                id: dropDashedFrame
                anchors.fill: parent
                anchors.margins: 16
                property color strokeColor: Theme.accent
                readonly property real frameRadius: (typeof HyprlandConfig !== "undefined" && HyprlandConfig.rounding >= 0) ? HyprlandConfig.rounding : Theme.radiusMd

                onWidthChanged: if (dropOverlay.visible) requestPaint()
                onHeightChanged: if (dropOverlay.visible) requestPaint()
                onStrokeColorChanged: if (dropOverlay.visible) requestPaint()
                onFrameRadiusChanged: if (dropOverlay.visible) requestPaint()
                Connections {
                    target: dropOverlay
                    function onVisibleChanged() {
                        if (dropOverlay.visible) dropDashedFrame.requestPaint()
                    }
                }

                onPaint: {
                    if (width <= 4 || height <= 4) return
                    var ctx = getContext("2d")
                    if (!ctx) return
                    ctx.clearRect(0, 0, width, height)
                    ctx.save()
                    var pad = 2
                    var w = width - pad * 2
                    var h = height - pad * 2
                    var r = Math.min(frameRadius, w / 2, h / 2)
                    ctx.beginPath()
                    ctx.moveTo(pad + r, pad)
                    ctx.lineTo(pad + w - r, pad)
                    ctx.quadraticCurveTo(pad + w, pad, pad + w, pad + r)
                    ctx.lineTo(pad + w, pad + h - r)
                    ctx.quadraticCurveTo(pad + w, pad + h, pad + w - r, pad + h)
                    ctx.lineTo(pad + r, pad + h)
                    ctx.quadraticCurveTo(pad, pad + h, pad, pad + h - r)
                    ctx.lineTo(pad, pad + r)
                    ctx.quadraticCurveTo(pad, pad, pad + r, pad)
                    ctx.closePath()
                    ctx.strokeStyle = strokeColor
                    ctx.lineWidth = 2
                    ctx.setLineDash([8, 6])
                    ctx.stroke()
                    ctx.restore()
                }
            }

            Rectangle {
                anchors.centerIn: parent
                width: Math.min(440, Math.max(280, parent.width - 72))
                height: dropCardCol.implicitHeight + 44
                radius: Theme.radiusLg
                color: Theme.surfaceCard
                border.color: Theme.tint(Theme.accent, 0.55)
                border.width: 1

                scale: root.dragActive ? 1.0 : 0.96
                Behavior on scale {
                    enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                    SpringAnimation {
                        spring: 10.0
                        damping: 0.65
                        mass: 1.0
                        epsilon: 0.005
                    }
                }

                ColumnLayout {
                    id: dropCardCol
                    anchors.centerIn: parent
                    width: parent.width - 48
                    spacing: 10

                    Rectangle {
                        Layout.alignment: Qt.AlignHCenter
                        width: 52
                        height: 52
                        radius: 26
                        color: Theme.tint(Theme.accent, 0.18)
                        border.color: Theme.tint(Theme.accent, 0.45)
                        border.width: 1

                        Image {
                            anchors.centerIn: parent
                            width: 24
                            height: 24
                            source: Theme.iconsPath + "upload-file.svg"
                            sourceSize: Qt.size(24, 24)
                            layer.enabled: dropOverlay.visible
                            layer.effect: MultiEffect {
                                colorization: 1.0
                                colorizationColor: Theme.accent
                            }
                        }
                    }

                    Text {
                        Layout.fillWidth: true
                        horizontalAlignment: Text.AlignHCenter
                        wrapMode: Text.WordWrap
                        text: root.dragValidCount > 1
                            ? I18n.t("config.wallpaper.drop_title_multi", "Suelta %1 imágenes para importar a Recientes").replace("%1", String(root.dragValidCount))
                            : I18n.t("config.wallpaper.drop_title", "Suelta para importar a Recientes")
                        color: Theme.text
                        font {
                            pixelSize: Theme.fontSizeTitleLarge
                            bold: true
                            family: Theme.fontFamilyDisplay
                        }
                    }

                    Text {
                        Layout.fillWidth: true
                        horizontalAlignment: Text.AlignHCenter
                        elide: Text.ElideMiddle
                        text: (root.dragValidCount === 1 && root.dragPreviewName !== "")
                            ? root.dragPreviewName
                            : "PNG · JPG · WEBP · BMP · GIF · MP4 · WEBM · MKV · MOV · M4V · AVI"
                        color: (root.dragValidCount === 1 && root.dragPreviewName !== "") ? Theme.accent : Theme.muted
                        font {
                            pixelSize: Theme.fontSizeSmall
                            bold: root.dragValidCount === 1 && root.dragPreviewName !== ""
                            family: Theme.fontFamily
                        }
                    }
                }
            }
        }
    }

    ContextMenu {
        id: sharedContextMenu
    }

    Component.onDestruction: {
        root._destroyed = true
        root._resetDragState()
        feedbackTimer.stop()
        dropScrollAnim.stop()
        if (customImagePickerProc.running) customImagePickerProc.running = false
        if (validateDropProc.running) validateDropProc.running = false
    }
}
