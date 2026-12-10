pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import CripertoShell 1.0
Singleton {
    id: root

    readonly property var schema: [
        { key: "barStyle", type: "enum",
          default: "floating",
          values: ["bar", "bar-curved", "floating"],
          labels: [I18n.t("bar.style.label_bar"), I18n.t("bar.style.label_curved"), I18n.t("bar.style.label_floating")],
          label: I18n.t("bar.style.title"),
          comment: I18n.t("bar.style.comment") },
        { key: "floatingRadius", type: "int", min: -1, max: 30, default: -1,
          syncFrom: "Hyprland", suffix: " px",
          showIf: "barStyle:floating",
          label: I18n.t("bar.floating_radius.title"),
          comment: I18n.t("bar.floating_radius.comment") },
        { key: "floatingMargin", type: "int", min: -1, max: 40, default: -1,
          syncFrom: "Hyprland", suffix: " px",
          showIf: "barStyle:floating",
          label: I18n.t("bar.floating_margin.title"),
          comment: I18n.t("bar.floating_margin.comment") },
        { key: "hideWorkspaces", type: "bool",
          default: false,
          label: I18n.t("bar.workspace_hide.title"),
          comment: I18n.t("bar.workspace_hide.comment") },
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
        { key: "autoHide", type: "bool",
          default: false,
          label: I18n.t("bar.autohide.title"),
          comment: I18n.t("bar.autohide.comment") },
        { key: "barPosition", type: "enum",
          default: "top",
          values: ["top", "bottom"],
          labels: [I18n.t("bar.position.label_top"), I18n.t("bar.position.label_bottom")],
          label: I18n.t("bar.position.title"),
          comment: I18n.t("bar.position.comment") },
        { header: I18n.t("bar.header_appearance"),
          key: "bgOpacity", type: "real", min: 0.0, max: 1.0, default: 0.50,
          label: I18n.t("bar.bg_opacity") },
        { key: "barHeight", type: "int", min: 5, max: 50, default: 30,
          label: I18n.t("bar.bar_height"),
          comment: I18n.t("bar.bar_height_comment") },
        { key: "notchSpace", type: "int", min: 0, max: 500, default: 0,
          widget: "spinbox", step: 5, suffix: " px",
          label: I18n.t("bar.notch_space.title"),
          comment: I18n.t("bar.notch_space.comment") },
        { key: "privacyDot", type: "bool",
          default: true,
          label: I18n.t("bar.privacy_dot.title"),
          comment: I18n.t("bar.privacy_dot.comment") },
        { key: "privacyDotAnimation", type: "bool",
          default: true,
          label: I18n.t("bar.privacy_dot_animation.title"),
          comment: I18n.t("bar.privacy_dot_animation.comment") }
    ]

    property string barStyle: "floating"
    readonly property string effectiveBarStyle: GamemodeService.gamemodeActive ? "bar" : barStyle
    property int floatingRadius: -1
    property int floatingMargin: -1
    readonly property int effectiveFloatingRadius: floatingRadius === -1
        ? Math.min(30, Math.max(0, HyprlandConfig.rounding))
        : Math.max(0, Math.min(30, floatingRadius))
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

    function setScreenBarVisibility(screenName, visible) {
        if (!screenName) return
        if (barVisibleByScreen[screenName] === visible) return
        var copy = Object.assign({}, barVisibleByScreen)
        copy[screenName] = visible
        barVisibleByScreen = copy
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

    readonly property int effectiveExclusionZone: {
        if (autoHide) return 0;
        if (effectiveBarStyle === "floating") {
            var h = barHeight;
            var m = effectiveFloatingMargin;
            var g = HyprlandConfig.gapsOut;
            var extraBottom = Math.round(m * 0.5) + 4;
            return Math.max(0, h + (m * 2) + extraBottom - g);
        }
        return barHeight;
    }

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
                "bash", "-c",
                "exec hyprctl eval \"hl.bind('Super_L', hl.dsp.exec_cmd('echo 1 > " + sp + "'), { non_consuming = true })\" && " +
                "hyprctl eval \"hl.bind('Super_L', hl.dsp.exec_cmd('echo 0 > " + sp + "'), { release = true, non_consuming = true })\" && " +
                "hyprctl eval \"hl.bind('SUPER + Super_L', hl.dsp.exec_cmd('echo 0 > " + sp + "'), { release = true, non_consuming = true })\" && " +
                "hyprctl eval \"hl.bind('Super_R', hl.dsp.exec_cmd('echo 1 > " + sp + "'), { non_consuming = true })\" && " +
                "hyprctl eval \"hl.bind('Super_R', hl.dsp.exec_cmd('echo 0 > " + sp + "'), { release = true, non_consuming = true })\" && " +
                "hyprctl eval \"hl.bind('SUPER + Super_R', hl.dsp.exec_cmd('echo 0 > " + sp + "'), { release = true, non_consuming = true })\""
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

    function postApply(raw) {
        root.loaded = true
    }

    onShowWorkspaceLabelsOnSuperChanged: _updateSuperKeybinds()
    Component.onCompleted: {
        _updateSuperKeybinds()
        Qt.callLater(() => {
            root.loaded = true
        })
    }

    ConfigBinder { target: root; configName: "bar" }
}

