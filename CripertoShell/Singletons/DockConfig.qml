// DockConfig.qml — Configuración persistente del Dock.
//
// Reglas especiales:
//   • position default = opuesta a BarStyleConfig.barPosition (bar tiene prioridad).
//   • Si BarStyleConfig.barPosition cambia y colisiona con position actual,
//     se mueve automáticamente a la opuesta y se reescribe .conf.
//   • disabledPositions expone la posición ocupada por el bar para que el
//     SchemaForm bloquee visualmente la pill correspondiente.

pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import CripertoShell 1.0
Singleton {
    id: root

    readonly property var schema: [
        { key: "enabled", type: "bool", default: true,
          label: I18n.t("config.dock.enabled"),
          comment: I18n.t("config.dock.enabled_comment") },

        { header: I18n.t("config.dock.header_position"),
          key: "position", type: "enum",
          values: ["bottom","top","left","right"],
          default: "bottom",
          labels: [I18n.t("config.dock.pos_bottom"),
                   I18n.t("config.dock.pos_top"),
                   I18n.t("config.dock.pos_left"),
                   I18n.t("config.dock.pos_right")],
          disabledValues: root.disabledPositions,
          label: I18n.t("config.dock.position"),
          comment: I18n.t("config.dock.position_collision_comment") },
        { key: "autoHide", type: "bool", default: true,
          label: I18n.t("config.dock.auto_hide"),
          comment: I18n.t("config.dock.auto_hide_comment") },
        { key: "multiMonitorDebounce", type: "int", min: 0, max: 500, default: 120, suffix: " ms",
          label: I18n.t("config.dock.multi_monitor_debounce"),
          comment: I18n.t("config.dock.multi_monitor_debounce_comment"),
          disabledWhen: { key: "autoHide", equals: false } },
        { key: "focusRestoreCursor", type: "bool", default: false,
          label: I18n.t("config.dock.focus_restore_cursor"),
          comment: I18n.t("config.dock.focus_restore_cursor_comment") },
        { key: "scope", type: "enum",
          values: ["current_workspace","all_workspaces"], default: "all_workspaces",
          labels: [I18n.t("config.dock.scope_current"),
                   I18n.t("config.dock.scope_all")],
          label: I18n.t("config.dock.scope"),
          comment: I18n.t("config.dock.scope_comment") },

        { header: I18n.t("config.dock.header_appearance"),
          key: "bgOpacity", type: "real", min: 0.0, max: 1.0, default: 0.25,
          label: I18n.t("config.dock.bg_opacity") },
        { key: "radius", type: "int", min: 0, max: 40, default: 20,
          label: I18n.t("config.dock.radius") },
        { key: "borderEnabled", type: "bool", default: false,
          label: I18n.t("config.dock.border_enabled"),
          comment: I18n.t("config.dock.border_enabled_comment") },
        { key: "borderWidth", type: "int", min: 1, max: 6, default: 1, suffix: " px",
          label: I18n.t("config.dock.border_width"),
          comment: I18n.t("config.dock.border_width_comment"),
          disabledWhen: { key: "borderEnabled", equals: false } },
        { key: "borderColorMode", type: "enum",
          values: ["ambient", "accent", "custom"],
          default: "ambient",
          labels: [I18n.t("config.dock.border_mode_ambient"),
                   I18n.t("config.dock.border_mode_accent"),
                   I18n.t("config.dock.border_mode_custom")],
          label: I18n.t("config.dock.border_color_mode"),
          comment: I18n.t("config.dock.border_color_mode_comment"),
          disabledWhen: { key: "borderEnabled", equals: false } },
        { key: "specularHighlight", type: "bool", default: true,
          label: I18n.t("config.dock.specular_highlight"),
          comment: I18n.t("config.dock.specular_highlight_comment"),
          showIf: ["borderEnabled", "borderColorMode:ambient"],
          disabledWhen: { key: "borderEnabled", equals: false } },
        { key: "borderGradientEnabled", type: "bool", default: false,
          label: I18n.t("config.dock.border_gradient_enabled"),
          comment: I18n.t("config.dock.border_gradient_enabled_comment"),
          showIf: ["borderEnabled", "!borderColorMode:ambient"],
          disabledWhen: { key: "borderEnabled", equals: false } },
        { key: "borderGradientAngle", type: "int", min: 0, max: 360, default: 90, suffix: "°",
          label: I18n.t("config.dock.border_gradient_angle"),
          comment: I18n.t("config.dock.border_gradient_angle_comment"),
          showIf: ["borderEnabled", "!borderColorMode:ambient", "borderGradientEnabled"],
          disabledWhen: { key: "borderGradientEnabled", equals: false } },
        { key: "borderAccentColor1", type: "enum", widget: "combobox",
          values: ["color1", "color2", "color3", "color4", "color5", "color6", "color7", "color8", "color9", "color10", "color11", "color12", "color13", "color14", "color15"],
          default: "color1",
          labels: ["Color 1 (" + I18n.t("config.dock.border_mode_accent") + ")", "Color 2", "Color 3", "Color 4", "Color 5", "Color 6", "Color 7", "Color 8", "Color 9", "Color 10", "Color 11", "Color 12", "Color 13", "Color 14", "Color 15"],
          label: I18n.t("config.dock.border_accent_color1"),
          comment: I18n.t("config.dock.border_accent_color1_comment"),
          showIf: ["borderEnabled", "borderColorMode:accent"],
          disabledWhen: { key: "borderEnabled", equals: false } },
        { key: "borderAccentColor2", type: "enum", widget: "combobox",
          values: ["color1", "color2", "color3", "color4", "color5", "color6", "color7", "color8", "color9", "color10", "color11", "color12", "color13", "color14", "color15"],
          default: "color2",
          labels: ["Color 1 (" + I18n.t("config.dock.border_mode_accent") + ")", "Color 2", "Color 3", "Color 4", "Color 5", "Color 6", "Color 7", "Color 8", "Color 9", "Color 10", "Color 11", "Color 12", "Color 13", "Color 14", "Color 15"],
          label: I18n.t("config.dock.border_accent_color2"),
          comment: I18n.t("config.dock.border_accent_color2_comment"),
          showIf: ["borderEnabled", "borderColorMode:accent", "borderGradientEnabled"],
          disabledWhen: { key: "borderGradientEnabled", equals: false } },
        { key: "customBorderColor", type: "color", default: "#ffffff",
          label: I18n.t("config.dock.custom_border_color"),
          comment: I18n.t("config.dock.custom_border_color_comment"),
          showIf: ["borderEnabled", "borderColorMode:custom"],
          disabledWhen: { key: "borderEnabled", equals: false } },
        { key: "customBorderColor2", type: "color", default: "#5599ff",
          label: I18n.t("config.dock.custom_border_color2"),
          comment: I18n.t("config.dock.custom_border_color2_comment"),
          showIf: ["borderEnabled", "borderColorMode:custom", "borderGradientEnabled"],
          disabledWhen: { key: "borderGradientEnabled", equals: false } },

        { header: I18n.t("config.dock.header_layout"),
          key: "iconSize", type: "int", min: 24, max: 80, default: 40,
          label: I18n.t("config.dock.icon_size") },
        { key: "iconSpacing", type: "int", min: 0, max: 32, default: 10,
          label: I18n.t("config.dock.icon_spacing") },
        { key: "edgeGap", type: "int", min: -1, max: 32, default: -1,
          syncFrom: "Hyprland", suffix: " px",
          label: I18n.t("config.dock.edge_gap"),
          comment: I18n.t("config.dock.edge_gap_comment") },
        { key: "widthMode", type: "enum",
          values: ["dynamic","fixed"], default: "dynamic",
          labels: [I18n.t("config.dock.width_dynamic"),
                   I18n.t("config.dock.width_fixed")],
          label: I18n.t("config.dock.width_mode") },
        { key: "fixedSize", type: "string", default: "max-gap",
          label: I18n.t("config.dock.fixed_size"),
          comment: I18n.t("config.dock.fixed_size_comment"),
          disabledWhen: { key: "widthMode", equals: "dynamic" } },

        { header: I18n.t("config.dock.header_indicators"),
          key: "indicators", type: "enum",
          values: ["none","single","per_window"], default: "single",
          labels: [I18n.t("config.dock.ind_none"),
                   I18n.t("config.dock.ind_single"),
                   I18n.t("config.dock.ind_per_window")],
          label: I18n.t("config.dock.indicators") },

        { header: I18n.t("config.dock.header_animations") },
        { key: "macosAnimation", type: "bool", default: true,
          label: I18n.t("config.dock.macos_animation"),
          comment: I18n.t("config.dock.macos_animation_comment") },
        { key: "macosBounce", type: "bool", default: true,
          label: I18n.t("config.dock.macos_bounce"),
          comment: I18n.t("config.dock.macos_bounce_comment"),
          disabledWhen: { key: "macosAnimation", equals: false } },
        { key: "macosScale", type: "real", min: 1.2, max: 2.5, default: 1.75,
          label: I18n.t("config.dock.macos_scale"),
          comment: I18n.t("config.dock.macos_scale_comment"),
          disabledWhen: { key: "macosAnimation", equals: false } },
        { key: "macosSpread", type: "real", min: 1.2, max: 3.5, default: 2.2,
          label: I18n.t("config.dock.macos_spread"),
          comment: I18n.t("config.dock.macos_spread_comment"),
          disabledWhen: { key: "macosAnimation", equals: false } },
        { key: "animSpawnCloseDuration", type: "int", min: 0, max: 1000, default: 420,
          label: I18n.t("config.dock.anim_spawn_close"),
          comment: I18n.t("config.dock.anim_spawn_close_comment") },
        { key: "animSlideResizeDuration", type: "int", min: 0, max: 1000, default: 280,
          label: I18n.t("config.dock.anim_slide_resize"),
          comment: I18n.t("config.dock.anim_slide_resize_comment") },
        { key: "animDragHoverDuration", type: "int", min: 0, max: 1000, default: 180,
          label: I18n.t("config.dock.anim_drag_hover"),
          comment: I18n.t("config.dock.anim_drag_hover_comment") },

        { header: I18n.t("config.dock.header_previews"),
          key: "showWindowPreviews", type: "bool", default: true,
          label: I18n.t("config.dock.show_window_previews"),
          comment: I18n.t("config.dock.show_window_previews_comment") },
        { key: "previewUseOverviewBlur", type: "bool", default: false,
          label: I18n.t("config.dock.preview_use_overview_blur"),
          comment: I18n.t("config.dock.preview_use_overview_blur_comment") },
        { key: "previewWidth", type: "int", min: 200, max: 600, default: 280,
          label: I18n.t("config.dock.preview_width"),
          comment: I18n.t("config.dock.preview_width_comment") },

        { header: I18n.t("config.dock.header_pinned"),
          key: "lockPinned", type: "bool", default: false,
          label: I18n.t("config.dock.lock_pinned"),
          comment: I18n.t("config.dock.lock_pinned_comment") },
        { key: "invertOrder", type: "bool", default: false,
          label: I18n.t("config.dock.invert_order"),
          comment: I18n.t("config.dock.invert_order_comment") },
        { key: "pinnedApps", type: "list", separator: ";", default: ["qs-config", "org.gnome.Nautilus", "kitty", "io.github.criperto.notes"],
          label: I18n.t("config.dock.pinned_apps"),
          comment: I18n.t("config.dock.pinned_apps_comment") },
    ]

    property bool enabled: true
    // Runtime-only: oculta temporalmente el dock vía IPC (no persistido; vuelve a false al reiniciar/recargar).
    property bool forceHidden: false
    property string position: BarStyleConfig.barPosition === "bottom" ? "top" : "bottom"
    property bool autoHide: true
    property int multiMonitorDebounce: 120
    property bool focusRestoreCursor: false
    property string scope: "all_workspaces"
    property real bgOpacity: 0.25
    readonly property real effectiveBgOpacity: GamemodeService.gamemodeActive ? 1.0 : bgOpacity
    property int radius: 20
    property bool borderEnabled: false
    property int borderWidth: 1
    property string borderColorMode: "ambient"
    property bool specularHighlight: true
    property bool borderGradientEnabled: false
    property int borderGradientAngle: 90
    property string borderAccentColor1: "color1"
    property string borderAccentColor2: "color2"
    property color customBorderColor: "#ffffff"
    property color customBorderColor2: "#5599ff"
    property int iconSize: 40
    property int iconSpacing: 10
    property int edgeGap: -1
    readonly property int effectiveEdgeGap: {
        if (edgeGap === -1) {
            return HyprlandConfig.gapsOut
        }
        return Math.max(0, edgeGap)
    }
    property string widthMode: "dynamic"
    // Soporta: "max", "max-gap" / "max-gaps", "<px>-gap" / "<px>-gaps" (ej. "1680-gap"), o entero en px.
    property string fixedSize: "max-gap"
    property string indicators: "single"
    property bool macosAnimation: true
    property real macosScale: 1.75
    property real macosSpread: 2.2
    property bool macosBounce: true
    readonly property bool effectiveMacosBounce: macosAnimation && macosBounce && !GamemodeService.gamemodeActive
    property int animSpawnCloseDuration: 420
    property int animSlideResizeDuration: 280
    property int animDragHoverDuration: 180
    property bool showWindowPreviews: true
    property bool previewUseOverviewBlur: false
    property int previewWidth: 280
    property bool lockPinned: false
    property bool invertOrder: false
    property var pinnedApps: ["qs-config", "org.gnome.Nautilus", "kitty", "io.github.criperto.notes"]

    readonly property var disabledPositions: [BarStyleConfig.barPosition]

    /**
     * Indica si una especificación de tamaño descuenta el gap exterior de Hyprland
     * (`max-gap`, `max-gaps`, `<N>-gap`, `<N>-gaps`, o vacío usando fallback `max-gap`).
     */
    function usesGapSpec(spec) {
        var raw = (spec === undefined || spec === null) ? "" : spec.toString().trim().toLowerCase()
        if (raw === "" || raw === "max-gap" || raw === "max-gaps") return true
        return /^\d+\s*-\s*gaps?$/.test(raw)
    }

    /**
     * Resuelve el tamaño del dock en px según `spec`:
     *   - "max"                        -> maxAxisPx (resolución del eje sin pisar MainPanel)
     *   - "max-gap" / "max-gaps"       -> maxAxisPx - maxGapReserve (alineado a ventanas)
     *   - "<N>-gap" / "<N>-gaps"       -> min(maxAxisPx, max(200, N - customGapReserve))
     *   - "<N>"                        -> min(maxAxisPx, max(200, N))
     */
    function resolveLengthSpec(spec, maxAxisPx, maxGapReserve, customGapReserve) {
        var limit = Math.max(200, Math.round(maxAxisPx || 200))
        var mGap = Math.max(0, Math.round(maxGapReserve || 0))
        var cGap = Math.max(0, Math.round(customGapReserve !== undefined ? customGapReserve : mGap))
        var raw = (spec === undefined || spec === null) ? "" : spec.toString().trim().toLowerCase()
        if (raw === "" || raw === "max-gap" || raw === "max-gaps") {
            return Math.max(200, limit - mGap)
        }
        if (raw === "max") {
            return limit
        }
        var gapMatch = raw.match(/^(\d+)\s*-\s*gaps?$/)
        if (gapMatch) {
            var basePx = parseInt(gapMatch[1], 10)
            if (!isNaN(basePx)) {
                return Math.min(limit, Math.max(200, basePx - cGap))
            }
        }
        var num = parseInt(raw, 10)
        if (!isNaN(num)) {
            return Math.min(limit, Math.max(200, num))
        }
        return Math.max(200, limit - mGap)
    }

    function _opposite(p) {
        return ({ top: "bottom", bottom: "top", left: "right", right: "left" })[p] || "bottom"
    }

    function postApply(raw) {
        if (root.position === BarStyleConfig.barPosition)
            root.position = root._opposite(BarStyleConfig.barPosition)
        if (root.borderColorMode === "glass")
            root.borderColorMode = "ambient"
    }

    // Helpers para pinned apps y capacidad mínima (piso 20 px)
    readonly property int minIconSizeFloor: 20
    readonly property int reservedUnpinnedSlots: 4

    signal pinLimitReached(int maxPinned)

    function computeAvailableAxisPxForScreen(screenObj) {
        var sw = (screenObj && screenObj.width) ? Math.max(200, Math.round(screenObj.width)) : 1920
        var sh = (screenObj && screenObj.height) ? Math.max(200, Math.round(screenObj.height)) : 1080
        var isHoriz = (root.position === "bottom" || root.position === "top")

        var barVisH = BarStyleConfig.effectiveBarStyle === "floating"
            ? (BarStyleConfig.barHeight + (BarStyleConfig.effectiveFloatingMargin * 2))
            : BarStyleConfig.barHeight
        var topClear = (!BarStyleConfig.autoHide && BarStyleConfig.barPosition === "top") ? barVisH : 0
        var botClear = (!BarStyleConfig.autoHide && BarStyleConfig.barPosition === "bottom") ? barVisH : 0
        var topWinGap = (!BarStyleConfig.autoHide && BarStyleConfig.barPosition === "top")
            ? Math.max(topClear, BarStyleConfig.effectiveExclusionZone + HyprlandConfig.gapsOut)
            : HyprlandConfig.gapsOut
        var botWinGap = (!BarStyleConfig.autoHide && BarStyleConfig.barPosition === "bottom")
            ? Math.max(botClear, BarStyleConfig.effectiveExclusionZone + HyprlandConfig.gapsOut)
            : HyprlandConfig.gapsOut

        var maxVert = Math.max(200, sh - topClear - botClear)
        var horizGapTotal = Math.max(0, HyprlandConfig.gapsOut * 2)
        var vertMaxGapTotal = Math.max(0, (topWinGap - topClear) + (botWinGap - botClear))

        if (root.widthMode === "fixed") {
            return isHoriz
                ? resolveLengthSpec(root.fixedSize, sw, horizGapTotal, horizGapTotal)
                : resolveLengthSpec(root.fixedSize, maxVert, vertMaxGapTotal, horizGapTotal)
        }
        return isHoriz
            ? Math.max(200, sw - horizGapTotal)
            : Math.max(200, maxVert - vertMaxGapTotal)
    }

    readonly property int maxPinnedAppsCount: {
        var screens = Quickshell.screens
        var minAvail = 1920
        if (screens && screens.length > 0) {
            minAvail = computeAvailableAxisPxForScreen(screens[0])
            for (var i = 1; i < screens.length; i++) {
                var len = computeAvailableAxisPxForScreen(screens[i])
                if (len < minAvail) minAvail = len
            }
        } else {
            minAvail = computeAvailableAxisPxForScreen(null)
        }

        var minSlot = root.minIconSizeFloor + 8
        var minSp = Math.min(root.iconSpacing, 2)
        var minPad = Math.max(4, Math.round(minSp * 0.5))
        var minSep = Math.max(2, Math.round(minSp * 0.5))
        var usable = minAvail - (minPad * 2) - (minSep + minSp)
        var totalSlotsAtFloor = Math.max(
            root.reservedUnpinnedSlots + 1,
            Math.floor((usable + minSp) / (minSlot + minSp))
        )
        return Math.max(1, totalSlotsAtFloor - root.reservedUnpinnedSlots)
    }

    readonly property bool canPinMoreApps: (pinnedApps ? pinnedApps.length : 0) < maxPinnedAppsCount

    function isPinned(id) {
        if (!id) return false
        for (var i = 0; i < pinnedApps.length; i++)
            if (pinnedApps[i] === id) return true
        return false
    }

    function pin(id) {
        if (!id || isPinned(id)) return false
        if (!canPinMoreApps) {
            var maxP = maxPinnedAppsCount
            pinLimitReached(maxP)
            var title = I18n.t("launcher.dock.pin_limit_title", "Límite del dock alcanzado")
            var body = I18n.t("launcher.dock.pin_limit_body", "No podés fijar más de %1 aplicaciones para mantener visibles las apps abiertas.").replace("%1", maxP.toString())
            Quickshell.execDetached([
                "notify-send",
                "-u", "normal",
                "-a", I18n.t("common.system", "Sistema"),
                title,
                body
            ])
            return false
        }
        var arr = pinnedApps.slice()
        arr.push(id)
        pinnedApps = arr
        return true
    }

    function unpin(id) {
        if (!id) return
        var arr = []
        for (var i = 0; i < pinnedApps.length; i++)
            if (pinnedApps[i] !== id) arr.push(pinnedApps[i])
        pinnedApps = arr
    }

    function replaceOrPin(oldIds, newId) {
        if (!newId) return false
        var cleanNew = String(newId).trim().replace(/\.desktop$/i, "")
        if (!cleanNew) return false

        var oldMap = {}
        if (oldIds && oldIds.length) {
            for (var k = 0; k < oldIds.length; k++) {
                var c = String(oldIds[k] || "").trim().replace(/\.desktop$/i, "")
                if (c) oldMap[c] = true
            }
        }
        oldMap[cleanNew] = true

        var cur = pinnedApps ? pinnedApps.slice() : []
        var replaced = false
        var out = []
        for (var i = 0; i < cur.length; i++) {
            var item = cur[i]
            if (oldMap[item]) {
                if (!replaced) {
                    out.push(cleanNew)
                    replaced = true
                }
            } else {
                out.push(item)
            }
        }

        if (replaced) {
            if (JSON.stringify(pinnedApps) !== JSON.stringify(out)) {
                pinnedApps = out
            }
            return true
        }
        return pin(cleanNew)
    }

    // Reactividad: si bar cambia y colisiona, expulsar a opuesta
    Connections {
        target: BarStyleConfig
        function onBarPositionChanged() {
            if (root.position === BarStyleConfig.barPosition)
                root.position = root._opposite(BarStyleConfig.barPosition)
        }
    }

    ConfigBinder { target: root; configName: "dock" }
}
