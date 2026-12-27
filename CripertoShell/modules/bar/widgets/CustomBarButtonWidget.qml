import QtQuick
import QtQuick.Effects
import Quickshell
import Quickshell.Io
import CripertoShell 1.0

Rectangle {
    id: root

    property var widgetId: ""
    property var widgetConfig: ({})
    property bool isVertical: false
    property ShellScreen screenScopeData: null
    property var mainBarRef: null
    property var mediaRef: null
    property bool barVisibleToUser: true

    readonly property string buttonId: (widgetConfig && widgetConfig.buttonId) ? String(widgetConfig.buttonId).trim() : ""
    readonly property var btn: (buttonId !== "" && BarStyleConfig._customButtonByIdMap)
        ? (BarStyleConfig._customButtonByIdMap[buttonId] || null)
        : null

    readonly property string _statusCmd: (btn && btn.statusCommand) ? String(btn.statusCommand).trim() : ""
    readonly property int _statusIntervalSec: (btn && btn.statusIntervalSec !== undefined) ? Math.max(0, parseInt(btn.statusIntervalSec, 10) || 0) : 0
    readonly property bool _canPollStatus: visible && (Window.window ? Window.window.visible : false) && !GamemodeService.gamemodeActive && _statusCmd !== ""
    readonly property int _effBarHeight: (mainBarRef && mainBarRef._effHeight > 0) ? mainBarRef._effHeight : BarStyleConfig.barHeight
    readonly property int iconSz: Math.max(12, Math.round(root._effBarHeight * (16.0 / 30.0)))

    property string _statusText: ""
    property bool _ranOnce: false
    property bool _pendingRerun: false
    property bool _destroyed: false
    property string _activeProcCmd: ""

    function _triggerStatus() {
        if (_destroyed || !_canPollStatus) return
        if (statusProc.running) {
            _pendingRerun = true
            return
        }
        _pendingRerun = false
        _activeProcCmd = root._statusCmd
        statusProc.command = ["bash", "-c", root._statusCmd]
        statusProc.running = true
    }

    on_CanPollStatusChanged: {
        if (_canPollStatus) {
            if (!_ranOnce || _statusIntervalSec > 0) {
                _ranOnce = true
                _triggerStatus()
            }
        }
    }

    on_StatusCmdChanged: {
        _statusText = ""
        _ranOnce = false
        if (statusProc.running) {
            _pendingRerun = _canPollStatus
            statusProc.running = false
            return
        }
        if (_canPollStatus) {
            _ranOnce = true
            _triggerStatus()
        }
    }

    Component.onCompleted: {
        if (_canPollStatus) {
            _ranOnce = true
            _triggerStatus()
        }
    }

    Component.onDestruction: {
        _destroyed = true
        _pendingRerun = false
        statusTimer.stop()
        if (statusProc.running) statusProc.running = false
    }

    Process {
        id: statusProc
        running: false
        stdout: StdioCollector {
            onStreamFinished: {
                if (root._destroyed || root._activeProcCmd !== root._statusCmd) return
                var raw = (text || "").trim()
                if (!raw) {
                    root._statusText = ""
                    return
                }
                var firstLine = raw.split(/\r?\n/)[0].trim()
                root._statusText = firstLine
            }
        }
        onExited: (code, status) => {
            if (root._destroyed) return
            if (root._pendingRerun) {
                root._pendingRerun = false
                if (root._canPollStatus) {
                    root._ranOnce = true
                    Qt.callLater(root._triggerStatus)
                }
                return
            }
            if (code !== 0) {
                // Conservar último valor válido
            }
        }
    }

    Timer {
        id: statusTimer
        interval: Math.max(2, root._statusIntervalSec) * 1000
        repeat: true
        running: root._canPollStatus && root._statusIntervalSec > 0
        onTriggered: root._triggerStatus()
    }

    readonly property bool _showLabel: Boolean(btn && btn.showLabel !== false) && !isVertical
    readonly property string _displayText: root._statusText !== ""
        ? root._statusText
        : ((btn && btn.label) ? String(btn.label) : "")

    visible: btn !== null && buttonId !== ""
    implicitWidth: isVertical ? root._effBarHeight : (contentRow.implicitWidth + 12)
    implicitHeight: isVertical ? (contentRow.implicitHeight + 8) : Math.max(18, Math.round(root._effBarHeight * (24.0 / 30.0)))
    width: implicitWidth
    height: implicitHeight
    radius: Theme.radiusSm
    color: "transparent"

    Row {
        id: contentRow
        anchors.centerIn: parent
        spacing: 5

        Image {
            visible: root.btn !== null
            anchors.verticalCenter: parent.verticalCenter
            width: root.iconSz
            height: root.iconSz
            source: {
                if (!root.btn || !root.btn.icon) return Theme.iconsPath + "terminal.svg"
                var ic = String(root.btn.icon).trim()
                if (ic === "") return Theme.iconsPath + "terminal.svg"
                if (ic.startsWith("file://")) {
                    var stripped = ic.slice(7)
                    var resFile = ConfigIO.resolvePath(stripped)
                    return resFile.startsWith("/") ? ("file://" + resFile) : ("file://" + stripped)
                }
                if (ic.startsWith("/") || ic.startsWith("~") || ic.startsWith("$")) {
                    var res = ConfigIO.resolvePath(ic)
                    if (res.startsWith("file://")) return res
                    return res.startsWith("/") ? ("file://" + res) : res
                }
                return Theme.iconsPath + ic
            }
            sourceSize: Qt.size(width, height)

            layer.enabled: visible && (!root.btn || root.btn.colorizeIcon !== false)
            layer.effect: MultiEffect {
                colorization: 1.0
                colorizationColor: Theme.text
            }
        }

        Text {
            visible: root._showLabel && root._displayText !== ""
            anchors.verticalCenter: parent.verticalCenter
            text: root._displayText
            color: Theme.text
            font.family: Theme.fontFamily
            font.pixelSize: Math.max(10, Math.round(Theme.fontSizeSmall * (root._effBarHeight / 30.0)))
            font.weight: Font.Medium
        }
    }

    MouseArea {
        id: mouseArea
        anchors.fill: parent
        hoverEnabled: false
        cursorShape: Qt.PointingHandCursor
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        onClicked: (mouse) => {
            if (!root.btn) return
            var cmd = (mouse.button === Qt.RightButton)
                ? String(root.btn.onRightClickCommand || "").trim()
                : String(root.btn.onClickCommand || "").trim()
            if (cmd !== "") {
                Quickshell.execDetached(["bash", "-c", cmd])
            }
        }
    }
}
