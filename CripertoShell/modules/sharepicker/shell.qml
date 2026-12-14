// shell.qml — Fallback standalone (ShellRoot) para qs-share-picker cuando CripertoShell no está activo.

import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Hyprland
import CripertoShell 1.0

ShellRoot {
    id: root

    readonly property string payloadFile: Quickshell.env("QS_SHARE_PICKER_PAYLOAD_FILE") || ""
    property bool _done: false

    function _emitAndQuit(jsonStr) {
        if (root._done) return
        root._done = true
        console.log("SELECTION_JSON:" + jsonStr)
        Qt.quit()
    }

    FileView {
        id: payloadReader
        path: root.payloadFile
        preload: root.payloadFile !== ""
        watchChanges: false
        printErrors: false
        onLoaded: {
            var payload = {}
            try {
                var txt = text()
                if (txt && txt.trim() !== "") payload = JSON.parse(txt)
            } catch (e) {}
            OverviewState.refreshClients()
            SharePickerState.openFromPayload(payload)
        }
        onLoadFailed: {
            OverviewState.refreshClients()
            SharePickerState.openFromPayload({})
        }
    }

    Component.onCompleted: {
        if (root.payloadFile === "") {
            OverviewState.refreshClients()
            SharePickerState.openFromPayload({})
        }
    }

    Connections {
        target: SharePickerState
        function onResponded(responseJson) {
            root._emitAndQuit(responseJson)
        }
    }

    PanelWindow {
        id: win
        screen: HyprlandEvents.resolveFocusedScreen()
        visible: SharePickerState.active

        WlrLayershell.namespace: OverviewState.effectiveBgOpacity < 0.50 ? "qsf-overview" : "qs-overview"
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive

        anchors.top: true
        anchors.bottom: true
        anchors.left: true
        anchors.right: true
        exclusionMode: ExclusionMode.Ignore
        color: "transparent"

        MouseArea {
            anchors.fill: parent
            onClicked: SharePickerState.cancel()
        }

        Item {
            id: stage
            readonly property int stagePadding: 12
            readonly property real maxAvailContentHeight: Math.max(160, parent.height - 80)
            readonly property real maxContentWidth: Math.max(360, Math.min(parent.width * 0.78, 1200) - stagePadding * 2)
            readonly property int outerRadius: Math.min(30, Math.max(0, HyprlandConfig.rounding))

            anchors.horizontalCenter: parent.horizontalCenter
            y: Math.max(24, HyprlandConfig.gapsOut)
            width: Math.ceil(pickerView.implicitWidth + stagePadding * 2)
            height: Math.ceil(pickerView.implicitHeight + stagePadding * 2)

            Rectangle {
                anchors.fill: parent
                radius: stage.outerRadius
                color: Theme.elevatedSurface(Theme.surface, 0.10, -0.06, OverviewState.effectiveBgOpacity)
                border.color: Theme.borderDefault
                border.width: 1
            }

            SharePickerView {
                id: pickerView
                targetScreen: win.screen
                anchors.fill: parent
                anchors.margins: stage.stagePadding
                maxWidth: stage.maxContentWidth
                maxHeight: stage.maxAvailContentHeight
                tileRadius: Math.min(16, Math.max(6, stage.outerRadius - stage.stagePadding))
                windowVisible: win.visible
                focus: true
            }

            MouseArea {
                anchors.fill: parent
                z: -1
                onPressed: (m) => { m.accepted = true }
            }
        }

        Shortcut {
            sequence: "Escape"
            onActivated: SharePickerState.cancel()
        }
    }
}
