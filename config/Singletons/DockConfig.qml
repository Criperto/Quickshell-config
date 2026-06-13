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
import ".."
import "../.."

Singleton {
    id: root

    readonly property var schema: [
        { key: "enabled", type: "bool", default: false,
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
          key: "bgColorMode", type: "enum",
          values: ["surface","black","white"], default: "surface",
          labels: [I18n.t("config.dock.bg_mode_surface"),
                   I18n.t("config.dock.bg_mode_black"),
                   I18n.t("config.dock.bg_mode_white")],
          label: I18n.t("config.dock.bg_color_mode"),
          comment: I18n.t("config.dock.bg_color_mode_comment") },
        { key: "bgOpacity", type: "real", min: 0.0, max: 1.0, default: 0.25,
          label: I18n.t("config.dock.bg_opacity") },
        { key: "radius", type: "int", min: 0, max: 40, default: 20,
          label: I18n.t("config.dock.radius") },

        { header: I18n.t("config.dock.header_layout"),
          key: "iconSize", type: "int", min: 24, max: 80, default: 40,
          label: I18n.t("config.dock.icon_size") },
        { key: "iconRadius", type: "int", min: 0, max: 100, default: 45,
          label: I18n.t("config.dock.icon_radius"),
          comment: I18n.t("config.dock.icon_radius_comment") },
        { key: "iconSpacing", type: "int", min: 0, max: 32, default: 10,
          label: I18n.t("config.dock.icon_spacing") },
        { key: "edgeGap", type: "int", min: 0, max: 32, default: 8,
          label: I18n.t("config.dock.edge_gap"),
          comment: I18n.t("config.dock.edge_gap_comment") },
        { key: "widthMode", type: "enum",
          values: ["dynamic","fixed"], default: "dynamic",
          labels: [I18n.t("config.dock.width_dynamic"),
                   I18n.t("config.dock.width_fixed")],
          label: I18n.t("config.dock.width_mode") },
        { key: "fixedSize", type: "int", min: 200, max: 2000, default: 2000, widget: "input",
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
        { key: "pinnedApps", type: "list", separator: ";", default: [],
          label: I18n.t("config.dock.pinned_apps"),
          comment: I18n.t("config.dock.pinned_apps_comment") },
    ]

    property bool enabled: false
    property string position: BarStyleConfig.barPosition === "bottom" ? "top" : "bottom"
    property bool autoHide: true
    property bool focusRestoreCursor: false
    property string scope: "all_workspaces"
    property string bgColorMode: "surface"
    property real bgOpacity: 0.25
    property int radius: 20
    property int iconSize: 40
    property int iconRadius: 45
    property int iconSpacing: 10
    property int edgeGap: 8
    property string widthMode: "dynamic"
    property int fixedSize: 2000
    property string indicators: "single"
    property int animSpawnCloseDuration: 420
    property int animSlideResizeDuration: 280
    property int animDragHoverDuration: 180
    property bool showWindowPreviews: true
    property bool previewUseOverviewBlur: false
    property int previewWidth: 280
    property bool lockPinned: false
    property bool invertOrder: false
    property var pinnedApps: []

    readonly property var disabledPositions: [BarStyleConfig.barPosition]

    function _opposite(p) {
        return ({ top: "bottom", bottom: "top", left: "right", right: "left" })[p] || "bottom"
    }

    function postApply(raw) {
        if (root.position === BarStyleConfig.barPosition)
            root.position = root._opposite(BarStyleConfig.barPosition)
    }

    // ── Helpers para pinned apps ─────────────────────────────────────────
    function isPinned(id) {
        if (!id) return false
        for (var i = 0; i < pinnedApps.length; i++)
            if (pinnedApps[i] === id) return true
        return false
    }

    function pin(id) {
        if (!id || isPinned(id)) return
        var arr = pinnedApps.slice()
        arr.push(id)
        pinnedApps = arr
    }

    function unpin(id) {
        if (!id) return
        var arr = []
        for (var i = 0; i < pinnedApps.length; i++)
            if (pinnedApps[i] !== id) arr.push(pinnedApps[i])
        pinnedApps = arr
    }

    // ── Reactividad: si bar cambia y colisiona, expulsar a opuesta ──────
    Connections {
        target: BarStyleConfig
        function onBarPositionChanged() {
            if (root.position === BarStyleConfig.barPosition)
                root.position = root._opposite(BarStyleConfig.barPosition)
        }
    }

    ConfigBinder { target: root; configName: "dock" }
}
