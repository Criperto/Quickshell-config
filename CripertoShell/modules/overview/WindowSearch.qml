// WindowSearch.qml — input que filtra ventanas abiertas en el overview.
// Escribe en OverviewState.searchQuery; cada WindowThumb baja opacity si no matchea.
// Si el texto es un número puro (1–workspaceCount), Enter navega a ese workspace.

import QtQuick
import QtQuick.Layouts
import QtQuick.Controls
import Quickshell
import Quickshell.Hyprland
import "."
import CripertoShell 1.0

Rectangle {
    id: root

    readonly property alias sharedContextMenu: sharedContextMenu
    property bool _destroyed: false
    Component.onDestruction: {
        root._destroyed = true
        searchDebounceTimer.stop()
    }
    property int cornerRadius: -1
    readonly property int effectiveRadius: {
        var maxR = Math.max(0, Math.floor(height / 2))
        if (cornerRadius >= 0) {
            return Math.min(maxR, cornerRadius)
        }
        var outer = Math.min(30, Math.max(0, HyprlandConfig.rounding))
        if (outer <= 0) return 0
        var raw = outer - 12
        var adapted = raw >= 6
            ? raw
            : Math.min(Math.max(1, outer - 2), Math.max(6, Math.round(outer * 0.5)))
        return Math.max(0, Math.min(maxR, Math.min(outer, adapted)))
    }

    implicitWidth:  420
    implicitHeight: 42
    radius: effectiveRadius
    color: Theme.tint(Theme.surface, 0.85)
    border.color: Theme.borderDefault
    border.width: 1

    // Workspace-number detection
    // Returns the workspace number if `text` is a pure integer within range,
    // or -1 if it is not a workspace-jump candidate.
    function workspaceNumberFor(text) {
        var trimmed = text.trim()
        if (!/^\d+$/.test(trimmed)) return -1
        var n = parseInt(trimmed, 10)
        if (n < 1 || n > OverviewState.workspaceCount) return -1
        return n
    }

    function goToWorkspace(n) {
        Hyprland.dispatch("hl.dsp.focus({workspace=" + n + "})")
        OverviewState.close()
    }

    function focusInput() { input.forceActiveFocus() }

    readonly property var _windowHaystacks: {
        var ts = (Hyprland.toplevels && Hyprland.toplevels.values) ? Hyprland.toplevels.values : []
        var list = []
        for (var i = 0; i < ts.length; i++) {
            var t = ts[i]
            if (!t) continue
            var a = OverviewState.normalizeAddr(t.address)
            var fresh = a ? OverviewState.clientsByAddr[a] : null
            var cls = (fresh && fresh["class"] !== undefined)
                ? fresh["class"].toString()
                : ((t.lastIpcObject && t.lastIpcObject["class"] !== undefined)
                    ? t.lastIpcObject["class"].toString()
                    : "")
            list.push({
                addr: a,
                hay: OverviewState.windowSearchText(cls, t.title || "").toLowerCase()
            })
        }
        return list
    }

    function focusFirstMatch() {
        if (searchDebounceTimer.running) {
            searchDebounceTimer.stop()
            OverviewState.searchQuery = input.text
        }
        var q = OverviewState.searchQuery
        if (q.trim().length === 0) return

        // Si es un número puro, navegar directo al workspace
        var wsNum = workspaceNumberFor(q)
        if (wsNum !== -1) {
            goToWorkspace(wsNum)
            return
        }

        var hays = root._windowHaystacks
        for (var i = 0; i < hays.length; i++) {
            var entry = hays[i]
            if (OverviewState.matchTokens(entry.hay, q) && entry.addr) {
                Hyprland.dispatch("hl.dsp.focus({window=\"address:" + entry.addr + "\"})")
                OverviewState.close()
                return
            }
        }
    }

    Timer {
        id: searchDebounceTimer
        interval: 60
        repeat: false
        onTriggered: OverviewState.searchQuery = input.text
    }

    RowLayout {
        anchors.fill: parent
        anchors.leftMargin: 16
        anchors.rightMargin: 16
        spacing: 10

        QsIcon {
            Layout.preferredWidth: 16
            Layout.preferredHeight: 16
            width: 16
            height: 16
            source: Theme.iconsPath + "search.svg"
            color: Theme.muted
            opacity: 0.7
        }

        TextField {
            id: input
            Layout.fillWidth: true
            placeholderText: I18n.t("overview.search_placeholder")
            color: Theme.text
            placeholderTextColor: Theme.muted
            background: null
            font { family: Theme.fontFamily; pixelSize: Theme.fontSizeSubheading }
            verticalAlignment: TextInput.AlignVCenter
            CustomTextCursor {}

            MouseArea {
                anchors.fill: parent
                acceptedButtons: Qt.RightButton
                onClicked: (mouse) => {
                    if (mouse.button === Qt.RightButton) {
                        sharedContextMenu.open(input)
                    }
                }
            }

            // Gate: en modo Alt+Tab cycle, no robar focus salvo que el usuario
            // lo haya pedido explícito via searchAutoFocusInTabCycle.
            readonly property bool _canAutoFocus:
                !TabCycle.active || OverviewState.searchAutoFocusInTabCycle
            focus: _canAutoFocus

            onTextChanged: {
                // Actualizar hint de workspace inmediatamente
                wsHint.wsNum = root.workspaceNumberFor(text)
                if (text === "") {
                    searchDebounceTimer.stop()
                    OverviewState.searchQuery = ""
                } else {
                    searchDebounceTimer.restart()
                }
            }
            onAccepted: root.focusFirstMatch()

            Keys.onEscapePressed: OverviewState.close()

            Component.onCompleted: {
                if (_canAutoFocus) Qt.callLater(function() {
                    if (!root._destroyed && input) input.forceActiveFocus()
                })
            }
        }

        // Hint "→ Workspace N" cuando el texto es un número puro
        Rectangle {
            id: wsHint
            property int wsNum: -1
            visible: wsNum !== -1
            implicitWidth: wsHintLabel.implicitWidth + 16
            implicitHeight: 22
            readonly property int _verticalInset: Math.max(0, Math.round((root.height - height) / 2))
            radius: root.effectiveRadius <= 0
                ? 0
                : Math.min(Math.floor(height / 2), Math.max(4, root.effectiveRadius - _verticalInset))
            color: Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.22)
            border.color: Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.55)
            border.width: 1

            Text {
                id: wsHintLabel
                anchors.centerIn: parent
                text: wsHint.wsNum !== -1 ? "→ WS " + wsHint.wsNum : ""
                color: Theme.accent
                font { family: Theme.fontFamily; pixelSize: Theme.fontSizeBodySecondary; bold: true }
            }
        }

        Text {
            font.family: Theme.fontFamily
            visible: input.text.length > 0
            text: "✕"
            color: Theme.muted
            font.pixelSize: Theme.fontSizeTitle
            MouseArea {
                anchors.fill: parent
                anchors.margins: -6
                cursorShape: Qt.PointingHandCursor
                onClicked: { input.text = ""; input.forceActiveFocus() }
            }
        }
    }

    Connections {
        target: OverviewState
        function onVisibleChanged() {
            if (OverviewState.visible) {
                input.text = ""
                if (input._canAutoFocus) Qt.callLater(() => { if (!root._destroyed && input) input.forceActiveFocus() })
            } else if (sharedContextMenu.visible) {
                sharedContextMenu.forceClose()
            }
        }
    }
    Connections {
        target: TabCycle
        function onActiveChanged() {
            if (OverviewState.visible && !TabCycle.active && input._canAutoFocus) {
                Qt.callLater(() => { if (!root._destroyed && input) input.forceActiveFocus() })
            }
        }
    }

    ContextMenu {
        id: sharedContextMenu
    }
}
