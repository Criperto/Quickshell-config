import QtQuick
import QtQuick.Effects
import Quickshell
import Quickshell.Io
import Quickshell.Networking
import Quickshell.Bluetooth
import quickshell 1.0

Item {
    id: settingsMenu

    readonly property string menuIcon:  "settings"
    readonly property string menuLabel: I18n.t("gameoverlay.settings.menu_label", "Configuración")

    // ── Estado (bindings reactivos + backend) ────
    property bool wifiEnabled:        Networking.wifiEnabled
    property bool btEnabled:          Bluetooth.defaultAdapter ? Bluetooth.defaultAdapter.enabled : false
    property bool blueLightEnabled:   false
    property bool blurEnabled:        true
    property bool animationsEnabled:  true
    property string overlaySide:      "left"
    // Ruta del side.conf — inyectada por GameOverlay via Binding
    property string sideFilePath:     ""
    signal sideChangeRequested(string newSide)  // solo para UI local
    signal overlayCloseRequested()              // pide al overlay que se cierre

    // Temperatura del filtro leída del .conf
    property int _sunsetFilterTemp: 3500

    // Rutas de archivos de hyprland (el overlay corre como proceso separado,
    // no tiene acceso a HyprlandConfig singleton del shell principal)
    readonly property string _hyprDir:    (Quickshell.env("HOME") || "") + "/.config/hypr"
    readonly property string _themeLua:   _hyprDir + "/theme.lua"
    readonly property string _sunsetConf: _hyprDir + "/hyprsunset.conf"

    // ── Foco teclado ────
    property int  keyIndex:     0
    property bool inputFocused: true

    readonly property int toggleCount: 6

    // ── Colores del tema ────
    readonly property color rowBg:          "transparent"
    readonly property color rowBgHover:     Qt.rgba(Theme.color0.r, Theme.color0.g, Theme.color0.b, 0.30)
    readonly property color rowBgFocus:     Qt.rgba(Theme.color0.r, Theme.color0.g, Theme.color0.b, 0.50)
    readonly property color rowBorder:      Qt.rgba(Theme.color1.r, Theme.color1.g, Theme.color1.b, 0.50)
    readonly property color rowBorderFocus: Qt.rgba(Theme.color1.r, Theme.color1.g, Theme.color1.b, 0.80)
    readonly property color toggleOn:       Qt.rgba(Theme.color1.r, Theme.color1.g, Theme.color1.b, 1.0)
    readonly property color toggleOff:      Qt.rgba(Theme.color8.r, Theme.color8.g, Theme.color8.b, 0.35)
    readonly property color iconOn:         Qt.rgba(Theme.color1.r, Theme.color1.g, Theme.color1.b, 1.0)
    readonly property color iconOff:        Qt.rgba(Theme.color8.r, Theme.color8.g, Theme.color8.b, 0.55)

    // ── Backend: Filtro de luz azul (hyprsunset) ──────────────────────────
    // Lee el hyprsunset.conf generado por DisplaysState para sincronizar el estado.
    // Perfil con temperature = N → filtro ON.  identity = true → filtro OFF.
    FileView {
        id: sunsetConfFile
        path: settingsMenu._sunsetConf
        watchChanges: true
        preload: true
        onLoaded:      settingsMenu._parseSunsetConf(text())
        onFileChanged: reload()
    }

    function _parseSunsetConf(txt) {
        var lines      = (txt || "").split("\n")
        var filterTemp = 3500
        var hasIdent   = false
        var hasTemp    = false
        for (var i = 0; i < lines.length; i++) {
            var raw = lines[i]
            var ft  = raw.match(/^#\s*qs-filter-temp:\s*(\d+)/)
            if (ft) { filterTemp = parseInt(ft[1]) || 3500; continue }
            var stripped = raw.replace(/#.*$/, "").trim()
            if (stripped === "identity = true") hasIdent = true
            if (stripped.startsWith("temperature"))  hasTemp  = true
        }
        settingsMenu._sunsetFilterTemp  = filterTemp
        settingsMenu.blueLightEnabled   = hasTemp && !hasIdent
    }

    // Toggle via hyprctl hyprsunset IPC (sin matar/reiniciar el proceso)
    Process {
        id: sunsetToggleProc
        running: false
        property bool targetOn: false
        command: targetOn
            ? ["bash", "-c",
               "pgrep -x hyprsunset >/dev/null || (hyprsunset >/dev/null 2>&1 &); " +
               "sleep 0.05; hyprctl hyprsunset temperature " + settingsMenu._sunsetFilterTemp]
            : ["bash", "-c", "hyprctl hyprsunset identity"]
    }

    // ── Backend: Blur ─────────────────────────────────────────────────────
    // Lee theme.lua al cargar. Al togglear: edita el Lua con sed + hyprctl keyword
    // (instantáneo) + hyprctl reload (persiste).
    FileView {
        id: themeLuaFile
        path: settingsMenu._themeLua
        watchChanges: true
        preload: true
        onLoaded:      settingsMenu._parseThemeLua(text())
        onFileChanged: reload()
    }

    function _parseThemeLua(txt) {
        if (!txt) return
        var mBlur = txt.match(/[bB]lur\s*=\s*\{[^}]*enabled\s*=\s*(true|false)/)
        if (mBlur) settingsMenu.blurEnabled = (mBlur[1] === "true")

        var mAnim = txt.match(/animations\s*=\s*\{[^}]*enabled\s*=\s*(true|false)/)
        if (mAnim) settingsMenu.animationsEnabled = (mAnim[1] === "true")
    }

    // Aplica hyprctl keyword en vivo y recarga hyprland para persistir
    Process {
        id: hyprThemeProc
        running: false
        command: ["bash", "-c", "true"]  // se sobreescribe antes de running = true
    }

    // Escribe theme.lua con el mismo mecanismo que HyprlandConfig.writeTheme():
    // lee el contenido completo, aplica regex JS (multiline), escribe con setText().
    // Luego dispara hyprctl keyword (vivo) + hyprctl reload (persistir).
    function _writeTheme(writeBlur, newBlur, writeAnim, newAnim) {
        var content = themeLuaFile.text()
        if (!content) return

        if (writeBlur)
            content = content.replace(
                /([bB]lur\s*=\s*\{[^}]*enabled\s*=\s*)(true|false)/,
                "$1" + (newBlur ? "true" : "false"))

        if (writeAnim)
            content = content.replace(
                /(animations\s*=\s*\{[^}]*enabled\s*=\s*)(true|false)/,
                "$1" + (newAnim ? "true" : "false"))

        themeLuaFile.setText(content)

        // Aplicar en vivo + reload persistente (debounce 100ms)
        var parts = []
        if (writeBlur)
            parts.push("hyprctl keyword decoration:blur:enabled " + (newBlur ? "true" : "false"))
        if (writeAnim)
            parts.push("hyprctl keyword animations:enabled " + (newAnim ? "true" : "false"))
        parts.push("sleep 0.1 && hyprctl reload")
        hyprThemeProc.command = ["bash", "-c", parts.join("; ")]
        hyprThemeProc.running = true
    }

    // ── Navegación por teclado ────
    Keys.onPressed: event => {
        if (event.key === Qt.Key_Down) {
            keyIndex = (keyIndex + 1) % toggleCount
            event.accepted = true
        } else if (event.key === Qt.Key_Up) {
            keyIndex = (keyIndex + toggleCount - 1) % toggleCount
            event.accepted = true
        } else if (event.key === Qt.Key_Return || event.key === Qt.Key_Space) {
            switch (keyIndex) {
                case 0: Networking.wifiEnabled = !Networking.wifiEnabled; break
                case 1: if (Bluetooth.defaultAdapter) Bluetooth.defaultAdapter.enabled = !Bluetooth.defaultAdapter.enabled; break
                case 2: _toggleBlueLight(); break
                case 3: _toggleBlur(); break
                case 4: _toggleAnimations(); break
                case 5: _toggleSide(); break
            }
            event.accepted = true
        }
    }

    function _toggleBlueLight() {
        var newVal = !settingsMenu.blueLightEnabled
        settingsMenu.blueLightEnabled = newVal
        sunsetToggleProc.targetOn = newVal
        sunsetToggleProc.running  = true
    }

    function _toggleBlur() {
        var newVal = !settingsMenu.blurEnabled
        settingsMenu.blurEnabled = newVal
        settingsMenu._writeTheme(true, newVal, false, settingsMenu.animationsEnabled)
    }

    function _toggleAnimations() {
        var newVal = !settingsMenu.animationsEnabled
        settingsMenu.animationsEnabled = newVal
        settingsMenu._writeTheme(false, settingsMenu.blurEnabled, true, newVal)
    }

    // Escribe side.conf con el nuevo lado + orden actual de menús.
    // SettingsMenu no conoce el orden (lo maneja GameOverlay), así que
    // solo actualiza la clave `side`; la clave `order` se preserva con sed.
    Process {
        id: writeSideProc
        running: false
        property string newSide: "left"
        command: [
            "bash", "-c",
            // Si el archivo existe: reemplazar la línea `side = ...` con sed.
            // Si no existe: crearlo desde cero (fallback seguro).
            "FILE='" + settingsMenu.sideFilePath + "'; " +
            "if [ -f \"$FILE\" ]; then " +
            "  sed -i 's/^side[[:space:]]*=.*/side = " + writeSideProc.newSide + "/' \"$FILE\"; " +
            "else " +
            "  printf '# Game Overlay config\\nside = " + writeSideProc.newSide + "\\n' > \"$FILE\"; " +
            "fi"
        ]
    }

    function _toggleSide() {
        if (!settingsMenu.sideFilePath) return
        var newSide = settingsMenu.overlaySide === "left" ? "right" : "left"
        settingsMenu.overlaySide = newSide
        // 1. Persiste el cambio en side.conf
        writeSideProc.newSide  = newSide
        writeSideProc.running  = true
        // 2. Señal local (para UI reactiva)
        settingsMenu.sideChangeRequested(newSide)
        // 3. Cierra el overlay — al reabrirse el FileView habrá detectado el cambio
        settingsMenu.overlayCloseRequested()
    }

    // ── Componente reutilizable: fila de toggle ────
    component SettingsRow: Rectangle {
        id: rowRoot

        property int    rowIndex:   0
        property bool   isOn:       false
        property string iconSource: ""
        property string labelText:  ""

        signal toggled()

        width: parent.width
        height: 54
        radius: 10

        color: (settingsMenu.inputFocused && settingsMenu.keyIndex === rowIndex)
            ? settingsMenu.rowBgFocus
            : (hoverArea.containsMouse ? settingsMenu.rowBgHover : settingsMenu.rowBg)

        border.color: (settingsMenu.inputFocused && settingsMenu.keyIndex === rowIndex)
            ? settingsMenu.rowBorderFocus
            : settingsMenu.rowBorder
        border.width: 1

        Behavior on color        { ColorAnimation { duration: 160 } }
        Behavior on border.color { ColorAnimation { duration: 160 } }

        // ── Ícono ──
        Item {
            id: iconSlot
            width: 20; height: 20
            anchors.verticalCenter: parent.verticalCenter
            anchors.left: parent.left; anchors.leftMargin: 14

            Image {
                id: iconImg
                anchors.fill: parent
                source: rowRoot.iconSource
                sourceSize: Qt.size(20, 20); smooth: true
                visible: false
            }
            MultiEffect {
                source: iconImg; anchors.fill: parent
                colorization: 1.0
                colorizationColor: rowRoot.isOn ? settingsMenu.iconOn : settingsMenu.iconOff
                Behavior on colorizationColor { ColorAnimation { duration: 200 } }
            }
        }

        // ── Label ──
        Text {
            anchors.verticalCenter: parent.verticalCenter
            anchors.left: iconSlot.right; anchors.leftMargin: 11
            text: rowRoot.labelText
            color: rowRoot.isOn
                ? Qt.rgba(Theme.color15.r, Theme.color15.g, Theme.color15.b, 0.92)
                : Qt.rgba(Theme.color8.r,  Theme.color8.g,  Theme.color8.b,  0.80)
            font.family: Theme.fontFamily
            font.pointSize: 11
            font.weight: rowRoot.isOn ? Font.Medium : Font.Normal
            Behavior on color { ColorAnimation { duration: 200 } }
        }

        // ── Toggle switch ──
        Item {
            id: toggleSlot
            width: 40; height: 20
            anchors.verticalCenter: parent.verticalCenter
            anchors.right: parent.right; anchors.rightMargin: 14

            Rectangle {
                anchors.fill: parent
                radius: 4
                color: rowRoot.isOn ? settingsMenu.toggleOn : settingsMenu.toggleOff
                Behavior on color { ColorAnimation { duration: 200 } }
            }
            Rectangle {
                width: 14; height: 14; radius: 3
                anchors.verticalCenter: parent.verticalCenter
                x: rowRoot.isOn ? 23 : 3
                color: Theme.text
                Behavior on x { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
            }
        }

        // ── Hover / click ──
        MouseArea {
            id: hoverArea
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onEntered: settingsMenu.keyIndex = rowRoot.rowIndex
            onClicked: { settingsMenu.keyIndex = rowRoot.rowIndex; rowRoot.toggled() }
        }
    }

    // ── UI ────
    Column {
        anchors {
            top: parent.top; left: parent.left; right: parent.right
            topMargin: 28; leftMargin: 16; rightMargin: 16
        }
        spacing: 0

        Text {
            width: parent.width
            text: I18n.t("gameoverlay.settings.title", "Configuración")
            color: Qt.rgba(Theme.color15.r, Theme.color15.g, Theme.color15.b, 0.92)
            font.family: Theme.fontFamily
            font.pointSize: 13
            font.weight: Font.Medium
        }

        Item { width: parent.width; height: 3 }

        Text {
            width: parent.width
            text: I18n.t("gameoverlay.settings.subtitle", "Ajustes rápidos")
            color: Qt.rgba(Theme.color8.r, Theme.color8.g, Theme.color8.b, 0.80)
            font.family: Theme.fontFamily
            font.pointSize: 9.5
            font.weight: Font.Normal
        }

        Item { width: parent.width; height: 18 }

        // ── WiFi ────
        SettingsRow {
            rowIndex:   0
            isOn:       settingsMenu.wifiEnabled
            iconSource: Theme.iconsPath + (wifiEnabled ? "wifi-3.svg" : "wifi-off.svg")
            labelText:  I18n.t("gameoverlay.settings.wifi_label", "WiFi")
            onToggled:  Networking.wifiEnabled = !Networking.wifiEnabled
        }

        Item { width: parent.width; height: 9 }

        // ── Bluetooth ────
        SettingsRow {
            rowIndex:   1
            isOn:       settingsMenu.btEnabled
            iconSource: Theme.iconsPath + (btEnabled ? "bluetooth-connected.svg" : "bluetooth-off.svg")
            labelText:  I18n.t("gameoverlay.settings.bluetooth_label", "Bluetooth")
            opacity:    Bluetooth.defaultAdapter ? 1.0 : 0.4
            enabled:    Bluetooth.defaultAdapter !== null
            onToggled:  {
                if (Bluetooth.defaultAdapter)
                    Bluetooth.defaultAdapter.enabled = !Bluetooth.defaultAdapter.enabled
            }
        }

        Item { width: parent.width; height: 9 }

        // ── Blue light filter ────
        SettingsRow {
            rowIndex:   2
            isOn:       settingsMenu.blueLightEnabled
            iconSource: Theme.iconsPath + "lightbulb.svg"
            labelText:  I18n.t("gameoverlay.settings.blue_light_label", "Filtro de luz azul")
            onToggled:  settingsMenu._toggleBlueLight()
        }

        Item { width: parent.width; height: 9 }

        // ── Blur ────
        SettingsRow {
            rowIndex:   3
            isOn:       settingsMenu.blurEnabled
            iconSource: Theme.iconsPath + "monitor.svg"
            labelText:  I18n.t("gameoverlay.settings.blur_label", "Blur")
            onToggled:  settingsMenu._toggleBlur()
        }

        Item { width: parent.width; height: 9 }

        // ── Animations ────
        SettingsRow {
            rowIndex:   4
            isOn:       settingsMenu.animationsEnabled
            iconSource: Theme.iconsPath + "rocket-launch.svg"
            labelText:  I18n.t("gameoverlay.settings.animations_label", "Animaciones")
            onToggled:  settingsMenu._toggleAnimations()
        }

        Item { width: parent.width; height: 9 }

        // ── Side position ────
        SettingsRow {
            rowIndex:   5
            isOn:       settingsMenu.overlaySide === "right"
            iconSource: Theme.iconsPath + (overlaySide === "left" ? "chevron-left.svg" : "chevron-right.svg")
            labelText:  overlaySide === "left"
                ? I18n.t("gameoverlay.settings.side_left_label",  "Posición: Izquierda")
                : I18n.t("gameoverlay.settings.side_right_label", "Posición: Derecha")
            onToggled:  settingsMenu._toggleSide()
        }
    }
}
