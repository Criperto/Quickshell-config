import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland
import Quickshell.Widgets
import quickshell 1.0
Item {
    id: root

    required property ShellScreen screenScopeData
    required property var mainBarRef

    visible: !BarStyleConfig.hideWorkspaces

    anchors.centerIn: parent
    anchors.verticalCenterOffset: BarStyleConfig.barStyle === "bar-curved"
        ? (BarStyleConfig.barPosition === "bottom" ? (mainBarRef.barCurveR / 2) : -(mainBarRef.barCurveR / 2))
        : 0

    // ── Fondo de la zona de Workspaces ─────────────────────────────────────
    Item {
        anchors.centerIn: workspacesRoot
        width: workspacesRoot.width + 10
        height: BarStyleConfig.barHeight
        clip: true

        Rectangle {
            anchors.fill: parent
            anchors.topMargin:    BarStyleConfig.barPosition === "bottom" ? 0 : -(BarStyleConfig.barHeight / 2)
            anchors.bottomMargin: BarStyleConfig.barPosition === "bottom" ? -(BarStyleConfig.barHeight / 2) : 0
            radius: BarStyleConfig.barHeight / 2
            color: mainBarRef.transparentBgColor
            Behavior on color {
                enabled: Theme.animationsEnabled
                ColorAnimation { duration: 200; easing.type: Easing.InOutQuad }
            }
        }
    }

    Item {
        id: workspacesRoot
        anchors.centerIn: parent

        readonly property var wsList: {
            var _trigger = OverviewState.workspaceMonitors // force reactivity
            return screenScopeData?.name ? OverviewState.getWorkspacesForMonitor(screenScopeData.name) : []
        }
        readonly property int count: wsList.length
        readonly property bool animationsEnabled: Theme.animationsEnabled && HyprlandConfig.animationsEnabled

        readonly property bool showWorkspaceNumbers: !BarStyleConfig.hideWorkspaceLabels || (BarStyleConfig.showWorkspaceLabelsOnSuper && BarStyleConfig.superPressed)

        readonly property int pillH:   Math.max(14, Math.round(BarStyleConfig.barHeight * (20.0 / 30.0)))
        readonly property int pillGap: Math.max(3, Math.round(pillH * 0.25))
        readonly property int targetPillW: !showWorkspaceNumbers ? pillH : Math.max(pillH, Math.round(BarStyleConfig.barHeight * (30.0 / 30.0)))
        property real pillW: targetPillW
        Behavior on pillW {
            enabled: Theme.animationsEnabled && (workspacesRoot.animationsEnabled)
            NumberAnimation {
                duration: 200
                easing.type: Easing.InOutQuad
            }
        }

        width:  count * pillW + Math.max(0, count - 1) * pillGap + (count > 5 ? BarStyleConfig.notchSpace : 0)
        height: pillH

        readonly property int activeWsId: Hyprland.focusedWorkspace?.id ?? -1
        readonly property int activeIndex: {
            var actId = activeWsId
            for (var i = 0; i < wsList.length; i++) {
                if (wsList[i] === actId) return i
            }
            return -1
        }

        function toRoman(num) {
            if (num <= 0) return num.toString();
            var val = [1000, 900, 500, 400, 100, 90, 50, 40, 10, 9, 5, 4, 1];
            var syb = ["M", "CM", "D", "CD", "C", "XC", "L", "XL", "X", "IX", "V", "IV", "I"];
            var roman = "";
            for (var i = 0; i < val.length; i++) {
                while (num >= val[i]) {
                    roman += syb[i];
                    num -= val[i];
                }
            }
            return roman;
        }

        function toJapanese(num) {
            if (num < 0) return num.toString();
            if (num === 0) return "〇";
            var kanji = ["", "一", "二", "三", "四", "五", "六", "七", "八", "九"];
            if (num < 10) return kanji[num];
            if (num === 10) return "十";
            if (num < 20) return "十" + kanji[num % 10];
            if (num < 100) {
                var tens = Math.floor(num / 10);
                var ones = num % 10;
                return kanji[tens] + "十" + kanji[ones];
            }
            return num.toString();
        }

        readonly property real targetIndex: activeIndex >= 0 ? activeIndex : 0
        property real animIndex: targetIndex
        Behavior on animIndex {
            enabled: Theme.animationsEnabled && (workspacesRoot.animationsEnabled)
            NumberAnimation {
                duration: 180
                easing.type: Easing.OutQuint
            }
        }

        readonly property real minIndex: Math.min(animIndex, targetIndex)
        readonly property real maxIndex: Math.max(animIndex, targetIndex)
        readonly property real extraStretch: (maxIndex - minIndex) * (pillW + pillGap)

        // Trigger reactivo: fuerza re-evaluación cuando cambia el workspace o la lista de workspaces.
        // Sin esto, getOccupiedWorkspacesMap() (función imperativa) no se re-invoca.
        readonly property int _wsTrigger: Hyprland.focusedWorkspace?.id ?? 0
        readonly property var _wsValues: Hyprland.workspaces?.values ?? []

        readonly property var occupiedMap: {
            var _t = _wsTrigger
            var _w = _wsValues
            return HyprlandEvents.getOccupiedWorkspacesMap()
        }

        // ── CAPA 1: Fondos de los Workspaces ─────────────────────────────────
        Repeater {
            model: workspacesRoot.wsList
            Rectangle {
                x:      index * (workspacesRoot.pillW + workspacesRoot.pillGap) + (index >= 5 ? BarStyleConfig.notchSpace : 0)
                y:      0
                width:  workspacesRoot.pillW
                height: workspacesRoot.pillH
                radius: workspacesRoot.pillH / 2

                readonly property int wsId: modelData
                readonly property bool isOccupied: !!workspacesRoot.occupiedMap[wsId]
                z: isOccupied ? 2 : 0

                // El color de fondo de las burbujas inactivas
                color: isOccupied
                    ? Qt.rgba(Theme.color9.r, Theme.color9.g, Theme.color9.b, 0.40)
                    : Qt.rgba(Theme.color8.r, Theme.color8.g, Theme.color8.b, 0.20)

                Behavior on color {
                    enabled: Theme.animationsEnabled && (workspacesRoot.animationsEnabled)
                    ColorAnimation { duration: 200 }
                }

                MouseArea {
                    anchors.fill: parent
                    cursorShape:  Qt.PointingHandCursor
                    onClicked:    Hyprland.dispatch("hl.dsp.focus({workspace=" + wsId + "})")
                }
            }
        }

        // ── CAPA 2: Píldora Activa (Efecto Elástico estilo end-4) ────────────
        Rectangle {
            id:      activePill
            visible: workspacesRoot.activeIndex >= 0
            x:       workspacesRoot.minIndex * (workspacesRoot.pillW + workspacesRoot.pillGap) + (workspacesRoot.minIndex >= 5 ? BarStyleConfig.notchSpace : 0)
            width:   workspacesRoot.pillW + workspacesRoot.extraStretch
            height:  workspacesRoot.pillH
            radius:  workspacesRoot.pillH / 2
            y:       0
            color:   Theme.color9
            z:       1
        }

        // ── CAPA 4: Números ─────────────────────────────────────────────────
        Repeater {
            model: workspacesRoot.wsList
            Text {
                readonly property int wsId: modelData
                readonly property bool isActive: Hyprland.focusedWorkspace?.id === wsId
                readonly property bool isOccupied: !!workspacesRoot.occupiedMap[wsId]
                z: 3
                opacity: workspacesRoot.showWorkspaceNumbers ? 1.0 : 0.0
                visible: opacity > 0.0
                Behavior on opacity {
                    enabled: Theme.animationsEnabled && (workspacesRoot.animationsEnabled)
                    NumberAnimation {
                        duration: 150
                        easing.type: Easing.InOutQuad
                    }
                }

                x: index * (workspacesRoot.pillW + workspacesRoot.pillGap) + (index >= 5 ? BarStyleConfig.notchSpace : 0)
                width:  workspacesRoot.pillW
                height: workspacesRoot.pillH

                text: {
                    var style = BarStyleConfig.workspaceLabelStyle;
                    if (style === "roman") return workspacesRoot.toRoman(wsId);
                    if (style === "japanese") return workspacesRoot.toJapanese(wsId);
                    return wsId.toString();
                }
                color: isActive
                    ? Theme.textOn(Theme.color9)
                    : (isOccupied ? Theme.color9 : Theme.color8)
                font { family: Theme.fontFamily; pixelSize: Math.max(9, Math.round(workspacesRoot.pillH * 0.65)); bold: true }
                verticalAlignment:   Text.AlignVCenter
                horizontalAlignment: Text.AlignHCenter

                MouseArea {
                    anchors.fill: parent
                    cursorShape:  Qt.PointingHandCursor
                    onClicked:    Hyprland.dispatch("hl.dsp.focus({workspace=" + wsId + "})")
                }
            }
        }

        // ── Click medio sobre la zona de pills → toggle Overview ──
        MouseArea {
            id: pillsMiddleClickArea
            anchors.fill: parent
            acceptedButtons: Qt.MiddleButton
            propagateComposedEvents: true
            z: -1
            onClicked: {
                Quickshell.execDetached(["qs", "ipc", "call", "overview", "toggle"])
            }
        }
    }
}
