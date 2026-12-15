import CripertoShell 1.0
import QtQuick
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

        if (data.type !== "group" && data.path) {
            root._loadFolder(data.path)
        }
        root.active = true
    }

    function close() {
        root.active = false
    }

    function closeImmediate() {
        root.active = false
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
        var dir = _expandHome(rawPath)
        _loadingFolder = true
        _lsProc.running = false
        _lsProc.command = ["ls", "-1Ap", "--group-directories-first", dir]
        _lsProc.running = true
    }

    Process {
        id: _lsProc
        running: false
        stdout: StdioCollector {
            onStreamFinished: {
                root._loadingFolder = false
                var lines = (text || "").split("\n")
                var out = []
                for (var i = 0; i < lines.length && out.length < 40; i++) {
                    var name = lines[i].trim()
                    if (!name) continue
                    var isDir = name.endsWith("/")
                    out.push({
                        name: isDir ? name.slice(0, -1) : name,
                        isDir: isDir,
                        rawName: name
                    })
                }
                root._folderEntries = out
            }
        }
        onExited: (code) => {
            if (code !== 0) root._loadingFolder = false
        }
    }

    Component.onDestruction: {
        if (_lsProc.running) _lsProc.running = false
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
            WlrLayershell.exclusiveZone: -1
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
                            source: Theme.iconsPath + ((root.stackData && root.stackData.icon) ? root.stackData.icon : "folder.svg")
                            width: 16
                            height: 16
                            sourceSize: Qt.size(16, 16)
                            smooth: true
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
                            visible: !win.isGroup
                            text: I18n.t("common.open", "Abrir")
                            color: Theme.accent
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.fontSizeSmall
                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    Quickshell.execDetached(["xdg-open", root._expandHome(root.stackData.path)])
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

                    ListView {
                        id: listView
                        Layout.fillWidth: true
                        Layout.preferredHeight: Math.min(260, contentHeight)
                        clip: true
                        spacing: 2
                        model: win.isGroup ? win.groupApps : root._folderEntries

                        CustomScrollBar {
                            id: vbar
                            flickable: listView
                        }

                        delegate: Rectangle {
                            required property var modelData
                            width: listView.width - vbar.reservedSpace
                            height: 32
                            radius: Theme.radiusSm
                            color: rowMa.containsMouse ? Theme.surfaceHover : "transparent"

                            readonly property var _appObj: win.isGroup ? AppService.appById(modelData) : null

                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: 8
                                anchors.rightMargin: 8
                                spacing: 8

                                AppIcon {
                                    visible: win.isGroup && !!_appObj
                                    app: _appObj
                                    size: 18
                                }

                                Image {
                                    visible: !win.isGroup
                                    source: Theme.iconsPath + (modelData.isDir ? "folder.svg" : "file.svg")
                                    width: 16
                                    height: 16
                                    sourceSize: Qt.size(16, 16)
                                    smooth: true
                                }

                                Text {
                                    Layout.fillWidth: true
                                    text: win.isGroup
                                        ? (_appObj && _appObj.name ? _appObj.name : String(modelData))
                                        : String(modelData.name || "")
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
                                        var target = AppService.resolveApp(_appObj, String(modelData))
                                        if (target) AppService.launch(target)
                                    } else {
                                        var base = root._expandHome(root.stackData.path)
                                        var full = base.endsWith("/") ? (base + modelData.name) : (base + "/" + modelData.name)
                                        Quickshell.execDetached(["xdg-open", full])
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
