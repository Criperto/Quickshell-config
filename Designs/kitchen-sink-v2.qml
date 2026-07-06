// ════════════════════════════════════════════════════════════════════════════
// kitchen-sink-v2.qml — Visual Design & UX Masterpiece Showcase (V2)
//
// DESIGN SYSTEM HIGHLIGHTS (UI-UX-PRO-MAX):
//   • Spring-physics interactive states via Easing.OutBack (Overshoot & Settle).
//   • Multi-layered premium card background with a real-time mouse-tracking glow.
//   • Organic "squishy" liquid toggles and bouncy radio buttons.
//   • Premium floating global tooltip with smooth spatial tracking and scaling.
//   • Beautiful top navigation tabs with active slide indicator and content cross-fade.
//   • High-fidelity vector design (no emoji structure).
//   • Stunning, real-time Canvas telemetry area chart with interactive hover probing.
//
// MODO VENTANA: Ventana flotante normal, centrado dinámico, prevención de multi-instancia.
// ════════════════════════════════════════════════════════════════════════════

import "."
import quickshell 1.0
import QtQuick
import QtQuick.Layouts
import QtQuick.Controls
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland
import QtQuick.Effects
import Quickshell.Widgets

ShellRoot {
    id: shellRoot

    readonly property string lockFile: {
        var runtimeDir = Quickshell.env("XDG_RUNTIME_DIR");
        if (runtimeDir) return runtimeDir + "/qs-kitchen-sink-v2.lock";
        var user = Quickshell.env("USER") || "user";
        return "/dev/shm/qs-kitchen-sink-v2-" + user + ".lock";
    }
    readonly property string winTitle: "qs-kitchen-sink-v2"
    readonly property int    cardW:    520
    readonly property int    cardH:    730

    // Componente divisor estándar con look modernizado (líneas delgadas, tracking sutil)
    component SectionDivider: RowLayout {
        required property string label
        Layout.fillWidth: true
        Layout.topMargin: 12
        Layout.bottomMargin: 6
        spacing: 8
        Rectangle {
            Layout.fillWidth: true; height: 1
            color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.08)
        }
        Text {
            text: label
            color: Theme.muted
            font { pixelSize: 9; family: Theme.fontFamily; capitalization: Font.AllUppercase; letterSpacing: 1.8; bold: true }
        }
        Rectangle {
            Layout.fillWidth: true; height: 1
            color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.08)
        }
    }

    // LÓGICA DE VENTANA (Mantenimiento del Singleton de proceso)
    Process {
        id: lockCheck
        command: ["/bin/sh", "-c",
            "L='" + lockFile + "'; " +
            "if [ -f \"$L\" ] && PID=$(cat \"$L\" 2>/dev/null) && [ -n \"$PID\" ] " +
            "&& kill -0 \"$PID\" 2>/dev/null; then " +
            "  WIN=$(hyprctl clients -j 2>/dev/null | jq -r --arg P \"$PID\" " +
            "    '.[] | select(.pid == ($P|tonumber)) | \"\\(.address) \\(.workspace.id)\"' | head -1); " +
            "  if [ -z \"$WIN\" ]; then " +
            "    kill -TERM \"$PID\" 2>/dev/null; sleep 0.1; " +
            "    echo \"$PPID\" > \"$L\"; echo new; " +
            "  else " +
            "    WA=$(echo \"$WIN\" | awk '{print $1}'); " +
            "    WW=$(echo \"$WIN\" | awk '{print $2}'); " +
            "    AW=$(hyprctl activeworkspace -j 2>/dev/null | jq -r '.id'); " +
            "    if [ \"$WW\" = \"$AW\" ]; then kill -TERM \"$PID\"; " +
            "    else hyprctl dispatch \"hl.dsp.window.move({workspace=$AW,window=\\\"address:$WA\\\"})\" >/dev/null; " +
            "      hyprctl dispatch \"hl.dsp.focus({window=\\\"address:$WA\\\"})\" >/dev/null; fi; " +
            "    echo exists; " +
            "  fi; " +
            "else echo \"$PPID\" > \"$L\"; echo new; fi"]
        running: true
        stdout: SplitParser {
            onRead: line => {
                const t = line.trim()
                if (t === "exists") Qt.quit()
                else if (t === "new") win.visible = true
            }
        }
    }

    Process {
        id: lockRemove
        command: ["/bin/sh", "-c", "rm -f '" + lockFile + "'"]
        running: false
        onRunningChanged: if (!running) Qt.quit()
    }

    Timer {
        id: applyTimer
        interval: 100
        repeat: true
        running: false
        property int tries: 0
        onTriggered: {
            tries++
            var tl = (Hyprland.toplevels?.values ?? []).find(t => t.title === shellRoot.winTitle)
            if (tl) {
                var addr = "address:" + tl.address
                Hyprland.dispatch("hl.dsp.window.alwaysontop({window=\"" + addr + "\"})")
                var mon = Hyprland.focusedMonitor
                if (mon) {
                    var cx = Math.round((mon.width  - shellRoot.cardW) / 2)
                    var cy = Math.round((mon.height - shellRoot.cardH) / 2)
                    Hyprland.dispatch("hl.dsp.window.move({x=" + cx + ",y=" + cy + ",window=\"" + addr + "\"})")
                }
                running = false
            } else if (tries >= 10) {
                running = false
            }
        }
    }

    FloatingWindow {
        id: win
        title:          shellRoot.winTitle
        implicitWidth:  shellRoot.cardW
        implicitHeight: shellRoot.cardH
        minimumSize:    Qt.size(shellRoot.cardW, shellRoot.cardH)
        color:          "transparent"
        visible:        false

        onVisibleChanged: if (visible) { applyTimer.tries = 0; applyTimer.running = true }

        Item {
            id: root
            anchors.fill: parent
            focus: true
            Keys.onEscapePressed: lockRemove.running = true

            // ── Sistema de Tooltip Premium ────────────────────────────────
            property string _tipText:   ""
            property real   _tipX:      0
            property real   _tipY:      0
            property bool   _tipActive: false

            Timer {
                id: _tipHideTimer
                interval: 120
                onTriggered: root._tipActive = false
            }

            function showFixedTip(text, px, py) {
                _tipHideTimer.stop()
                _tipText = text
                targetX = px
                targetY = py
                _tipActive = true
            }

            function showMouseTip(text, px, py) {
                _tipHideTimer.stop()
                _tipText = text
                targetX = px
                targetY = py
                _tipActive = true
            }

            function hideTip() { _tipHideTimer.restart() }

            // Coordenadas internas suavizadas para la flotación del Tooltip
            property real targetX: 0
            property real targetY: 0
            property real currentX: 0
            property real currentY: 0

            Behavior on currentX {
                enabled: !GamemodeService.gamemodeActive
                 NumberAnimation { duration: 120; easing.type: Easing.OutCubic } }
            Behavior on currentY {
                enabled: !GamemodeService.gamemodeActive
                 NumberAnimation { duration: 120; easing.type: Easing.OutCubic } }

            onTargetXChanged: currentX = targetX
            onTargetYChanged: currentY = targetY

            // ── Fondo de Card con Glow Dinámico y Efecto Vidrio ──────────
            Rectangle {
                id: bgCard
                anchors.fill: parent
                radius: 0
                color: Qt.hsva(Theme.surface.hsvHue,
                               Math.min(1, Theme.surface.hsvSaturation),
                               Math.min(1, Theme.surface.hsvValue + 0.05),
                               GamemodeService.gamemodeActive ? 1.0 : 0.90)
                layer.enabled: true
                layer.effect: MultiEffect {
                    shadowEnabled: true; shadowColor: "#D0000000"
                    shadowBlur: 0.8; shadowVerticalOffset: 12; shadowHorizontalOffset: 0
                }

                // Rastreador de Mouse para el brillo de fondo dinámico (Mouse Tracker Glow)
                MouseArea {
                    id: globalMouseTracker
                    anchors.fill: parent
                    hoverEnabled: true
                    propagateComposedEvents: true
                    acceptedButtons: Qt.NoButton // No bloquea los clicks
                }

                // Círculo de glow suave que sigue al cursor
                Rectangle {
                    z: -1
                    width: 320; height: 320; radius: 160
                    x: globalMouseTracker.mouseX - 160
                    y: globalMouseTracker.mouseY - 160
                    color: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.04)
                    opacity: globalMouseTracker.containsMouse ? 1 : 0
                    Behavior on opacity {
                        enabled: !GamemodeService.gamemodeActive
                         NumberAnimation { duration: 300 } }
                    layer.enabled: true
                    layer.effect: MultiEffect {
                        blurEnabled: true
                        blur: 0.9
                    }
                }
            }

            // Clipping de contenido
            ClippingRectangle {
                anchors.fill: parent; radius: 0; color: "transparent"

                // ── Contenido de la Aplicación ──────────────────────────────
                ColumnLayout {
                    anchors.fill: parent
                    anchors.margins: 16
                    spacing: 12

                    // ── Header Premium ──────────────────────────────────────────
                    RowLayout {
                        Layout.fillWidth: true
                        Layout.topMargin: 4
                        spacing: 10

                        // Ícono Vectorizado en lugar de Emojis para Diseño Estructural (Regla 4)
                        Image {
                            width: 24; height: 24
                            source: Theme.iconsPath + "bolt.svg"
                            sourceSize: Qt.size(24, 24)
                            layer.enabled: true
                            layer.effect: MultiEffect {
                                colorization: 1.0
                                colorizationColor: Theme.accent
                            }
                        }

                        ColumnLayout {
                            spacing: 0
                            Text {
                                text: I18n.t("designs.title", "DESIGN SYSTEM V2")
                                color: Theme.text
                                font { pixelSize: 15; bold: true; family: Theme.fontFamilyDisplay; letterSpacing: 0.5 }
                            }
                            Text {
                                text: I18n.t("designs.title_subtitle", "Premium Interaction & UI Telemetry Showcase")
                                color: Theme.muted
                                font { pixelSize: 10; family: Theme.fontFamily }
                            }
                        }

                        Item { Layout.fillWidth: true }

                        // Indicador de Versión en Capsule
                        Rectangle {
                            implicitWidth: 38; implicitHeight: 18; radius: 9
                            color: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.18)
                            Text {
                                anchors.centerIn: parent
                                text: I18n.t("designs.version_badge", "PRO")
                                color: Theme.accent
                                font { pixelSize: 9; bold: true; family: Theme.fontFamily; letterSpacing: 0.5 }
                            }
                        }
                    }

                    // ── Tabs de Navegación Estilo Bento (Dashboard) ─────────────
                    Item {
                        id: tabContainer
                        Layout.fillWidth: true
                        Layout.topMargin: 4
                        Layout.bottomMargin: 4
                        Layout.preferredHeight: 32

                        property int currentTab: 0
                        property var tabKeys: [
                            { key: "controls", labelKey: "designs.tabs.controls",  icon: "settings.svg" },
                            { key: "visuals",  labelKey: "designs.tabs.visuals",   icon: "folder.svg" },
                            { key: "feedback", labelKey: "designs.tabs.feedback",  icon: "notifications.svg" },
                            { key: "charts",   labelKey: "designs.tabs.analytics", icon: "bolt.svg" }
                        ]

                        // Array para guardar referencias a los delegates
                        property var tabRefs: []

                        // Indicador de cápsula deslizante activa — bindings reactivos
                        Rectangle {
                            id: tabIndicator
                            z: 1
                            height: 32; radius: 10
                            color: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.14)
                            border.color: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.25)
                            border.width: 1

                            // Bindings reactivos: mapToItem para correcta conversión de coords al resize
                            readonly property var activeRef: tabContainer.tabRefs[tabContainer.currentTab] ?? null
                            x: activeRef && tabRow.width > 0
                               ? tabRow.mapToItem(tabContainer, activeRef.x, 0).x
                               : 0
                            width: activeRef ? activeRef.width : 0

                            // Animaciones espaciales fluidas
                            Behavior on x     {
                                enabled: !GamemodeService.gamemodeActive
                                 NumberAnimation { duration: 250; easing.type: Easing.OutBack } }
                            Behavior on width {
                                enabled: !GamemodeService.gamemodeActive
                                 NumberAnimation { duration: 200; easing.type: Easing.OutBack } }
                        }

                        RowLayout {
                            id: tabRow
                            anchors.fill: parent
                            spacing: 6

                            Repeater {
                                id: tabRepeater
                                model: tabContainer.tabKeys
                                delegate: Rectangle {
                                    id: tabItem
                                    Layout.fillWidth: true
                                    height: 32; radius: 10
                                    color: "transparent"

                                    readonly property bool isActive: tabContainer.currentTab === index

                                    // Registrar referencia para que el indicador pueda bindear
                                    Component.onCompleted: {
                                        var refs = tabContainer.tabRefs.slice()
                                        refs[index] = tabItem
                                        tabContainer.tabRefs = refs
                                    }

                                    RowLayout {
                                        anchors.centerIn: parent
                                        spacing: 6
                                        Image {
                                            width: 14; height: 14
                                            source: Theme.iconsPath + modelData.icon
                                            sourceSize: Qt.size(14, 14)
                                            layer.enabled: true
                                            layer.effect: MultiEffect {
                                                colorization: 1.0
                                                colorizationColor: tabItem.isActive ? Theme.accent : Theme.muted
                                            }
                                        }
                                        Text {
                                            text: I18n.t(modelData.labelKey)
                                            color: tabItem.isActive ? Theme.text : Theme.muted
                                            font { pixelSize: 11; bold: tabItem.isActive; family: Theme.fontFamily }
                                            Behavior on color {
                                                enabled: !GamemodeService.gamemodeActive
                                                 ColorAnimation { duration: 150 } }
                                        }
                                    }

                                    MouseArea {
                                        anchors.fill: parent
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: tabContainer.currentTab = index
                                    }
                                }
                            }
                        }
                    }

                    // Separador sutil abajo de la barra de navegación
                    Rectangle {
                        Layout.fillWidth: true; height: 1
                        color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.06)
                    }

                    // ── Stack de Vistas con Transiciones Fluidas ───────────────
                    Item {
                        Layout.fillWidth: true
                        Layout.fillHeight: true

                        // ── TAB 1: CONTROLS ─────────────────────────────────────
                        ScrollView {
                            id: viewControls
                            anchors.fill: parent
                            visible: opacity > 0
                            opacity: tabContainer.currentTab === 0 ? 1 : 0
                            clip: true

                            Behavior on opacity {
                                enabled: !GamemodeService.gamemodeActive
                                 NumberAnimation { duration: 180; easing.type: Easing.OutQuad } }

                            ColumnLayout {
                                width: viewControls.width - 12
                                spacing: 14

                                SectionDivider { label: I18n.t("designs.sections.buttons", "SPRING-ACTION BUTTONS") }

                                Flow {
                                    Layout.fillWidth: true
                                    spacing: 10

                                    // Primario con Elastic Spring Bounce en Click
                                    Rectangle {
                                        id: btnPrim
                                        implicitWidth: lblPrim.implicitWidth + 28
                                        implicitHeight: 34; radius: 10
                                        color: maPrim.pressed
                                            ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Math.min(1, Theme.accent.hsvValue + 0.15), 0.55)
                                            : hPrim.containsMouse
                                              ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.40)
                                              : Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.24)
                                        
                                        // Efecto de Spring Bounce táctil en Click (Overshoot & Settle)
                                        scale: maPrim.pressed ? 0.92 : 1.0
                                        Behavior on color {
                                            enabled: !GamemodeService.gamemodeActive
                                             ColorAnimation { duration: 100 } }
                                        Behavior on scale {
                                            enabled: !GamemodeService.gamemodeActive
                                             NumberAnimation { duration: 250; easing.type: Easing.OutBack } }

                                        HoverHandler { id: hPrim }
                                        Rectangle { id: flashPrim; anchors.fill: parent; radius: 10; color: Theme.accent; opacity: 0 }
                                        SequentialAnimation {
                                            id: animFlashPrim
                                            NumberAnimation { target: flashPrim; property: "opacity"; to: 0.35; duration: 60 }
                                            NumberAnimation { target: flashPrim; property: "opacity"; to: 0;    duration: 200 }
                                        }

                                        Text {
                                            id: lblPrim
                                            anchors.centerIn: parent
                                            text: I18n.t("designs.buttons.primary", "Primary Tap")
                                            color: Theme.accent
                                            font { pixelSize: 12; bold: true; family: Theme.fontFamily }
                                        }
                                        MouseArea {
                                            id: maPrim
                                            anchors.fill: parent
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: animFlashPrim.restart()
                                        }
                                    }

                                    // Secundario con Contorno Reactivo y Glow Suave
                                    Rectangle {
                                        id: btnSec
                                        implicitWidth: lblSec.implicitWidth + 28
                                        implicitHeight: 34; radius: 10
                                        color: hSec.containsMouse
                                            ? Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.08)
                                            : "transparent"
                                        border.color: hSec.containsMouse
                                            ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.50)
                                            : Qt.hsva(Theme.muted.hsvHue, Theme.muted.hsvSaturation, Theme.muted.hsvValue, 0.30)
                                        border.width: 1

                                        scale: maSec.pressed ? 0.94 : 1.0
                                        Behavior on color {
                                            enabled: !GamemodeService.gamemodeActive
                                             ColorAnimation { duration: 120 } }
                                        Behavior on border.color {
                                            enabled: !GamemodeService.gamemodeActive
                                             ColorAnimation { duration: 120 } }
                                        Behavior on scale {
                                            enabled: !GamemodeService.gamemodeActive
                                             NumberAnimation { duration: 200; easing.type: Easing.OutBack } }

                                        HoverHandler { id: hSec }
                                        Text {
                                            id: lblSec
                                            anchors.centerIn: parent
                                            text: I18n.t("designs.buttons.secondary", "Secondary Outline")
                                            color: hSec.containsMouse ? Theme.text : Theme.muted
                                            font { pixelSize: 12; family: Theme.fontFamily }
                                            Behavior on color {
                                                enabled: !GamemodeService.gamemodeActive
                                                 ColorAnimation { duration: 100 } }
                                        }
                                        MouseArea {
                                            id: maSec
                                            anchors.fill: parent
                                            cursorShape: Qt.PointingHandCursor
                                        }
                                    }

                                    // Destructivo con micro-escala
                                    Rectangle {
                                        id: btnDest
                                        implicitWidth: lblDest.implicitWidth + 28
                                        implicitHeight: 34; radius: 10
                                        color: maDest.pressed
                                            ? Qt.hsva(Theme.warning.hsvHue, Theme.warning.hsvSaturation, Math.min(1, Theme.warning.hsvValue + 0.15), 0.55)
                                            : hDest.containsMouse
                                              ? Qt.hsva(Theme.warning.hsvHue, Theme.warning.hsvSaturation, Theme.warning.hsvValue, 0.38)
                                              : Qt.hsva(Theme.warning.hsvHue, Theme.warning.hsvSaturation, Theme.warning.hsvValue, 0.22)
                                        
                                        scale: maDest.pressed ? 0.92 : 1.0
                                        Behavior on color {
                                            enabled: !GamemodeService.gamemodeActive
                                             ColorAnimation { duration: 100 } }
                                        Behavior on scale {
                                            enabled: !GamemodeService.gamemodeActive
                                             NumberAnimation { duration: 220; easing.type: Easing.OutBack } }

                                        HoverHandler { id: hDest }
                                        Text {
                                            id: lblDest
                                            anchors.centerIn: parent
                                            text: I18n.t("designs.buttons.destructive", "Danger Action")
                                            color: Theme.warning
                                            font { pixelSize: 12; bold: true; family: Theme.fontFamily }
                                        }
                                        MouseArea {
                                            id: maDest
                                            anchors.fill: parent
                                            cursorShape: Qt.PointingHandCursor
                                        }
                                    }

                                    // Ícono con Brillo Centrado
                                    Rectangle {
                                        id: btnIco
                                        width: 34; height: 34; radius: 10
                                        color: hIco.containsMouse
                                            ? Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.08)
                                            : "transparent"
                                        border.color: hIco.containsMouse ? Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.12) : "transparent"
                                        border.width: 1

                                        scale: maIco.pressed ? 0.88 : 1.0
                                        Behavior on color {
                                            enabled: !GamemodeService.gamemodeActive
                                             ColorAnimation { duration: 120 } }
                                        Behavior on scale {
                                            enabled: !GamemodeService.gamemodeActive
                                             NumberAnimation { duration: 200; easing.type: Easing.OutBack } }

                                        HoverHandler { id: hIco }
                                        Image {
                                            anchors.centerIn: parent; width: 16; height: 16
                                            source: Theme.iconsPath + "settings.svg"
                                            sourceSize: Qt.size(16, 16)
                                            layer.enabled: true
                                            layer.effect: MultiEffect {
                                                colorization: 1.0
                                                colorizationColor: hIco.containsMouse ? Theme.accent : Theme.muted
                                            }
                                        }
                                        MouseArea {
                                            id: maIco
                                            anchors.fill: parent
                                            cursorShape: Qt.PointingHandCursor
                                        }
                                    }
                                }

                                SectionDivider { label: I18n.t("designs.sections.switches", "FLUID TOGGLES & SQUISHY SWITCHES") }

                                GridLayout {
                                    id: switchGrid
                                    property int radioSel: 0
                                    Layout.fillWidth: true
                                    columns: 2; columnSpacing: 24; rowSpacing: 14

                                    // Switch con Squash and Stretch (Estiramiento Dinámico de Líquido)
                                    RowLayout {
                                        id: swRowA; property bool val: true; spacing: 10
                                        Rectangle {
                                            width: 42; height: 22; radius: 11
                                            color: swRowA.val
                                                ? Qt.hsva(Theme.success.hsvHue, Theme.success.hsvSaturation, Theme.success.hsvValue, 0.70)
                                                : Qt.hsva(Theme.muted.hsvHue, Theme.muted.hsvSaturation, Theme.muted.hsvValue, 0.35)
                                            Behavior on color {
                                                enabled: !GamemodeService.gamemodeActive
                                                 ColorAnimation { duration: 220 } }

                                            // Thumb estirable
                                            Rectangle {
                                                id: swThumbA
                                                width: swMouseA.pressed ? 20 : 16 // Estira en press para feedback orgánico
                                                height: 16; radius: 8; color: Theme.text
                                                anchors.verticalCenter: parent.verticalCenter
                                                x: swRowA.val ? parent.width - width - 3 : 3
                                                
                                                // Movimiento elástico
                                                Behavior on x {
                                                    enabled: !GamemodeService.gamemodeActive
                                                     NumberAnimation { duration: 250; easing.type: Easing.OutBack } }
                                                Behavior on width {
                                                    enabled: !GamemodeService.gamemodeActive
                                                     NumberAnimation { duration: 150; easing.type: Easing.OutCubic } }
                                            }

                                            MouseArea {
                                                id: swMouseA
                                                anchors.fill: parent
                                                cursorShape: Qt.PointingHandCursor
                                                onClicked: swRowA.val = !swRowA.val
                                            }
                                        }
                                        Text {
                                            text: swRowA.val ? I18n.t("designs.switches.on_state", "Active State") : I18n.t("designs.switches.off_state", "Disabled State")
                                            color: swRowA.val ? Theme.success : Theme.muted
                                            font { pixelSize: 12; family: Theme.fontFamily; bold: true }
                                            Behavior on color {
                                                enabled: !GamemodeService.gamemodeActive
                                                 ColorAnimation { duration: 180 } }
                                        }
                                    }

                                    // Switch B
                                    RowLayout {
                                        id: swRowB; property bool val: false; spacing: 10
                                        Rectangle {
                                            width: 42; height: 22; radius: 11
                                            color: swRowB.val
                                                ? Qt.hsva(Theme.success.hsvHue, Theme.success.hsvSaturation, Theme.success.hsvValue, 0.70)
                                                : Qt.hsva(Theme.muted.hsvHue, Theme.muted.hsvSaturation, Theme.muted.hsvValue, 0.35)
                                            Behavior on color {
                                                enabled: !GamemodeService.gamemodeActive
                                                 ColorAnimation { duration: 220 } }

                                            Rectangle {
                                                id: swThumbB
                                                width: swMouseB.pressed ? 20 : 16
                                                height: 16; radius: 8; color: Theme.text
                                                anchors.verticalCenter: parent.verticalCenter
                                                x: swRowB.val ? parent.width - width - 3 : 3
                                                Behavior on x {
                                                    enabled: !GamemodeService.gamemodeActive
                                                     NumberAnimation { duration: 250; easing.type: Easing.OutBack } }
                                                Behavior on width {
                                                    enabled: !GamemodeService.gamemodeActive
                                                     NumberAnimation { duration: 150; easing.type: Easing.OutCubic } }
                                            }

                                            MouseArea {
                                                id: swMouseB
                                                anchors.fill: parent
                                                cursorShape: Qt.PointingHandCursor
                                                onClicked: swRowB.val = !swRowB.val
                                            }
                                        }
                                        Text {
                                            text: swRowB.val ? I18n.t("designs.switches.on_state", "Active State") : I18n.t("designs.switches.off_state", "Disabled State")
                                            color: swRowB.val ? Theme.success : Theme.muted
                                            font { pixelSize: 12; family: Theme.fontFamily; bold: true }
                                            Behavior on color {
                                                enabled: !GamemodeService.gamemodeActive
                                                 ColorAnimation { duration: 180 } }
                                        }
                                    }

                                    // Checkbox con Animación de Escala Elástica en ✓
                                    RowLayout {
                                        id: cbRowA; property bool val: true; spacing: 10
                                        Rectangle {
                                            width: 20; height: 20; radius: 6
                                            color: cbRowA.val
                                                ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.24)
                                                : "transparent"
                                            border.color: cbRowA.val
                                                ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.75)
                                                : Qt.hsva(Theme.muted.hsvHue, Theme.muted.hsvSaturation, Theme.muted.hsvValue, 0.40)
                                            border.width: 1.5
                                            scale: cbMouseA.pressed ? 0.90 : 1.0
                                            Behavior on color {
                                                enabled: !GamemodeService.gamemodeActive
                                                 ColorAnimation { duration: 120 } }
                                            Behavior on border.color {
                                                enabled: !GamemodeService.gamemodeActive
                                                 ColorAnimation { duration: 120 } }
                                            Behavior on scale {
                                                enabled: !GamemodeService.gamemodeActive
                                                 NumberAnimation { duration: 150; easing.type: Easing.OutBack } }

                                            Text {
                                                anchors.centerIn: parent
                                                text: "✓"
                                                color: Theme.accent
                                                font { family: Theme.fontFamily; pixelSize: 11; bold: true}
                                                scale: cbRowA.val ? 1.0 : 0.0
                                                Behavior on scale {
                                                    enabled: !GamemodeService.gamemodeActive
                                                     NumberAnimation { duration: 200; easing.type: Easing.OutBack } }
                                            }

                                            MouseArea {
                                                id: cbMouseA
                                                anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                                                onClicked: cbRowA.val = !cbRowA.val
                                            }
                                        }
                                        Text { text: I18n.t("designs.switches.checkbox_a", "Checkbox Option A"); color: Theme.text; font { pixelSize: 12; family: Theme.fontFamily } }
                                    }

                                    RowLayout {
                                        id: cbRowB; property bool val: false; spacing: 10
                                        Rectangle {
                                            width: 20; height: 20; radius: 6
                                            color: cbRowB.val
                                                ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.24)
                                                : "transparent"
                                            border.color: cbRowB.val
                                                ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.75)
                                                : Qt.hsva(Theme.muted.hsvHue, Theme.muted.hsvSaturation, Theme.muted.hsvValue, 0.40)
                                            border.width: 1.5
                                            scale: cbMouseB.pressed ? 0.90 : 1.0
                                            Behavior on color {
                                                enabled: !GamemodeService.gamemodeActive
                                                 ColorAnimation { duration: 120 } }
                                            Behavior on border.color {
                                                enabled: !GamemodeService.gamemodeActive
                                                 ColorAnimation { duration: 120 } }
                                            Behavior on scale {
                                                enabled: !GamemodeService.gamemodeActive
                                                 NumberAnimation { duration: 150; easing.type: Easing.OutBack } }

                                            Text {
                                                anchors.centerIn: parent
                                                text: "✓"
                                                color: Theme.accent
                                                font { family: Theme.fontFamily; pixelSize: 11; bold: true}
                                                scale: cbRowB.val ? 1.0 : 0.0
                                                Behavior on scale {
                                                    enabled: !GamemodeService.gamemodeActive
                                                     NumberAnimation { duration: 200; easing.type: Easing.OutBack } }
                                            }

                                            MouseArea {
                                                id: cbMouseB
                                                anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                                                onClicked: cbRowB.val = !cbRowB.val
                                            }
                                        }
                                        Text { text: I18n.t("designs.switches.checkbox_b", "Checkbox Option B"); color: Theme.text; font { pixelSize: 12; family: Theme.fontFamily } }
                                    }

                                    // Radios con Core Pop-Up Elástico
                                    RowLayout {
                                        spacing: 10
                                        Rectangle {
                                            width: 20; height: 20; radius: 10
                                            border.color: switchGrid.radioSel === 0
                                                ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.85)
                                                : Qt.hsva(Theme.muted.hsvHue, Theme.muted.hsvSaturation, Theme.muted.hsvValue, 0.45)
                                            border.width: 1.5
                                            color: "transparent"
                                            scale: rA.pressed ? 0.90 : 1.0
                                            Behavior on border.color {
                                                enabled: !GamemodeService.gamemodeActive
                                                 ColorAnimation { duration: 150 } }
                                            Behavior on scale {
                                                enabled: !GamemodeService.gamemodeActive
                                                 NumberAnimation { duration: 150 } }

                                            Rectangle {
                                                anchors.centerIn: parent
                                                width: 8; height: 8; radius: 4
                                                color: Theme.accent
                                                scale: switchGrid.radioSel === 0 ? 1.0 : 0.0
                                                Behavior on scale {
                                                    enabled: !GamemodeService.gamemodeActive
                                                     NumberAnimation { duration: 250; easing.type: Easing.OutBack } }
                                            }

                                            MouseArea {
                                                id: rA
                                                anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                                                onClicked: switchGrid.radioSel = 0
                                            }
                                        }
                                        Text { text: I18n.t("designs.switches.radio_x", "Radio Choice X"); color: Theme.text; font { pixelSize: 12; family: Theme.fontFamily } }
                                    }

                                    RowLayout {
                                        spacing: 10
                                        Rectangle {
                                            width: 20; height: 20; radius: 10
                                            border.color: switchGrid.radioSel === 1
                                                ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.85)
                                                : Qt.hsva(Theme.muted.hsvHue, Theme.muted.hsvSaturation, Theme.muted.hsvValue, 0.45)
                                            border.width: 1.5
                                            color: "transparent"
                                            scale: rB.pressed ? 0.90 : 1.0
                                            Behavior on border.color {
                                                enabled: !GamemodeService.gamemodeActive
                                                 ColorAnimation { duration: 150 } }
                                            Behavior on scale {
                                                enabled: !GamemodeService.gamemodeActive
                                                 NumberAnimation { duration: 150 } }

                                            Rectangle {
                                                anchors.centerIn: parent
                                                width: 8; height: 8; radius: 4
                                                color: Theme.accent
                                                scale: switchGrid.radioSel === 1 ? 1.0 : 0.0
                                                Behavior on scale {
                                                    enabled: !GamemodeService.gamemodeActive
                                                     NumberAnimation { duration: 250; easing.type: Easing.OutBack } }
                                            }

                                            MouseArea {
                                                id: rB
                                                anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                                                onClicked: switchGrid.radioSel = 1
                                            }
                                        }
                                        Text { text: I18n.t("designs.switches.radio_y", "Radio Choice Y"); color: Theme.text; font { pixelSize: 12; family: Theme.fontFamily } }
                                    }
                                }

                                SectionDivider { label: I18n.t("designs.sections.sliders", "SLIDERS & AUDIO TELEMETRY") }

                                ColumnLayout {
                                    Layout.fillWidth: true
                                    spacing: 12

                                    // Slider sin Lag en Arrastre
                                    ColumnLayout {
                                        Layout.fillWidth: true; spacing: 4
                                        property real sliderVal: 0.65
                                        RowLayout {
                                            Layout.fillWidth: true
                                            Text { text: I18n.t("designs.sliders.volume_v2", "System Volume"); color: Theme.muted; font { pixelSize: 11; family: Theme.fontFamily; bold: true } }
                                            Item { Layout.fillWidth: true }
                                            Text {
                                                text: Math.round(parent.parent.sliderVal * 100) + "%"
                                                color: Theme.accent
                                                font { pixelSize: 11; bold: true; family: Theme.fontFamily }
                                            }
                                        }
                                        Item {
                                            id: sliderTrack
                                            readonly property real vol: parent.sliderVal
                                            Layout.fillWidth: true
                                            Layout.preferredHeight: 6
                                            Layout.topMargin: 8; Layout.bottomMargin: 8

                                            Rectangle {
                                                anchors.fill: parent; radius: 3
                                                color: Qt.hsva(Theme.muted.hsvHue, Theme.muted.hsvSaturation, Theme.muted.hsvValue, 0.16)
                                            }

                                            Rectangle {
                                                width: Math.max(height, sliderTrack.vol * sliderTrack.width)
                                                height: parent.height; radius: 3
                                                color: Theme.accent
                                            }

                                            // Thumb con scale elástico en hover/arrastre, pero X libre de behaviors para evitar lag
                                            Rectangle {
                                                id: thumb
                                                z: 1
                                                width: 8; height: 18; radius: 4
                                                anchors.verticalCenter: parent.verticalCenter
                                                x: sliderTrack.vol * sliderTrack.width - 4
                                                color: Theme.color2
                                                scale: thumbDrag.active ? 1.3 : (hThumb.hovered ? 1.15 : 1.0)
                                                Behavior on scale {
                                                    enabled: !GamemodeService.gamemodeActive
                                                     NumberAnimation { duration: 120; easing.type: Easing.OutBack } }

                                                HoverHandler { id: hThumb }
                                                DragHandler {
                                                    id: thumbDrag
                                                    target: null
                                                    xAxis.enabled: true
                                                    yAxis.enabled: false
                                                    onCentroidChanged: {
                                                        if (active) {
                                                            var nx = Math.max(0, Math.min(sliderTrack.width, centroid.position.x + thumb.x + 4))
                                                            sliderTrack.parent.sliderVal = nx / sliderTrack.width
                                                        }
                                                    }
                                                }

                                                MouseArea {
                                                    anchors.fill: parent
                                                    acceptedButtons: Qt.NoButton
                                                    cursorShape: Qt.SizeHorCursor
                                                }
                                            }

                                            MouseArea {
                                                anchors.fill: parent
                                                cursorShape: Qt.PointingHandCursor
                                                onClicked: mouse => {
                                                    sliderTrack.parent.sliderVal = Math.max(0, Math.min(1, mouse.x / sliderTrack.width))
                                                }
                                            }
                                        }
                                    }

                                    // Barra de progreso con gradiente
                                    ColumnLayout {
                                        Layout.fillWidth: true; spacing: 4
                                        RowLayout {
                                            Layout.fillWidth: true
                                            Text { text: I18n.t("designs.sliders.download_v2", "Telemetry Asset Download"); color: Theme.muted; font { pixelSize: 11; family: Theme.fontFamily } }
                                            Item { Layout.fillWidth: true }
                                            Text { text: "82%"; color: Theme.success; font { pixelSize: 11; bold: true; family: Theme.fontFamily } }
                                        }
                                        Rectangle {
                                            Layout.fillWidth: true; height: 6; radius: 3
                                            color: Qt.hsva(Theme.muted.hsvHue, Theme.muted.hsvSaturation, Theme.muted.hsvValue, 0.16)
                                            Rectangle {
                                                width: parent.width * 0.82; height: parent.height; radius: 3
                                                gradient: Gradient {
                                                    orientation: Gradient.Horizontal
                                                    GradientStop { position: 0.0; color: Theme.accent }
                                                    GradientStop { position: 1.0; color: Theme.success }
                                                }
                                            }
                                        }
                                    }
                                }

                                Item { implicitHeight: 14 }
                            }
                        }

                        // ── TAB 2: VISUALS ──────────────────────────────────────
                        ScrollView {
                            id: viewVisuals
                            anchors.fill: parent
                            visible: opacity > 0
                            opacity: tabContainer.currentTab === 1 ? 1 : 0
                            clip: true

                            Behavior on opacity {
                                enabled: !GamemodeService.gamemodeActive
                                 NumberAnimation { duration: 180; easing.type: Easing.OutQuad } }

                            ColumnLayout {
                                width: viewVisuals.width - 12
                                spacing: 14

                                SectionDivider { label: I18n.t("designs.sections.typography", "ACCESSIBLE TYPOGRAPHY") }

                                ColumnLayout {
                                    Layout.fillWidth: true
                                    spacing: 8
                                    Text {
                                        text: I18n.t("designs.typography.sample_display", "Display Header Bold")
                                        color: Theme.text
                                        font { pixelSize: 22; bold: true; family: Theme.fontFamilyDisplay }
                                    }
                                    Text {
                                        text: I18n.t("designs.typography.sample_heading", "Section Category Header")
                                        color: Theme.text
                                        font { pixelSize: 15; bold: true; family: Theme.fontFamily }
                                    }
                                    Text {
                                        text: I18n.t("designs.typography.sample_body", "Standard interface body copy for user descriptions.")
                                        color: Theme.text
                                        font { pixelSize: 13; family: Theme.fontFamily }
                                    }
                                    Text {
                                        text: I18n.t("designs.typography.sample_caption", "Helper caption text with muted contrast.")
                                        color: Theme.muted
                                        font { pixelSize: 11; family: Theme.fontFamily }
                                    }
                                    
                                    // Código en bloque estilizado
                                    Rectangle {
                                        Layout.fillWidth: true; implicitHeight: 30; radius: 8
                                        color: Qt.hsva(Theme.surface.hsvHue,
                                                       Math.min(1, Theme.surface.hsvSaturation),
                                                       Math.min(1, Theme.surface.hsvValue + 0.09), 1)
                                        border.color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.06)
                                        border.width: 1
                                        Text {
                                            anchors { fill: parent; leftMargin: 12; rightMargin: 12 }
                                            verticalAlignment: Text.AlignVCenter
                                            text: I18n.t("designs.typography.sample_code", "qs-reload")
                                            color: Theme.accent
                                            font { pixelSize: 11; family: "Monospace" }
                                        }
                                    }
                                }

                                SectionDivider { label: I18n.t("designs.sections.pills", "STATUS PILLS & VISUAL INDICATORS") }

                                Flow {
                                    Layout.fillWidth: true; spacing: 8

                                    Repeater {
                                        model: [
                                            { labelKey: "designs.pills.active",    bg: 0.18, col: Theme.accent,  border: true },
                                            { labelKey: "designs.pills.stable",    bg: 0.18, col: Theme.success, border: false },
                                            { labelKey: "designs.pills.pending",   bg: 0.18, col: Theme.warning, border: false },
                                            { labelKey: "designs.pills.muted_lbl", bg: 0.14, col: Theme.muted,   border: false }
                                        ]
                                        delegate: Rectangle {
                                            implicitWidth:  pillTxt.implicitWidth + 18
                                            implicitHeight: 22; radius: 11
                                            color: Qt.hsva(modelData.col.hsvHue, modelData.col.hsvSaturation, modelData.col.hsvValue, modelData.bg)
                                            border.color: modelData.border ? Qt.hsva(modelData.col.hsvHue, modelData.col.hsvSaturation, modelData.col.hsvValue, 0.40) : "transparent"
                                            border.width: modelData.border ? 1 : 0
                                            Text {
                                                id: pillTxt; anchors.centerIn: parent; text: I18n.t(modelData.labelKey)
                                                color: modelData.col
                                                font { pixelSize: 10; bold: true; family: Theme.fontFamily }
                                            }
                                        }
                                    }
                                    
                                    // Notification badge
                                    Rectangle {
                                        width: 22; height: 22; radius: 11; color: Theme.warning
                                        Text {
                                            anchors.centerIn: parent; text: "5"
                                            color: Theme.surface
                                            font { pixelSize: 10; bold: true; family: Theme.fontFamily }
                                        }
                                    }
                                }

                                SectionDivider { label: I18n.t("designs.sections.cards", "HIERARCHICAL DEPTH CARDS") }

                                // Card de Nivel 1
                                Rectangle {
                                    Layout.fillWidth: true
                                    implicitHeight: outerCardCol.implicitHeight + 20; radius: 14
                                    color: Qt.hsva(Theme.surface.hsvHue, Math.min(1, Theme.surface.hsvSaturation), Math.min(1, Theme.surface.hsvValue + 0.03), 1)
                                    border.color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.08)
                                    border.width: 1

                                    ColumnLayout {
                                        id: outerCardCol
                                        anchors { fill: parent; margins: 12 }
                                        spacing: 10

                                        RowLayout {
                                            Layout.fillWidth: true; spacing: 8
                                            Image {
                                                width: 14; height: 14
                                                source: Theme.iconsPath + "folder.svg"; sourceSize: Qt.size(14, 14)
                                                layer.enabled: true
                                                layer.effect: MultiEffect { colorization: 1.0; colorizationColor: Theme.accent }
                                            }
                                            Text {
                                                text: I18n.t("designs.cards.tier_1", "First-Tier Nested Card"); color: Theme.text
                                                font { pixelSize: 12; bold: true; family: Theme.fontFamily }
                                            }
                                            Item { Layout.fillWidth: true }
                                            Rectangle {
                                                width: 16; height: 16; radius: 8; color: Theme.accent
 font.family: Theme.fontFamily
                                                Text { anchors.centerIn: parent; text: "1"; color: Theme.surface; font { pixelSize: 9; bold: true } }
                                            }
                                        }

                                        // Card de Nivel 2
                                        Rectangle {
                                            Layout.fillWidth: true
                                            implicitHeight: innerCardCol.implicitHeight + 16; radius: 10
                                            color: Qt.hsva(Theme.surface.hsvHue, Math.min(1, Theme.surface.hsvSaturation), Math.min(1, Theme.surface.hsvValue + 0.07), 1)
                                            border.color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.06)
                                            border.width: 1
                                            ColumnLayout {
                                                id: innerCardCol
                                                anchors { fill: parent; margins: 10 }
                                                spacing: 4
                                                Text {
                                                    text: I18n.t("designs.cards.tier_2", "Second-Tier Embedded Box"); color: Theme.accent
                                                    font { pixelSize: 10; bold: true; family: Theme.fontFamily; capitalization: Font.AllUppercase; letterSpacing: 0.8 }
                                                }
                                                Text {
                                                    Layout.fillWidth: true
                                                    text: I18n.t("designs.cards.tier_2_body", "Demonstrating physical layering and shadow elevation hierarchy.")
                                                    color: Theme.muted
                                                    font { pixelSize: 11; family: Theme.fontFamily }
                                                    wrapMode: Text.WordWrap
                                                }
                                            }
                                        }
                                    }
                                }

                                SectionDivider { label: I18n.t("designs.sections.palette", "SEMANTIC COLOR SYSTEM") }

                                Flow {
                                    Layout.fillWidth: true; spacing: 10
                                    Repeater {
                                        model: [
                                            { col: Theme.accent,   lbl: "accent"   },
                                            { col: Theme.success,  lbl: "success"  },
                                            { col: Theme.warning,  lbl: "warning"  },
                                            { col: Theme.muted,    lbl: "muted"    },
                                            { col: Theme.text,     lbl: "text"     },
                                            { col: Theme.color4,   lbl: "color4"   },
                                            { col: Theme.color5,   lbl: "color5"   },
                                            { col: Qt.hsva(Theme.surface.hsvHue, Math.min(1, Theme.surface.hsvSaturation), Math.min(1, Theme.surface.hsvValue + 0.12), 1), lbl: "surface+" }
                                        ]
                                        delegate: ColumnLayout {
                                            spacing: 4
                                            Rectangle {
                                                width: 46; height: 46; radius: 10; color: modelData.col
                                                border.color: Qt.rgba(1, 1, 1, 0.12); border.width: 1
                                                layer.enabled: true
                                                layer.effect: MultiEffect {
                                                    shadowEnabled: true; shadowColor: "#40000000"
                                                    shadowBlur: 0.4; shadowVerticalOffset: 3
                                                }
                                            }
                                            Text {
                                                Layout.alignment: Qt.AlignHCenter
                                                text: modelData.lbl; color: Theme.muted
                                                font { pixelSize: 9; capitalization: Font.AllUppercase; letterSpacing: 0.5; family: Theme.fontFamily }
                                            }
                                        }
                                    }
                                }

                                Item { implicitHeight: 14 }
                            }
                        }

                        // ── TAB 3: FEEDBACK ─────────────────────────────────────
                        ScrollView {
                            id: viewFeedback
                            anchors.fill: parent
                            visible: opacity > 0
                            opacity: tabContainer.currentTab === 2 ? 1 : 0
                            clip: true

                            Behavior on opacity {
                                enabled: !GamemodeService.gamemodeActive
                                 NumberAnimation { duration: 180; easing.type: Easing.OutQuad } }

                            ColumnLayout {
                                width: viewFeedback.width - 12
                                spacing: 14

                                SectionDivider { label: I18n.t("designs.sections.inputs", "FORM FIELDS & INPUT STATES") }

                                ColumnLayout {
                                    Layout.fillWidth: true; spacing: 12

                                    // Input de búsqueda con Clear y Focus Glow
                                    Rectangle {
                                        Layout.fillWidth: true; implicitHeight: 36; radius: 10
                                        color: Qt.hsva(Theme.surface.hsvHue,
                                                       Math.min(1, Theme.surface.hsvSaturation),
                                                       Math.min(1, Theme.surface.hsvValue + 0.04), 1)
                                        border.color: searchF.activeFocus
                                            ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.65)
                                            : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.12)
                                        border.width: 1
                                        Behavior on border.color {
                                            enabled: !GamemodeService.gamemodeActive
                                             ColorAnimation { duration: 150 } }

                                        RowLayout {
                                            anchors { fill: parent; leftMargin: 10; rightMargin: 8 }
                                            spacing: 8
                                            Image {
                                                width: 14; height: 14
                                                source: Theme.iconsPath + "search.svg"; sourceSize: Qt.size(14, 14)
                                                layer.enabled: true
                                                layer.effect: MultiEffect { colorization: 1.0; colorizationColor: Theme.muted }
                                            }
                                            Item {
                                                Layout.fillWidth: true; implicitHeight: 20
                                                Text {
                                                    visible: !searchF.activeFocus && searchF.text === ""
                                                    text: I18n.t("designs.inputs.search_placeholder_v2", "Search system configuration..."); color: Theme.muted
                                                    font { pixelSize: 12; family: Theme.fontFamily }
                                                    anchors.verticalCenter: parent.verticalCenter
                                                }
                                                TextInput {
                                                    MouseArea {
                                                        anchors.fill: parent
                                                        acceptedButtons: Qt.RightButton
                                                        onClicked: (mouse) => {
                                                            if (mouse.button === Qt.RightButton) {
                                                                sharedContextMenu.open(parent)
                                                            }
                                                        }
                                                    }
                                                    selectionColor: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.35)
                                                    selectedTextColor: Theme.text
                                                    id: searchF
                                                    anchors.fill: parent
                                                    verticalAlignment: TextInput.AlignVCenter
                                                    color: Theme.text
                                                    font { pixelSize: 12; family: Theme.fontFamily }
                                                    clip: true
                                                    Keys.onEscapePressed: text = ""
                                                    cursorDelegate: Component {
                                                        Rectangle {
                                                            width: 2.5; radius: 1.25
                                                            color: Theme.accent
                                                        }
                                                    }
                                                }
                                            }
                                            // Botón X Clear
                                            Rectangle {
                                                visible: searchF.text !== ""
                                                width: 18; height: 18; radius: 9
                                                color: xHov.containsMouse
                                                    ? Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.15)
                                                    : "transparent"
                                                HoverHandler { id: xHov }
                                                Text {
                                                    font.family: Theme.fontFamily
                                                    anchors.centerIn: parent
                                                    text: "✕"
                                                    color: Theme.muted
                                                    font.pixelSize: 10
                                                }
                                                MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: searchF.text = "" }
                                            }
                                        }
                                    }

                                    // Input clásico con Label
                                    ColumnLayout {
                                        Layout.fillWidth: true; spacing: 4
                                        Text {
                                            text: I18n.t("designs.inputs.admin_label", "Administrator Identity")
                                            color: Theme.muted
                                            font { pixelSize: 9; family: Theme.fontFamily; capitalization: Font.AllUppercase; letterSpacing: 0.8; bold: true }
                                        }
                                        Rectangle {
                                            Layout.fillWidth: true; implicitHeight: 36; radius: 10
                                            color: Qt.hsva(Theme.surface.hsvHue,
                                                           Math.min(1, Theme.surface.hsvSaturation),
                                                           Math.min(1, Theme.surface.hsvValue + 0.04), 1)
                                            border.color: simpleF.activeFocus
                                                ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.65)
                                                : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.12)
                                            border.width: 1
                                            Behavior on border.color {
                                                enabled: !GamemodeService.gamemodeActive
                                                 ColorAnimation { duration: 150 } }
                                            TextInput {
                                                MouseArea {
                                                    anchors.fill: parent
                                                    acceptedButtons: Qt.RightButton
                                                    onClicked: (mouse) => {
                                                        if (mouse.button === Qt.RightButton) {
                                                            sharedContextMenu.open(parent)
                                                        }
                                                    }
                                                }
                                                id: simpleF
                                                anchors { fill: parent; leftMargin: 10; rightMargin: 10 }
                                                verticalAlignment: TextInput.AlignVCenter
                                                color: Theme.text; text: I18n.t("designs.inputs.name_sample", "Tomas")
                                                font { pixelSize: 12; family: Theme.fontFamily }
                                                clip: true
                                                selectionColor: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.35)
                                                selectedTextColor: Theme.text
                                                cursorDelegate: Component {
                                                    Rectangle { width: 2.5; radius: 1.25; color: Theme.accent }
                                                }
                                            }
                                        }
                                    }
                                }

                                SectionDivider { label: I18n.t("designs.sections.banners", "ACCESSIBLE NOTIFICATION BANNERS") }

                                ColumnLayout {
                                    Layout.fillWidth: true; spacing: 8

                                    // Banner de Éxito
                                    Rectangle {
                                        Layout.fillWidth: true
                                        implicitHeight: rowSuccess.implicitHeight + 16; radius: 10
                                        color: Qt.hsva(Theme.success.hsvHue, Theme.success.hsvSaturation, Theme.success.hsvValue, 0.12)
                                        border.color: Qt.hsva(Theme.success.hsvHue, Theme.success.hsvSaturation, Theme.success.hsvValue, 0.35); border.width: 1
                                        RowLayout {
                                            id: rowSuccess
                                            anchors { fill: parent; margins: 10 }
                                            spacing: 10
 font.family: Theme.fontFamily
                                            Text { text: "✓"; color: Theme.success; font { pixelSize: 15; bold: true } }
                                            Text {
                                                Layout.fillWidth: true; text: I18n.t("designs.banners.success_v2", "Task completed successfully. All telemetry packets verified.")
                                                color: Theme.success
                                                font { pixelSize: 11; family: Theme.fontFamily; bold: true }
                                                wrapMode: Text.WordWrap
                                            }
                                        }
                                    }

                                    // Banner de Error
                                    Rectangle {
                                        Layout.fillWidth: true
                                        implicitHeight: rowError.implicitHeight + 16; radius: 10
                                        color: Qt.hsva(Theme.color9.hsvHue, Theme.color9.hsvSaturation, Theme.color9.hsvValue, 0.12)
                                        border.color: Qt.hsva(Theme.color9.hsvHue, Theme.color9.hsvSaturation, Theme.color9.hsvValue, 0.35); border.width: 1
                                        RowLayout {
                                            id: rowError
                                            anchors { fill: parent; margins: 10 }
                                            spacing: 10
                                            Image {
                                                width: 14; height: 14; source: Theme.iconsPath + "error.svg"; sourceSize: Qt.size(14, 14)
                                                layer.enabled: true; layer.effect: MultiEffect { colorization: 1.0; colorizationColor: Theme.color9 }
                                            }
                                            Text {
                                                Layout.fillWidth: true; text: I18n.t("designs.banners.error_v2", "Connection failure: system telemetry endpoint unreachable.")
                                                color: Theme.color9
                                                font { pixelSize: 11; family: Theme.fontFamily; bold: true }
                                                wrapMode: Text.WordWrap
                                            }
                                        }
                                    }
                                }

                                SectionDivider { label: I18n.t("designs.sections.empty", "EMPTY ILLUSTRATIVE STATES") }

                                Rectangle {
                                    Layout.fillWidth: true; implicitHeight: emptyCol.implicitHeight + 24; radius: 12
                                    color: Qt.hsva(Theme.surface.hsvHue, Math.min(1, Theme.surface.hsvSaturation), Math.min(1, Theme.surface.hsvValue + 0.02), 1)
                                    border.color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.06); border.width: 1

                                    ColumnLayout {
                                        id: emptyCol; anchors.centerIn: parent; spacing: 6
                                        Image {
                                            Layout.alignment: Qt.AlignHCenter
                                            width: 28; height: 28
                                            source: Theme.iconsPath + "search.svg"; sourceSize: Qt.size(28, 28)
                                            opacity: 0.30
                                            layer.enabled: true
                                            layer.effect: MultiEffect { colorization: 1.0; colorizationColor: Theme.muted }
                                        }
                                        Text {
                                            Layout.alignment: Qt.AlignHCenter
                                            text: I18n.t("designs.empty.title_v2", "No Items Registered")
                                            color: Theme.muted; opacity: 0.85
                                            font { pixelSize: 12; bold: true; family: Theme.fontFamily }
                                        }
                                        Text {
                                            Layout.alignment: Qt.AlignHCenter
                                            text: I18n.t("designs.empty.hint_v2", "Adjust search filter parameters to fetch database entries.")
                                            color: Theme.muted; opacity: 0.60
                                            font { pixelSize: 10; family: Theme.fontFamily }
                                        }
                                    }
                                }

                                Item { implicitHeight: 14 }
                            }
                        }

                        // ── TAB 4: ANALYTICS (TELEMETRY CHARTS) ──────────────────
                        Item {
                            id: viewCharts
                            anchors.fill: parent
                            visible: opacity > 0
                            opacity: tabContainer.currentTab === 3 ? 1 : 0

                            Behavior on opacity {
                                enabled: !GamemodeService.gamemodeActive
                                 NumberAnimation { duration: 180; easing.type: Easing.OutQuad } }

                            ColumnLayout {
                                anchors.fill: parent
                                spacing: 10

                                SectionDivider { label: I18n.t("designs.sections.charts", "INTERACTIVE REAL-TIME TELEMETRY") }

                                // Tarjeta de Telemetría
                                Rectangle {
                                    Layout.fillWidth: true
                                    Layout.fillHeight: true
                                    radius: 14
                                    color: Qt.hsva(Theme.surface.hsvHue, Math.min(1, Theme.surface.hsvSaturation), Math.min(1, Theme.surface.hsvValue + 0.02), 1)
                                    border.color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.08)
                                    border.width: 1

                                    ColumnLayout {
                                        anchors.fill: parent
                                        anchors.margins: 14
                                        spacing: 12

                                        // Métricas de Cabecera
                                        RowLayout {
                                            Layout.fillWidth: true
                                            spacing: 16

                                            ColumnLayout {
                                                spacing: 2
                                                Text { text: I18n.t("designs.charts.cpu_label", "CPU TELEMETRY"); color: Theme.muted; font { pixelSize: 9; bold: true; family: Theme.fontFamily; letterSpacing: 0.5 } }
                                                RowLayout {
                                                    spacing: 4
                                                    Text { text: Math.round(telemetryTimer.currentCPU) + "%"; color: Theme.accent; font { pixelSize: 20; bold: true; family: Theme.fontFamilyDisplay } }
                                                    Text { text: I18n.t("designs.charts.cpu_unit", "load"); color: Theme.muted; font { pixelSize: 10; family: Theme.fontFamily } }
                                                }
                                            }

                                            Rectangle { width: 1; height: 32; color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.12) }

                                            ColumnLayout {
                                                spacing: 2
                                                Text { text: I18n.t("designs.charts.temp_label", "SYS TEMPERATURE"); color: Theme.muted; font { pixelSize: 9; bold: true; family: Theme.fontFamily; letterSpacing: 0.5 } }
                                                RowLayout {
                                                    spacing: 4
                                                    Text { text: I18n.t("designs.charts.temp_value", "47.2°C"); color: Theme.success; font { pixelSize: 20; bold: true; family: Theme.fontFamilyDisplay } }
                                                    Text { text: I18n.t("designs.charts.temp_unit", "stable"); color: Theme.muted; font { pixelSize: 10; family: Theme.fontFamily } }
                                                }
                                            }
                                        }

                                        // Lienzo de Gráfico Canvas
                                        Item {
                                            id: chartArea
                                            Layout.fillWidth: true
                                            Layout.fillHeight: true

                                            property var dataPoints: [42, 48, 40, 52, 58, 48, 62, 55, 68, 72, 60, 50, 48, 55, 62, 70, 78, 68, 72, 85]
                                            property int hoverIndex: -1

                                            // Actualizar Datos de Telemetría Dinámicamente
                                            Timer {
                                                id: telemetryTimer
                                                interval: 1000
                                                running: tabContainer.currentTab === 3
                                                repeat: true
                                                property real currentCPU: 58

                                                onTriggered: {
                                                    var rawCPU = 40 + Math.random() * 45
                                                    currentCPU = 0.7 * currentCPU + 0.3 * rawCPU // Suavizado
                                                    
                                                    // Desplazar puntos
                                                    var pts = chartArea.dataPoints
                                                    pts.shift()
                                                    pts.push(Math.round(currentCPU))
                                                    chartArea.dataPoints = pts
                                                    canvas.requestPaint()
                                                }
                                            }

                                            Canvas {
                                                id: canvas
                                                anchors.fill: parent
                                                onPaint: {
                                                    var ctx = getContext("2d")
                                                    ctx.clearRect(0, 0, width, height)

                                                    var pts = chartArea.dataPoints
                                                    var maxVal = 100
                                                    var stepX = width / (pts.length - 1)

                                                    // ── Dibujar Guías de Rejilla Horizontales ──
                                                    ctx.strokeStyle = Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.06)
                                                    ctx.lineWidth = 1
                                                    for (var g = 0.25; g < 1.0; g += 0.25) {
                                                        var gy = height * (1 - g)
                                                        ctx.beginPath()
                                                        ctx.moveTo(0, gy)
                                                        ctx.lineTo(width, gy)
                                                        ctx.stroke()
                                                    }

                                                    // ── Relleno de Área Degradada Bajo la Línea ──
                                                    var grad = ctx.createLinearGradient(0, 0, 0, height)
                                                    grad.addColorStop(0, Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.22))
                                                    grad.addColorStop(1, "transparent")
                                                    
                                                    ctx.beginPath()
                                                    ctx.moveTo(0, height)
                                                    for (var i = 0; i < pts.length; i++) {
                                                        var px = i * stepX
                                                        var py = height - (pts[i] / maxVal) * height * 0.85 - 5
                                                        ctx.lineTo(px, py)
                                                    }
                                                    ctx.lineTo(width, height)
                                                    ctx.closePath()
                                                    ctx.fillStyle = grad
                                                    ctx.fill()

                                                    // ── Dibujar Línea de Gráfico Principal ──
                                                    ctx.strokeStyle = Theme.accent
                                                    ctx.lineWidth = 2.5
                                                    ctx.beginPath()
                                                    for (var j = 0; j < pts.length; j++) {
                                                        var lx = j * stepX
                                                        var ly = height - (pts[j] / maxVal) * height * 0.85 - 5
                                                        if (j === 0) ctx.moveTo(lx, ly)
                                                        else ctx.lineTo(lx, ly)
                                                    }
                                                    ctx.stroke()

                                                    // ── Dibujar Proyección en Hover ──
                                                    if (chartArea.hoverIndex >= 0 && chartArea.hoverIndex < pts.length) {
                                                        var hx = chartArea.hoverIndex * stepX
                                                        var hy = height - (pts[chartArea.hoverIndex] / maxVal) * height * 0.85 - 5

                                                        // Línea guía vertical
                                                        ctx.strokeStyle = Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.20)
                                                        ctx.lineWidth = 1
                                                        ctx.beginPath()
                                                        ctx.moveTo(hx, 0)
                                                        ctx.lineTo(hx, height)
                                                        ctx.stroke()

                                                        // Círculo exterior brillante
                                                        ctx.fillStyle = Theme.accent
                                                        ctx.beginPath()
                                                        ctx.arc(hx, hy, 6, 0, 2 * Math.PI)
                                                        ctx.fill()

                                                        // Círculo interior blanco
                                                        ctx.fillStyle = Theme.text
                                                        ctx.beginPath()
                                                        ctx.arc(hx, hy, 3, 0, 2 * Math.PI)
                                                        ctx.fill()
                                                    }
                                                }
                                            }

                                            // Área interactiva de rastreo de cursor sobre el gráfico
                                            MouseArea {
                                                anchors.fill: parent
                                                hoverEnabled: true
                                                onPositionChanged: mouse => {
                                                    var pts = chartArea.dataPoints
                                                    var stepX = width / (pts.length - 1)
                                                    var rawIdx = Math.round(mouse.x / stepX)
                                                    var idx = Math.max(0, Math.min(pts.length - 1, rawIdx))
                                                    
                                                    if (chartArea.hoverIndex !== idx) {
                                                        chartArea.hoverIndex = idx
                                                        canvas.requestPaint()
                                                    }

                                                    // Mostrar Tooltip dinámico con la métrica
                                                    var hx = idx * stepX
                                                    var hy = height - (pts[idx] / 100) * height * 0.85 - 5
                                                    var mappedPos = chartArea.mapToItem(root, hx, hy)
                                                    root.showMouseTip(I18n.t("designs.charts.tooltip_load", "Load") + ": " + pts[idx] + "%", mappedPos.x, mappedPos.y)
                                                }
                                                onExited: {
                                                    chartArea.hoverIndex = -1
                                                    canvas.requestPaint()
                                                    root.hideTip()
                                                }
                                            }
                                        }

                                        // Etiquetas de Eje de Tiempo
                                        RowLayout {
                                            Layout.fillWidth: true
                                            Text { text: I18n.t("designs.charts.time_20s", "20s ago"); color: Theme.muted; font { pixelSize: 9; family: "Monospace" } }
                                            Item { Layout.fillWidth: true }
                                            Text { text: I18n.t("designs.charts.time_10s", "10s ago"); color: Theme.muted; font { pixelSize: 9; family: "Monospace" } }
                                            Item { Layout.fillWidth: true }
                                            Text { text: I18n.t("designs.charts.time_now", "Real-time"); color: Theme.accent; font { pixelSize: 9; bold: true; family: "Monospace" } }
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }

            // ── Tooltip Global de UI Premium (z: 9999) ──────────────────
            Item {
                id: globalTip
                z: 9999
                opacity: root._tipActive && root._tipText !== "" ? 1.0 : 0.0
                visible: opacity > 0
                
                // Animación elástica de fade-in y zoom-in (Escala elástica)
                scale: root._tipActive ? 1.0 : 0.75
                Behavior on scale {
                    enabled: !GamemodeService.gamemodeActive
                     NumberAnimation { duration: 180; easing.type: Easing.OutBack } }
                Behavior on opacity {
                    enabled: !GamemodeService.gamemodeActive
                     NumberAnimation { duration: 120; easing.type: Easing.OutCubic } }

                x: root.currentX - width / 2
                y: root.currentY - height - 10
                width:  _tipBg.width
                height: _tipBg.height

                Rectangle {
                    id: _tipBg
                    width:  _tipTxt.implicitWidth + 16
                    height: _tipTxt.implicitHeight + 10
                    radius: 8
                    color:  Qt.hsva(Theme.surface.hsvHue, Math.min(1, Theme.surface.hsvSaturation), Math.min(1, Theme.surface.hsvValue + 0.15), 0.96)
                    border.color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.16)
                    border.width: 1
                    layer.enabled: true
                    layer.effect: MultiEffect {
                        shadowEnabled: true; shadowColor: "#90000000"
                        shadowBlur: 0.6; shadowVerticalOffset: 6
                    }
                    Text {
                        id: _tipTxt; anchors.centerIn: parent
                        text: root._tipText; color: Theme.text
                        font { pixelSize: 11; family: Theme.fontFamily; bold: true }
                    }
                }
            }
        }
    }

    ContextMenu {
        id: sharedContextMenu
    }
}
