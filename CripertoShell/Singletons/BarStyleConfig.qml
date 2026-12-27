pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland
import CripertoShell 1.0
import "BarLayoutLogic.js" as BarLogic
Singleton {
    id: root

    readonly property var schema: [
        // 1. Ubicación y Estilo
        { header: I18n.t("bar.header_general", "Ubicación y estilo"),
          key: "barStyle", type: "enum",
          default: "floating",
          values: ["bar", "bar-curved", "floating", "islands", "dynamic-island"],
          labels: [I18n.t("bar.style.label_bar"), I18n.t("bar.style.label_curved"), I18n.t("bar.style.label_floating"), I18n.t("bar.style.label_islands", "Islas"), I18n.t("bar.style.label_dynamic_island", "Dynamic Island")],
          label: I18n.t("bar.style.title"),
          comment: I18n.t("bar.style.comment") },
        { key: "barPosition", type: "enum",
          default: "top",
          values: ["top", "bottom", "left", "right"],
          labels: [I18n.t("bar.position.label_top"), I18n.t("bar.position.label_bottom"), I18n.t("bar.position.label_left", "Izquierda"), I18n.t("bar.position.label_right", "Derecha")],
          label: I18n.t("bar.position.title"),
          comment: I18n.t("bar.position.comment") },
        { key: "barHeight", type: "int", min: 18, max: 56, default: 30,
          label: I18n.t("bar.bar_height"),
          comment: I18n.t("bar.bar_height_comment") },
        { key: "autoHide", type: "bool",
          default: false,
          label: I18n.t("bar.autohide.title"),
          comment: I18n.t("bar.autohide.comment") },

        // 2. Superficie, Geometría y Espaciado
        { header: I18n.t("bar.header_appearance"),
          key: "bgOpacity", type: "real", min: 0.0, max: 1.0, default: 0.50,
          label: I18n.t("bar.bg_opacity") },
        { key: "floatingRadius", type: "int", min: -1, max: 30, default: -1,
          syncFrom: "Hyprland", suffix: " px",
          showIf: "barStyle:floating",
          label: I18n.t("bar.floating_radius.title"),
          comment: I18n.t("bar.floating_radius.comment") },
        { key: "islandRadius", type: "int", min: -1, max: 30, default: -1,
          syncFrom: "Hyprland", suffix: " px",
          showIf: "barStyle:islands|dynamic-island",
          label: I18n.t("bar.island_radius.title", "Radio de islas"),
          comment: I18n.t("bar.island_radius.comment", "Redondeo de las esquinas de las islas (-1 sincroniza con Hyprland)") },
        { key: "floatingMargin", type: "int", min: -1, max: 40, default: -1,
          syncFrom: "Hyprland", suffix: " px",
          showIf: ["!barStyle:bar", "!barStyle:bar-curved"],
          label: I18n.t("bar.floating_margin.title"),
          comment: I18n.t("bar.floating_margin.comment") },
        { key: "islandSpacing", type: "int", min: -1, max: 32, default: -1,
          syncFrom: "Hyprland", suffix: " px",
          showIf: "barStyle:islands|dynamic-island",
          label: I18n.t("bar.island_spacing.title", "Separación entre islas"),
          comment: I18n.t("bar.island_spacing.comment", "Espacio mínimo entre las islas flotantes de la barra (-1 sincroniza con Hyprland)") },
        { key: "islandUseBarOpacity", type: "bool", default: true,
          showIf: "barStyle:islands|dynamic-island",
          label: I18n.t("bar.island_use_bar_opacity.title", "Usar opacidad general de barra"),
          comment: I18n.t("bar.island_use_bar_opacity.comment", "Mantiene la opacidad de las islas sincronizada con la opacidad principal") },
        { key: "islandOpacity", type: "real", min: 0.0, max: 1.0, default: 0.65,
          showIf: ["barStyle:islands|dynamic-island", "!islandUseBarOpacity"],
          label: I18n.t("bar.island_opacity.title", "Opacidad de islas"),
          comment: I18n.t("bar.island_opacity.comment", "Transparencia individual de las cápsulas de islas") },
        { key: "barSidePadding", type: "int", min: 0, max: 32, default: 14, suffix: " px",
          label: I18n.t("bar.side_padding.title", "Margen interno lateral"),
          comment: I18n.t("bar.side_padding.comment", "Espacio en los extremos izquierdo y derecho de la barra") },
        { key: "widgetSpacing", type: "int", min: 0, max: 20, default: 3, suffix: " px",
          label: I18n.t("bar.widget_spacing.title", "Espacio entre widgets"),
          comment: I18n.t("bar.widget_spacing.comment", "Separación horizontal o vertical entre widgets de la barra") },
        { key: "notchSpace", type: "int", min: 0, max: 500, default: 0,
          widget: "spinbox", step: 5, suffix: " px",
          label: I18n.t("bar.notch_space.title"),
          comment: I18n.t("bar.notch_space.comment") },

        // 3. Bordes y Brillo
        { header: I18n.t("bar.header_borders", "Bordes y destello"),
          key: "borderEnabled", type: "bool", default: false,
          label: I18n.t("bar.border_enabled.title", "Borde decorativo"),
          comment: I18n.t("bar.border_enabled.comment", "Muestra un borde sutil o de acento alrededor de la barra o islas") },
        { key: "borderWidth", type: "int", min: 1, max: 6, default: 1, suffix: " px",
          disabledWhen: { key: "borderEnabled", equals: false },
          label: I18n.t("bar.border_width.title", "Grosor del borde") },
        { key: "borderColorMode", type: "enum",
          values: ["ambient", "accent", "custom"], default: "ambient",
          labels: [I18n.t("config.dock.border_mode_ambient"), I18n.t("config.dock.border_mode_accent"), I18n.t("config.dock.border_mode_custom")],
          disabledWhen: { key: "borderEnabled", equals: false },
          label: I18n.t("bar.border_color_mode.title", "Color del borde") },
        { key: "specularHighlight", type: "bool", default: true,
          showIf: ["borderEnabled", "borderColorMode:ambient"],
          label: I18n.t("bar.specular_highlight.title", "Destello especular superior"),
          comment: I18n.t("bar.specular_highlight.comment", "Reflejo de luz en el borde superior de la barra flotante o islas") },
        { key: "borderGradientEnabled", type: "bool", default: false,
          showIf: ["borderEnabled", "!borderColorMode:ambient"],
          label: I18n.t("bar.border_gradient.title", "Borde con gradiente") },
        { key: "borderGradientAngle", type: "int", min: 0, max: 360, default: 90, suffix: "°",
          showIf: ["borderEnabled", "!borderColorMode:ambient", "borderGradientEnabled"],
          label: I18n.t("bar.border_gradient_angle.title", "Ángulo del gradiente") },
        { key: "customBorderColor", type: "color", default: "#ffffff",
          showIf: ["borderEnabled", "borderColorMode:custom"],
          label: I18n.t("bar.custom_border_color.title", "Color de borde") },
        { key: "customBorderColor2", type: "color", default: "#5599ff",
          showIf: ["borderEnabled", "borderColorMode:custom", "borderGradientEnabled"],
          label: I18n.t("bar.custom_border_color2.title", "Color secundario del borde") },

        // 4. Espacios de trabajo
        { header: I18n.t("bar.header_workspaces", "Espacios de trabajo"),
          key: "hideWorkspaces", type: "bool",
          default: false,
          label: I18n.t("bar.workspace_hide.title"),
          comment: I18n.t("bar.workspace_hide.comment") },
        { key: "workspaceStyle", type: "enum",
          default: "pill",
          showIf: "!hideWorkspaces",
          values: ["pill", "dot", "line", "square"],
          labels: [I18n.t("bar.workspace_style.pill", "Píldora"), I18n.t("bar.workspace_style.dot", "Puntos"), I18n.t("bar.workspace_style.line", "Línea"), I18n.t("bar.workspace_style.square", "Cuadrado")],
          label: I18n.t("bar.workspace_style.title", "Forma de workspaces"),
          comment: I18n.t("bar.workspace_style.comment", "Estilo visual de los indicadores de espacios de trabajo") },
        { key: "onlyOccupiedWorkspaces", type: "bool",
          default: false,
          showIf: "!hideWorkspaces",
          label: I18n.t("bar.workspace_only_occupied.title", "Solo workspaces ocupados"),
          comment: I18n.t("bar.workspace_only_occupied.comment", "Oculta los workspaces vacíos salvo el activo") },
        { key: "workspaceLabelStyle", type: "enum",
          default: "numbers",
          showIf: ["!hideWorkspaces", "!hideWorkspaceLabels"],
          values: ["numbers", "roman", "japanese"],
          labels: [I18n.t("bar.workspace_label.label_numbers"), I18n.t("bar.workspace_label.label_roman"), I18n.t("bar.workspace_label.label_japanese")],
          label: I18n.t("bar.workspace_label.title"),
          comment: I18n.t("bar.workspace_label.comment") },
        { key: "hideWorkspaceLabels", type: "bool",
          default: false,
          showIf: "!hideWorkspaces",
          label: I18n.t("bar.workspace_hide_labels.title"),
          comment: I18n.t("bar.workspace_hide_labels.comment") },
        { key: "showWorkspaceLabelsOnSuper", type: "bool",
          default: false,
          showIf: ["!hideWorkspaces", "hideWorkspaceLabels"],
          label: I18n.t("bar.workspace_show_labels_on_super.title"),
          comment: I18n.t("bar.workspace_show_labels_on_super.comment") },

        // 5. OSD y Privacidad
        { header: I18n.t("bar.header_osd_privacy", "Indicadores OSD y privacidad"),
          key: "osdMode", type: "enum",
          default: "workspaces_morph",
          values: ["workspaces_morph", "center_bar", "unified_osd"],
          labels: [I18n.t("bar.osd_mode.workspaces_morph", "Morph en Workspaces"), I18n.t("bar.osd_mode.center_bar", "Widget OSD en barra"), I18n.t("bar.osd_mode.unified_osd", "OSD flotante")],
          label: I18n.t("bar.osd_mode.title", "Modo de OSD en barra"),
          comment: I18n.t("bar.osd_mode.comment", "Dónde se muestran los indicadores de volumen y brillo al ajustarlos") },
        { key: "barOsdStyle", type: "enum",
          default: "inline",
          showIf: "osdMode:center_bar",
          values: ["workspaces_morph", "inline", "pill", "tinted"],
          labels: [I18n.t("bar.osd_style.workspaces_morph", "Estilo Morph"), I18n.t("bar.osd_style.inline", "Sin píldora"), I18n.t("bar.osd_style.pill", "Píldora"), I18n.t("bar.osd_style.tinted", "Tinte acento")],
          label: I18n.t("bar.osd_style.title", "Estilo del OSD en barra"),
          comment: I18n.t("bar.osd_style.comment", "Apariencia integrada o en píldora para el indicador OSD") },
        { key: "privacyDot", type: "bool",
          default: true,
          label: I18n.t("bar.privacy_dot.title"),
          comment: I18n.t("bar.privacy_dot.comment") },
        { key: "privacyDotAnimation", type: "bool",
          default: true,
          label: I18n.t("bar.privacy_dot_animation.title"),
          comment: I18n.t("bar.privacy_dot_animation.comment") },

        // 6. Propiedades internas
        { key: "monitorMode", type: "enum", internal: true, default: "all", values: ["all", "primary", "selected"] },
        { key: "enabledMonitors", type: "list", separator: ";", internal: true, default: [] },
        { key: "barLayoutJson", type: "string", internal: true, default: JSON.stringify(BarLogic.defaultLayout()) },
        { key: "widgetConfigsJson", type: "string", internal: true, default: "{}" },
        { key: "customBarButtonsJson", type: "string", internal: true, default: "[]" },
        { key: "monitorOverridesJson", type: "string", internal: true, default: "{}" }
    ]

    property string barStyle: "floating"
    readonly property string effectiveBarStyle: GamemodeService.gamemodeActive ? "bar" : barStyle
    property int floatingRadius: -1
    property int islandRadius: -1
    property int floatingMargin: -1
    property int islandSpacing: -1
    property bool islandUseBarOpacity: true
    property real islandOpacity: 0.65
    readonly property real effectiveIslandOpacity: GamemodeService.gamemodeActive ? 1.0 : (islandUseBarOpacity ? effectiveBgOpacity : islandOpacity)
    property int widgetSpacing: 3
    property int barSidePadding: 14
    property bool borderEnabled: false
    property int borderWidth: 1
    property string borderColorMode: "ambient"
    property bool specularHighlight: true
    property bool borderGradientEnabled: false
    property int borderGradientAngle: 90
    property color customBorderColor: "#ffffff"
    property color customBorderColor2: "#5599ff"
    property string workspaceStyle: "pill"
    property bool onlyOccupiedWorkspaces: false
    property string osdMode: "workspaces_morph"
    property string barOsdStyle: "inline"
    property string monitorMode: "all"
    property var enabledMonitors: []
    property string barLayoutJson: JSON.stringify(BarLogic.defaultLayout())
    property string widgetConfigsJson: "{}"
    property string customBarButtonsJson: "[]"
    property string monitorOverridesJson: "{}"

    // Runtime-only edit mode state
    property bool editMode: false
    property string selectedEditWidgetId: ""

    property var barLayout: BarLogic.defaultLayout()
    property var widgetConfigs: ({})
    property var customBarButtons: []
    property var _customButtonByIdMap: ({})
    property var monitorOverrides: ({})

    readonly property bool isHorizontal: barPosition === "top" || barPosition === "bottom"
    readonly property int effectiveFloatingRadius: floatingRadius === -1
        ? Math.min(30, Math.max(0, HyprlandConfig.rounding))
        : Math.max(0, Math.min(30, floatingRadius))
    readonly property int effectiveIslandRadius: islandRadius === -1
        ? Math.min(30, Math.max(0, HyprlandConfig.rounding))
        : Math.max(0, Math.min(30, islandRadius))
    readonly property int effectiveIslandSpacing: islandSpacing === -1
        ? Math.min(32, Math.max(4, HyprlandConfig.gapsOut))
        : Math.max(4, Math.min(32, islandSpacing))
    readonly property int effectiveFloatingMargin: GamemodeService.gamemodeActive
        ? 0
        : (floatingMargin === -1
            ? Math.min(40, Math.max(0, HyprlandConfig.gapsOut))
            : Math.max(0, Math.min(40, floatingMargin)))
    property bool hideWorkspaces: false
    property string workspaceLabelStyle: "numbers"
    property bool hideWorkspaceLabels: false
    property bool showWorkspaceLabelsOnSuper: false
    property bool superPressed: false
    // Runtime-only: oculta temporalmente la barra vía IPC (no persistido; vuelve a false al reiniciar/recargar).
    property bool forceHidden: false

    // Registro de visibilidad real de la barra por monitor (para OSDs)
    property var barVisibleByScreen: ({})
    // Geometría viva de la isla central por monitor (para morphing de Overview)
    property var centerIslandGeoByScreen: ({})
    property string overviewMorphScreen: ""

    function setScreenBarVisibility(screenName, visible) {
        if (!screenName) return
        if (barVisibleByScreen[screenName] === visible) return
        var copy = Object.assign({}, barVisibleByScreen)
        copy[screenName] = visible
        barVisibleByScreen = copy
    }

    function _sameColor(a, b) {
        if (a === b) return true
        if (!a || !b) return false
        try {
            return Qt.colorEqual(a, b)
        } catch (e) {
            return String(a) === String(b)
        }
    }

    function setCenterIslandGeo(screenName, geo) {
        if (!screenName) return
        var next = geo || ({ valid: false })
        var prev = centerIslandGeoByScreen[screenName]
        var nextValid = !!next.valid
        if (prev) {
            var prevValid = !!prev.valid
            if (!prevValid && !nextValid) return
            if (prevValid && nextValid
                && Math.abs((prev.x || 0) - (next.x || 0)) < 0.01
                && Math.abs((prev.y || 0) - (next.y || 0)) < 0.01
                && Math.abs((prev.width || 0) - (next.width || 0)) < 0.01
                && Math.abs((prev.height || 0) - (next.height || 0)) < 0.01
                && Math.abs((prev.radius || 0) - (next.radius || 0)) < 0.01
                && (prev.borderWidth || 0) === (next.borderWidth || 0)
                && _sameColor(prev.bgColor, next.bgColor)
                && _sameColor(prev.borderColor, next.borderColor)) {
                return
            }
        } else if (!nextValid) {
            return
        }
        var copy = Object.assign({}, centerIslandGeoByScreen)
        copy[screenName] = next
        centerIslandGeoByScreen = copy
    }

    function centerIslandGeoForScreen(screenName) {
        if (!screenName || !centerIslandGeoByScreen) return ({ valid: false })
        return centerIslandGeoByScreen[screenName] || ({ valid: false })
    }

    Timer {
        id: comboReleaseTimer
        interval: 550
        repeat: false
        onTriggered: root.superPressed = false
    }

    // Detección de Super vía archivo en tmpfs (cero subprocesos)
    // Hyprland escribe 1/0 a $XDG_RUNTIME_DIR/qs_super_state con echo (builtin, ~1ms).
    // FileView lo detecta via inotify — sin fork+exec de qs (~44ms).
    // Elimina la tormenta de procesos al spamear WIN.
    readonly property string _superStatePath: {
        var rt = Quickshell.env("XDG_RUNTIME_DIR")
        if (rt && rt.length > 0) return rt + "/qs_super_state"
        var u = Quickshell.env("USER") || "user"
        return "/dev/shm/qs_super_state_" + u
    }

    FileView {
        id: superStateFile
        path: root._superStatePath
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: {
            var v = text().trim()
            var isPressed = (v === "1")
            if (!isPressed) {
                comboReleaseTimer.stop()
            }
            root.superPressed = isPressed
        }
    }

    // Fallback IPC (para qs ipc call panel setSuperPressed manual/debug)
    function setSuperPressed(pressed) {
        var isPressed = (pressed === true || pressed === "true" || pressed === 1 || pressed === "1")
        if (!isPressed) {
            comboReleaseTimer.stop()
        }
        root.superPressed = isPressed
    }

    Connections {
        target: HyprlandEvents
        function onWorkspaceChanged() {
            if (root.superPressed) {
                comboReleaseTimer.restart()
            }
        }
    }

    property bool autoHide: false
    property string barPosition: "top"
    property real bgOpacity: 0.50
    readonly property real appletOpacity: GeneralConfig.appletOpacity / 100.0
    property int barHeight: 30
    property int notchSpace: 0
    property bool privacyDot: true
    property bool privacyDotAnimation: true

    readonly property real effectiveBgOpacity: GamemodeService.gamemodeActive ? 1.0 : bgOpacity
    readonly property real effectiveAppletOpacity: GeneralConfig.effectiveAppletOpacity

    function exclusionZoneFor(effStyle, effHeight, autoHide) {
        if (autoHide) return 0
        var h = (effHeight !== undefined && effHeight > 0) ? effHeight : root.barHeight
        if (effStyle === "floating" || effStyle === "islands" || effStyle === "dynamic-island") {
            var m = root.effectiveFloatingMargin
            var g = HyprlandConfig.gapsOut
            return Math.max(0, h + (m * 2) + (Math.round(m * 0.5) + 4) - g)
        }
        return h
    }

    readonly property int effectiveExclusionZone: exclusionZoneFor(effectiveBarStyle, barHeight, autoHide)

    readonly property bool barAtBottom: barPosition === "bottom"
    readonly property int barOffset: autoHide ? barHeight : 0
    readonly property int barTopOffset: barAtBottom ? 0 : barOffset
    readonly property int barBottomOffset: barAtBottom ? barOffset : 0

    readonly property color appletBgColor: Qt.hsva(Theme.surface.hsvHue,
                                                   Math.min(1, Theme.surface.hsvSaturation),
                                                   Math.min(1, Theme.surface.hsvValue + 0.1),
                                                   effectiveAppletOpacity)

    function _updateSuperKeybinds() {
        if (root.showWorkspaceLabelsOnSuper) {
            var sp = root._superStatePath.replace(/'/g, "'\\''");
            // Usa echo (builtin) → $XDG_RUNTIME_DIR/qs_super_state en vez de qs ipc call (fork+exec pesado).
            Quickshell.execDetached([
                "hyprctl", "eval",
                "hl.bind('Super_L', hl.dsp.exec_cmd('echo 1 > " + sp + "'), { non_consuming = true }); " +
                "hl.bind('Super_L', hl.dsp.exec_cmd('echo 0 > " + sp + "'), { release = true, non_consuming = true }); " +
                "hl.bind('SUPER + Super_L', hl.dsp.exec_cmd('echo 0 > " + sp + "'), { release = true, non_consuming = true }); " +
                "hl.bind('Super_R', hl.dsp.exec_cmd('echo 1 > " + sp + "'), { non_consuming = true }); " +
                "hl.bind('Super_R', hl.dsp.exec_cmd('echo 0 > " + sp + "'), { release = true, non_consuming = true }); " +
                "hl.bind('SUPER + Super_R', hl.dsp.exec_cmd('echo 0 > " + sp + "'), { release = true, non_consuming = true })"
            ])
        }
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

    function formatWorkspaceLabel(wsId) {
        var style = root.workspaceLabelStyle;
        if (style === "roman") return toRoman(wsId);
        if (style === "japanese") return toJapanese(wsId);
        return wsId.toString();
    }

    property bool loaded: false

    function _syncJsonState() {
        var validMap = (typeof BarWidgetRegistry !== "undefined" && BarWidgetRegistry)
            ? BarWidgetRegistry.validTypeMap()
            : null
        barLayout = BarLogic.normalizeLayout(barLayoutJson, validMap)
        widgetConfigs = BarLogic.normalizeWidgetConfigs(widgetConfigsJson)
        monitorOverrides = BarLogic.normalizeMonitorOverrides(monitorOverridesJson)
        var btns = BarLogic.normalizeCustomButtons(customBarButtonsJson)
        var bMap = ({})
        for (var i = 0; i < btns.length; i++) {
            bMap[btns[i].id] = btns[i]
        }
        _customButtonByIdMap = bMap
        customBarButtons = btns
    }

    onBarLayoutJsonChanged: _syncJsonState()
    onWidgetConfigsJsonChanged: _syncJsonState()
    onCustomBarButtonsJsonChanged: _syncJsonState()
    onMonitorOverridesJsonChanged: _syncJsonState()

    function isEnabledOnScreen(screenName, screensList) {
        if (screenName && monitorOverrides[screenName] && monitorOverrides[screenName].enabled === false) {
            return false
        }
        if (monitorMode === "primary") {
            var prim = (Hyprland.focusedMonitor && Hyprland.focusedMonitor.name)
                ? Hyprland.focusedMonitor.name
                : ((screensList && screensList.length > 0 && screensList[0] && screensList[0].name) ? screensList[0].name : "")
            return !screenName || screenName === prim
        }
        if (monitorMode === "selected") {
            var list = enabledMonitors || []
            if (list.length === 0) return true
            return list.indexOf(screenName) !== -1
        }
        return true
    }

    function effectiveConfigForScreen(screenName) {
        var base = {
            barStyle: root.barStyle,
            barPosition: root.barPosition,
            barHeight: root.barHeight,
            bgOpacity: root.bgOpacity,
            autoHide: root.autoHide
        }
        var res = BarLogic.resolveScreenSettings(base, root.monitorOverrides, screenName)
        if (GamemodeService.gamemodeActive) {
            res.barStyle = "bar"
            res.bgOpacity = 1.0
        }
        return res
    }

    function effectiveLayoutForScreen(screenName) {
        var ov = (screenName && root.monitorOverrides[screenName]) ? root.monitorOverrides[screenName] : null
        if (ov && ov.barLayout && typeof ov.barLayout === "object") {
            var validMap = (typeof BarWidgetRegistry !== "undefined" && BarWidgetRegistry)
                ? BarWidgetRegistry.validTypeMap()
                : null
            return BarLogic.normalizeLayout(ov.barLayout, validMap)
        }
        return root.barLayout
    }

    function getWidgetConfig(instanceId, type) {
        var def = (typeof BarWidgetRegistry !== "undefined" && BarWidgetRegistry)
            ? BarWidgetRegistry.defaultConfigFor(type)
            : ({})
        var saved = (instanceId && root.widgetConfigs[instanceId]) ? root.widgetConfigs[instanceId] : null
        if (!saved) return def
        return Object.assign({}, def, saved)
    }

    function setWidgetConfig(instanceId, patch) {
        if (!instanceId || !patch || typeof patch !== "object") return
        var copy = BarLogic.cloneObj(root.widgetConfigs)
        copy[instanceId] = Object.assign({}, copy[instanceId] || {}, patch)
        var nextJson = JSON.stringify(copy)
        if (root.widgetConfigsJson !== nextJson) {
            root.widgetConfigsJson = nextJson
        }
    }

    function hasWidgetType(type, screenName) {
        if (!type) return false
        var layout = screenName ? root.effectiveLayoutForScreen(screenName) : root.barLayout
        if (!layout) return false
        var zones = BarLogic.ZONES
        for (var z = 0; z < zones.length; z++) {
            var arr = layout[zones[z]]
            if (!Array.isArray(arr)) continue
            for (var i = 0; i < arr.length; i++) {
                if (arr[i] && arr[i].type === type) return true
            }
        }
        return false
    }

    function addWidget(zone, type, atIdx) {
        var validMap = (typeof BarWidgetRegistry !== "undefined" && BarWidgetRegistry)
            ? BarWidgetRegistry.validTypeMap()
            : null
        var res = BarLogic.addWidget(root.barLayout, zone, type, atIdx, validMap)
        if (!res || !res.layout) return ""
        var nextJson = JSON.stringify(res.layout)
        if (root.barLayoutJson !== nextJson) {
            root.barLayoutJson = nextJson
        }
        if (type === "bar_osd" && root.osdMode !== "center_bar") {
            root.osdMode = "center_bar"
        }
        return res.createdId || ""
    }

    function removeWidget(zone, idx) {
        var validMap = (typeof BarWidgetRegistry !== "undefined" && BarWidgetRegistry)
            ? BarWidgetRegistry.validTypeMap()
            : null
        var removedId = (root.barLayout[zone] && root.barLayout[zone][idx]) ? root.barLayout[zone][idx].id : ""
        var nextLayout = BarLogic.removeWidget(root.barLayout, zone, idx, validMap)
        var nextJson = JSON.stringify(nextLayout)
        if (root.barLayoutJson !== nextJson) {
            root.barLayoutJson = nextJson
        }
        if (removedId) {
            if (root.widgetConfigs && Object.prototype.hasOwnProperty.call(root.widgetConfigs, removedId)) {
                var cfgCopy = BarLogic.cloneObj(root.widgetConfigs)
                delete cfgCopy[removedId]
                var cfgJson = JSON.stringify(cfgCopy)
                if (root.widgetConfigsJson !== cfgJson) {
                    root.widgetConfigsJson = cfgJson
                }
            }
            if (root.selectedEditWidgetId === removedId) {
                root.selectedEditWidgetId = ""
            }
        }
    }

    function moveWidget(fromZone, fromIdx, toZone, toIdx) {
        var validMap = (typeof BarWidgetRegistry !== "undefined" && BarWidgetRegistry)
            ? BarWidgetRegistry.validTypeMap()
            : null
        var nextLayout = BarLogic.moveWidget(root.barLayout, fromZone, fromIdx, toZone, toIdx, validMap)
        var nextJson = JSON.stringify(nextLayout)
        if (root.barLayoutJson !== nextJson) {
            root.barLayoutJson = nextJson
        }
    }

    function resetLayout() {
        root.selectedEditWidgetId = ""
        root.barLayoutJson = JSON.stringify(BarLogic.defaultLayout())
        root.widgetConfigsJson = "{}"
    }

    function saveCustomButton(btnObj) {
        var list = (root.customBarButtons || []).slice()
        var cleanId = (btnObj && btnObj.id) ? String(btnObj.id).trim() : ("bar_btn_" + Date.now())
        var normalized = BarLogic.normalizeCustomButtons([Object.assign({}, btnObj, { id: cleanId })])
        if (normalized.length === 0) return ""
        var entry = normalized[0]
        var replaced = false
        for (var i = 0; i < list.length; i++) {
            if (list[i].id === entry.id) {
                list[i] = entry
                replaced = true
                break
            }
        }
        if (!replaced) list.push(entry)
        root.customBarButtonsJson = JSON.stringify(list)
        return entry.id
    }

    function deleteCustomButton(btnId) {
        if (!btnId) return
        var list = (root.customBarButtons || []).filter(function(b) { return b.id !== btnId })
        root.customBarButtonsJson = JSON.stringify(list)

        var layoutCopy = BarLogic.cloneObj(root.barLayout)
        var cfgCopy = BarLogic.cloneObj(root.widgetConfigs)
        var layoutChanged = false
        var cfgChanged = false
        var zones = BarLogic.ZONES
        for (var z = 0; z < zones.length; z++) {
            var zone = zones[z]
            var arr = Array.isArray(layoutCopy[zone]) ? layoutCopy[zone] : []
            var nextArr = []
            for (var i = 0; i < arr.length; i++) {
                var item = arr[i]
                var itemCfg = (item && item.id && cfgCopy[item.id]) ? cfgCopy[item.id] : null
                if (item && item.type === "custom_btn" && itemCfg && itemCfg.buttonId === btnId) {
                    layoutChanged = true
                    delete cfgCopy[item.id]
                    cfgChanged = true
                    if (root.selectedEditWidgetId === item.id) {
                        root.selectedEditWidgetId = ""
                    }
                } else {
                    nextArr.push(item)
                }
            }
            layoutCopy[zone] = nextArr
        }
        if (layoutChanged) {
            var nextLayoutJson = JSON.stringify(layoutCopy)
            if (root.barLayoutJson !== nextLayoutJson) {
                root.barLayoutJson = nextLayoutJson
            }
        }
        if (cfgChanged) {
            var nextCfgJson = JSON.stringify(cfgCopy)
            if (root.widgetConfigsJson !== nextCfgJson) {
                root.widgetConfigsJson = nextCfgJson
            }
        }
    }

    function setMonitorOverride(screenName, patch) {
        if (!screenName || !patch || typeof patch !== "object") return
        var copy = BarLogic.cloneObj(root.monitorOverrides)
        var ov = Object.assign({}, copy[screenName] || {})
        var keys = Object.keys(patch)
        for (var i = 0; i < keys.length; i++) {
            var k = keys[i]
            var v = patch[k]
            if (v === null || v === "" || v === undefined) {
                delete ov[k]
            } else {
                ov[k] = v
            }
        }
        if (Object.keys(ov).length === 0) {
            delete copy[screenName]
        } else {
            copy[screenName] = ov
        }
        var nextJson = JSON.stringify(copy)
        if (root.monitorOverridesJson !== nextJson) {
            root.monitorOverridesJson = nextJson
        }
    }

    function clearMonitorOverride(screenName) {
        if (!screenName) return
        var copy = BarLogic.cloneObj(root.monitorOverrides)
        if (screenName in copy) {
            delete copy[screenName]
            root.monitorOverridesJson = JSON.stringify(copy)
        }
    }

    function postApply(raw) {
        _syncJsonState()
        root.loaded = true
    }

    onShowWorkspaceLabelsOnSuperChanged: _updateSuperKeybinds()
    Component.onCompleted: {
        _syncJsonState()
        _updateSuperKeybinds()
        Qt.callLater(() => {
            root.loaded = true
        })
    }

    Component.onDestruction: {
        comboReleaseTimer.stop()
    }

    ConfigBinder { target: root; configName: "bar" }
}

