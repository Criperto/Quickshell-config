// WindowSearch.qml — input que filtra ventanas abiertas en el overview.
// Escribe en OverviewState.searchQuery; cada WindowThumb baja opacity si no matchea.
// Si el texto es un número puro (1–workspaceCount), Enter navega a ese workspace.

import QtQuick
import QtQuick.Layouts
import QtQuick.Controls
import Quickshell
import Quickshell.Hyprland
import "."
import quickshell 1.0

Rectangle {
    id: root

    readonly property alias sharedContextMenu: sharedContextMenu

    implicitWidth:  420
    implicitHeight: 42
    radius: 21
    color: Qt.rgba(Theme.surface.r, Theme.surface.g, Theme.surface.b, 0.85)
    border.color: Qt.rgba(Theme.color15.r, Theme.color15.g, Theme.color15.b, 0.10)
    border.width: 1

    // ── Workspace-number detection ────────────────────────────────────────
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

    function focusFirstMatch() {
        var q = OverviewState.searchQuery
        if (q.trim().length === 0) return

        // Si es un número puro, navegar directo al workspace
        var wsNum = workspaceNumberFor(q)
        if (wsNum !== -1) {
            goToWorkspace(wsNum)
            return
        }

        var ts = Hyprland.toplevels?.values ?? []
        for (var i = 0; i < ts.length; i++) {
            var t = ts[i]
            var title = (t?.title ?? "").toLowerCase()
            var cls = (t?.lastIpcObject?.class ?? "").toString().toLowerCase()
            var matchHay = title + " " + cls
            if (title === "qs-config" || cls === "qs-config") {
                matchHay += " configuracion settings config ajustes preferencias"
            }
            if (title === "qs-wallpaper-searcher" || cls === "qs-wallpaper-searcher") {
                matchHay += " wallpaper wallpapers fondos booru danbooru yande konachan safebooru wallhaven arte imagenes fotos buscador"
            }
            if (title === "qs-notes" || cls === "qs-notes") {
                matchHay += " notas notes markdown md apuntes editor texto checklist tareas"
            }
            if (OverviewState.matchTokens(matchHay, q)) {
                var a = t.address
                if (a && !a.startsWith("0x")) a = "0x" + a
                Hyprland.dispatch("hl.dsp.focus({window=\"address:" + a + "\"})")
                OverviewState.close()
                return
            }
        }
    }

    RowLayout {
        anchors.fill: parent
        anchors.leftMargin: 16
        anchors.rightMargin: 16
        spacing: 10

        Image {
            Layout.preferredWidth:  16
            Layout.preferredHeight: 16
            source: Theme.iconsPath + "search.svg"
            sourceSize: Qt.size(16, 16)
            opacity: 0.7
        }

        TextField {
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
            placeholderText: I18n.t("overview.search_placeholder")
            color: Theme.text
            placeholderTextColor: Theme.muted
            selectionColor: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.35)
            selectedTextColor: Theme.text
            background: null
            font { family: Theme.fontFamily; pixelSize: 13 }
            verticalAlignment: TextInput.AlignVCenter

            // Gate: en modo Alt+Tab cycle, no robar focus salvo que el usuario
            // lo haya pedido explícito via searchAutoFocusInTabCycle.
            readonly property bool _canAutoFocus:
                !TabCycle.active || OverviewState.searchAutoFocusInTabCycle
            focus: _canAutoFocus

            onTextChanged: {
                OverviewState.searchQuery = text
                // Actualizar hint de workspace
                wsHint.wsNum = root.workspaceNumberFor(text)
            }
            onAccepted: root.focusFirstMatch()

            Keys.onEscapePressed: OverviewState.close()

            cursorDelegate: Component {
                Rectangle {
                    width: 3
                    radius: 1.5
                    color: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.65)
                }
            }

            Component.onCompleted: {
                if (_canAutoFocus) Qt.callLater(forceActiveFocus)
            }
        }

        // Hint "→ Workspace N" cuando el texto es un número puro
        Rectangle {
            id: wsHint
            property int wsNum: -1
            visible: wsNum !== -1
            implicitWidth: wsHintLabel.implicitWidth + 16
            implicitHeight: 22
            radius: 11
            color: Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.22)
            border.color: Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.55)
            border.width: 1

            Text {
                id: wsHintLabel
                anchors.centerIn: parent
                text: wsHint.wsNum !== -1 ? "→ WS " + wsHint.wsNum : ""
                color: Theme.accent
                font { family: Theme.fontFamily; pixelSize: 11; bold: true }
            }

            Behavior on opacity {
                enabled: Theme.animationsEnabled
                 NumberAnimation { duration: 120 } }
        }

        Text {
            font.family: Theme.fontFamily
            visible: input.text.length > 0
            text: "✕"
            color: Theme.muted
            font.pixelSize: 14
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
                if (input._canAutoFocus) Qt.callLater(() => input.forceActiveFocus())
            }
        }
    }
    Connections {
        target: TabCycle
        function onActiveChanged() {
            if (OverviewState.visible && !TabCycle.active && input._canAutoFocus) {
                Qt.callLater(() => input.forceActiveFocus())
            }
        }
    }

    ContextMenu {
        id: sharedContextMenu
    }
}
