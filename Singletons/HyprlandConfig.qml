// HyprlandConfig.qml — Singleton de configuración para Hyprland.
//
// Se encarga de:
//   1. Exponer la configuración del compositor bajo el esquema declarativo.
//   2. Leer y parsear archivos .lua (~/.config/hypr/theme.lua, input.lua, windows.lua, keybinduser.lua).
//   3. Actualizar estos archivos en base a cambios reactivos desde la interfaz.
//   4. Invocar 'hyprctl reload' con un timer de rebote (debounce).

pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import quickshell 1.0

Singleton {
    id: root

    readonly property string homeDir: Quickshell.env("HOME") ?? ""

    // ── Schema declarativo para SchemaForm ───────────────────────────────
    readonly property var schema: [
        // ── Aspecto y Tema ──
        { header: I18n.t("config.hyprland.header_theme"),
          key: "borderSize", type: "int", min: 0, max: 20, default: 3,
          label: I18n.t("config.hyprland.border_size"),
          comment: I18n.t("config.hyprland.border_size_comment") },
        { key: "gapsIn", type: "int", min: 0, max: 60, default: 3,
          label: I18n.t("config.hyprland.gaps_in"),
          comment: I18n.t("config.hyprland.gaps_in_comment") },
        { key: "gapsOut", type: "int", min: 0, max: 60, default: 10,
          label: I18n.t("config.hyprland.gaps_out"),
          comment: I18n.t("config.hyprland.gaps_out_comment") },
        { key: "resizeOnBorder", type: "bool", default: false,
          label: I18n.t("config.hyprland.resize_on_border"),
          comment: I18n.t("config.hyprland.resize_on_border_comment") },
        { key: "extendBorderGrabArea", type: "int", min: 0, max: 50, default: 15,
          label: I18n.t("config.hyprland.extend_border_grab_area"),
          comment: I18n.t("config.hyprland.extend_border_grab_area_comment") },
        { key: "hoverIconOnBorder", type: "bool", default: true,
          label: I18n.t("config.hyprland.hover_icon_on_border"),
          comment: I18n.t("config.hyprland.hover_icon_on_border_comment") },
        { key: "allowTearing", type: "bool", default: true,
          label: I18n.t("config.hyprland.allow_tearing"),
          comment: I18n.t("config.hyprland.allow_tearing_comment") },
        { key: "layout", type: "enum", default: "dwindle",
          values: ["dwindle", "master"],
          labels: ["Dwindle", "Master"],
          label: I18n.t("config.hyprland.layout"),
          comment: I18n.t("config.hyprland.layout_comment") },
        { key: "rounding", type: "int", min: 0, max: 30, default: 10,
          label: I18n.t("config.hyprland.rounding"),
          comment: I18n.t("config.hyprland.rounding_comment") },
        { key: "blurEnabled", type: "bool", default: true,
          label: I18n.t("config.hyprland.blur_enabled"),
          comment: I18n.t("config.hyprland.blur_enabled_comment") },
        { key: "blurSize", type: "int", min: 1, max: 20, default: 4,
          label: I18n.t("config.hyprland.blur_size"),
          comment: I18n.t("config.hyprland.blur_size_comment") },
        { key: "blurPasses", type: "int", min: 1, max: 10, default: 4,
          label: I18n.t("config.hyprland.blur_passes"),
          comment: I18n.t("config.hyprland.blur_passes_comment") },
        { key: "ignore_opacity", type: "bool", default: true,
          label: I18n.t("config.hyprland.ignore_opacity"),
          comment: I18n.t("config.hyprland.ignore_opacity_comment") },
        { key: "new_optimizations", type: "bool", default: true,
          label: I18n.t("config.hyprland.new_optimizations"),
          comment: I18n.t("config.hyprland.new_optimizations_comment") },
        { key: "xray", type: "bool", default: false,
          label: I18n.t("config.hyprland.xray"),
          comment: I18n.t("config.hyprland.xray_comment") },
        { key: "noise", type: "real", min: 0.0, max: 1.0, default: 0.0117,
          label: I18n.t("config.hyprland.noise"),
          comment: I18n.t("config.hyprland.noise_comment") },
        { key: "contrast", type: "real", min: 0.0, max: 2.0, default: 0.8916,
          label: I18n.t("config.hyprland.contrast"),
          comment: I18n.t("config.hyprland.contrast_comment") },
        { key: "brightness", type: "real", min: 0.0, max: 2.0, default: 0.8172,
          label: I18n.t("config.hyprland.brightness"),
          comment: I18n.t("config.hyprland.brightness_comment") },
        { key: "vibrancy", type: "real", min: 0.0, max: 1.0, default: 0.1696,
          label: I18n.t("config.hyprland.vibrancy"),
          comment: I18n.t("config.hyprland.vibrancy_comment") },
        { key: "vibrancy_darkness", type: "real", min: 0.0, max: 1.0, default: 0.0,
          label: I18n.t("config.hyprland.vibrancy_darkness"),
          comment: I18n.t("config.hyprland.vibrancy_darkness_comment") },
        { key: "special", type: "bool", default: false,
          label: I18n.t("config.hyprland.special"),
          comment: I18n.t("config.hyprland.special_comment") },
        { key: "popups", type: "bool", default: false,
          label: I18n.t("config.hyprland.popups"),
          comment: I18n.t("config.hyprland.popups_comment") },
        { key: "popups_ignorealpha", type: "real", default: 0.2,
          label: I18n.t("config.hyprland.popups_ignorealpha"),
          comment: I18n.t("config.hyprland.popups_ignorealpha_comment") },
        { key: "input_methods", type: "bool", default: false,
          label: I18n.t("config.hyprland.input_methods"),
          comment: I18n.t("config.hyprland.input_methods_comment") },
        { key: "input_methods_ignorealpha", type: "real", default: 0.2,
          label: I18n.t("config.hyprland.input_methods_ignorealpha"),
          comment: I18n.t("config.hyprland.input_methods_ignorealpha_comment") },
        { key: "animationsEnabled", type: "bool", default: true,
          label: I18n.t("config.hyprland.animations_enabled"),
          comment: I18n.t("config.hyprland.animations_enabled_comment") },
        { key: "preserveSplit", type: "bool", default: true,
          label: I18n.t("config.hyprland.preserve_split"),
          comment: I18n.t("config.hyprland.preserve_split_comment") },
        { key: "smartSplit", type: "bool", default: false,
          label: I18n.t("config.hyprland.smart_split"),
          comment: I18n.t("config.hyprland.smart_split_comment") },
        { key: "activeOpacity", type: "real", min: 0.1, max: 1.0, default: 1.0,
          label: I18n.t("config.hyprland.active_opacity"),
          comment: I18n.t("config.hyprland.active_opacity_comment") },
        { key: "inactiveOpacity", type: "real", min: 0.1, max: 1.0, default: 0.9,
          label: I18n.t("config.hyprland.inactive_opacity"),
          comment: I18n.t("config.hyprland.inactive_opacity_comment") },

        // ── Magnetismo (Snap) ──
        { header: I18n.t("config.hyprland.header_snap"),
          key: "snapEnabled", type: "bool", default: false,
          label: I18n.t("config.hyprland.snap_enabled"),
          comment: I18n.t("config.hyprland.snap_enabled_comment") },
        { key: "snapWindowGap", type: "int", min: 0, max: 50, default: 10,
          label: I18n.t("config.hyprland.snap_window_gap"),
          comment: I18n.t("config.hyprland.snap_window_gap_comment") },
        { key: "snapMonitorGap", type: "int", min: 0, max: 50, default: 10,
          label: I18n.t("config.hyprland.snap_monitor_gap"),
          comment: I18n.t("config.hyprland.snap_monitor_gap_comment") },
        { key: "snapBorderOverlap", type: "bool", default: false,
          label: I18n.t("config.hyprland.snap_border_overlap"),
          comment: I18n.t("config.hyprland.snap_border_overlap_comment") },
        { key: "snapRespectGaps", type: "bool", default: false,
          label: I18n.t("config.hyprland.snap_respect_gaps"),
          comment: I18n.t("config.hyprland.snap_respect_gaps_comment") },

        // ── Sombras ──
        { header: I18n.t("config.hyprland.header_shadows"),
          key: "shadowEnabled", type: "bool", default: true,
          label: I18n.t("config.hyprland.shadow_enabled"),
          comment: I18n.t("config.hyprland.shadow_enabled_comment") },
        { key: "shadowRange", type: "int", min: 0, max: 60, default: 4,
          label: I18n.t("config.hyprland.shadow_range"),
          comment: I18n.t("config.hyprland.shadow_range_comment") },
        { key: "shadowRenderPower", type: "int", min: 1, max: 4, default: 3,
          label: I18n.t("config.hyprland.shadow_render_power"),
          comment: I18n.t("config.hyprland.shadow_render_power_comment") },
        { key: "shadowScale", type: "real", min: 0.0, max: 2.0, default: 1.0,
          label: I18n.t("config.hyprland.shadow_scale"),
          comment: I18n.t("config.hyprland.shadow_scale_comment") },

        // ── Atenuación y Curvatura ──
        { header: I18n.t("config.hyprland.header_dimming"),
          key: "dimInactive", type: "bool", default: false,
          label: I18n.t("config.hyprland.dim_inactive"),
          comment: I18n.t("config.hyprland.dim_inactive_comment") },
        { key: "dimStrength", type: "real", min: 0.0, max: 1.0, default: 0.5,
          label: I18n.t("config.hyprland.dim_strength"),
          comment: I18n.t("config.hyprland.dim_strength_comment") },
        { key: "dimSpecial", type: "real", min: 0.0, max: 1.0, default: 0.2,
          label: I18n.t("config.hyprland.dim_special"),
          comment: I18n.t("config.hyprland.dim_special_comment") },
        { key: "roundingPower", type: "real", min: 1.0, max: 10.0, default: 2.0,
          label: I18n.t("config.hyprland.rounding_power"),
          comment: I18n.t("config.hyprland.rounding_power_comment") },

        // ── Dwindle & Master Layout ──
        { key: "dwindleForceSplit", type: "enum", default: "0",
          values: ["0", "1", "2"],
          labels: [
              I18n.t("config.hyprland.dwindle_split_mouse"),
              I18n.t("config.hyprland.dwindle_split_left_top"),
              I18n.t("config.hyprland.dwindle_split_right_bottom")
          ],
          label: I18n.t("config.hyprland.dwindle_force_split"),
          comment: I18n.t("config.hyprland.dwindle_force_split_comment") },
        { key: "dwindleDefaultSplitRatio", type: "real", min: 0.1, max: 1.9, default: 1.0,
          label: I18n.t("config.hyprland.dwindle_split_ratio"),
          comment: I18n.t("config.hyprland.dwindle_split_ratio_comment") },
        { key: "masterOrientation", type: "enum", default: "left",
          values: ["left", "right", "top", "bottom", "center"],
          labels: ["Left", "Right", "Top", "Bottom", "Center"],
          label: I18n.t("config.hyprland.master_orientation"),
          comment: I18n.t("config.hyprland.master_orientation_comment") },
        { key: "masterMfact", type: "real", min: 0.1, max: 0.9, default: 0.55,
          label: I18n.t("config.hyprland.master_mfact"),
          comment: I18n.t("config.hyprland.master_mfact_comment") },

        // ── Dispositivos de Entrada (Básico) ──
        { header: I18n.t("config.hyprland.header_input"),
          key: "followMouse", type: "enum", default: "1",
          values: ["0", "1", "2", "3"],
          labels: [
              I18n.t("config.hyprland.follow_mouse_click"),
              I18n.t("config.hyprland.follow_mouse_move"),
              I18n.t("config.hyprland.follow_mouse_strict"),
              I18n.t("config.hyprland.follow_mouse_detached")
          ],
          label: I18n.t("config.hyprland.follow_mouse"),
          comment: I18n.t("config.hyprland.follow_mouse_comment") },
        { key: "sensitivity", type: "real", min: -1.0, max: 1.0, default: 0.0,
          label: I18n.t("config.hyprland.sensitivity"),
          comment: I18n.t("config.hyprland.sensitivity_comment") },
        { key: "naturalScroll", type: "bool", default: false,
          label: I18n.t("config.hyprland.natural_scroll"),
          comment: I18n.t("config.hyprland.natural_scroll_comment") },
        { key: "tapToClick", type: "bool", default: true,
          label: I18n.t("config.hyprland.tap_to_click"),
          comment: I18n.t("config.hyprland.tap_to_click_comment") },
        { key: "disableWhileTyping", type: "bool", default: true,
          label: I18n.t("config.hyprland.disable_while_typing"),
          comment: I18n.t("config.hyprland.disable_while_typing_comment") },
        { key: "workspaceSwipe", type: "bool", default: true,
          label: I18n.t("config.hyprland.workspace_swipe"),
          comment: I18n.t("config.hyprland.workspace_swipe_comment") },

        // ── Entrada Avanzada y Touchpad ──
        { header: I18n.t("config.hyprland.header_input_advanced"),
          key: "accelProfile", type: "enum", default: "flat",
          values: ["flat", "adaptive", "custom"],
          labels: [
              I18n.t("config.hyprland.accel_profile_flat"),
              I18n.t("config.hyprland.accel_profile_adaptive"),
              I18n.t("config.hyprland.accel_profile_custom")
          ],
          label: I18n.t("config.hyprland.accel_profile"),
          comment: I18n.t("config.hyprland.accel_profile_comment") },
        { key: "forceNoAccel", type: "bool", default: true,
          label: I18n.t("config.hyprland.force_no_accel"),
          comment: I18n.t("config.hyprland.force_no_accel_comment") },
        { key: "scrollFactor", type: "real", min: 0.1, max: 5.0, default: 1.0,
          label: I18n.t("config.hyprland.scroll_factor"),
          comment: I18n.t("config.hyprland.scroll_factor_comment") },
        { key: "leftHanded", type: "bool", default: false,
          label: I18n.t("config.hyprland.left_handed"),
          comment: I18n.t("config.hyprland.left_handed_comment") },
        { key: "mouseRefocus", type: "bool", default: true,
          label: I18n.t("config.hyprland.mouse_refocus"),
          comment: I18n.t("config.hyprland.mouse_refocus_comment") },
        { key: "numlockByDefault", type: "bool", default: true,
          label: I18n.t("config.hyprland.numlock_by_default"),
          comment: I18n.t("config.hyprland.numlock_by_default_comment") },
        { key: "repeatRate", type: "int", min: 10, max: 100, default: 40,
          label: I18n.t("config.hyprland.repeat_rate"),
          comment: I18n.t("config.hyprland.repeat_rate_comment") },
        { key: "repeatDelay", type: "int", min: 100, max: 1000, default: 300,
          label: I18n.t("config.hyprland.repeat_delay"),
          comment: I18n.t("config.hyprland.repeat_delay_comment") },
        { key: "touchpadClickfinger", type: "bool", default: false,
          label: I18n.t("config.hyprland.touchpad_clickfinger"),
          comment: I18n.t("config.hyprland.touchpad_clickfinger_comment") },
        { key: "touchpadDragLock", type: "bool", default: false,
          label: I18n.t("config.hyprland.touchpad_drag_lock"),
          comment: I18n.t("config.hyprland.touchpad_drag_lock_comment") },
        { key: "touchpadScrollFactor", type: "real", min: 0.1, max: 5.0, default: 1.0,
          label: I18n.t("config.hyprland.touchpad_scroll_factor"),
          comment: I18n.t("config.hyprland.touchpad_scroll_factor_comment") },

        // ── Gestos Táctiles Avanzados ──
        { header: I18n.t("config.hyprland.header_gestures"),
          key: "workspaceSwipeForever", type: "bool", default: false,
          label: I18n.t("config.hyprland.workspace_swipe_forever"),
          comment: I18n.t("config.hyprland.workspace_swipe_forever_comment") },
        { key: "workspaceSwipeCancelRatio", type: "real", min: 0.0, max: 1.0, default: 0.5,
          label: I18n.t("config.hyprland.workspace_swipe_cancel_ratio"),
          comment: I18n.t("config.hyprland.workspace_swipe_cancel_ratio_comment") },
        { key: "workspaceSwipeMinSpeed", type: "int", min: 0, max: 100, default: 10,
          label: I18n.t("config.hyprland.workspace_swipe_min_speed"),
          comment: I18n.t("config.hyprland.workspace_swipe_min_speed_comment") },
        { key: "workspaceSwipeDirectionLock", type: "bool", default: true,
          label: I18n.t("config.hyprland.workspace_swipe_direction_lock"),
          comment: I18n.t("config.hyprland.workspace_swipe_direction_lock_comment") },
        { key: "workspaceSwipeUseR", type: "bool", default: false,
          label: I18n.t("config.hyprland.workspace_swipe_use_r"),
          comment: I18n.t("config.hyprland.workspace_swipe_use_r_comment") },

        // ── Rendimiento y Pantalla (Misc) ──
        { header: I18n.t("config.hyprland.header_performance"),
          key: "miscVrr", type: "enum", default: "1",
          values: ["0", "1", "2", "3"],
          labels: [
              I18n.t("config.hyprland.misc_vrr_off"),
              I18n.t("config.hyprland.misc_vrr_on"),
              I18n.t("config.hyprland.misc_vrr_fullscreen"),
              I18n.t("config.hyprland.misc_vrr_gaming")
          ],
          label: I18n.t("config.hyprland.misc_vrr"),
          comment: I18n.t("config.hyprland.misc_vrr_comment") },
        { key: "mouseMoveEnablesDpms", type: "bool", default: false,
          label: I18n.t("config.hyprland.mouse_move_enables_dpms"),
          comment: I18n.t("config.hyprland.mouse_move_enables_dpms_comment") },
        { key: "keyPressEnablesDpms", type: "bool", default: true,
          label: I18n.t("config.hyprland.key_press_enables_dpms"),
          comment: I18n.t("config.hyprland.key_press_enables_dpms_comment") },
        { key: "focusOnActivate", type: "bool", default: false,
          label: I18n.t("config.hyprland.focus_on_activate"),
          comment: I18n.t("config.hyprland.focus_on_activate_comment") },
        { key: "animateManualResizes", type: "bool", default: false,
          label: I18n.t("config.hyprland.animate_manual_resizes"),
          comment: I18n.t("config.hyprland.animate_manual_resizes_comment") },
        { key: "animateMouseWindowdragging", type: "bool", default: false,
          label: I18n.t("config.hyprland.animate_mouse_windowdragging"),
          comment: I18n.t("config.hyprland.animate_mouse_windowdragging_comment") },
        { key: "noDonationNag", type: "bool", default: true,
          label: I18n.t("config.hyprland.no_donation_nag"),
          comment: I18n.t("config.hyprland.no_donation_nag_comment") },

        // ── Ecosistema y XWayland ──
        { header: I18n.t("config.hyprland.header_windows"),
          key: "xwaylandZeroScaling", type: "bool", default: true,
          label: I18n.t("config.hyprland.xwayland_zero_scaling"),
          comment: I18n.t("config.hyprland.xwayland_zero_scaling_comment") },
        { key: "noUpdateNews", type: "bool", default: true,
          label: I18n.t("config.hyprland.no_update_news"),
          comment: I18n.t("config.hyprland.no_update_news_comment") },
        { key: "enableSwallow", type: "bool", default: true,
          label: I18n.t("config.hyprland.enable_swallow"),
          comment: I18n.t("config.hyprland.enable_swallow_comment") },
        { key: "disableHyprlandLogo", type: "bool", default: true,
          label: I18n.t("config.hyprland.disable_hyprland_logo"),
          comment: I18n.t("config.hyprland.disable_hyprland_logo_comment") }
    ]

    // ── Properties reactivas ─────────────────────────────────────────────
    // Tema y Ventanas básicas
    property int borderSize: 3
    property int gapsIn: 3
    property int gapsOut: 10
    property bool resizeOnBorder: false
    property bool allowTearing: true
    property string layout: "dwindle"
    property int rounding: 10
    property bool blurEnabled: true
    property int blurSize: 4
    property int blurPasses: 4
    readonly property int quickshellBlurMax: Math.max(16, Math.min(96, blurSize * blurPasses * 4.5))
    property bool animationsEnabled: true
    property bool preserveSplit: true
    property bool smartSplit: false
    property real activeOpacity: 1.0
    property real inactiveOpacity: 0.9
    property bool disableHyprlandLogo: true

    property bool ignore_opacity: true
    property bool new_optimizations: true
    property bool xray: false
    property real noise: 0.0117
    property real contrast: 0.8916
    property real brightness: 0.8172
    property real vibrancy: 0.1696
    property real vibrancy_darkness: 0.0
    property bool special: false
    property bool popups: false
    property real popups_ignorealpha: 0.2
    property bool input_methods: false
    property real input_methods_ignorealpha: 0.2

    // Magnetismo (Snap)
    property bool snapEnabled: false
    property int snapWindowGap: 10
    property int snapMonitorGap: 10
    property bool snapBorderOverlap: false
    property bool snapRespectGaps: false

    // Bordes Extras
    property int extendBorderGrabArea: 15
    property bool hoverIconOnBorder: true

    // Sombras
    property bool shadowEnabled: true
    property int shadowRange: 4
    property int shadowRenderPower: 3
    property real shadowScale: 1.0

    // Atenuación y Curvatura
    property bool dimInactive: false
    property real dimStrength: 0.5
    property real dimSpecial: 0.2
    property real roundingPower: 2.0

    // Dwindle & Master extras
    property string dwindleForceSplit: "0"
    property real dwindleDefaultSplitRatio: 1.0
    property string masterOrientation: "left"
    property real masterMfact: 0.55

    // Input básico
    property string followMouse: "1"
    property real sensitivity: 0.0
    property bool naturalScroll: false
    property bool tapToClick: true
    property bool disableWhileTyping: true
    property bool workspaceSwipe: true

    // Input avanzado y Touchpad
    property string accelProfile: "flat"
    property bool forceNoAccel: true
    property real scrollFactor: 1.0
    property bool leftHanded: false
    property bool mouseRefocus: true
    property bool numlockByDefault: true
    property int repeatRate: 40
    property int repeatDelay: 300
    property bool touchpadClickfinger: false
    property bool touchpadDragLock: false
    property real touchpadScrollFactor: 1.0

    // Gestos avanzados
    property bool workspaceSwipeForever: false
    property real workspaceSwipeCancelRatio: 0.5
    property int workspaceSwipeMinSpeed: 10
    property bool workspaceSwipeDirectionLock: true
    property bool workspaceSwipeUseR: false

    // Rendimiento y Pantalla (Misc)
    property string miscVrr: "1"
    property bool mouseMoveEnablesDpms: false
    property bool keyPressEnablesDpms: true
    property bool focusOnActivate: false
    property bool animateManualResizes: false
    property bool animateMouseWindowdragging: false
    property bool noDonationNag: true

    // Ecosistema y XWayland
    property bool xwaylandZeroScaling: true
    property bool noUpdateNews: true
    property bool enableSwallow: true

    // ── Propiedades de compatibilidad heredadas de HyprConfig ─────────────
    property bool activeIsGradient: true
    property real activeGradientAngle: 90

    // ── Programas de usuario heredados de HyprPrograms (keybinduser.lua) ─
    property string browser: "zen-browser"
    property string mail: 'zen-browser "mail.proton.me/u/0/inbox"'
    property string terminal: "kitty"
    property string fileManager: "dolphin"
    property string calculator: "gnome-calculator"
    property string tools: "sone"
    property string taskManager: "kitty --title btm btm"

    // Evita loops infinitos de actualización al leer el archivo.
    property bool _loading: false

    // ── FileViews para carga y detección de cambios ───────────────────────
    FileView {
        id: themeFile
        path: Quickshell.env("HOME") + "/.config/hypr/theme.lua"
        watchChanges: true
        preload: true
        onLoaded: {
            root._loading = true
            try {
                root.parseTheme(text())
            } catch (e) {
                console.error("Failed to parse theme.lua:", e)
            }
            root._loading = false
        }
        onFileChanged: reload()
    }

    FileView {
        id: inputFile
        path: root.homeDir + "/.config/hypr/input.lua"
        watchChanges: true
        preload: true
        onLoaded: {
            root._loading = true
            try {
                root.parseInput(text())
            } finally {
                root._loading = false
            }
        }
        onFileChanged: reload()
    }

    FileView {
        id: windowsFile
        path: root.homeDir + "/.config/hypr/windows.lua"
        watchChanges: true
        preload: true
        onLoaded: {
            root._loading = true
            try {
                root.parseWindows(text())
            } finally {
                root._loading = false
            }
        }
        onFileChanged: reload()
    }

    FileView {
        id: keybindUserFile
        path: root.homeDir + "/.config/hypr/keybinduser.lua"
        watchChanges: true
        preload: true
        onLoaded: {
            try {
                root.parseKeybindUser(text())
            } catch (e) {
                console.error("Failed to parse keybinduser.lua:", e)
            }
        }
        onFileChanged: reload()
    }

    // ── Helper functions para reemplazo e inserción en tablas Lua ──────────
    function _setField(content, parentRegex, key, valueStr) {
        var kr = new RegExp("(" + key + "\\s*=\\s*)[^,\\n}]+");
        if (kr.test(content)) {
            return content.replace(kr, "$1" + valueStr);
        }
        if (parentRegex) {
            var pr = new RegExp("(" + parentRegex + "\\s*=\\s*\\{)", "m");
            if (pr.test(content)) {
                return content.replace(pr, "$1\n        " + key + " = " + valueStr + ",");
            }
        }
        return content;
    }

    function _setSubTableField(content, parentRegex, subName, key, valueStr) {
        var subKr = new RegExp("(" + subName + "\\s*=\\s*\\{[^}]*?)(" + key + "\\s*=\\s*)[^,\\n}]+([^}]*\\})");
        if (subKr.test(content)) {
            return content.replace(subKr, "$1$2" + valueStr + "$3");
        }
        var subOpen = new RegExp("(" + subName + "\\s*=\\s*\\{)");
        if (subOpen.test(content)) {
            return content.replace(subOpen, "$1\n            " + key + " = " + valueStr + ",");
        }
        var pr = new RegExp("(" + parentRegex + "\\s*=\\s*\\{)", "m");
        if (pr.test(content)) {
            return content.replace(pr, "$1\n        " + subName + " = {\n            " + key + " = " + valueStr + ",\n        },");
        }
        return content;
    }

    // ── Parseadores Regex de Lua ──────────────────────────────────────────
    function parseTheme(content) {
        if (!content) return
        var mBorder = content.match(/border_size\s*=\s*(\d+)/)
        if (mBorder) borderSize = parseInt(mBorder[1])

        var mGapsIn = content.match(/gaps_in\s*=\s*(\d+)/)
        if (mGapsIn) gapsIn = parseInt(mGapsIn[1])

        var mGapsOut = content.match(/gaps_out\s*=\s*(\d+)/)
        if (mGapsOut) gapsOut = parseInt(mGapsOut[1])

        var mResizeOnBorder = content.match(/resize_on_border\s*=\s*(true|false)/)
        if (mResizeOnBorder) resizeOnBorder = (mResizeOnBorder[1] === "true")

        var mExtB = content.match(/extend_border_grab_area\s*=\s*(\d+)/)
        if (mExtB) extendBorderGrabArea = parseInt(mExtB[1])

        var mHovB = content.match(/hover_icon_on_border\s*=\s*(true|false)/)
        if (mHovB) hoverIconOnBorder = (mHovB[1] === "true")

        var mAllowTearing = content.match(/allow_tearing\s*=\s*(true|false)/)
        if (mAllowTearing) allowTearing = (mAllowTearing[1] === "true")

        var mLayout = content.match(/layout\s*=\s*["\x27]([^"\x27]+)["\x27]/)
        if (mLayout) layout = mLayout[1]

        var mRounding = content.match(/rounding\s*=\s*(\d+)/)
        if (mRounding) rounding = parseInt(mRounding[1])

        var mRoundPow = content.match(/rounding_power\s*=\s*([\d.]+)/)
        if (mRoundPow) roundingPower = parseFloat(mRoundPow[1])

        var mBlurEnabled = content.match(/[bB]lur\s*=\s*\{[^}]*enabled\s*=\s*(true|false)/)
        if (mBlurEnabled) blurEnabled = (mBlurEnabled[1] === "true")

        var mBlurSize = content.match(/[bB]lur\s*=\s*\{[^}]*size\s*=\s*(\d+)/)
        if (mBlurSize) blurSize = parseInt(mBlurSize[1])

        var mBlurPasses = content.match(/[bB]lur\s*=\s*\{[^}]*passes\s*=\s*(\d+)/)
        if (mBlurPasses) blurPasses = parseInt(mBlurPasses[1])

        var mIgnoreOpacity = content.match(/ignore_opacity\s*=\s*(true|false)/)
        if (mIgnoreOpacity) ignore_opacity = (mIgnoreOpacity[1] === "true")

        var mNewOptimizations = content.match(/new_optimizations\s*=\s*(true|false)/)
        if (mNewOptimizations) new_optimizations = (mNewOptimizations[1] === "true")

        var mXray = content.match(/xray\s*=\s*(true|false)/)
        if (mXray) xray = (mXray[1] === "true")

        var mNoise = content.match(/noise\s*=\s*([\d.]+)/)
        if (mNoise) noise = parseFloat(mNoise[1])

        var mContrast = content.match(/contrast\s*=\s*([\d.]+)/)
        if (mContrast) contrast = parseFloat(mContrast[1])

        var mBrightness = content.match(/brightness\s*=\s*([\d.]+)/)
        if (mBrightness) brightness = parseFloat(mBrightness[1])

        var mVibrancy = content.match(/vibrancy\s*=\s*([\d.]+)/)
        if (mVibrancy) vibrancy = parseFloat(mVibrancy[1])

        var mVibrancyDarkness = content.match(/vibrancy_darkness\s*=\s*([\d.]+)/)
        if (mVibrancyDarkness) vibrancy_darkness = parseFloat(mVibrancyDarkness[1])

        var mSpecial = content.match(/special\s*=\s*(true|false)/)
        if (mSpecial) special = (mSpecial[1] === "true")

        var mPopups = content.match(/popups\s*=\s*(true|false)/)
        if (mPopups) popups = (mPopups[1] === "true")

        var mPopupsIgnoreAlpha = content.match(/popups_ignorealpha\s*=\s*([\d.]+)/)
        if (mPopupsIgnoreAlpha) popups_ignorealpha = parseFloat(mPopupsIgnoreAlpha[1])

        var mInputMethods = content.match(/input_methods\s*=\s*(true|false)/)
        if (mInputMethods) input_methods = (mInputMethods[1] === "true")

        var mInputMethodsIgnoreAlpha = content.match(/input_methods_ignorealpha\s*=\s*([\d.]+)/)
        if (mInputMethodsIgnoreAlpha) input_methods_ignorealpha = parseFloat(mInputMethodsIgnoreAlpha[1])

        // Snap
        var mSnapEn = content.match(/snap\s*=\s*\{[^}]*enabled\s*=\s*(true|false)/)
        if (mSnapEn) snapEnabled = (mSnapEn[1] === "true")

        var mSnapWg = content.match(/snap\s*=\s*\{[^}]*window_gap\s*=\s*(\d+)/)
        if (mSnapWg) snapWindowGap = parseInt(mSnapWg[1])

        var mSnapMg = content.match(/snap\s*=\s*\{[^}]*monitor_gap\s*=\s*(\d+)/)
        if (mSnapMg) snapMonitorGap = parseInt(mSnapMg[1])

        var mSnapBo = content.match(/snap\s*=\s*\{[^}]*border_overlap\s*=\s*(true|false)/)
        if (mSnapBo) snapBorderOverlap = (mSnapBo[1] === "true")

        var mSnapRg = content.match(/snap\s*=\s*\{[^}]*respect_gaps\s*=\s*(true|false)/)
        if (mSnapRg) snapRespectGaps = (mSnapRg[1] === "true")

        // Shadows
        var mShEn = content.match(/shadow\s*=\s*\{[^}]*enabled\s*=\s*(true|false)/)
        if (mShEn) shadowEnabled = (mShEn[1] === "true")

        var mShR = content.match(/shadow\s*=\s*\{[^}]*range\s*=\s*(\d+)/)
        if (mShR) shadowRange = parseInt(mShR[1])

        var mShRp = content.match(/shadow\s*=\s*\{[^}]*render_power\s*=\s*(\d+)/)
        if (mShRp) shadowRenderPower = parseInt(mShRp[1])

        var mShSc = content.match(/shadow\s*=\s*\{[^}]*scale\s*=\s*([\d.]+)/)
        if (mShSc) shadowScale = parseFloat(mShSc[1])

        // Dimming
        var mDimIn = content.match(/dim_inactive\s*=\s*(true|false)/)
        if (mDimIn) dimInactive = (mDimIn[1] === "true")

        var mDimSt = content.match(/dim_strength\s*=\s*([\d.]+)/)
        if (mDimSt) dimStrength = parseFloat(mDimSt[1])

        var mDimSp = content.match(/dim_special\s*=\s*([\d.]+)/)
        if (mDimSp) dimSpecial = parseFloat(mDimSp[1])

        // Dwindle
        var mAnimEnabled = content.match(/animations\s*=\s*\{[^}]*enabled\s*=\s*(true|false)/)
        if (mAnimEnabled) animationsEnabled = (mAnimEnabled[1] === "true")

        var mPreserveSplit = content.match(/dwindle\s*=\s*\{[^}]*preserve_split\s*=\s*(true|false)/)
        if (mPreserveSplit) preserveSplit = (mPreserveSplit[1] === "true")

        var mSmartSplit = content.match(/dwindle\s*=\s*\{[^}]*smart_split\s*=\s*(true|false)/)
        if (mSmartSplit) smartSplit = (mSmartSplit[1] === "true")

        var mForceSp = content.match(/dwindle\s*=\s*\{[^}]*force_split\s*=\s*(\d+)/)
        if (mForceSp) dwindleForceSplit = mForceSp[1]

        var mDefSplit = content.match(/dwindle\s*=\s*\{[^}]*default_split_ratio\s*=\s*([\d.]+)/)
        if (mDefSplit) dwindleDefaultSplitRatio = parseFloat(mDefSplit[1])

        // Master
        var mMstOr = content.match(/master\s*=\s*\{[^}]*orientation\s*=\s*["\x27]([^"\x27]+)["\x27]/)
        if (mMstOr) masterOrientation = mMstOr[1]

        var mMfact = content.match(/master\s*=\s*\{[^}]*mfact\s*=\s*([\d.]+)/)
        if (mMfact) masterMfact = parseFloat(mMfact[1])

        var mActiveOpacity = content.match(/active_opacity\s*=\s*([\d.]+)/)
        if (mActiveOpacity) activeOpacity = parseFloat(mActiveOpacity[1])

        var mInactiveOpacity = content.match(/inactive_opacity\s*=\s*([\d.]+)/)
        if (mInactiveOpacity) inactiveOpacity = parseFloat(mInactiveOpacity[1])

        var mLogo = content.match(/disable_hyprland_logo\s*=\s*(true|false)/)
        if (mLogo) disableHyprlandLogo = (mLogo[1] === "true")

        var mActBorder = content.match(/active_border\s*=\s*\{[^}]*\}/)
        if (mActBorder) {
            activeIsGradient = mActBorder[0].indexOf("colors") !== -1
            var mAng = mActBorder[0].match(/angle\s*=\s*(\d+)/)
            if (mAng) activeGradientAngle = parseInt(mAng[1])
        }
    }

    function parseInput(content) {
        if (!content) return
        var mFollow = content.match(/follow_mouse\s*=\s*(\d+)/)
        if (mFollow) followMouse = mFollow[1]

        var mSens = content.match(/sensitivity\s*=\s*([-\d.]+)/)
        if (mSens) sensitivity = parseFloat(mSens[1])

        var mAccel = content.match(/accel_profile\s*=\s*["\x27]([^"\x27]+)["\x27]/)
        if (mAccel) accelProfile = mAccel[1]

        var mForceNoAcc = content.match(/force_no_accel\s*=\s*(true|false)/)
        if (mForceNoAcc) forceNoAccel = (mForceNoAcc[1] === "true")

        var mScFac = content.match(/(?:^|\n)\s*scroll_factor\s*=\s*([\d.]+)/)
        if (mScFac) scrollFactor = parseFloat(mScFac[1])

        var mLeftH = content.match(/left_handed\s*=\s*(true|false)/)
        if (mLeftH) leftHanded = (mLeftH[1] === "true")

        var mMouseRef = content.match(/mouse_refocus\s*=\s*(true|false)/)
        if (mMouseRef) mouseRefocus = (mMouseRef[1] === "true")

        var mNumlock = content.match(/numlock_by_default\s*=\s*(true|false)/)
        if (mNumlock) numlockByDefault = (mNumlock[1] === "true")

        var mRepR = content.match(/repeat_rate\s*=\s*(\d+)/)
        if (mRepR) repeatRate = parseInt(mRepR[1])

        var mRepD = content.match(/repeat_delay\s*=\s*(\d+)/)
        if (mRepD) repeatDelay = parseInt(mRepD[1])

        var mNatural = content.match(/touchpad\s*=\s*\{[^}]*natural_scroll\s*=\s*(true|false)/)
        if (mNatural) naturalScroll = (mNatural[1] === "true")

        var mTap = content.match(/touchpad\s*=\s*\{[^}]*tap_to_click\s*=\s*(true|false)/)
        if (mTap) tapToClick = (mTap[1] === "true")

        var mDwt = content.match(/touchpad\s*=\s*\{[^}]*disable_while_typing\s*=\s*(true|false)/)
        if (mDwt) disableWhileTyping = (mDwt[1] === "true")

        var mClickF = content.match(/touchpad\s*=\s*\{[^}]*clickfinger_behavior\s*=\s*(true|false)/)
        if (mClickF) touchpadClickfinger = (mClickF[1] === "true")

        var mDragL = content.match(/touchpad\s*=\s*\{[^}]*drag_lock\s*=\s*(true|false)/)
        if (mDragL) touchpadDragLock = (mDragL[1] === "true")

        var mTpScFac = content.match(/touchpad\s*=\s*\{[^}]*scroll_factor\s*=\s*([\d.]+)/)
        if (mTpScFac) touchpadScrollFactor = parseFloat(mTpScFac[1])

        // Gestures
        var mSwipe = content.match(/^\s*(-{0,2})\s*hl\.gesture\s*\(\s*\{[^}]*action\s*=\s*"workspace"/m)
        if (mSwipe) workspaceSwipe = (mSwipe[1] === "")

        var mSwpFor = content.match(/workspace_swipe_forever\s*=\s*(true|false)/)
        if (mSwpFor) workspaceSwipeForever = (mSwpFor[1] === "true")

        var mSwpRatio = content.match(/workspace_swipe_cancel_ratio\s*=\s*([\d.]+)/)
        if (mSwpRatio) workspaceSwipeCancelRatio = parseFloat(mSwpRatio[1])

        var mSwpSpeed = content.match(/workspace_swipe_min_speed_to_force\s*=\s*(\d+)/)
        if (mSwpSpeed) workspaceSwipeMinSpeed = parseInt(mSwpSpeed[1])

        var mSwpLock = content.match(/workspace_swipe_direction_lock\s*=\s*(true|false)/)
        if (mSwpLock) workspaceSwipeDirectionLock = (mSwpLock[1] === "true")

        var mSwpUseR = content.match(/workspace_swipe_use_r\s*=\s*(true|false)/)
        if (mSwpUseR) workspaceSwipeUseR = (mSwpUseR[1] === "true")
    }

    function parseWindows(content) {
        if (!content) return
        var mZero = content.match(/xwayland\s*=\s*\{[^}]*force_zero_scaling\s*=\s*(true|false)/)
        if (mZero) xwaylandZeroScaling = (mZero[1] === "true")

        var mNews = content.match(/ecosystem\s*=\s*\{[^}]*no_update_news\s*=\s*(true|false)/)
        if (mNews) noUpdateNews = (mNews[1] === "true")

        var mDonNag = content.match(/ecosystem\s*=\s*\{[^}]*no_donation_nag\s*=\s*(true|false)/)
        if (mDonNag) noDonationNag = (mDonNag[1] === "true")

        var mSwallow = content.match(/enable_swallow\s*=\s*(true|false)/)
        if (mSwallow) enableSwallow = (mSwallow[1] === "true")

        var mVrr = content.match(/misc\s*=\s*\{[^}]*vrr\s*=\s*(\d+)/)
        if (mVrr) miscVrr = mVrr[1]

        var mMoveDpms = content.match(/misc\s*=\s*\{[^}]*mouse_move_enables_dpms\s*=\s*(true|false)/)
        if (mMoveDpms) mouseMoveEnablesDpms = (mMoveDpms[1] === "true")

        var mKeyDpms = content.match(/misc\s*=\s*\{[^}]*key_press_enables_dpms\s*=\s*(true|false)/)
        if (mKeyDpms) keyPressEnablesDpms = (mKeyDpms[1] === "true")

        var mFocAct = content.match(/misc\s*=\s*\{[^}]*focus_on_activate\s*=\s*(true|false)/)
        if (mFocAct) focusOnActivate = (mFocAct[1] === "true")

        var mAnimRes = content.match(/misc\s*=\s*\{[^}]*animate_manual_resizes\s*=\s*(true|false)/)
        if (mAnimRes) animateManualResizes = (mAnimRes[1] === "true")

        var mAnimDrag = content.match(/misc\s*=\s*\{[^}]*animate_mouse_windowdragging\s*=\s*(true|false)/)
        if (mAnimDrag) animateMouseWindowdragging = (mAnimDrag[1] === "true")
    }

    function parseKeybindUser(content) {
        if (!content) return
        var lines = content.split("\n")
        var lastName = ""
        for (var i = 0; i < lines.length; i++) {
            var l = lines[i].trim()
            if (l === "") continue
            if (l.startsWith("--Name:")) {
                var mName = l.match(/--Name:\s*"([^"]*)"/)
                if (mName) lastName = mName[1]
                continue
            }
            if (lastName !== "" && l.indexOf("hl.bind") !== -1) {
                var mCmd = l.match(/hl\.dsp\.exec_cmd\(\s*(?:(["'])(.*)\1|\[\[([\s\S]*?)\]\])\s*\)/)
                if (mCmd) {
                    var val = mCmd[2] || mCmd[3]
                    if (lastName === "config.shortcuts.browser") root.browser = val
                    else if (lastName === "config.shortcuts.mail") root.mail = val
                    else if (lastName === "config.shortcuts.terminal") root.terminal = val
                    else if (lastName === "config.shortcuts.filemanager") root.fileManager = val
                    else if (lastName === "config.shortcuts.calculator") root.calculator = val
                    else if (lastName === "config.shortcuts.tools") root.tools = val
                    else if (lastName === "config.shortcuts.taskmanager") root.taskManager = val
                }
                lastName = ""
            }
        }
    }

    // ── Timers de debounce y reactivación de FileView para escrituras ──────
    property Timer writeThemeTimer: Timer {
        interval: 180
        repeat: false
        onTriggered: root._performWriteTheme()
    }

    property Timer writeInputTimer: Timer {
        interval: 180
        repeat: false
        onTriggered: root._performWriteInput()
    }

    property Timer writeWindowsTimer: Timer {
        interval: 180
        repeat: false
        onTriggered: root._performWriteWindows()
    }

    property Timer reenableThemeWatcherTimer: Timer {
        interval: 250
        repeat: false
        onTriggered: themeFile.watchChanges = true
    }

    property Timer reenableInputWatcherTimer: Timer {
        interval: 250
        repeat: false
        onTriggered: inputFile.watchChanges = true
    }

    property Timer reenableWindowsWatcherTimer: Timer {
        interval: 250
        repeat: false
        onTriggered: windowsFile.watchChanges = true
    }

    function flushAllWrites() {
        if (writeThemeTimer.running) {
            writeThemeTimer.stop()
            _performWriteTheme()
        }
        if (writeInputTimer.running) {
            writeInputTimer.stop()
            _performWriteInput()
        }
        if (writeWindowsTimer.running) {
            writeWindowsTimer.stop()
            _performWriteWindows()
        }
    }

    // ── Escritura y reemplazo Regex en archivos con debounce ─────────────
    function writeTheme() {
        if (root._loading) return
        writeThemeTimer.restart()
    }

    function _performWriteTheme() {
        if (root._loading) return
        var content = themeFile.text()
        if (!content) return

        themeFile.watchChanges = false

        content = _setField(content, "general", "border_size", borderSize)
        content = _setField(content, "general", "gaps_in", gapsIn)
        content = _setField(content, "general", "gaps_out", gapsOut)
        content = _setField(content, "general", "resize_on_border", resizeOnBorder)
        content = _setField(content, "general", "extend_border_grab_area", extendBorderGrabArea)
        content = _setField(content, "general", "hover_icon_on_border", hoverIconOnBorder)
        content = _setField(content, "general", "allow_tearing", allowTearing)
        content = _setField(content, "general", "layout", "\"" + layout + "\"")

        // Snap
        content = _setSubTableField(content, "general", "snap", "enabled", snapEnabled)
        content = _setSubTableField(content, "general", "snap", "window_gap", snapWindowGap)
        content = _setSubTableField(content, "general", "snap", "monitor_gap", snapMonitorGap)
        content = _setSubTableField(content, "general", "snap", "border_overlap", snapBorderOverlap)
        content = _setSubTableField(content, "general", "snap", "respect_gaps", snapRespectGaps)

        // Decoration
        content = _setField(content, "decoration", "rounding", rounding)
        content = _setField(content, "decoration", "rounding_power", roundingPower.toFixed(2))
        content = _setField(content, "decoration", "active_opacity", activeOpacity.toFixed(2))
        content = _setField(content, "decoration", "inactive_opacity", inactiveOpacity.toFixed(2))
        content = _setField(content, "decoration", "dim_inactive", dimInactive)
        content = _setField(content, "decoration", "dim_strength", dimStrength.toFixed(2))
        content = _setField(content, "decoration", "dim_special", dimSpecial.toFixed(2))

        // Blur
        content = _setSubTableField(content, "decoration", "blur", "enabled", blurEnabled)
        content = _setSubTableField(content, "decoration", "blur", "size", blurSize)
        content = _setSubTableField(content, "decoration", "blur", "passes", blurPasses)
        content = _setSubTableField(content, "decoration", "blur", "ignore_opacity", ignore_opacity)
        content = _setSubTableField(content, "decoration", "blur", "new_optimizations", new_optimizations)
        content = _setSubTableField(content, "decoration", "blur", "xray", xray)
        content = _setSubTableField(content, "decoration", "blur", "noise", noise.toFixed(5))
        content = _setSubTableField(content, "decoration", "blur", "contrast", contrast.toFixed(3))
        content = _setSubTableField(content, "decoration", "blur", "brightness", brightness.toFixed(3))
        content = _setSubTableField(content, "decoration", "blur", "vibrancy", vibrancy.toFixed(3))
        content = _setSubTableField(content, "decoration", "blur", "vibrancy_darkness", vibrancy_darkness.toFixed(1))
        content = _setSubTableField(content, "decoration", "blur", "special", special)
        content = _setSubTableField(content, "decoration", "blur", "popups", popups)
        content = _setSubTableField(content, "decoration", "blur", "popups_ignorealpha", popups_ignorealpha.toFixed(1))
        content = _setSubTableField(content, "decoration", "blur", "input_methods", input_methods)
        content = _setSubTableField(content, "decoration", "blur", "input_methods_ignorealpha", input_methods_ignorealpha.toFixed(1))

        // Shadows
        content = _setSubTableField(content, "decoration", "shadow", "enabled", shadowEnabled)
        content = _setSubTableField(content, "decoration", "shadow", "range", shadowRange)
        content = _setSubTableField(content, "decoration", "shadow", "render_power", shadowRenderPower)
        content = _setSubTableField(content, "decoration", "shadow", "scale", shadowScale.toFixed(2))

        // Animations, Dwindle, Master, Misc
        content = _setSubTableField(content, "hl\\.config", "animations", "enabled", animationsEnabled)
        content = _setSubTableField(content, "hl\\.config", "dwindle", "preserve_split", preserveSplit)
        content = _setSubTableField(content, "hl\\.config", "dwindle", "smart_split", smartSplit)
        content = _setSubTableField(content, "hl\\.config", "dwindle", "force_split", dwindleForceSplit)
        content = _setSubTableField(content, "hl\\.config", "dwindle", "default_split_ratio", dwindleDefaultSplitRatio.toFixed(2))

        content = _setSubTableField(content, "hl\\.config", "master", "orientation", "\"" + masterOrientation + "\"")
        content = _setSubTableField(content, "hl\\.config", "master", "mfact", masterMfact.toFixed(2))

        content = _setSubTableField(content, "hl\\.config", "misc", "disable_hyprland_logo", disableHyprlandLogo)

        themeFile.setText(content)
        reenableThemeWatcherTimer.restart()
        triggerReload()
    }

    function writeInput() {
        if (root._loading) return
        writeInputTimer.restart()
    }

    function _performWriteInput() {
        if (root._loading) return
        var content = inputFile.text()
        if (!content) return

        inputFile.watchChanges = false
        content = _setField(content, "input", "follow_mouse", followMouse)
        content = _setField(content, "input", "sensitivity", sensitivity.toFixed(2))
        content = _setField(content, "input", "accel_profile", "\"" + accelProfile + "\"")
        content = _setField(content, "input", "force_no_accel", forceNoAccel)
        content = _setField(content, "input", "scroll_factor", scrollFactor.toFixed(2))
        content = _setField(content, "input", "left_handed", leftHanded)
        content = _setField(content, "input", "mouse_refocus", mouseRefocus)
        content = _setField(content, "input", "numlock_by_default", numlockByDefault)
        content = _setField(content, "input", "repeat_rate", repeatRate)
        content = _setField(content, "input", "repeat_delay", repeatDelay)

        content = _setSubTableField(content, "input", "touchpad", "natural_scroll", naturalScroll)
        content = _setSubTableField(content, "input", "touchpad", "tap_to_click", tapToClick)
        content = _setSubTableField(content, "input", "touchpad", "disable_while_typing", disableWhileTyping)
        content = _setSubTableField(content, "input", "touchpad", "clickfinger_behavior", touchpadClickfinger)
        content = _setSubTableField(content, "input", "touchpad", "drag_lock", touchpadDragLock)
        content = _setSubTableField(content, "input", "touchpad", "scroll_factor", touchpadScrollFactor.toFixed(2))

        // Gestures subtable inside hl.config
        content = _setSubTableField(content, "hl\\.config", "gestures", "workspace_swipe_forever", workspaceSwipeForever)
        content = _setSubTableField(content, "hl\\.config", "gestures", "workspace_swipe_cancel_ratio", workspaceSwipeCancelRatio.toFixed(2))
        content = _setSubTableField(content, "hl\\.config", "gestures", "workspace_swipe_min_speed_to_force", workspaceSwipeMinSpeed)
        content = _setSubTableField(content, "hl\\.config", "gestures", "workspace_swipe_direction_lock", workspaceSwipeDirectionLock)
        content = _setSubTableField(content, "hl\\.config", "gestures", "workspace_swipe_use_r", workspaceSwipeUseR)

        // Gesture call: first uncomment, then re-comment if disabled
        content = content.replace(/^(\s*)-{0,2}\s*(hl\.gesture\s*\(\s*\{[^}]*action\s*=\s*"workspace")/m, "$1$2")
        if (!workspaceSwipe) {
            content = content.replace(/^(\s*)(hl\.gesture\s*\(\s*\{[^}]*action\s*=\s*"workspace")/m, "$1--$2")
        }

        inputFile.setText(content)
        reenableInputWatcherTimer.restart()
        triggerReload()
    }

    function writeWindows() {
        if (root._loading) return
        writeWindowsTimer.restart()
    }

    function _performWriteWindows() {
        if (root._loading) return
        var content = windowsFile.text()
        if (!content) return

        windowsFile.watchChanges = false
        content = _setSubTableField(content, "hl\\.config", "xwayland", "force_zero_scaling", xwaylandZeroScaling)
        content = _setSubTableField(content, "hl\\.config", "ecosystem", "no_update_news", noUpdateNews)
        content = _setSubTableField(content, "hl\\.config", "ecosystem", "no_donation_nag", noDonationNag)
        content = _setSubTableField(content, "hl\\.config", "misc", "enable_swallow", enableSwallow)
        content = _setSubTableField(content, "hl\\.config", "misc", "vrr", miscVrr)
        content = _setSubTableField(content, "hl\\.config", "misc", "mouse_move_enables_dpms", mouseMoveEnablesDpms)
        content = _setSubTableField(content, "hl\\.config", "misc", "key_press_enables_dpms", keyPressEnablesDpms)
        content = _setSubTableField(content, "hl\\.config", "misc", "focus_on_activate", focusOnActivate)
        content = _setSubTableField(content, "hl\\.config", "misc", "animate_manual_resizes", animateManualResizes)
        content = _setSubTableField(content, "hl\\.config", "misc", "animate_mouse_windowdragging", animateMouseWindowdragging)

        windowsFile.setText(content)
        reenableWindowsWatcherTimer.restart()
        triggerReload()
    }

    // ── Vinculación de señales onPropertyChanged ──────────────────────────
    onBorderSizeChanged: writeTheme()
    onGapsInChanged: writeTheme()
    onGapsOutChanged: writeTheme()
    onResizeOnBorderChanged: writeTheme()
    onExtendBorderGrabAreaChanged: writeTheme()
    onHoverIconOnBorderChanged: writeTheme()
    onAllowTearingChanged: writeTheme()
    onLayoutChanged: writeTheme()
    onRoundingChanged: writeTheme()
    onRoundingPowerChanged: writeTheme()
    onBlurEnabledChanged: writeTheme()
    onBlurSizeChanged: writeTheme()
    onBlurPassesChanged: writeTheme()
    onAnimationsEnabledChanged: writeTheme()
    onPreserveSplitChanged: writeTheme()
    onSmartSplitChanged: writeTheme()
    onDwindleForceSplitChanged: writeTheme()
    onDwindleDefaultSplitRatioChanged: writeTheme()
    onMasterOrientationChanged: writeTheme()
    onMasterMfactChanged: writeTheme()
    onActiveOpacityChanged: writeTheme()
    onInactiveOpacityChanged: writeTheme()
    onDisableHyprlandLogoChanged: writeTheme()

    // Snap
    onSnapEnabledChanged: writeTheme()
    onSnapWindowGapChanged: writeTheme()
    onSnapMonitorGapChanged: writeTheme()
    onSnapBorderOverlapChanged: writeTheme()
    onSnapRespectGapsChanged: writeTheme()

    // Sombras
    onShadowEnabledChanged: writeTheme()
    onShadowRangeChanged: writeTheme()
    onShadowRenderPowerChanged: writeTheme()
    onShadowScaleChanged: writeTheme()

    // Dimming
    onDimInactiveChanged: writeTheme()
    onDimStrengthChanged: writeTheme()
    onDimSpecialChanged: writeTheme()

    // Blur extras
    onIgnore_opacityChanged: writeThemeAndReload()
    onNew_optimizationsChanged: writeThemeAndReload()
    onXrayChanged: writeThemeAndReload()
    onNoiseChanged: writeThemeAndReload()
    onContrastChanged: writeThemeAndReload()
    onBrightnessChanged: writeThemeAndReload()
    onVibrancyChanged: writeThemeAndReload()
    onVibrancy_darknessChanged: writeThemeAndReload()
    onSpecialChanged: writeThemeAndReload()
    onPopupsChanged: writeThemeAndReload()
    onPopups_ignorealphaChanged: writeThemeAndReload()
    onInput_methodsChanged: writeThemeAndReload()
    onInput_methods_ignorealphaChanged: writeThemeAndReload()

    // Input
    onFollowMouseChanged: writeInput()
    onSensitivityChanged: writeInput()
    onAccelProfileChanged: writeInput()
    onForceNoAccelChanged: writeInput()
    onScrollFactorChanged: writeInput()
    onLeftHandedChanged: writeInput()
    onMouseRefocusChanged: writeInput()
    onNumlockByDefaultChanged: writeInput()
    onRepeatRateChanged: writeInput()
    onRepeatDelayChanged: writeInput()
    onNaturalScrollChanged: writeInput()
    onTapToClickChanged: writeInput()
    onDisableWhileTypingChanged: writeInput()
    onTouchpadClickfingerChanged: writeInput()
    onTouchpadDragLockChanged: writeInput()
    onTouchpadScrollFactorChanged: writeInput()
    onWorkspaceSwipeChanged: writeInput()
    onWorkspaceSwipeForeverChanged: writeInput()
    onWorkspaceSwipeCancelRatioChanged: writeInput()
    onWorkspaceSwipeMinSpeedChanged: writeInput()
    onWorkspaceSwipeDirectionLockChanged: writeInput()
    onWorkspaceSwipeUseRChanged: writeInput()

    // Windows & Misc
    onXwaylandZeroScalingChanged: writeWindows()
    onNoUpdateNewsChanged: writeWindows()
    onNoDonationNagChanged: writeWindows()
    onEnableSwallowChanged: writeWindows()
    onMiscVrrChanged: writeWindows()
    onMouseMoveEnablesDpmsChanged: writeWindows()
    onKeyPressEnablesDpmsChanged: writeWindows()
    onFocusOnActivateChanged: writeWindows()
    onAnimateManualResizesChanged: writeWindows()
    onAnimateMouseWindowdraggingChanged: writeWindows()

    function writeThemeAndReload() {
        writeTheme()
    }

    // ── Debounce de recarga de Hyprland ──────────────────────────────────
    property Timer reloadTimer: Timer {
        interval: 350
        repeat: false
        onTriggered: {
            Quickshell.execDetached(["hyprctl", "reload"])
        }
    }

    function triggerReload() {
        reloadTimer.restart()
    }

    function execLua(luaCode) {
        if (!luaCode) return
        Quickshell.execDetached(["hyprctl", "eval", luaCode])
    }

    function snapWindowMove() {
        execLua("hl.animation({ leaf = 'windowsMove', enabled = false })")
        snapRestoreTimer.restart()
    }

    property Timer snapRestoreTimer: Timer {
        interval: 140
        repeat: false
        onTriggered: {
            HyprlandConfig.execLua("hl.animation({ leaf = 'windowsMove', enabled = true, speed = 3, bezier = 'easeInOutExpo', style = 'slide' })")
        }
    }

    Component.onDestruction: {
        root.flushAllWrites()
    }
}
