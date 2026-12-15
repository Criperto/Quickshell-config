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
    readonly property int iconSz: Math.max(12, Math.round(BarStyleConfig.barHeight * (16.0 / 30.0)))

    property string _statusText: ""
    property bool _ranOnce: false

    function _triggerStatus() {
        if (!_canPollStatus || statusProc.running) return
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
        statusTimer.stop()
        if (statusProc.running) statusProc.running = false
    }

    Process {
        id: statusProc
        running: false
        stdout: StdioCollector {
            onStreamFinished: {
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

    anchors.verticalCenter: (!isVertical && parent) ? parent.verticalCenter : undefined
    anchors.horizontalCenter: (isVertical && parent) ? parent.horizontalCenter : undefined

    visible: btn !== null && buttonId !== ""
    implicitWidth: isVertical ? BarStyleConfig.barHeight : (contentRow.implicitWidth + 12)
    implicitHeight: isVertical ? (contentRow.implicitHeight + 8) : Math.max(18, Math.round(BarStyleConfig.barHeight * (24.0 / 30.0)))
    width: implicitWidth
    height: implicitHeight
    radius: Theme.radiusSm
    color: mouseArea.containsMouse ? Theme.tint(Theme.text, Theme.ghostHover) : "transparent"

    Behavior on color {
        enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
        ColorAnimation { duration: Theme.animFast }
    }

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
                if (ic.startsWith("/") || ic.startsWith("file://")) return ConfigIO.resolvePath(ic)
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
            font.pixelSize: Math.max(10, Math.round(Theme.fontSizeSmall * (BarStyleConfig.barHeight / 30.0)))
            font.weight: Font.Medium
        }
    }

    MouseArea {
        id: mouseArea
        anchors.fill: parent
        hoverEnabled: true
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
