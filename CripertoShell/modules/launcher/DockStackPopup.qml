import CripertoShell 1.0
import QtQuick
import QtQuick.Controls
import QtQuick.Effects
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland
import Quickshell.Wayland

Scope {
    id: root

    property bool active: false
    property var stackData: null
    property ShellScreen targetScreen: null
    property real anchorX: 0
    property real anchorY: 0
    property string dockPosition: "bottom"
    property int dockOffset: 60

    property var _folderEntries: []
    property bool _loadingFolder: false
    property bool _folderError: false

    function openFor(data, screen, ax, ay, pos, offset) {
        if (!data) return
        if (root.active && root.stackData && root.stackData.id === data.id) {
            root.close()
            return
        }
        root.stackData = data
        root.targetScreen = screen
        root.anchorX = ax
        root.anchorY = ay
        root.dockPosition = pos || "bottom"
        root.dockOffset = offset || 60
        root._folderEntries = []
        root._folderError = false

        if (data.type !== "group" && data.path) {
            root._loadFolder(data.path)
        } else {
            if (_dirProc.running) _dirProc.running = false
            root._loadingFolder = false
        }
        root.active = true
    }

    function close() {
        root.active = false
        if (_dirProc.running) _dirProc.running = false
    }

    function closeImmediate() {
        root.close()
    }

    Connections {
        target: OverlayManager
        function onEphemeralsCloseRequested() {
            if (root.active) root.closeImmediate()
        }
    }

    function _expandHome(p) {
        var s = String(p || "~")
        if (s === "~" || s.startsWith("~/")) {
            var home = Quickshell.env("HOME") || ""
            return home + s.slice(1)
        }
        return s
    }

    function _loadFolder(rawPath) {
        _loadingFolder = true
        _folderError = false
        _dirProc.running = false
        _dirProc.command = ConfigIO.resolveHelperCommand(["dir-list", String(rawPath || "~"), "--limit", "24"])
        _dirProc.running = true
    }

    Process {
        id: _dirProc
        running: false
        stdout: StdioCollector {
            onStreamFinished: {
                root._loadingFolder = false
                var raw = (text || "").trim()
                if (!raw || !raw.startsWith("{")) {
                    root._folderEntries = []
                    return
                }
                try {
                    var parsed = JSON.parse(raw)
                    root._folderEntries = Array.isArray(parsed.entries) ? parsed.entries : []
                } catch (e) {
                    console.warn("[DockStackPopup] dir-list JSON parse error:", e.message)
                    root._folderEntries = []
                    root._folderError = true
                }
            }
        }
        onExited: (code) => {
            if (code !== 0) {
                console.warn("[DockStackPopup] dir-list exited with code:", code)
                root._loadingFolder = false
                root._folderError = true
            }
        }
    }

    Component.onDestruction: {
        if (_dirProc.running) _dirProc.running = false
    }

    LazyLoader {
        id: popupLoader
        active: root.active && !!root.targetScreen && !!root.stackData

        PanelWindow {
            id: win
            screen: root.targetScreen
            visible: true
            color: "transparent"
            WlrLayershell.namespace: "qs-dock-stack"
            WlrLayershell.layer: WlrLayer.Overlay
            exclusionMode: ExclusionMode.Ignore
            WlrLayershell.exclusiveZone: 0
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.OnDemand

            anchors.top: true
            anchors.bottom: true
            anchors.left: true
            anchors.right: true

            HyprlandFocusGrab {
                active: win.visible
                windows: [win]
                onCleared: root.close()
            }

            MouseArea {
                anchors.fill: parent
                onClicked: root.close()
            }

            readonly property bool isGroup: root.stackData && root.stackData.type === "group"
            readonly property var groupApps: isGroup && Array.isArray(root.stackData.apps) ? root.stackData.apps : []
            readonly property int popupW: 260
            readonly property int maxPopupH: 340

            Rectangle {
                id: card
                focus: true
                Keys.onEscapePressed: root.close()
                width: win.popupW
                height: Math.min(win.maxPopupH, contentCol.implicitHeight + 20)
                radius: Theme.radiusMd
                color: Theme.surfaceCard
                border.width: 1
                border.color: Theme.borderDefault

                x: {
                    var sw = win.screen ? win.screen.width : 1920
                    if (root.dockPosition === "left") return root.dockOffset
                    if (root.dockPosition === "right") return Math.max(8, sw - root.dockOffset - width)
                    return Math.max(8, Math.min(sw - width - 8, Math.round(root.anchorX - width / 2)))
                }
                y: {
                    var sh = win.screen ? win.screen.height : 1080
                    if (root.dockPosition === "bottom") return Math.max(8, sh - root.dockOffset - height)
                    if (root.dockPosition === "top") return root.dockOffset
                    return Math.max(8, Math.min(sh - height - 8, Math.round(root.anchorY - height / 2)))
                }

                MouseArea {
                    anchors.fill: parent
                    onClicked: {}
                }

                ColumnLayout {
                    id: contentCol
                    anchors.fill: parent
                    anchors.margins: 10
                    spacing: 6

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 8

                        Image {
                            id: headerIcon
                            source: Theme.iconsPath + ((root.stackData && root.stackData.icon) ? root.stackData.icon : "folder.svg")
                            Layout.preferredWidth: 16
                            Layout.preferredHeight: 16
                            sourceSize: Qt.size(16, 16)
                            smooth: true
                            layer.enabled: visible
                            layer.effect: MultiEffect {
                                colorization: 1.0
                                colorizationColor: Theme.accent
                            }
                        }

                        Text {
                            Layout.fillWidth: true
                            text: (root.stackData && root.stackData.label) ? root.stackData.label : "Stack"
                            color: Theme.text
                            elide: Text.ElideRight
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.fontSizeBody
                            font.bold: true
                        }

                        Text {
                            visible: !win.isGroup && !!(root.stackData && root.stackData.path)
                            text: I18n.t("common.open", "Abrir")
                            color: Theme.accent
                            opacity: openMa.pressed ? 0.55 : (openMa.containsMouse ? 0.8 : 1.0)
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.fontSizeSmall
                            font.underline: openMa.containsMouse
                            MouseArea {
                                id: openMa
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    if (root.stackData && root.stackData.path) {
                                        Quickshell.execDetached(["xdg-open", root._expandHome(root.stackData.path)])
                                    }
                                    root.close()
                                }
                            }
                        }
                    }

                    Rectangle {
                        Layout.fillWidth: true
                        height: 1
                        color: Theme.borderSubtle
                    }

                    Text {
                        visible: !win.isGroup && root._folderEntries.length === 0
                        Layout.fillWidth: true
                        Layout.topMargin: 6
                        Layout.bottomMargin: 6
                        horizontalAlignment: Text.AlignHCenter
                        text: root._loadingFolder
                            ? I18n.t("common.actions.loading", "Cargando...")
                            : (root._folderError
                                ? I18n.t("common.states.unavailable", "No disponible")
                                : I18n.t("launcher.dock.stack_empty", "Carpeta vacía"))
                        color: Theme.muted
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.fontSizeSmall
                    }

                    ListView {
                        id: listView
                        visible: win.isGroup || root._folderEntries.length > 0
                        Layout.fillWidth: true
                        Layout.preferredHeight: Math.min(260, contentHeight)
                        clip: true
                        spacing: 2
                        model: win.isGroup ? win.groupApps : root._folderEntries

                        ScrollBar.vertical: CustomScrollBar {
                            id: vbar
                        }

                        delegate: Rectangle {
                            id: entryRow
                            required property var modelData
                            width: listView.width - vbar.reservedSpace
                            height: 32
                            radius: Theme.radiusSm
                            color: rowMa.containsMouse ? Theme.tint(Theme.text, Theme.ghostHover) : "transparent"

                            readonly property string _appIdStr: win.isGroup ? String(modelData || "") : ""
                            readonly property var _appObj: win.isGroup ? AppService.appById(_appIdStr) : null

                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: 8
                                anchors.rightMargin: 8
                                spacing: 8

                                AppIcon {
                                    visible: win.isGroup && entryRow._appIdStr !== ""
                                    Layout.preferredWidth: 18
                                    Layout.preferredHeight: 18
                                    appClass: entryRow._appIdStr
                                }

                                Image {
                                    visible: !win.isGroup
                                    source: Theme.iconsPath + (entryRow.modelData && entryRow.modelData.isDir ? "folder.svg" : "docs.svg")
                                    Layout.preferredWidth: 16
                                    Layout.preferredHeight: 16
                                    sourceSize: Qt.size(16, 16)
                                    smooth: true
                                    layer.enabled: visible
                                    layer.effect: MultiEffect {
                                        colorization: 1.0
                                        colorizationColor: (entryRow.modelData && entryRow.modelData.isDir) ? Theme.accent : Theme.text
                                    }
                                }

                                Text {
                                    Layout.fillWidth: true
                                    text: win.isGroup
                                        ? (entryRow._appObj && entryRow._appObj.name ? entryRow._appObj.name : entryRow._appIdStr)
                                        : String((entryRow.modelData && entryRow.modelData.name) ? entryRow.modelData.name : "")
                                    color: Theme.text
                                    elide: Text.ElideRight
                                    font.family: Theme.fontFamily
                                    font.pixelSize: Theme.fontSizeSmall
                                }
                            }

                            MouseArea {
                                id: rowMa
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    if (win.isGroup) {
                                        var target = AppService.resolveApp(entryRow._appObj, entryRow._appIdStr)
                                        if (target) AppService.launch(target)
                                    } else {
                                        var entryPath = (entryRow.modelData && entryRow.modelData.path) ? String(entryRow.modelData.path) : ""
                                        if (!entryPath) {
                                            if (!root.stackData || !root.stackData.path) { root.close(); return }
                                            var base = root._expandHome(root.stackData.path)
                                            var fname = (entryRow.modelData && entryRow.modelData.name) ? String(entryRow.modelData.name) : ""
                                            if (!fname) { root.close(); return }
                                            entryPath = base.endsWith("/") ? (base + fname) : (base + "/" + fname)
                                        }
                                        Quickshell.execDetached(["xdg-open", entryPath])
                                    }
                                    root.close()
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
