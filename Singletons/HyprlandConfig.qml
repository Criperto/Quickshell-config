// HyprlandConfig.qml — Singleton de configuración para Hyprland.
//
// Se encarga de:
//   1. Exponer la configuración del compositor bajo el esquema declarativo.
//   2. Leer y parsear archivos .lua (~/.config/hypr/theme.lua, input.lua, windows.lua).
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

    property string followMouse: "1"
    property real sensitivity: 0.0
    property bool naturalScroll: false

    property bool xwaylandZeroScaling: true
    property bool noUpdateNews: true

    property real activeOpacity: 1.0
    property real inactiveOpacity: 0.9

    property bool tapToClick: true
    property bool disableWhileTyping: true
    property bool workspaceSwipe: true

    property bool enableSwallow: true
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

        var mAllowTearing = content.match(/allow_tearing\s*=\s*(true|false)/)
        if (mAllowTearing) allowTearing = (mAllowTearing[1] === "true")

        var mLayout = content.match(/layout\s*=\s*["']([^"']+)["']/)
        if (mLayout) layout = mLayout[1]

        var mRounding = content.match(/rounding\s*=\s*(\d+)/)
        if (mRounding) rounding = parseInt(mRounding[1])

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

        var mAnimEnabled = content.match(/animations\s*=\s*\{[^}]*enabled\s*=\s*(true|false)/)
        if (mAnimEnabled) animationsEnabled = (mAnimEnabled[1] === "true")

        var mPreserveSplit = content.match(/dwindle\s*=\s*\{[^}]*preserve_split\s*=\s*(true|false)/)
        if (mPreserveSplit) preserveSplit = (mPreserveSplit[1] === "true")

        var mSmartSplit = content.match(/dwindle\s*=\s*\{[^}]*smart_split\s*=\s*(true|false)/)
        if (mSmartSplit) smartSplit = (mSmartSplit[1] === "true")

        var mActiveOpacity = content.match(/active_opacity\s*=\s*([\d\.]+)/)
        if (mActiveOpacity) activeOpacity = parseFloat(mActiveOpacity[1])

        var mInactiveOpacity = content.match(/inactive_opacity\s*=\s*([\d\.]+)/)
        if (mInactiveOpacity) inactiveOpacity = parseFloat(mInactiveOpacity[1])

        var mLogo = content.match(/disable_hyprland_logo\s*=\s*(true|false)/)
        if (mLogo) disableHyprlandLogo = (mLogo[1] === "true")
    }

    function parseInput(content) {
        if (!content) return
        var mFollow = content.match(/follow_mouse\s*=\s*(\d+)/)
        if (mFollow) followMouse = mFollow[1]

        var mSens = content.match(/sensitivity\s*=\s*([-\d\.]+)/)
        if (mSens) sensitivity = parseFloat(mSens[1])

        var mNatural = content.match(/touchpad\s*=\s*\{[^}]*natural_scroll\s*=\s*(true|false)/)
        if (mNatural) naturalScroll = (mNatural[1] === "true")

        var mTap = content.match(/touchpad\s*=\s*\{[^}]*tap_to_click\s*=\s*(true|false)/)
        if (mTap) tapToClick = (mTap[1] === "true")

        var mDwt = content.match(/touchpad\s*=\s*\{[^}]*disable_while_typing\s*=\s*(true|false)/)
        if (mDwt) disableWhileTyping = (mDwt[1] === "true")

        var mSwipe = content.match(/^\s*(-{0,2})\s*hl\.gesture\s*\(\s*\{[^}]*action\s*=\s*"workspace"/m)
        if (mSwipe) workspaceSwipe = (mSwipe[1] === "")
    }

    function parseWindows(content) {
        if (!content) return
        var mZero = content.match(/xwayland\s*=\s*\{[^}]*force_zero_scaling\s*=\s*(true|false)/)
        if (mZero) xwaylandZeroScaling = (mZero[1] === "true")

        var mNews = content.match(/ecosystem\s*=\s*\{[^}]*no_update_news\s*=\s*(true|false)/)
        if (mNews) noUpdateNews = (mNews[1] === "true")

        var mSwallow = content.match(/enable_swallow\s*=\s*(true|false)/)
        if (mSwallow) enableSwallow = (mSwallow[1] === "true")
    }

    // ── Escritura y reemplazo Regex en archivos ──────────────────────────
    function writeTheme() {
        if (root._loading) return
        var content = themeFile.text()
        if (!content) return

        content = content.replace(/(border_size\s*=\s*)\d+/, "$1" + borderSize)
        content = content.replace(/(gaps_in\s*=\s*)\d+/, "$1" + gapsIn)
        content = content.replace(/(gaps_out\s*=\s*)\d+/, "$1" + gapsOut)
        content = content.replace(/(resize_on_border\s*=\s*)(true|false)/, "$1" + resizeOnBorder)
        content = content.replace(/(allow_tearing\s*=\s*)(true|false)/, "$1" + allowTearing)
        content = content.replace(/(layout\s*=\s*["'])[^"']+(["'])/, "$1" + layout + "$2")
        content = content.replace(/(rounding\s*=\s*)\d+/, "$1" + rounding)

        content = content.replace(/([bB]lur\s*=\s*\{[^}]*enabled\s*=\s*)(true|false)/, "$1" + blurEnabled)
        content = content.replace(/([bB]lur\s*=\s*\{[^}]*size\s*=\s*)\d+/, "$1" + blurSize)
        content = content.replace(/([bB]lur\s*=\s*\{[^}]*passes\s*=\s*)\d+/, "$1" + blurPasses)
        content = content.replace(/ignore_opacity\s*=\s*(true|false)/, "ignore_opacity = " + ignore_opacity)
        content = content.replace(/new_optimizations\s*=\s*(true|false)/, "new_optimizations = " + new_optimizations)
        content = content.replace(/xray\s*=\s*(true|false)/, "xray = " + xray)
        content = content.replace(/noise\s*=\s*[\d.]+/, "noise = " + noise.toFixed(5))
        content = content.replace(/contrast\s*=\s*[\d.]+/, "contrast = " + contrast.toFixed(3))
        content = content.replace(/brightness\s*=\s*[\d.]+/, "brightness = " + brightness.toFixed(3))
        content = content.replace(/vibrancy\s*=\s*[\d.]+/, "vibrancy = " + vibrancy.toFixed(3))
        content = content.replace(/vibrancy_darkness\s*=\s*[\d.]+/, "vibrancy_darkness = " + vibrancy_darkness.toFixed(1))
        content = content.replace(/special\s*=\s*(true|false)/, "special = " + special)
        content = content.replace(/popups\s*=\s*(true|false)/, "popups = " + popups)
        content = content.replace(/popups_ignorealpha\s*=\s*[\d.]+/, "popups_ignorealpha = " + popups_ignorealpha.toFixed(1))
        content = content.replace(/input_methods\s*=\s*(true|false)/, "input_methods = " + input_methods)
        content = content.replace(/input_methods_ignorealpha\s*=\s*[\d.]+/, "input_methods_ignorealpha = " + input_methods_ignorealpha.toFixed(1))
        content = content.replace(/(animations\s*=\s*\{[^}]*enabled\s*=\s*)(true|false)/, "$1" + animationsEnabled)
        content = content.replace(/(dwindle\s*=\s*\{[^}]*preserve_split\s*=\s*)(true|false)/, "$1" + preserveSplit)
        content = content.replace(/(dwindle\s*=\s*\{[^}]*smart_split\s*=\s*)(true|false)/, "$1" + smartSplit)

        content = content.replace(/(active_opacity\s*=\s*)[\d\.]+/, "$1" + activeOpacity.toFixed(2))
        content = content.replace(/(inactive_opacity\s*=\s*)[\d\.]+/, "$1" + inactiveOpacity.toFixed(2))
        content = content.replace(/(disable_hyprland_logo\s*=\s*)(true|false)/, "$1" + disableHyprlandLogo)

        themeFile.setText(content)
        triggerReload()
    }

    function writeInput() {
        if (root._loading) return
        var content = inputFile.text()
        if (!content) return

        content = content.replace(/(follow_mouse\s*=\s*)\d+/, "$1" + followMouse)
        content = content.replace(/(sensitivity\s*=\s*)[-\d\.]+/, "$1" + sensitivity)
        content = content.replace(/(touchpad\s*=\s*\{[^}]*natural_scroll\s*=\s*)(true|false)/, "$1" + naturalScroll)
        content = content.replace(/(touchpad\s*=\s*\{[^}]*tap_to_click\s*=\s*)(true|false)/, "$1" + tapToClick)
        content = content.replace(/(touchpad\s*=\s*\{[^}]*disable_while_typing\s*=\s*)(true|false)/, "$1" + disableWhileTyping)

        // Gesture: first uncomment, then re-comment if disabled
        content = content.replace(/^(\s*)--\s*(hl\.gesture\s*\(\s*\{[^}]*action\s*=\s*"workspace")/m, "$1$2")
        if (!workspaceSwipe) {
            content = content.replace(/^(\s*)(hl\.gesture\s*\(\s*\{[^}]*action\s*=\s*"workspace")/m, "$1--$2")
        }

        inputFile.setText(content)
        triggerReload()
    }

    function writeWindows() {
        if (root._loading) return
        var content = windowsFile.text()
        if (!content) return

        content = content.replace(/(xwayland\s*=\s*\{[^}]*force_zero_scaling\s*=\s*)(true|false)/, "$1" + xwaylandZeroScaling)
        content = content.replace(/(ecosystem\s*=\s*\{[^}]*no_update_news\s*=\s*)(true|false)/, "$1" + noUpdateNews)
        content = content.replace(/(enable_swallow\s*=\s*)(true|false)/, "$1" + enableSwallow)

        windowsFile.setText(content)
        triggerReload()
    }

    // Vinculación de señales onPropertyChanged
    onBorderSizeChanged: writeTheme()
    onGapsInChanged: writeTheme()
    onGapsOutChanged: writeTheme()
    onResizeOnBorderChanged: writeTheme()
    onAllowTearingChanged: writeTheme()
    onLayoutChanged: writeTheme()
    onRoundingChanged: writeTheme()
    onBlurEnabledChanged: writeTheme()
    onBlurSizeChanged: writeTheme()
    onBlurPassesChanged: writeTheme()
    onAnimationsEnabledChanged: writeTheme()
    onPreserveSplitChanged: writeTheme()
    onSmartSplitChanged: writeTheme()

    onFollowMouseChanged: writeInput()
    onSensitivityChanged: writeInput()
    onNaturalScrollChanged: writeInput()

    onXwaylandZeroScalingChanged: writeWindows()
    onNoUpdateNewsChanged: writeWindows()

    onActiveOpacityChanged: writeTheme()
    onInactiveOpacityChanged: writeTheme()
    onDisableHyprlandLogoChanged: writeTheme()

    onTapToClickChanged: writeInput()
    onDisableWhileTypingChanged: writeInput()
    onWorkspaceSwipeChanged: writeInput()

    onEnableSwallowChanged: writeWindows()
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

    function writeThemeAndReload() {
        writeTheme()
        triggerReload()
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
}
