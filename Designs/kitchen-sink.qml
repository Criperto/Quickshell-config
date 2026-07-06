// ════════════════════════════════════════════════════════════════════════════
// kitchen-sink.qml — Referencia visual completa del design system
//
// REGLAS GENERALES DEL DESIGN SYSTEM:
//   • Todos los colores vienen de Theme (pywal); nunca hardcodear colores.
//   • Usar aliases semánticos: accent, success, warning, muted, text, surface.
//     Solo usar colorN directamente para casos sin semántica clara (color4, color5, color9).
//   • Transparencia siempre con Qt.hsva(color.hsvHue, color.hsvSaturation,
//     color.hsvValue, alpha) — nunca Qt.rgba ni strings hex con alpha.
//   • Fuente principal: Theme.fontFamily ("Google Sans")
//     Display/títulos grandes: Theme.fontFamilyDisplay ("Google Sans Display")
//     Código/mono: "Monospace"
//   • Iconos: Theme.iconsPath + "nombre.svg", siempre colorizados vía MultiEffect.
//   • Animaciones: ColorAnimation 100-150ms para colores, NumberAnimation
//     con Easing.OutCubic para posición/tamaño.
//
// MODO VENTANA: ventana XDG flotante normal (no layer-shell).
//   • Toggle vía shortcut: si no existe → abre; si existe en mismo WS → cierra;
//     si existe en otro WS → hl.dsp.window.move + hl.dsp.focus al WS activo.
//   • Una sola instancia (lockfile PID-aware).
//   • float: window rule "qs_windows" en windows.lua lo maneja globalmente.
//   • alwaysontop + centrado: Hyprland.dispatch() con formato Lua tras mapeo.
//   • Requiere: hyprctl, jq.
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

    // REGLA — Identidad de la ventana:
    //   • lockFile en /dev/shm: rápido, se borra al reiniciar.
    //   • winTitle: usado por hyprctl para identificar la ventana.
    readonly property string lockFile: {
        var runtimeDir = Quickshell.env("XDG_RUNTIME_DIR");
        if (runtimeDir) return runtimeDir + "/qs-kitchen-sink.lock";
        var user = Quickshell.env("USER") || "user";
        return "/dev/shm/qs-kitchen-sink-" + user + ".lock";
    }
    readonly property string winTitle: "qs-kitchen-sink"
    readonly property int    cardW:    500
    readonly property int    cardH:    700

    // REGLA — SectionDivider: separador estándar entre secciones.
    // Estructura: línea 1px (10% opacidad) — label uppercase 9px muted — línea 1px.
    // letterSpacing: 1.5 para labels de sección, Font.AllUppercase siempre.
    component SectionDivider: RowLayout {
        required property string label
        Layout.fillWidth: true
        Layout.topMargin: 8
        Layout.bottomMargin: 2
        spacing: 8
        Rectangle {
            Layout.fillWidth: true; height: 1
            color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.10)
        }
        Text {
            text: label
            color: Theme.muted
            font { pixelSize: 9; family: Theme.fontFamily; capitalization: Font.AllUppercase; letterSpacing: 1.5 }
        }
        Rectangle {
            Layout.fillWidth: true; height: 1
            color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.10)
        }
    }

    // LOGICA DE VENTANA: Lock + toggle/move logic:
    //   1. Lee PID del lockfile. Si vivo (kill -0) → instancia ya corriendo.
    //   2. Busca su ventana en hyprctl clients por PID.
    //   3a. Ventana NO encontrada → proceso zombie (Quickshell vivo pero sin ventana,
    //       pasa cuando Hyprland cierra con SUPER+W y Qt no auto-quit).
    //       → kill zombie, escribir nuevo PID, echo "new" (arrancar ventana fresca).
    //   3b. Ventana en WS activo → SIGTERM (toggle off). echo "exists".
    //   3c. Ventana en otro WS → move + focus. echo "exists".
    //   4. Sin lock o PID muerto → escribir PID, echo "new".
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
        // LOGICA DE VENTANA: La ventana NO se muestra hasta que lockCheck confirma "new".
        // Si confirma "exists", Qt.quit antes de mapear la surface — así no parpadea
        // una ventana nueva en el WS activo cuando solo había que mover la existente.
        stdout: SplitParser {
            onRead: line => {
                const t = line.trim()
                if (t === "exists") Qt.quit()
                else if (t === "new") win.visible = true
            }
        }
    }

    // LOGICA DE VENTANA: Limpieza explícita (Escape): borra lockfile y mata el proceso.
    Process {
        id: lockRemove
        command: ["/bin/sh", "-c", "rm -f '" + lockFile + "'"]
        running: false
        onRunningChanged: if (!running) Qt.quit()
    }

    // LOGICA DE VENTANA: Aplicar flags Hyprland tras el mapeo de la ventana (QML puro, sin shell):
    //   • Polling vía Timer (100ms × 10 intentos) esperando que la ventana aparezca
    //     en Hyprland.toplevels, buscada por título.
    //   • float ya lo maneja la window rule "qs_windows" en windows.lua.
    //   • alwaysontop: hl.dsp.window.alwaysontop (Lua dispatch format).
    //   • center: hl.dsp.window.move con coordenadas calculadas desde Hyprland.focusedMonitor.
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

    // LOGICA DE VENTANA: Ventana XDG flotante (no layer-shell):
    //   • FloatingWindow = ventana cliente normal (xdg_toplevel).
    //   • title fijo para que hyprctl pueda matchearla por título si hace falta.
    //   • color: "transparent" para que el radius del card se vea (Hyprland respeta alpha).
    //   • visible: false al inicio — solo true cuando lockCheck confirma "new"
    //     (evita el flash de una ventana nueva cuando se va a mover una existente).
    //   • applyHyprFlags se dispara cuando la ventana se vuelve visible.
    FloatingWindow {
        id: win
        title:          shellRoot.winTitle
        implicitWidth:  shellRoot.cardW
        implicitHeight: shellRoot.cardH
        minimumSize:    Qt.size(shellRoot.cardW, shellRoot.cardH)
        color:          "transparent"
        visible:        false

        onVisibleChanged: if (visible) { applyTimer.tries = 0; applyTimer.running = true }

        // ── Contenedor raíz ───────────────────────────────────────────────
        Item {
            id: root
            anchors.fill: parent
            focus: true
            // LOGICA DE VENTANA: Cierre con Escape — el item raíz captura teclado vía focus: true.
            Keys.onEscapePressed: lockRemove.running = true

            // ── Estado global del tooltip ─────────────────────────────────
            // showFixedTip/showMouseTip: cancelan el hide pendiente y actualizan
            // posición+texto inmediatamente (patrón Overview: sin fade-out/fade-in
            // al mover entre elementos con tooltip).
            // hideTip: inicia timer de 120ms antes de ocultar; si llega un nuevo
            // show antes de que dispare, el timer se cancela → transición suave.
            property string _tipText:   ""
            property real   _tipX:      0
            property real   _tipY:      0
            property bool   _tipActive: false

            Timer {
                id: _tipHideTimer
                interval: 120; repeat: false
                onTriggered: root._tipActive = false
            }

            function showFixedTip(text, px, py) {
                _tipHideTimer.stop()
                _tipText = text; _tipX = px; _tipY = py; _tipActive = true
            }
            function showMouseTip(text, px, py) {
                _tipHideTimer.stop()
                _tipText = text; _tipX = px; _tipY = py; _tipActive = true
            }
            function hideTip() { _tipHideTimer.restart() }

            // ── Card background ───────────────────────────────────────────
            // REGLA — Fondo de card: surface + 0.06 value, alpha 0.92.
            // La ligera elevación de value crea separación del fondo de pantalla
            // sin romper la paleta pywal. Alpha 0.92 da sensación de material.
            Rectangle {
                anchors.fill: parent
                radius: 0
                color: Qt.hsva(Theme.surface.hsvHue,
                               Math.min(1, Theme.surface.hsvSaturation),
                               Math.min(1, Theme.surface.hsvValue + 0.06),
                               GamemodeService.gamemodeActive ? 1.0 : 0.90)
                layer.enabled: true
                // REGLA — Sombra estándar: shadowBlur 0.7, offset vertical 10,
                // color #B0000000 (opacidad ~69%). Igual en mixer, bluetooth, emoji_picker.
                layer.effect: MultiEffect {
                    shadowEnabled: true; shadowColor: "#B0000000"
                    shadowBlur: 0.7; shadowVerticalOffset: 10; shadowHorizontalOffset: 0
                }
            }

            // REGLA — ClippingRectangle (Quickshell.Widgets): recorta todos los hijos
            // al radius 20 del card, igual que NotificationApplet.qml (morphBg).
            // clip:true recorta al bounding box (ignora radius); layer.enabled tampoco
            // clipea hijos animados correctamente. ClippingRectangle es la solución.
            // El borde de 1px queda DENTRO para que las esquinas sean redondeadas.
            ClippingRectangle {
                anchors.fill: parent; radius: 0; color: "transparent"

                // ── Scrollable content ────────────────────────────────────────
                // REGLA — Sin drag strip. topMargin=14 igual a left/bottom.
                // clip:false — el ClippingRectangle padre ya clipa el contenido.
                // WheelHandler custom reemplaza wheel nativo: directo sobre contentY,
                // sin física de Qt → rueda libre (Basilisk v3) se siente como drag táctil.
                Flickable {
                    id: mainFlick
                    anchors {
                        fill: parent
                        topMargin:    14
                        leftMargin:   14
                        rightMargin:  5
                        bottomMargin: 14
                    }
                    clip: false
                    contentHeight: flickContent.implicitHeight
                    contentWidth:  width
                    flickDeceleration: 600
                    maximumFlickVelocity: 8000

                    WheelHandler {
                        acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
                        target: null
                        onWheel: event => {
                            var dy = -event.angleDelta.y * 0.5
                            mainFlick.contentY = Math.max(0, Math.min(
                                mainFlick.contentHeight - mainFlick.height,
                                mainFlick.contentY + dy
                            ))
                        }
                    }

                // REGLA — ScrollBar custom: contentItem Rectangle, implicitWidth 4px,
                // radius 2, color accent 45% opacidad. Sin fondo visible.
                // visible: size < 1 oculta la bar cuando contenido cabe en viewport.
                ScrollBar.vertical: ScrollBar {
                    id: ksScrollBar
                    policy: ScrollBar.AsNeeded
                    visible: size < 1.0
                    contentItem: Rectangle {
                        implicitWidth: 4; radius: 2
                        color: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.45)
                    }
                }

                ColumnLayout {
                    id: flickContent
                    // REGLA — width: parent.width - 12 para dejar gap entre contenido
                    // y scrollbar. El scrollbar flota sobre el Flickable; sin este margen
                    // el contenido quedaría tapado por la barra.
                    width: parent.width - 12
                    spacing: 6

                    Component.onCompleted: Qt.callLater(function() { root.forceActiveFocus() })

                    // ── Header ────────────────────────────────────────────
                    RowLayout {
                        Layout.fillWidth: true
                        Layout.topMargin: 10
                        spacing: 8
                        Text {
                            font.family: Theme.fontFamilyDisplay
                            text: "🎨"
                            font.pixelSize: 22
                        }
                        Text {
                            text: I18n.t("designs.title")
                            color: Theme.text
                            font { pixelSize: 16; bold: true; family: Theme.fontFamilyDisplay }
                        }
                        Item { Layout.fillWidth: true }
                    }

                    // ════════════════════════════════════════════════════
                    // 1 — TIPOGRAFÍA
                    // ════════════════════════════════════════════════════
                    SectionDivider { label: I18n.t("designs.sections.typography") }

                    // REGLA — Escala tipográfica:
                    //   22px bold Display  → títulos de ventana / hero text
                    //   16px bold          → encabezados de sección
                    //   13px normal        → cuerpo principal
                    //   12px normal muted  → texto secundario / subtítulos
                    //   10px uppercase     → labels de categoría (letterSpacing 1.5)
                    //   11px mono accent   → código inline, con fondo surface+0.10
                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 5
                        Text {
                            text: I18n.t("designs.typography.display")
                            color: Theme.text
                            font { pixelSize: 22; bold: true; family: Theme.fontFamilyDisplay }
                        }
                        Text {
                            text: I18n.t("designs.typography.heading")
                            color: Theme.text
                            font { pixelSize: 16; bold: true; family: Theme.fontFamily }
                        }
                        Text {
                            text: I18n.t("designs.typography.body")
                            color: Theme.text
                            font { pixelSize: 13; family: Theme.fontFamily }
                        }
                        Text {
                            text: I18n.t("designs.typography.secondary")
                            color: Theme.muted
                            font { pixelSize: 12; family: Theme.fontFamily }
                        }
                        Text {
                            text: I18n.t("designs.typography.caption")
                            color: Theme.muted
                            font { pixelSize: 10; capitalization: Font.AllUppercase; letterSpacing: 1.5; family: Theme.fontFamily }
                        }
                        // REGLA — Código inline: fondo surface+0.10, texto accent,
                        // padding horizontal 10px, radius 6.
                        Rectangle {
                            Layout.fillWidth: true; implicitHeight: 28; radius: 6
                            color: Qt.hsva(Theme.surface.hsvHue,
                                           Math.min(1, Theme.surface.hsvSaturation),
                                           Math.min(1, Theme.surface.hsvValue + 0.10), 1)
                            Text {
                                anchors { fill: parent; leftMargin: 10; rightMargin: 10 }
                                verticalAlignment: Text.AlignVCenter
                                text: I18n.t("designs.typography.code")
                                color: Theme.accent
                                font { pixelSize: 11; family: "Monospace" }
                            }
                        }
                    }

                    // ════════════════════════════════════════════════════
                    // 2 — BOTONES
                    // ════════════════════════════════════════════════════
                    SectionDivider { label: I18n.t("designs.sections.buttons") }

                    // REGLA — Botones: Rectangle con radius 8, height 32.
                    // Padding horizontal = 12px a cada lado (implicitWidth = texto + 24).
                    // Hover: aumentar alpha del fondo (28% → 42%), ColorAnimation 100ms.
                    // Flash de confirmación al click: Rectangle encima, opacity 0→0.30→0
                    // en SequentialAnimation (60ms + 180ms).
                    // cursorShape: Qt.PointingHandCursor siempre en botones interactivos.
                    Flow {
                        Layout.fillWidth: true
                        spacing: 8

                        // Primario: relleno accent. Pressed: brillo + scale 0.94.
                        // REGLA — Estado pressed: aumentar hsvValue + alpha; scale 0.94 da
                        // feedback táctil inmediato. Behavior on scale 80ms OutCubic.
                        Rectangle {
                            implicitWidth: lbl1.implicitWidth + 24; implicitHeight: 32; radius: 8
                            color: ma1.pressed
                                ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Math.min(1, Theme.accent.hsvValue + 0.18), 0.65)
                                : h1.containsMouse
                                  ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.42)
                                  : Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.28)
                            scale: ma1.pressed ? 0.94 : 1
                            Behavior on color {
                                enabled: !GamemodeService.gamemodeActive
                                 ColorAnimation { duration: 80 } }
                            Behavior on scale {
                                enabled: !GamemodeService.gamemodeActive
                                 NumberAnimation { duration: 80; easing.type: Easing.OutCubic } }
                            HoverHandler { id: h1 }
                            Rectangle { id: fl1; anchors.fill: parent; radius: 8; color: Theme.accent; opacity: 0 }
                            SequentialAnimation {
                                id: fa1
                                NumberAnimation { target: fl1; property: "opacity"; to: 0.30; duration: 60 }
                                NumberAnimation { target: fl1; property: "opacity"; to: 0;    duration: 180 }
                            }
                            Text {
                                id: lbl1; anchors.centerIn: parent; text: I18n.t("designs.buttons.primary")
                                color: Theme.accent
                                font { pixelSize: 12; bold: true; family: Theme.fontFamily }
                            }
                            MouseArea { id: ma1; anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: fa1.restart() }
                        }

                        // Secundario: outline muted 35%, texto muted → text en hover
                        Rectangle {
                            implicitWidth: lbl2.implicitWidth + 24; implicitHeight: 32; radius: 8
                            color: h2.containsMouse
                                ? Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.10)
                                : "transparent"
                            border.color: Qt.hsva(Theme.muted.hsvHue, Theme.muted.hsvSaturation, Theme.muted.hsvValue, 0.35)
                            border.width: 1
                            Behavior on color {
                                enabled: !GamemodeService.gamemodeActive
                                 ColorAnimation { duration: 100 } }
                            HoverHandler { id: h2 }
                            Text {
                                id: lbl2; anchors.centerIn: parent; text: I18n.t("designs.buttons.secondary")
                                color: h2.containsMouse ? Theme.text : Theme.muted
                                font { pixelSize: 12; family: Theme.fontFamily }
                                Behavior on color {
                                    enabled: !GamemodeService.gamemodeActive
                                     ColorAnimation { duration: 100 } }
                            }
                            MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor }
                        }

                        // Destructivo: relleno warning 28%→42%, scale en press
                        Rectangle {
                            implicitWidth: lbl3.implicitWidth + 24; implicitHeight: 32; radius: 8
                            color: ma3.pressed
                                ? Qt.hsva(Theme.warning.hsvHue, Theme.warning.hsvSaturation, Math.min(1, Theme.warning.hsvValue + 0.15), 0.60)
                                : h3.containsMouse
                                  ? Qt.hsva(Theme.warning.hsvHue, Theme.warning.hsvSaturation, Theme.warning.hsvValue, 0.42)
                                  : Qt.hsva(Theme.warning.hsvHue, Theme.warning.hsvSaturation, Theme.warning.hsvValue, 0.28)
                            scale: ma3.pressed ? 0.94 : 1
                            Behavior on color {
                                enabled: !GamemodeService.gamemodeActive
                                 ColorAnimation { duration: 80 } }
                            Behavior on scale {
                                enabled: !GamemodeService.gamemodeActive
                                 NumberAnimation { duration: 80; easing.type: Easing.OutCubic } }
                            HoverHandler { id: h3 }
                            Text {
                                id: lbl3; anchors.centerIn: parent; text: I18n.t("designs.buttons.destructive")
                                color: Theme.warning
                                font { pixelSize: 12; bold: true; family: Theme.fontFamily }
                            }
                            MouseArea { id: ma3; anchors.fill: parent; cursorShape: Qt.PointingHandCursor }
                        }

                        // Ícono solo: 32×32, sin texto, hover bg text 10%
                        Rectangle {
                            width: 32; height: 32; radius: 8
                            color: h4.containsMouse
                                ? Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.10)
                                : "transparent"
                            Behavior on color {
                                enabled: !GamemodeService.gamemodeActive
                                 ColorAnimation { duration: 100 } }
                            HoverHandler { id: h4 }
                            Image {
                                anchors.centerIn: parent; width: 16; height: 16
                                source: Theme.iconsPath + "settings.svg"; sourceSize: Qt.size(16,16)
                                layer.enabled: true
                                layer.effect: MultiEffect {
                                    colorization: 1.0
                                    colorizationColor: h4.containsMouse ? Theme.text : Theme.muted
                                }
                            }
                            MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor }
                        }

                        // Ícono + texto: Row centrado, ícono 14px + texto bold, scale en press
                        Rectangle {
                            implicitWidth: icoTxtRow.implicitWidth + 20; implicitHeight: 32; radius: 8
                            color: ma5.pressed
                                ? Qt.hsva(Theme.success.hsvHue, Theme.success.hsvSaturation, Math.min(1, Theme.success.hsvValue + 0.15), 0.60)
                                : h5.containsMouse
                                  ? Qt.hsva(Theme.success.hsvHue, Theme.success.hsvSaturation, Theme.success.hsvValue, 0.42)
                                  : Qt.hsva(Theme.success.hsvHue, Theme.success.hsvSaturation, Theme.success.hsvValue, 0.28)
                            scale: ma5.pressed ? 0.94 : 1
                            Behavior on color {
                                enabled: !GamemodeService.gamemodeActive
                                 ColorAnimation { duration: 80 } }
                            Behavior on scale {
                                enabled: !GamemodeService.gamemodeActive
                                 NumberAnimation { duration: 80; easing.type: Easing.OutCubic } }
                            HoverHandler { id: h5 }
                            Row {
                                id: icoTxtRow; anchors.centerIn: parent; spacing: 6
                                Image {
                                    width: 14; height: 14; anchors.verticalCenter: parent.verticalCenter
                                    source: Theme.iconsPath + "bolt.svg"; sourceSize: Qt.size(14,14)
                                    layer.enabled: true
                                    layer.effect: MultiEffect { colorization: 1.0; colorizationColor: Theme.success }
                                }
                                Text {
                                    anchors.verticalCenter: parent.verticalCenter; text: I18n.t("designs.buttons.action")
                                    color: Theme.success
                                    font { pixelSize: 12; bold: true; family: Theme.fontFamily }
                                }
                            }
                            MouseArea { id: ma5; anchors.fill: parent; cursorShape: Qt.PointingHandCursor }
                        }

                        // Deshabilitado: opacity 0.38, sin interacción, muted 18%
                        Rectangle {
                            implicitWidth: lbl6.implicitWidth + 24; implicitHeight: 32; radius: 8
                            opacity: 0.38
                            color: Qt.hsva(Theme.muted.hsvHue, Theme.muted.hsvSaturation, Theme.muted.hsvValue, 0.18)
                            Text {
                                id: lbl6; anchors.centerIn: parent; text: I18n.t("common.states.disabled")
                                color: Theme.muted
                                font { pixelSize: 12; family: Theme.fontFamily }
                            }
                        }
                    }

                    // ════════════════════════════════════════════════════
                    // 3 — CAMPOS DE TEXTO
                    // ════════════════════════════════════════════════════
                    SectionDivider { label: I18n.t("designs.sections.inputs") }

                    // REGLA — Inputs: Rectangle radius 8, border 1px.
                    // Sin foco: border text 10% opacidad.
                    // Con foco: border accent 55% opacidad, ColorAnimation 120ms.
                    // Fondo: surface + 0.06 value.
                    // Cursor custom: Rectangle 3px wide, radius 1.5, accent 65%.
                    // selectionColor: accent 38%, selectedTextColor: text.
                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 8

                        // Search field: lupa + placeholder + TextInput + X clear
                        Rectangle {
                            Layout.fillWidth: true; implicitHeight: 32; radius: 8
                            color: Qt.hsva(Theme.surface.hsvHue,
                                           Math.min(1, Theme.surface.hsvSaturation),
                                           Math.min(1, Theme.surface.hsvValue + 0.06), 1)
                            border.color: searchF.activeFocus
                                ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.55)
                                : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.10)
                            border.width: 1
                            Behavior on border.color {
                                enabled: !GamemodeService.gamemodeActive
                                 ColorAnimation { duration: 120 } }

                            RowLayout {
                                anchors { fill: parent; leftMargin: 8; rightMargin: 6 }
                                spacing: 6
                                Image {
                                    width: 13; height: 13
                                    source: Theme.iconsPath + "search.svg"; sourceSize: Qt.size(13,13)
                                    layer.enabled: true
                                    layer.effect: MultiEffect { colorization: 1.0; colorizationColor: Theme.muted }
                                }
                                Item {
                                    Layout.fillWidth: true; implicitHeight: 18
                                    // REGLA — Placeholder: Text separado del TextInput, visible
                                    // solo cuando !activeFocus && text === "". Nunca usar
                                    // placeholderText de TextInput (no se puede estilizar).
                                    Text {
                                        visible: !searchF.activeFocus && searchF.text === ""
                                        text: I18n.t("designs.inputs.search_placeholder"); color: Theme.muted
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
                                                width: 3; radius: 1.5
                                                color: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.65)
                                            }
                                        }
                                    }
                                }
                                // REGLA — Botón X para limpiar: aparece solo cuando hay texto.
                                // Círculo 16px, hover bg text 15%, símbolo ✕ 10px muted.
                                Rectangle {
                                    visible: searchF.text !== ""
                                    width: 16; height: 16; radius: 8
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

                        // Input con label: label uppercase 11px muted arriba, campo 34px abajo
                        ColumnLayout {
                            Layout.fillWidth: true; spacing: 4
                            // REGLA — Label de input: 11px uppercase, letterSpacing 0.8, muted.
                            Text {
                                text: I18n.t("designs.inputs.name_label")
                                color: Theme.muted
                                font { pixelSize: 11; family: Theme.fontFamily; capitalization: Font.AllUppercase; letterSpacing: 0.8 }
                            }
                            Rectangle {
                                Layout.fillWidth: true; implicitHeight: 34; radius: 8
                                color: Qt.hsva(Theme.surface.hsvHue,
                                               Math.min(1, Theme.surface.hsvSaturation),
                                               Math.min(1, Theme.surface.hsvValue + 0.06), 1)
                                border.color: simpleF.activeFocus
                                    ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.55)
                                    : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.10)
                                border.width: 1
                                Behavior on border.color {
                                    enabled: !GamemodeService.gamemodeActive
                                     ColorAnimation { duration: 120 } }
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
                                    color: Theme.text; text: I18n.t("designs.inputs.name_sample")
                                    font { pixelSize: 12; family: Theme.fontFamily }
                                    clip: true
                                    selectionColor: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.38)
                                    selectedTextColor: Theme.text
                                    cursorDelegate: Component {
                                        Rectangle {
                                            width: 3; radius: 1.5
                                            color: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.65)
                                        }
                                    }
                                }
                            }
                        }

                        // Deshabilitado: opacity 0.40 en el ColumnLayout padre, readOnly: true
                        ColumnLayout {
                            Layout.fillWidth: true; spacing: 4; opacity: 0.40
                            Text {
                                text: I18n.t("common.states.disabled")
                                color: Theme.muted
                                font { pixelSize: 11; family: Theme.fontFamily; capitalization: Font.AllUppercase; letterSpacing: 0.8 }
                            }
                            Rectangle {
                                Layout.fillWidth: true; implicitHeight: 34; radius: 8
                                color: Qt.hsva(Theme.surface.hsvHue,
                                               Math.min(1, Theme.surface.hsvSaturation),
                                               Math.min(1, Theme.surface.hsvValue + 0.06), 1)
                                border.color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.10)
                                border.width: 1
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
                                    cursorDelegate: Component {
                                        Rectangle {
                                            width: 3
                                            radius: 1.5
                                            color: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.65)
                                        }
                                    }
                                    anchors { fill: parent; leftMargin: 10; rightMargin: 10 }
                                    verticalAlignment: TextInput.AlignVCenter
                                    color: Theme.muted; text: I18n.t("designs.inputs.readonly_sample"); readOnly: true
                                    font { pixelSize: 12; family: Theme.fontFamily }
                                }
                            }
                        }
                    }

                    // ════════════════════════════════════════════════════
                    // 4 — SWITCHES & CHECKBOXES
                    // ════════════════════════════════════════════════════
                    SectionDivider { label: I18n.t("designs.sections.switches") }

                    // REGLA — Exclusión mutua de radios: definir property int en el
                    // GridLayout padre (radioSel: 0) y referenciarla desde ambos hijos.
                    // Nunca usar propiedades locales en cada radio; no comparten estado.
                    GridLayout {
                        id: switchGrid
                        property int radioSel: 0
                        Layout.fillWidth: true
                        columns: 2; columnSpacing: 16; rowSpacing: 10

                        // Switch: pill 38×20 radius 10, thumb Rectangle 14×14 radius 7.
                        // REGLA — Color: ON = success 75% alpha, OFF = muted 40% alpha.
                        // Thumb: color text (siempre blanco/oscuro según tema para contraste).
                        // Animación: Behavior on x OutCubic 200ms, Behavior on color 200ms.
                        RowLayout {
                            id: swRowA; property bool val: true; spacing: 10
                            Rectangle {
                                width: 38; height: 20; radius: 10
                                color: swRowA.val
                                    ? Qt.hsva(Theme.success.hsvHue, Theme.success.hsvSaturation, Theme.success.hsvValue, 0.75)
                                    : Qt.hsva(Theme.muted.hsvHue, Theme.muted.hsvSaturation, Theme.muted.hsvValue, 0.4)
                                Behavior on color {
                                    enabled: !GamemodeService.gamemodeActive
                                     ColorAnimation { duration: 200 } }
                                Rectangle {
                                    width: 14; height: 14; radius: 7; color: Theme.text
                                    anchors.verticalCenter: parent.verticalCenter
                                    x: swRowA.val ? parent.width - width - 3 : 3
                                    Behavior on x {
                                        enabled: !GamemodeService.gamemodeActive
                                         NumberAnimation { duration: 200; easing.type: Easing.OutCubic } }
                                }
                                MouseArea {
                                    anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                                    onClicked: swRowA.val = !swRowA.val
                                }
                            }
                            // REGLA — Texto de switch animado: smooth width + crossfade.
                            // _w anima entre el ancho del texto activo e inactivo (OutCubic 200ms).
                            // Layout.preferredWidth: _w transmite el ancho animado al RowLayout.
                            // clip:true recorta el texto saliente mientras el Item encoge.
                            Item {
                                clip: true
                                property real _w: swRowA.val ? swA_on.implicitWidth : swA_off.implicitWidth
                                Behavior on _w {
                                    enabled: !GamemodeService.gamemodeActive
                                     NumberAnimation { duration: 200; easing.type: Easing.OutCubic } }
                                Layout.preferredWidth: _w
                                Layout.preferredHeight: swA_on.implicitHeight
                                Text {
                                    id: swA_on; text: I18n.t("designs.switches.on"); color: Theme.success
                                    font { pixelSize: 12; family: Theme.fontFamily }
                                    opacity: swRowA.val ? 1 : 0
                                    Behavior on opacity {
                                        enabled: !GamemodeService.gamemodeActive
                                         NumberAnimation { duration: 180 } }
                                }
                                Text {
                                    id: swA_off; text: I18n.t("designs.switches.off"); color: Theme.muted
                                    font { pixelSize: 12; family: Theme.fontFamily }
                                    opacity: swRowA.val ? 0 : 1
                                    Behavior on opacity {
                                        enabled: !GamemodeService.gamemodeActive
                                         NumberAnimation { duration: 180 } }
                                }
                            }
                        }

                        RowLayout {
                            id: swRowB; property bool val: false; spacing: 10
                            Rectangle {
                                width: 38; height: 20; radius: 10
                                color: swRowB.val
                                    ? Qt.hsva(Theme.success.hsvHue, Theme.success.hsvSaturation, Theme.success.hsvValue, 0.75)
                                    : Qt.hsva(Theme.muted.hsvHue, Theme.muted.hsvSaturation, Theme.muted.hsvValue, 0.4)
                                Behavior on color {
                                    enabled: !GamemodeService.gamemodeActive
                                     ColorAnimation { duration: 200 } }
                                Rectangle {
                                    width: 14; height: 14; radius: 7; color: Theme.text
                                    anchors.verticalCenter: parent.verticalCenter
                                    x: swRowB.val ? parent.width - width - 3 : 3
                                    Behavior on x {
                                        enabled: !GamemodeService.gamemodeActive
                                         NumberAnimation { duration: 200; easing.type: Easing.OutCubic } }
                                }
                                MouseArea {
                                    anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                                    onClicked: swRowB.val = !swRowB.val
                                }
                            }
                            Item {
                                clip: true
                                property real _w: swRowB.val ? swB_on.implicitWidth : swB_off.implicitWidth
                                Behavior on _w {
                                    enabled: !GamemodeService.gamemodeActive
                                     NumberAnimation { duration: 200; easing.type: Easing.OutCubic } }
                                Layout.preferredWidth: _w
                                Layout.preferredHeight: swB_on.implicitHeight
                                Text {
                                    id: swB_on; text: I18n.t("designs.switches.on"); color: Theme.success
                                    font { pixelSize: 12; family: Theme.fontFamily }
                                    opacity: swRowB.val ? 1 : 0
                                    Behavior on opacity {
                                        enabled: !GamemodeService.gamemodeActive
                                         NumberAnimation { duration: 180 } }
                                }
                                Text {
                                    id: swB_off; text: I18n.t("designs.switches.off"); color: Theme.muted
                                    font { pixelSize: 12; family: Theme.fontFamily }
                                    opacity: swRowB.val ? 0 : 1
                                    Behavior on opacity {
                                        enabled: !GamemodeService.gamemodeActive
                                         NumberAnimation { duration: 180 } }
                                }
                            }
                        }

                        // Checkbox: 18×18 radius 4.
                        // REGLA — Marcado: fondo accent 28%, borde accent 70%, ✓ 11px bold.
                        // Desmarcado: fondo transparent, borde muted 40%.
                        // Behavior en color y border.color: ColorAnimation 150ms.
                        RowLayout {
                            id: cbRowA; property bool val: true; spacing: 10
                            Rectangle {
                                width: 18; height: 18; radius: 4
                                color: cbRowA.val
                                    ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.28)
                                    : "transparent"
                                border.color: cbRowA.val
                                    ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.70)
                                    : Qt.hsva(Theme.muted.hsvHue, Theme.muted.hsvSaturation, Theme.muted.hsvValue, 0.4)
                                border.width: 1.5
                                Behavior on color       {
                                    enabled: !GamemodeService.gamemodeActive
                                     ColorAnimation { duration: 150 } }
                                Behavior on border.color{
                                    enabled: !GamemodeService.gamemodeActive
                                     ColorAnimation { duration: 150 } }
                                Text {
                                    visible: cbRowA.val; anchors.centerIn: parent; text: "✓"
                                    font.family: Theme.fontFamily
                                    color: Theme.accent; font { pixelSize: 11; bold: true }
                                }
                                MouseArea {
                                    anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                                    onClicked: cbRowA.val = !cbRowA.val
                                }
                            }
                            Text { text: I18n.t("designs.switches.option_a"); color: Theme.text; font { pixelSize: 12; family: Theme.fontFamily } }
                        }

                        RowLayout {
                            id: cbRowB; property bool val: false; spacing: 10
                            Rectangle {
                                width: 18; height: 18; radius: 4
                                color: cbRowB.val
                                    ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.28)
                                    : "transparent"
                                border.color: cbRowB.val
                                    ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.70)
                                    : Qt.hsva(Theme.muted.hsvHue, Theme.muted.hsvSaturation, Theme.muted.hsvValue, 0.4)
                                border.width: 1.5
                                Behavior on color       {
                                    enabled: !GamemodeService.gamemodeActive
                                     ColorAnimation { duration: 150 } }
                                Behavior on border.color{
                                    enabled: !GamemodeService.gamemodeActive
                                     ColorAnimation { duration: 150 } }
                                Text {
                                    visible: cbRowB.val; anchors.centerIn: parent; text: "✓"
                                    font.family: Theme.fontFamily
                                    color: Theme.accent; font { pixelSize: 11; bold: true }
                                }
                                MouseArea {
                                    anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                                    onClicked: cbRowB.val = !cbRowB.val
                                }
                            }
                            Text { text: I18n.t("designs.switches.option_b"); color: Theme.text; font { pixelSize: 12; family: Theme.fontFamily } }
                        }

                        // Radio: 18×18 radius 9 (círculo).
                        // REGLA — Seleccionado: borde accent 80%, punto interior 8×8 accent.
                        // Deseleccionado: borde muted 40%, sin punto interior.
                        // Estado compartido via switchGrid.radioSel (int, índice del seleccionado).
                        RowLayout {
                            spacing: 10
                            Rectangle {
                                width: 18; height: 18; radius: 9
                                border.color: switchGrid.radioSel === 0
                                    ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.80)
                                    : Qt.hsva(Theme.muted.hsvHue, Theme.muted.hsvSaturation, Theme.muted.hsvValue, 0.4)
                                border.width: 1.5
                                color: "transparent"
                                Behavior on border.color {
                                    enabled: !GamemodeService.gamemodeActive
                                     ColorAnimation { duration: 150 } }
                                Rectangle {
                                    anchors.centerIn: parent
                                    width: 8; height: 8; radius: 4
                                    color: Theme.accent
                                    visible: switchGrid.radioSel === 0
                                }
                                MouseArea {
                                    anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                                    onClicked: switchGrid.radioSel = 0
                                }
                            }
                            Text { text: I18n.t("designs.switches.radio_a"); color: Theme.text; font { pixelSize: 12; family: Theme.fontFamily } }
                        }

                        RowLayout {
                            spacing: 10
                            Rectangle {
                                width: 18; height: 18; radius: 9
                                border.color: switchGrid.radioSel === 1
                                    ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.80)
                                    : Qt.hsva(Theme.muted.hsvHue, Theme.muted.hsvSaturation, Theme.muted.hsvValue, 0.4)
                                border.width: 1.5
                                color: "transparent"
                                Behavior on border.color {
                                    enabled: !GamemodeService.gamemodeActive
                                     ColorAnimation { duration: 150 } }
                                Rectangle {
                                    anchors.centerIn: parent
                                    width: 8; height: 8; radius: 4
                                    color: Theme.accent
                                    visible: switchGrid.radioSel === 1
                                }
                                MouseArea {
                                    anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                                    onClicked: switchGrid.radioSel = 1
                                }
                            }
                            Text { text: I18n.t("designs.switches.radio_b"); color: Theme.text; font { pixelSize: 12; family: Theme.fontFamily } }
                        }
                    }

                    // ════════════════════════════════════════════════════
                    // 5 — SLIDERS & PROGRESS
                    // ════════════════════════════════════════════════════
                    SectionDivider { label: I18n.t("designs.sections.sliders") }

                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 12

                        // REGLA — Slider (patrón VolumeApplet):
                        //   Track: Item height 6px con dos Rectangle (fondo + fill).
                        //   Thumb: Rectangle 6×20, NO Behavior on x (causa lag durante drag).
                        //   x del thumb: vol * trackWidth - halfThumb (sin animación).
                        //   DragHandler: target: null, xAxis.enabled: true.
                        //     En onCentroidChanged calcular nueva posición y actualizar valor.
                        //   MouseArea en thumb: acceptedButtons: Qt.NoButton (solo cursor),
                        //     cursorShape: Qt.SizeHorCursor.
                        //   MouseArea en track: onClicked calcula posición desde mouse.x.
                        //   Behavior on scale del thumb: NumberAnimation 100ms (ok, no es x).
                        ColumnLayout {
                            Layout.fillWidth: true; spacing: 6
                            property real sliderVal: 0.68
                            RowLayout {
                                Layout.fillWidth: true
                                Text { text: I18n.t("designs.sliders.volume"); color: Theme.muted; font { pixelSize: 11; family: Theme.fontFamily } }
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
                                Layout.topMargin: 7; Layout.bottomMargin: 7

                                Rectangle {
                                    anchors.fill: parent; radius: 3
                                    color: Qt.hsva(Theme.muted.hsvHue, Theme.muted.hsvSaturation, Theme.muted.hsvValue, 0.20)
                                }

                                Rectangle {
                                    width: Math.max(height, sliderTrack.vol * sliderTrack.width)
                                    height: parent.height; radius: 3
                                    color: Theme.accent
                                }

                                Rectangle {
                                    id: thumb
                                    z: 1
                                    width: 6; height: 20; radius: 3
                                    anchors.verticalCenter: parent.verticalCenter
                                    x: sliderTrack.vol * sliderTrack.width - 3
                                    color: Theme.text
                                    scale: thumbDrag.active ? 1.25 : 1
                                    Behavior on scale {
                                        enabled: !GamemodeService.gamemodeActive
                                         NumberAnimation { duration: 100 } }

                                    DragHandler {
                                        id: thumbDrag
                                        target: null
                                        xAxis.enabled: true
                                        yAxis.enabled: false
                                        onCentroidChanged: {
                                            if (active) {
                                                var nx = Math.max(0, Math.min(sliderTrack.width, centroid.position.x + thumb.x + 7))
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

                        // Progress determinado: fill width * porcentaje, gradiente accent→success
                        ColumnLayout {
                            Layout.fillWidth: true; spacing: 6
                            RowLayout {
                                Layout.fillWidth: true
                                Text { text: I18n.t("designs.sliders.download"); color: Theme.muted; font { pixelSize: 11; family: Theme.fontFamily } }
                                Item { Layout.fillWidth: true }
                                Text { text: "65%"; color: Theme.success; font { pixelSize: 11; bold: true; family: Theme.fontFamily } }
                            }
                            Rectangle {
                                Layout.fillWidth: true; height: 6; radius: 3
                                color: Qt.hsva(Theme.muted.hsvHue, Theme.muted.hsvSaturation, Theme.muted.hsvValue, 0.20)
                                Rectangle {
                                    width: parent.width * 0.65; height: parent.height; radius: 3
                                    // REGLA — Gradiente horizontal en progress: Gradient.Horizontal,
                                    // accent (inicio) → success (fin). Solo para barras de carga/descarga.
                                    gradient: Gradient {
                                        orientation: Gradient.Horizontal
                                        GradientStop { position: 0.0; color: Theme.accent }
                                        GradientStop { position: 1.0; color: Theme.success }
                                    }
                                }
                            }
                        }

                        // Progress indeterminado: barra animada en loop
                        // REGLA — Indeterminado: SequentialAnimation infinite, x de -width a
                        // parent.width en 1400ms InOutCubic, luego reset instantáneo a -width.
                        // clip: true en el track para que la barra no desborde.
                        ColumnLayout {
                            Layout.fillWidth: true; spacing: 6
                            Text { text: I18n.t("common.actions.loading"); color: Theme.muted; font { pixelSize: 11; family: Theme.fontFamily } }
                            // REGLA — Progress bar animada: usar ClippingRectangle de
                            // Quickshell.Widgets para clipear con radius. clip:true ignora radius;
                            // layer.enabled tampoco clipea hijos animados correctamente.
                            ClippingRectangle {
                                Layout.fillWidth: true; height: 6; radius: 3
                                color: Qt.hsva(Theme.muted.hsvHue, Theme.muted.hsvSaturation, Theme.muted.hsvValue, 0.20)
                                Rectangle {
                                    id: indBar; height: parent.height; width: parent.width * 0.35; radius: 3
                                    color: Theme.accent; x: -width
                                    SequentialAnimation on x {
                                        loops: GamemodeService.gamemodeActive ? 0 : Animation.Infinite; running: true
                                        NumberAnimation { to: indBar.parent.width; duration: 1400; easing.type: Easing.InOutCubic }
                                        NumberAnimation { to: -indBar.width; duration: 0 }
                                    }
                                }
                            }
                        }
                    }

                    // ════════════════════════════════════════════════════
                    // 6 — PILLS & BADGES
                    // ════════════════════════════════════════════════════
                    SectionDivider { label: I18n.t("designs.sections.pills") }

                    // REGLA — Pills: radius = height/2 (22px → radius 11 = círculo perfecto).
                    // Filled: fondo color 22% alpha, texto color bold.
                    // Outline: fondo transparent, borde color 45% alpha, texto color.
                    // Muted: fondo muted 18%, texto muted, sin borde.
                    // Badge contador: círculo 22px, fondo warning sólido, texto surface bold.
                    // REGLA i18n — Para data en model, guardar `labelKey` (clave) y
                    // resolver con I18n.t() en el delegate. Así rebindea al cambiar idioma.
                    Flow {
                        Layout.fillWidth: true; spacing: 8

                        Repeater {
                            model: [
                                { labelKey: "designs.pills.active",    bg: 0.22, col: "accent",  outline: false },
                                { labelKey: "designs.pills.beta",      bg: 0,    col: "accent",  outline: true  },
                                { labelKey: "designs.pills.connected", bg: 0.22, col: "success", outline: false },
                                { labelKey: "designs.pills.warning",   bg: 0.22, col: "warning", outline: false },
                                { labelKey: "designs.pills.archived",  bg: 0.18, col: "muted",   outline: false }
                            ]
                            delegate: Rectangle {
                                required property var modelData
                                implicitWidth:  pillTxt.implicitWidth + 16
                                implicitHeight: 22; radius: 11
                                color: modelData.outline ? "transparent"
                                    : modelData.col === "accent"  ? Qt.hsva(Theme.accent.hsvHue,  Theme.accent.hsvSaturation,  Theme.accent.hsvValue,  modelData.bg)
                                    : modelData.col === "success" ? Qt.hsva(Theme.success.hsvHue, Theme.success.hsvSaturation, Theme.success.hsvValue, modelData.bg)
                                    : modelData.col === "warning" ? Qt.hsva(Theme.warning.hsvHue, Theme.warning.hsvSaturation, Theme.warning.hsvValue, modelData.bg)
                                    : Qt.hsva(Theme.muted.hsvHue, Theme.muted.hsvSaturation, Theme.muted.hsvValue, modelData.bg)
                                border.color: modelData.outline
                                    ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.45)
                                    : "transparent"
                                border.width: modelData.outline ? 1 : 0
                                Text {
                                    id: pillTxt; anchors.centerIn: parent; text: I18n.t(modelData.labelKey)
                                    color: modelData.col === "accent"  ? Theme.accent
                                         : modelData.col === "success" ? Theme.success
                                         : modelData.col === "warning" ? Theme.warning
                                         : Theme.muted
                                    font { pixelSize: 11; bold: !modelData.outline && modelData.col !== "muted"; family: Theme.fontFamily }
                                }
                            }
                        }

                        Rectangle {
                            width: 22; height: 22; radius: 11; color: Theme.warning
                            Text {
                                anchors.centerIn: parent; text: "9"; color: Theme.surface
                                font { pixelSize: 11; bold: true; family: Theme.fontFamily }
                            }
                        }
                    }

                    // ════════════════════════════════════════════════════
                    // 7 — CARDS ANIDADAS
                    // ════════════════════════════════════════════════════
                    SectionDivider { label: I18n.t("designs.sections.cards") }

                    // REGLA — Jerarquía de cards (profundidad visual):
                    //   Nivel 0 (fondo ventana): surface base
                    //   Nivel 1 (card principal): surface + 0.06 value, alpha 0.92
                    //   Nivel 2 (card interior):  surface + 0.04 value, borde text 8%
                    //   Nivel 3 (card más anidada): surface + 0.09 value, borde text 6%
                    // Cada nivel: radius más pequeño (20 → 12 → 8).
                    // Padding interno: 14 (card principal) → 10 → 8.
                    Rectangle {
                        Layout.fillWidth: true
                        implicitHeight: outerCardCol.implicitHeight + 20; radius: 12
                        color: Qt.hsva(Theme.surface.hsvHue, Math.min(1, Theme.surface.hsvSaturation), Math.min(1, Theme.surface.hsvValue + 0.04), 1)
                        border.color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.08)
                        border.width: 1

                        ColumnLayout {
                            id: outerCardCol
                            anchors { fill: parent; margins: 10 }
                            spacing: 8

                            RowLayout {
                                Layout.fillWidth: true; spacing: 8
                                Image {
                                    width: 14; height: 14
                                    source: Theme.iconsPath + "folder.svg"; sourceSize: Qt.size(14,14)
                                    layer.enabled: true
                                    layer.effect: MultiEffect { colorization: 1.0; colorizationColor: Theme.accent }
                                }
                                Text {
                                    text: I18n.t("designs.cards.level_1"); color: Theme.text
                                    font { pixelSize: 13; bold: true; family: Theme.fontFamily }
                                }
                                Item { Layout.fillWidth: true }
                                Rectangle {
                                    width: 18; height: 18; radius: 9; color: Theme.accent
 font.family: Theme.fontFamily
                                    Text { anchors.centerIn: parent; text: "3"; color: Theme.surface; font { pixelSize: 10; bold: true } }
                                }
                            }

                            Rectangle {
                                Layout.fillWidth: true
                                implicitHeight: innerCardCol.implicitHeight + 16; radius: 8
                                color: Qt.hsva(Theme.surface.hsvHue, Math.min(1, Theme.surface.hsvSaturation), Math.min(1, Theme.surface.hsvValue + 0.09), 1)
                                border.color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.06)
                                border.width: 1
                                ColumnLayout {
                                    id: innerCardCol
                                    anchors { fill: parent; margins: 8 }
                                    spacing: 4
                                    Text {
                                        text: I18n.t("designs.cards.level_2"); color: Theme.muted
                                        font { pixelSize: 11; bold: true; family: Theme.fontFamily; capitalization: Font.AllUppercase; letterSpacing: 0.5 }
                                    }
                                    Text {
                                        Layout.fillWidth: true
                                        text: I18n.t("designs.cards.level_2_body")
                                        color: Theme.text; opacity: 0.75
                                        font { pixelSize: 12; family: Theme.fontFamily }
                                        wrapMode: Text.WordWrap
                                    }
                                }
                            }
                        }
                    }

                    // ════════════════════════════════════════════════════
                    // 8 — LISTA DE ITEMS
                    // ════════════════════════════════════════════════════
                    SectionDivider { label: I18n.t("designs.sections.list") }

                    // REGLA — Items de lista:
                    //   Height: implicitHeight 48px (permite dos líneas de texto).
                    //   Hover: bg text 7% alpha, ColorAnimation 80ms.
                    //   Seleccionado: bg accent 18% alpha; texto titulo accent bold.
                    //   Ícono: 18×18, colorizado según estado (accent=sel, warning=warn, muted=normal).
                    //   Texto secundario: 11px muted, siempre elide: Text.ElideRight.
                    //   Chevron: opacity 0 por defecto, 0.55 en hover o seleccionado, anim 120ms.
                    //   Padding horizontal: leftMargin/rightMargin 12px.
                    //   Usar ListModel + required property para delegates tipados.
                    ColumnLayout {
                        Layout.fillWidth: true; spacing: 2

                        Repeater {
                            model: ListModel {
                                ListElement { icon: "bluetooth.svg";     titleKey: "designs.list.bluetooth_title";     subKey: "designs.list.bluetooth_sub";     sel: false; warn: false }
                                ListElement { icon: "wifi-3.svg";        titleKey: "designs.list.wifi_title";          subKey: "designs.list.wifi_sub";          sel: true;  warn: false }
                                ListElement { icon: "notifications.svg"; titleKey: "designs.list.notifications_title"; subKey: "designs.list.notifications_sub"; sel: false; warn: true  }
                            }

                            delegate: Rectangle {
                                id: listItem
                                required property string icon
                                required property string titleKey
                                required property string subKey
                                required property bool   sel
                                required property bool   warn
                                readonly property string title: I18n.t(titleKey)
                                readonly property string sub:   I18n.t(subKey)
                                Layout.fillWidth: true
                                implicitHeight: 48
                                radius: 8
                                color: sel
                                    ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.18)
                                    : listHov.containsMouse
                                      ? Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.07)
                                      : "transparent"
                                Behavior on color {
                                    enabled: !GamemodeService.gamemodeActive
                                     ColorAnimation { duration: 80 } }
                                HoverHandler { id: listHov }

                                RowLayout {
                                    anchors.fill: parent
                                    anchors.leftMargin: 12
                                    anchors.rightMargin: 12
                                    spacing: 12

                                    Image {
                                        Layout.alignment: Qt.AlignVCenter
                                        width: 18; height: 18
                                        sourceSize: Qt.size(18,18)
                                        source: Theme.iconsPath + listItem.icon
                                        layer.enabled: true
                                        layer.effect: MultiEffect {
                                            colorization: 1.0
                                            colorizationColor: listItem.sel ? Theme.accent
                                                : listItem.warn ? Theme.warning
                                                : Theme.muted
                                        }
                                    }

                                    ColumnLayout {
                                        Layout.fillWidth: true
                                        Layout.alignment: Qt.AlignVCenter
                                        spacing: 2
                                        Text {
                                            Layout.fillWidth: true
                                            text: listItem.title
                                            color: listItem.sel ? Theme.accent : Theme.text
                                            elide: Text.ElideRight
                                            font { pixelSize: 13; bold: listItem.sel; family: Theme.fontFamily }
                                            Behavior on color {
                                                enabled: !GamemodeService.gamemodeActive
                                                 ColorAnimation { duration: 120 } }
                                        }
                                        Text {
                                            Layout.fillWidth: true
                                            text: listItem.sub
                                            color: Theme.muted
                                            elide: Text.ElideRight
                                            font { pixelSize: 11; family: Theme.fontFamily }
                                        }
                                    }

                                    Image {
                                        Layout.alignment: Qt.AlignVCenter
                                        width: 12; height: 12
                                        sourceSize: Qt.size(12,12)
                                        source: Theme.iconsPath + "chevron-right.svg"
                                        opacity: listHov.containsMouse || listItem.sel ? 0.55 : 0
                                        Behavior on opacity {
                                            enabled: !GamemodeService.gamemodeActive
                                             NumberAnimation { duration: 120 } }
                                        layer.enabled: true
                                        layer.effect: MultiEffect {
                                            colorization: 1.0
                                            colorizationColor: listItem.sel ? Theme.accent : Theme.text
                                        }
                                    }
                                }

                                MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor }

                                // REGLA — Tooltip dinámico (showMouseTip): posición se actualiza
                                // en onPointChanged → sigue el cursor mientras el mouse se mueve.
                                // Si ya hay un tooltip visible (_tipActive), se muestra sin delay
                                // (transición suave entre items). Si no, espera 400ms.
                                Timer {
                                    id: listTipTimer; interval: 400; repeat: false
                                    running: listHov.hovered && !root._tipActive
                                    onTriggered: {
                                        var pos = listHov.point.position
                                        var p   = listItem.mapToItem(root, pos.x, pos.y)
                                        root.showMouseTip(listItem.title + " — " + listItem.sub, p.x, p.y)
                                    }
                                }
                                Connections {
                                    target: listHov
                                    function onHoveredChanged() {
                                        if (listHov.hovered) {
                                            if (root._tipActive) {
                                                var pos = listHov.point.position
                                                var p   = listItem.mapToItem(root, pos.x, pos.y)
                                                root.showMouseTip(listItem.title + " — " + listItem.sub, p.x, p.y)
                                            }
                                        } else {
                                            root.hideTip()
                                        }
                                    }
                                    function onPointChanged() {
                                        if (listHov.hovered && root._tipActive) {
                                            var pos = listHov.point.position
                                            var p   = listItem.mapToItem(root, pos.x, pos.y)
                                            root._tipX = p.x; root._tipY = p.y
                                        }
                                    }
                                }
                            }
                        }
                    }

                    // ════════════════════════════════════════════════════
                    // 9 — PALETA
                    // ════════════════════════════════════════════════════
                    SectionDivider { label: I18n.t("designs.sections.palette") }

                    // REGLA — Swatches: 44×44 radius 8, borde Qt.rgba(1,1,1,0.12).
                    // Label: 9px uppercase, letterSpacing 0.5, muted, centrado.
                    // Sombra ligera: shadowBlur 0.4, shadowVerticalOffset 2, #40000000.
                    // Mostrar siempre los aliases semánticos, no los colorN directos.
                    Flow {
                        Layout.fillWidth: true; spacing: 8
                        Repeater {
                            model: [
                                { col: Theme.accent,   lbl: "accent"   },
                                { col: Theme.success,  lbl: "success"  },
                                { col: Theme.warning,  lbl: "warning"  },
                                { col: Theme.muted,    lbl: "muted"    },
                                { col: Theme.text,     lbl: "text"     },
                                { col: Theme.color4,   lbl: "color4"   },
                                { col: Theme.color5,   lbl: "color5"   },
                                { col: Qt.hsva(Theme.surface.hsvHue, Math.min(1,Theme.surface.hsvSaturation), Math.min(1,Theme.surface.hsvValue+0.14),1), lbl: "surface+" }
                            ]
                            delegate: ColumnLayout {
                                required property var modelData; spacing: 4
                                Rectangle {
                                    width: 44; height: 44; radius: 8; color: modelData.col
                                    border.color: Qt.rgba(1,1,1,0.12); border.width: 1
                                    layer.enabled: true
                                    layer.effect: MultiEffect {
                                        shadowEnabled: true; shadowColor: "#40000000"
                                        shadowBlur: 0.4; shadowVerticalOffset: 2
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

                    // ════════════════════════════════════════════════════
                    // 10 — BANNERS
                    // ════════════════════════════════════════════════════
                    SectionDivider { label: I18n.t("designs.sections.banners") }

                    // REGLA — Banners de estado:
                    //   Success: fondo success 15%, borde success 35%, ícono/texto success.
                    //   Warning: fondo warning 15%, borde warning 35%, ícono/texto warning.
                    //   Error:   fondo color9  15%, borde color9  35%, ícono/texto color9.
                    //   Altura: implicitHeight del RowLayout interno + 16px de padding.
                    //   wrapMode: Text.WordWrap en el texto para mensajes largos.
                    ColumnLayout {
                        Layout.fillWidth: true; spacing: 6

                        Rectangle {
                            Layout.fillWidth: true
                            implicitHeight: banS.implicitHeight + 16; radius: 8
                            color: Qt.hsva(Theme.success.hsvHue, Theme.success.hsvSaturation, Theme.success.hsvValue, 0.15)
                            border.color: Qt.hsva(Theme.success.hsvHue, Theme.success.hsvSaturation, Theme.success.hsvValue, 0.35); border.width: 1
                            RowLayout {
                                id: banS
                                anchors { fill: parent; margins: 8 }
                                spacing: 8
 font.family: Theme.fontFamily
                                Text { text: "✓"; color: Theme.success; font { pixelSize: 14; bold: true } }
                                Text {
                                    Layout.fillWidth: true; text: I18n.t("designs.banners.success")
                                    color: Theme.success
                                    font { pixelSize: 12; family: Theme.fontFamily }
                                    wrapMode: Text.WordWrap
                                }
                            }
                        }

                        Rectangle {
                            Layout.fillWidth: true
                            implicitHeight: banW.implicitHeight + 16; radius: 8
                            color: Qt.hsva(Theme.warning.hsvHue, Theme.warning.hsvSaturation, Theme.warning.hsvValue, 0.15)
                            border.color: Qt.hsva(Theme.warning.hsvHue, Theme.warning.hsvSaturation, Theme.warning.hsvValue, 0.35); border.width: 1
                            RowLayout {
                                id: banW
                                anchors { fill: parent; margins: 8 }
                                spacing: 8
                                Image {
                                    width: 14; height: 14; source: Theme.iconsPath + "alert.svg"; sourceSize: Qt.size(14,14)
                                    layer.enabled: true; layer.effect: MultiEffect { colorization: 1.0; colorizationColor: Theme.warning }
                                }
                                Text {
                                    Layout.fillWidth: true; text: I18n.t("designs.banners.warning")
                                    color: Theme.warning
                                    font { pixelSize: 12; family: Theme.fontFamily }
                                    wrapMode: Text.WordWrap
                                }
                            }
                        }

                        Rectangle {
                            Layout.fillWidth: true
                            implicitHeight: banE.implicitHeight + 16; radius: 8
                            color: Qt.hsva(Theme.color9.hsvHue, Theme.color9.hsvSaturation, Theme.color9.hsvValue, 0.15)
                            border.color: Qt.hsva(Theme.color9.hsvHue, Theme.color9.hsvSaturation, Theme.color9.hsvValue, 0.35); border.width: 1
                            RowLayout {
                                id: banE
                                anchors { fill: parent; margins: 8 }
                                spacing: 8
                                Image {
                                    width: 14; height: 14; source: Theme.iconsPath + "error.svg"; sourceSize: Qt.size(14,14)
                                    layer.enabled: true; layer.effect: MultiEffect { colorization: 1.0; colorizationColor: Theme.color9 }
                                }
                                Text {
                                    Layout.fillWidth: true; text: I18n.t("designs.banners.error")
                                    color: Theme.color9
                                    font { pixelSize: 12; family: Theme.fontFamily }
                                    wrapMode: Text.WordWrap
                                }
                            }
                        }
                    }

                    // ════════════════════════════════════════════════════
                    // 11 — ÍCONOS
                    // ════════════════════════════════════════════════════
                    SectionDivider { label: I18n.t("designs.sections.icons") }

                    // REGLA — Íconos en grid:
                    //   Contenedor: 36×36 radius 8, hover bg text 10%.
                    //   Fondo normal: surface + 0.06 value (mismo que inputs/cards).
                    //   Ícono: 18×18, siempre con layer.effect MultiEffect colorization 1.0.
                    //   Color según contexto semántico (accent, success, warning, muted, text).
                    //   Spinner (loading.svg): NumberAnimation 0→360 en 900ms infinite.
                    //     onStopped: rotation = 0 para que no quede en posición aleatoria.
                    Flow {
                        Layout.fillWidth: true; spacing: 6

                        Repeater {
                            // REGLA i18n — labelKey en lugar de lbl literal. Resolver
                            // con I18n.t(modelData.labelKey) en el delegate (ver tooltip abajo).
                            model: [
                                { file: "settings.svg",       spin: false, labelKey: "designs.icons.settings"      },
                                { file: "notifications.svg",  spin: false, labelKey: "designs.icons.notifications" },
                                { file: "bluetooth.svg",      spin: false, labelKey: "designs.icons.bluetooth"     },
                                { file: "wifi-3.svg",         spin: false, labelKey: "designs.icons.wifi"          },
                                { file: "music-note.svg",     spin: false, labelKey: "designs.icons.music"         },
                                { file: "search.svg",         spin: false, labelKey: "designs.icons.search"        },
                                { file: "bolt.svg",           spin: false, labelKey: "designs.icons.action"        },
                                { file: "lock.svg",           spin: false, labelKey: "designs.icons.lock"          },
                                { file: "camera.svg",         spin: false, labelKey: "designs.icons.camera"        },
                                { file: "keyboard.svg",       spin: false, labelKey: "designs.icons.keyboard"      },
                                { file: "terminal.svg",       spin: false, labelKey: "designs.icons.terminal"      },
                                { file: "loading.svg",        spin: true,  labelKey: "designs.icons.loading"       }
                            ]
                            delegate: Rectangle {
                                id: icoDelegate
                                required property var modelData
                                required property int index
                                width: 36; height: 36; radius: 8
                                color: icoH.containsMouse
                                    ? Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.10)
                                    : Qt.hsva(Theme.surface.hsvHue, Math.min(1,Theme.surface.hsvSaturation), Math.min(1,Theme.surface.hsvValue+0.06), 1)
                                Behavior on color {
                                    enabled: !GamemodeService.gamemodeActive
                                     ColorAnimation { duration: 80 } }
                                HoverHandler { id: icoH }
                                Image {
                                    id: icoImg
                                    anchors.centerIn: parent; width: 18; height: 18
                                    source: Theme.iconsPath + modelData.file; sourceSize: Qt.size(18,18)
                                    layer.enabled: true
                                    layer.effect: MultiEffect {
                                        colorization: 1.0
                                        colorizationColor: [Theme.muted, Theme.accent, Theme.success, Theme.accent,
                                                            Theme.color5, Theme.muted, Theme.warning, Theme.text,
                                                            Theme.color4, Theme.muted, Theme.success, Theme.accent][index]
                                    }
                                    NumberAnimation {
                                        target: icoImg; property: "rotation"; from: 0; to: 360; duration: 900
                                        loops: GamemodeService.gamemodeActive ? 0 : Animation.Infinite; running: modelData.spin
                                        onStopped: icoImg.rotation = 0
                                    }
                                }
                                MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor }

                                // REGLA — Tooltip fijo (showFixedTip): posición calculada desde el
                                // centro superior del ícono, mapeada al root Item.
                                // Si ya hay tooltip visible (_tipActive), actualiza inmediatamente
                                // sin esperar 500ms (transición suave entre íconos).
                                Timer {
                                    id: icoTipTimer; interval: 500; repeat: false
                                    running: icoH.hovered && !root._tipActive
                                    onTriggered: {
                                        var p = icoDelegate.mapToItem(root, icoDelegate.width / 2, 0)
                                        root.showFixedTip(I18n.t(modelData.labelKey), p.x, p.y)
                                    }
                                }
                                Connections {
                                    target: icoH
                                    function onHoveredChanged() {
                                        if (icoH.hovered) {
                                            if (root._tipActive) {
                                                var p = icoDelegate.mapToItem(root, icoDelegate.width / 2, 0)
                                                root.showFixedTip(I18n.t(modelData.labelKey), p.x, p.y)
                                            }
                                        } else {
                                            root.hideTip()
                                        }
                                    }
                                }
                            }
                        }
                    }

                    // ════════════════════════════════════════════════════
                    // 12 — ESTADO VACÍO
                    // ════════════════════════════════════════════════════
                    SectionDivider { label: I18n.t("designs.sections.empty") }

                    // REGLA — Empty state:
                    //   Card con fondo surface + 0.04, borde text 7%.
                    //   Ícono grande (32px) centrado, opacity 0.25.
                    //   Título: 13px bold muted, opacity 0.7.
                    //   Subtítulo: 11px muted, opacity 0.5.
                    //   ColumnLayout centrado dentro del Rectangle (anchors.centerIn).
                    //   Padding: implicitHeight = contenido + 32px.
                    Rectangle {
                        Layout.fillWidth: true; implicitHeight: emptyCol.implicitHeight + 32; radius: 12
                        color: Qt.hsva(Theme.surface.hsvHue, Math.min(1,Theme.surface.hsvSaturation), Math.min(1,Theme.surface.hsvValue+0.04), 1)
                        border.color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.07); border.width: 1

                        ColumnLayout {
                            id: emptyCol; anchors.centerIn: parent; spacing: 8
                            Image {
                                Layout.alignment: Qt.AlignHCenter
                                width: 32; height: 32
                                source: Theme.iconsPath + "search.svg"; sourceSize: Qt.size(32,32)
                                opacity: 0.25
                                layer.enabled: true
                                layer.effect: MultiEffect { colorization: 1.0; colorizationColor: Theme.muted }
                            }
                            Text {
                                Layout.alignment: Qt.AlignHCenter
                                text: I18n.t("designs.empty.title")
                                color: Theme.muted; opacity: 0.7
                                font { pixelSize: 13; bold: true; family: Theme.fontFamily }
                            }
                            Text {
                                Layout.alignment: Qt.AlignHCenter
                                text: I18n.t("designs.empty.hint")
                                color: Theme.muted; opacity: 0.5
                                font { pixelSize: 11; family: Theme.fontFamily }
                            }
                        }
                    }

                    Item { implicitHeight: 10 }

                } // flickContent
            } // Flickable

            } // ClippingRectangle

            // REGLA — Tooltip global: renderizado en el root Item (z:9999), fuera del
            // ClippingRectangle y del Flickable → nunca clipado, siempre visible.
            // x/y calculados via mapToItem(root,...) desde los delegates fuente.
            // opacity usa visible:opacity>0 para que el fade-out complete antes de ocultar.
            Item {
                id: globalTip
                z: 9999
                opacity: root._tipActive && root._tipText !== "" ? 1 : 0
                visible: opacity > 0
                Behavior on opacity {
                    enabled: !GamemodeService.gamemodeActive
                     NumberAnimation { duration: 150; easing.type: Easing.OutCubic } }
                x: root._tipX - width / 2
                y: root._tipY - height - 8
                width:  _tipBg.width
                height: _tipBg.height

                Rectangle {
                    id: _tipBg
                    width:  _tipTxt.implicitWidth + 14
                    height: _tipTxt.implicitHeight + 8
                    radius: 6
                    color:  Qt.hsva(Theme.surface.hsvHue, Math.min(1, Theme.surface.hsvSaturation), Math.min(1, Theme.surface.hsvValue + 0.16), 0.97)
                    border.color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.15)
                    border.width: 1
                    layer.enabled: true
                    layer.effect: MultiEffect {
                        shadowEnabled: true; shadowColor: "#80000000"
                        shadowBlur: 0.6; shadowVerticalOffset: 4
                    }
                    Text {
                        id: _tipTxt; anchors.centerIn: parent
                        text: root._tipText; color: Theme.text
                        font { pixelSize: 11; family: Theme.fontFamily }
                    }
                }
            }

        } // root
    } // FloatingWindow

    ContextMenu {
        id: sharedContextMenu
    }
} // ShellRoot
