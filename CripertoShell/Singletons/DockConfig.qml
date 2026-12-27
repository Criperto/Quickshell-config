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
        // 1) Activación y Posición
        { header: I18n.t("config.dock.header_activation_position", "Activación y Posición"),
          key: "enabled", type: "bool", default: true,
          label: I18n.t("config.dock.enabled"),
          comment: I18n.t("config.dock.enabled_comment") },
        { key: "position", type: "enum",
          values: ["bottom","top","left","right"],
          default: "bottom",
          labels: [I18n.t("config.dock.pos_bottom"),
                   I18n.t("config.dock.pos_top"),
                   I18n.t("config.dock.pos_left"),
                   I18n.t("config.dock.pos_right")],
          disabledValues: root.disabledPositions,
          label: I18n.t("config.dock.position"),
          comment: I18n.t("config.dock.position_collision_comment") },
        { key: "dockStyle", type: "enum",
          values: ["floating", "attached", "panel"], default: "floating",
          labels: [I18n.t("config.dock.style_floating", "Flotante"),
                   I18n.t("config.dock.style_attached", "Pegado al borde"),
                   I18n.t("config.dock.style_panel", "Panel completo")],
          label: I18n.t("config.dock.dock_style", "Estilo de superficie"),
          comment: I18n.t("config.dock.dock_style_comment", "Elige entre dock flotante con margen, pegado al borde o barra de ancho completo") },
        { key: "alignment", type: "enum",
          values: ["center", "start", "end"], default: "center",
          labels: [I18n.t("config.dock.align_center", "Centro"),
                   I18n.t("config.dock.align_start", "Inicio"),
                   I18n.t("config.dock.align_end", "Final")],
          label: I18n.t("config.dock.alignment", "Alineación"),
          comment: I18n.t("config.dock.alignment_comment", "Alineación del dock a lo largo del borde de la pantalla") },
        { key: "autoHide", type: "bool", default: true,
          label: I18n.t("config.dock.auto_hide"),
          comment: I18n.t("config.dock.auto_hide_comment") },
        { key: "multiMonitorDebounce", type: "int", min: 0, max: 500, default: 120, suffix: " ms",
          label: I18n.t("config.dock.multi_monitor_debounce"),
          comment: I18n.t("config.dock.multi_monitor_debounce_comment"),
          disabledWhen: { key: "autoHide", equals: false } },

        // 2) Superficie y Bordes
        { header: I18n.t("config.dock.header_surface_borders", "Superficie y Bordes"),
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

        // 3) Tamaño, Íconos y Margen
        { header: I18n.t("config.dock.header_size_icons", "Tamaño, Íconos y Margen"),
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
        { key: "iconShape", type: "enum",
          values: ["default", "squircle", "circle"], default: "default",
          labels: [I18n.t("config.dock.icon_shape_default", "Original"),
                   I18n.t("config.dock.icon_shape_squircle", "Squircle"),
                   I18n.t("config.dock.icon_shape_circle", "Circular")],
          label: I18n.t("config.dock.icon_shape", "Forma de íconos") },
        { key: "dimUnlaunchedPinned", type: "bool", default: false,
          label: I18n.t("config.dock.dim_unlaunched", "Atenuar apps cerradas"),
          comment: I18n.t("config.dock.dim_unlaunched_comment", "Reduce ligeramente la opacidad de las apps fijadas que no tienen ventanas abiertas") },

        // 4) Indicadores y Notificaciones
        { header: I18n.t("config.dock.header_indicators_notifs", "Indicadores y Notificaciones"),
          key: "indicators", type: "enum",
          values: ["none","single","per_window"], default: "single",
          labels: [I18n.t("config.dock.ind_none"),
                   I18n.t("config.dock.ind_single"),
                   I18n.t("config.dock.ind_per_window")],
          label: I18n.t("config.dock.indicators") },
        { key: "indicatorStyle", type: "enum",
          values: ["dot", "pill", "underline", "glow", "ring"], default: "dot",
          disabledWhen: { key: "indicators", equals: "none" },
          labels: [I18n.t("config.dock.ind_style_dot", "Punto"),
                   I18n.t("config.dock.ind_style_pill", "Píldora"),
                   I18n.t("config.dock.ind_style_underline", "Línea"),
                   I18n.t("config.dock.ind_style_glow", "Resplandor"),
                   I18n.t("config.dock.ind_style_ring", "Anillo")],
          label: I18n.t("config.dock.indicator_style", "Estilo del indicador") },
        { key: "indicatorColorMode", type: "enum",
          values: ["accent", "custom", "dim_inactive"], default: "accent",
          disabledWhen: { key: "indicators", equals: "none" },
          labels: [I18n.t("config.dock.ind_color_accent", "Acento del tema"),
                   I18n.t("config.dock.ind_color_custom", "Personalizado"),
                   I18n.t("config.dock.ind_color_dim", "Atenuar sin foco")],
          label: I18n.t("config.dock.indicator_color_mode", "Color del indicador") },
        { key: "customIndicatorColor", type: "color", default: "#ffffff",
          showIf: "indicatorColorMode:custom",
          disabledWhen: { key: "indicators", equals: "none" },
          label: I18n.t("config.dock.custom_indicator_color", "Color personalizado") },
        { key: "urgentBounce", type: "bool", default: true,
          label: I18n.t("config.dock.urgent_bounce", "Rebote en ventanas urgentes"),
          comment: I18n.t("config.dock.urgent_bounce_comment", "Anima el ícono cuando una ventana solicita atención") },
        { key: "showNotificationBadges", type: "bool", default: true,
          label: I18n.t("config.dock.show_notif_badges", "Badges de notificaciones"),
          comment: I18n.t("config.dock.show_notif_badges_comment", "Muestra el contador de notificaciones no leídas sobre cada aplicación") },
        { key: "notificationBadgeStyle", type: "enum",
          values: ["count", "dot"], default: "count",
          showIf: "showNotificationBadges",
          labels: [I18n.t("config.dock.notif_badge_style_count", "Número"),
                   I18n.t("config.dock.notif_badge_style_dot", "Puntito")],
          label: I18n.t("config.dock.notif_badge_style", "Estilo del contador") },
        { key: "notificationBadgeColorMode", type: "enum",
          values: ["red", "accent"], default: "accent",
          showIf: "showNotificationBadges",
          labels: [I18n.t("config.dock.notif_badge_color_red", "Rojo"),
                   I18n.t("config.dock.notif_badge_color_accent", "Acento del tema")],
          label: I18n.t("config.dock.notif_badge_color_mode", "Color del badge") },
        { key: "notificationBadgeRadius", type: "int", min: -1, max: 16, default: -1, suffix: " px",
          showIf: ["showNotificationBadges", "notificationBadgeStyle:count"],
          label: I18n.t("config.dock.notif_badge_radius", "Radio del badge"),
          comment: I18n.t("config.dock.notif_badge_radius_comment", "Redondeo de las esquinas (-1 = círculo completo, o 0 a 16 px)") },

        // 5) Física y Animaciones
        { header: I18n.t("config.dock.header_physics_animations", "Física y Animaciones"),
          key: "macosAnimation", type: "bool", default: true,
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

        // 6) Vistas Previas, Menú y Tooltip
        { header: I18n.t("config.dock.header_previews"),
          key: "popupRadius", type: "int", min: -1, max: 30, default: -1,
          syncFrom: "Hyprland", suffix: " px",
          label: I18n.t("config.dock.popup_radius", "Radio de popups"),
          comment: I18n.t("config.dock.popup_radius_comment", "Redondeo compartido por vistas previas, menú y tooltip (-1 sincroniza con Hyprland)") },
        { key: "popupUseDockOpacity", type: "bool", default: true,
          label: I18n.t("config.dock.popup_use_dock_opacity", "Usar opacidad del dock"),
          comment: I18n.t("config.dock.popup_use_dock_opacity_comment", "Mantiene la opacidad de previews, menú y tooltip sincronizada con el dock") },
        { key: "popupBgOpacity", type: "real", min: 0.0, max: 1.0, default: 0.72,
          showIf: "!popupUseDockOpacity",
          label: I18n.t("config.dock.popup_bg_opacity", "Opacidad de popups") },
        { key: "popupBorderFollowDock", type: "bool", default: true,
          label: I18n.t("config.dock.popup_border_follow_dock", "Seguir borde del dock"),
          comment: I18n.t("config.dock.popup_border_follow_dock_comment", "Aplica el estado, grosor y color del borde del dock a previews, menú y tooltip") },
        { key: "popupBorderEnabled", type: "bool", default: false,
          showIf: "!popupBorderFollowDock",
          label: I18n.t("config.dock.popup_border_enabled", "Borde en popups") },
        { key: "popupBorderWidth", type: "int", min: 1, max: 6, default: 1, suffix: " px",
          showIf: ["!popupBorderFollowDock", "popupBorderEnabled"],
          label: I18n.t("config.dock.popup_border_width", "Grosor del borde de popups") },
        { key: "showWindowPreviews", type: "bool", default: true,
          label: I18n.t("config.dock.show_window_previews"),
          comment: I18n.t("config.dock.show_window_previews_comment") },
        { key: "previewUseOverviewBlur", type: "bool", default: false,
          label: I18n.t("config.dock.preview_use_overview_blur"),
          comment: I18n.t("config.dock.preview_use_overview_blur_comment") },
        { key: "previewWidth", type: "int", min: 200, max: 600, default: 280,
          label: I18n.t("config.dock.preview_width"),
          comment: I18n.t("config.dock.preview_width_comment") },
        { key: "showTooltipsWithoutPreview", type: "bool", default: true,
          label: I18n.t("config.dock.tooltips_no_preview", "Mostrar nombre al pasar el cursor"),
          comment: I18n.t("config.dock.tooltips_no_preview_comment", "Muestra un tooltip con el nombre de la app si no hay vista previa activa") },
        { key: "tooltipShowDelay", type: "int", min: 0, max: 800, default: 180, suffix: " ms",
          showIf: "showTooltipsWithoutPreview",
          label: I18n.t("config.dock.tooltip_show_delay", "Retardo del tooltip") },

        // 7) Lanzador e Interacción
        { header: I18n.t("config.dock.header_launcher_interaction", "Lanzador e Interacción"),
          key: "showLauncherButton", type: "bool", default: false,
          label: I18n.t("config.dock.show_launcher_button", "Botón de App Launcher en el dock"),
          comment: I18n.t("config.dock.show_launcher_button_comment", "Agrega un acceso directo al lanzador de aplicaciones") },
        { key: "showUnpinnedApps", type: "bool", default: true,
          label: I18n.t("config.dock.show_unpinned_apps", "Mostrar apps abiertas no fijadas"),
          comment: I18n.t("config.dock.show_unpinned_apps_comment", "Si se desactiva, el dock funciona solo como lanzador de apps fijadas") },
        { key: "scope", type: "enum",
          values: ["current_workspace","all_workspaces"], default: "all_workspaces",
          labels: [I18n.t("config.dock.scope_current"),
                   I18n.t("config.dock.scope_all")],
          label: I18n.t("config.dock.scope"),
          comment: I18n.t("config.dock.scope_comment") },
        { key: "middleClickAction", type: "enum",
          values: ["close_window", "new_instance", "close_all", "none"], default: "close_window",
          labels: [I18n.t("config.dock.mid_close_win", "Cerrar ventana"),
                   I18n.t("config.dock.mid_new_inst", "Nueva instancia"),
                   I18n.t("config.dock.mid_close_all", "Cerrar todas"),
                   I18n.t("config.dock.mid_none", "Nada")],
          label: I18n.t("config.dock.middle_click_action", "Acción de clic central") },
        { key: "wheelAction", type: "enum",
          values: ["cycle_windows", "scroll_dock", "none"], default: "cycle_windows",
          labels: [I18n.t("config.dock.wheel_cycle", "Alternar ventanas"),
                   I18n.t("config.dock.wheel_scroll", "Desplazar dock"),
                   I18n.t("config.dock.wheel_none", "Nada")],
          label: I18n.t("config.dock.wheel_action", "Acción de rueda sobre ícono") },
        { key: "focusRestoreCursor", type: "bool", default: false,
          label: I18n.t("config.dock.focus_restore_cursor"),
          comment: I18n.t("config.dock.focus_restore_cursor_comment") },
        { key: "allowDragOffUnpin", type: "bool", default: true,
          label: I18n.t("config.dock.allow_drag_off_unpin", "Arrastrar fuera para desfijar"),
          comment: I18n.t("config.dock.allow_drag_off_unpin_comment", "Permite quitar una app fijada arrastrándola lejos del borde del dock") },
        { key: "lockPinned", type: "bool", default: false,
          label: I18n.t("config.dock.lock_pinned"),
          comment: I18n.t("config.dock.lock_pinned_comment") },
        { key: "invertOrder", type: "bool", default: false,
          label: I18n.t("config.dock.invert_order"),
          comment: I18n.t("config.dock.invert_order_comment") },

        // 8) Propiedades internas
        { key: "pinnedApps", type: "list", separator: ";", internal: true, default: ["qs-config", "org.gnome.Nautilus", "kitty", "io.github.criperto.notes"],
          label: I18n.t("config.dock.pinned_apps"),
          comment: I18n.t("config.dock.pinned_apps_comment") },
        { key: "monitorMode", type: "enum", internal: true, default: "all", values: ["all", "primary", "selected"] },
        { key: "enabledMonitors", type: "list", separator: ";", internal: true, default: [] },
        { key: "dockStacksJson", type: "string", internal: true, default: "[]" },
        { key: "monitorOverridesJson", type: "string", internal: true, default: "{}" },
    ]

    property bool enabled: true
    // Runtime-only: oculta temporalmente el dock vía IPC (no persistido; vuelve a false al reiniciar/recargar).
    property bool forceHidden: false
    property string position: BarStyleConfig.barPosition === "bottom" ? "top" : "bottom"
    property bool autoHide: true
    property int multiMonitorDebounce: 120
    property bool focusRestoreCursor: false
    property string scope: "all_workspaces"
    property string dockStyle: "floating"
    property string alignment: "center"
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
        if (dockStyle === "attached" || dockStyle === "panel") return 0
        if (edgeGap === -1) {
            return HyprlandConfig.gapsOut
        }
        return Math.max(0, edgeGap)
    }
    property string widthMode: "dynamic"
    // Soporta: "max", "max-gap" / "max-gaps", "<px>-gap" / "<px>-gaps" (ej. "1680-gap"), o entero en px.
    property string fixedSize: "max-gap"
    property string indicators: "single"
    property string indicatorStyle: "dot"
    property string indicatorColorMode: "accent"
    property color customIndicatorColor: "#ffffff"
    property string iconShape: "default"
    property bool dimUnlaunchedPinned: false
    property bool showNotificationBadges: true
    property string notificationBadgeStyle: "count"
    property string notificationBadgeColorMode: "accent"
    property int notificationBadgeRadius: -1
    property bool urgentBounce: true
    property bool showLauncherButton: false
    property bool showUnpinnedApps: true
    property string middleClickAction: "close_window"
    property string wheelAction: "cycle_windows"
    property bool showTooltipsWithoutPreview: true
    property int tooltipShowDelay: 180
    property int popupRadius: -1
    readonly property int effectivePopupRadius: popupRadius === -1
        ? Math.max(0, Math.min(30, HyprlandConfig.rounding))
        : Math.max(0, Math.min(30, popupRadius))
    property bool popupUseDockOpacity: true
    property real popupBgOpacity: 0.72
    readonly property real effectivePopupBgOpacity: GamemodeService.gamemodeActive
        ? 1.0
        : (popupUseDockOpacity ? bgOpacity : popupBgOpacity)
    property bool popupBorderFollowDock: true
    property bool popupBorderEnabled: false
    property int popupBorderWidth: 1
    property bool allowDragOffUnpin: true
    property string monitorMode: "all"
    property var enabledMonitors: []
    property string dockStacksJson: "[]"
    property string monitorOverridesJson: "{}"
    property var dockStacks: []
    property var monitorOverrides: ({})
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

    property bool _configLoaded: false

    function _opposite(p) {
        return ({ top: "bottom", bottom: "top", left: "right", right: "left" })[p] || "bottom"
    }

    function _syncLauncherInPinned(show) {
        var cur = pinnedApps || []
        var hasLauncher = cur.indexOf("__launcher__") !== -1
        if (show) {
            if (!hasLauncher) {
                var arr = cur.slice()
                arr.unshift("__launcher__")
                pinnedApps = arr
            }
        } else {
            if (hasLauncher) {
                pinnedApps = cur.filter(function(item) { return item !== "__launcher__" })
            }
        }
    }

    function _syncJsonState() {
        try {
            var st = JSON.parse(dockStacksJson || "[]")
            dockStacks = Array.isArray(st) ? st : []
        } catch (e) {
            dockStacks = []
        }
        try {
            var ov = JSON.parse(monitorOverridesJson || "{}")
            monitorOverrides = (ov && typeof ov === "object" && !Array.isArray(ov)) ? ov : ({})
        } catch (e2) {
            monitorOverrides = ({})
        }
    }

    onShowLauncherButtonChanged: _syncLauncherInPinned(showLauncherButton)
    onDockStacksJsonChanged: _syncJsonState()
    onMonitorOverridesJsonChanged: _syncJsonState()
    Component.onCompleted: {
        _syncJsonState()
        _syncLauncherInPinned(root.showLauncherButton)
    }

    function onInitialConfigCreated() {
        _configLoaded = true
        _syncLauncherInPinned(root.showLauncherButton)
    }

    function postApply(raw) {
        _configLoaded = true
        _syncJsonState()
        _syncLauncherInPinned(root.showLauncherButton)
        if (root.position === BarStyleConfig.barPosition)
            root.position = root._opposite(BarStyleConfig.barPosition)
        if (root.borderColorMode === "glass")
            root.borderColorMode = "ambient"
    }

    function isEnabledOnScreen(screenName, screensList) {
        if (screenName && monitorOverrides[screenName] && monitorOverrides[screenName].enabled === false) {
            return false
        }
        if (monitorMode === "primary") {
            var prim = (screensList && screensList.length > 0 && screensList[0]) ? screensList[0].name : ""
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
            position: root.position,
            dockStyle: root.dockStyle,
            alignment: root.alignment,
            autoHide: root.autoHide,
            iconSize: root.iconSize,
            bgOpacity: root.bgOpacity
        }
        var ov = (screenName && monitorOverrides[screenName]) ? monitorOverrides[screenName] : null
        if (ov) {
            var keys = Object.keys(ov)
            for (var i = 0; i < keys.length; i++) {
                var k = keys[i]
                if (ov[k] !== undefined && ov[k] !== null && ov[k] !== "__inherit__") {
                    base[k] = ov[k]
                }
            }
        }
        var barPos = screenName
            ? BarStyleConfig.effectiveConfigForScreen(screenName).barPosition
            : BarStyleConfig.barPosition
        if (base.position === barPos) {
            base.position = _opposite(barPos)
        }
        if (GamemodeService.gamemodeActive) {
            base.bgOpacity = 1.0
        }
        return base
    }

    function setMonitorOverride(screenName, patch) {
        if (!screenName || !patch || typeof patch !== "object") return
        var copy = Object.assign({}, root.monitorOverrides)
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
        var copy = Object.assign({}, root.monitorOverrides)
        if (screenName in copy) {
            delete copy[screenName]
            root.monitorOverridesJson = JSON.stringify(copy)
        }
    }

    property int _sepSeq: 0

    function addCustomSeparator() {
        if (!canPinMoreApps) {
            pinLimitReached(maxPinnedAppsCount)
            return
        }
        var arr = (pinnedApps || []).slice()
        var ts = Date.now()
        root._sepSeq += 1
        var sepId = "__sep__:" + ts + "_" + root._sepSeq
        while (arr.indexOf(sepId) !== -1) {
            root._sepSeq += 1
            sepId = "__sep__:" + ts + "_" + root._sepSeq
        }
        arr.push(sepId)
        pinnedApps = arr
    }

    function movePinnedIndex(fromIdx, toIdx) {
        var arr = (pinnedApps || []).slice()
        if (fromIdx < 0 || fromIdx >= arr.length || toIdx < 0 || toIdx >= arr.length || fromIdx === toIdx) return
        var item = arr.splice(fromIdx, 1)[0]
        arr.splice(toIdx, 0, item)
        pinnedApps = arr
    }

    function addStack(stackObj) {
        if (!stackObj) return ""
        var arr = (dockStacks || []).slice()
        var id = (stackObj.id && String(stackObj.id).trim() !== "") ? String(stackObj.id).trim() : ("stack_" + Date.now())
        arr.push({
            id: id,
            type: stackObj.type === "group" ? "group" : "folder",
            label: String(stackObj.label || "Stack"),
            icon: String(stackObj.icon || (stackObj.type === "group" ? "apps.svg" : "folder.svg")),
            path: String(stackObj.path || "~"),
            apps: Array.isArray(stackObj.apps) ? stackObj.apps.slice() : []
        })
        dockStacksJson = JSON.stringify(arr)
        return id
    }

    function updateStack(stackObj) {
        if (!stackObj || !stackObj.id) return
        var arr = (dockStacks || []).slice()
        for (var i = 0; i < arr.length; i++) {
            if (arr[i] && arr[i].id === stackObj.id) {
                arr[i] = Object.assign({}, arr[i], stackObj)
                dockStacksJson = JSON.stringify(arr)
                return
            }
        }
    }

    function removeStack(stackId) {
        if (!stackId) return
        var arr = (dockStacks || []).filter(function(s) { return s && s.id !== stackId })
        dockStacksJson = JSON.stringify(arr)
    }

    // Helpers para pinned apps y capacidad mínima (piso 20 px)
    readonly property int minIconSizeFloor: 20
    readonly property int reservedUnpinnedSlots: 4

    signal pinLimitReached(int maxPinned)

    function computeAvailableAxisPxForScreen(screenObj) {
        var sw = (screenObj && screenObj.width) ? Math.max(200, Math.round(screenObj.width)) : 1920
        var sh = (screenObj && screenObj.height) ? Math.max(200, Math.round(screenObj.height)) : 1080
        var scrName = (screenObj && screenObj.name) ? screenObj.name : ""
        var dockCfg = scrName ? effectiveConfigForScreen(scrName) : null
        var dockPos = (dockCfg && dockCfg.position) ? dockCfg.position : root.position
        var isHoriz = (dockPos === "bottom" || dockPos === "top")

        var barCfg = scrName ? BarStyleConfig.effectiveConfigForScreen(scrName) : null
        var barStyle = (barCfg && barCfg.barStyle) ? barCfg.barStyle : BarStyleConfig.effectiveBarStyle
        var barPos = (barCfg && barCfg.barPosition) ? barCfg.barPosition : BarStyleConfig.barPosition
        var barH = (barCfg && barCfg.barHeight !== undefined) ? barCfg.barHeight : BarStyleConfig.barHeight
        var barAutoHide = (barCfg && barCfg.autoHide !== undefined) ? Boolean(barCfg.autoHide) : BarStyleConfig.autoHide
        var barFloating = (barStyle === "floating" || barStyle === "islands" || barStyle === "dynamic-island")
        var barVisH = barFloating
            ? (barH + (BarStyleConfig.effectiveFloatingMargin * 2))
            : barH
        var barExcl = BarStyleConfig.exclusionZoneFor(barStyle, barH, barAutoHide)

        var topClear = (!barAutoHide && barPos === "top") ? barVisH : 0
        var botClear = (!barAutoHide && barPos === "bottom") ? barVisH : 0
        var topWinGap = (!barAutoHide && barPos === "top")
            ? Math.max(topClear, barExcl + HyprlandConfig.gapsOut)
            : HyprlandConfig.gapsOut
        var botWinGap = (!barAutoHide && barPos === "bottom")
            ? Math.max(botClear, barExcl + HyprlandConfig.gapsOut)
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
        if (!id) return false
        var cleanId = String(id).trim()
        if (cleanId === "__launcher__") {
            if (!root.showLauncherButton) root.showLauncherButton = true
            else _syncLauncherInPinned(true)
            return true
        }
        if (isPinned(id)) return false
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
        var cleanId = String(id).trim()
        if (cleanId === "__launcher__" || cleanId.replace(/\.desktop$/i, "") === "__launcher__") {
            if (root.showLauncherButton) root.showLauncherButton = false
            var cur = pinnedApps || []
            if (cur.indexOf("__launcher__") !== -1) {
                pinnedApps = cur.filter(function(item) { return item !== "__launcher__" })
            }
            return
        }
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
