pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import CripertoShell 1.0

Singleton {
    id: root

    // Public reactive state
    property bool ready: false
    property bool hasCoreIssues: false
    property var missingCore: []
    property var missingOptional: []
    property var missingAssets: []
    property var availableBins: ({})
    property string detectedTerminal: ""
    property var detectedTerminals: []
    property string pkgManager: ""
    property string setupScriptPath: ""
    property bool qsHelperAvailable: true
    property string qsHelperBin: ConfigIO.qsHelperBin

    property bool dialogOpen: false
    property bool bannerVisible: false
    property var activeContextMissing: []

    // Internal state
    property bool _walAutoHealed: false
    property bool _recheckInFlight: false
    property int _candidateIdx: 0
    property bool _doctorGotExit: false
    property string _doctorOut: ""
    property string _fallbackOut: ""
    property bool _destroyed: false

    // Single source of truth for dependency metadata (used by require, reportMissing, and POSIX fallback)
    readonly property var _binCatalog: ({
        // Tier 1 Core
        "qs":                  { tier: "core",     pkg: "quickshell-git",      repo: "aur",    feature: "CripertoShell (Quickshell)" },
        "hyprctl":             { tier: "core",     pkg: "hyprland",            repo: "pacman", feature: "Hyprland compositor" },
        "inotifywait":         { tier: "core",     pkg: "inotify-tools",       repo: "pacman", feature: "File & state watchers" },
        "jq":                  { tier: "core",     pkg: "jq",                  repo: "pacman", feature: "Wallpaper & Hyprland scripts" },
        "matugen":             { tier: "core",     pkg: "matugen",             repo: "pacman", feature: "Material You color theming" },
        "pactl":               { tier: "core",     pkg: "libpulse",            repo: "pacman", feature: "Audio volume & device control" },
        "pw-dump":             { tier: "core",     pkg: "pipewire",            repo: "pacman", feature: "PipeWire audio & privacy detection" },
        "gdbus":               { tier: "core",     pkg: "glib2",               repo: "pacman", feature: "D-Bus portals & system queries" },
        "gsettings":           { tier: "core",     pkg: "glib2",               repo: "pacman", feature: "GTK theme & icon settings" },
        "qs-helper":           { tier: "core",     pkg: "rust",                repo: "pacman", feature: I18n.t("common.deps.feature_qs_helper", "Helper nativo (qs-helper)") },

        // Tier 2/3 Optional
        "nmcli":               { tier: "optional", pkg: "networkmanager",      repo: "pacman", feature: "Wi-Fi & network panel" },
        "bluetoothctl":        { tier: "optional", pkg: "bluez-utils",         repo: "pacman", feature: "Bluetooth panel" },
        "hyprsunset":          { tier: "optional", pkg: "hyprsunset",          repo: "pacman", feature: "Blue light filter" },
        "hypridle":            { tier: "optional", pkg: "hypridle",            repo: "pacman", feature: "Idle & auto-lock" },
        "cliphist":            { tier: "optional", pkg: "cliphist",            repo: "pacman", feature: "Clipboard history" },
        "wl-copy":             { tier: "optional", pkg: "wl-clipboard",        repo: "pacman", feature: "Clipboard copy" },
        "wtype":               { tier: "optional", pkg: "wtype",               repo: "pacman", feature: "Clipboard direct paste" },
        "fd":                  { tier: "optional", pkg: "fd",                  repo: "pacman", feature: "Launcher file search" },
        "grim":                { tier: "optional", pkg: "grim",                repo: "pacman", feature: "Screenshots & color picker" },
        "gpu-screen-recorder": { tier: "optional", pkg: "gpu-screen-recorder", repo: "aur",    feature: "GPU screen recording" },
        "wf-recorder":         { tier: "optional", pkg: "wf-recorder",         repo: "pacman", feature: "Software screen recording" },
        "ffmpeg":              { tier: "optional", pkg: "ffmpeg",              repo: "pacman", feature: "Media & video thumbnails" },
        "ffprobe":             { tier: "optional", pkg: "ffmpeg",              repo: "pacman", feature: "Video wallpaper metadata" },
        "qalc":                { tier: "optional", pkg: "libqalculate",        repo: "pacman", feature: "Launcher calculator" },
        "powerprofilesctl":    { tier: "optional", pkg: "power-profiles-daemon", repo: "pacman", feature: "Power profiles" },
        "playerctl":           { tier: "optional", pkg: "playerctl",           repo: "pacman", feature: "Media player controls" },
        "notify-send":         { tier: "optional", pkg: "libnotify",           repo: "pacman", feature: "System notifications" },
        "pkexec":              { tier: "optional", pkg: "polkit",              repo: "pacman", feature: "Privilege escalation" },
        "magick":              { tier: "optional", pkg: "imagemagick",         repo: "pacman", feature: "Image & wallpaper processing" },
        "convert":             { tier: "optional", pkg: "imagemagick",         repo: "pacman", feature: "Image & wallpaper processing" },
        "brightnessctl":       { tier: "optional", pkg: "brightnessctl",       repo: "pacman", feature: "Screen brightness control" },
        "qrencode":            { tier: "optional", pkg: "qrencode",            repo: "pacman", feature: "Wi-Fi QR code sharing" },
        "fuser":               { tier: "optional", pkg: "psmisc",              repo: "pacman", feature: "Camera & audio device usage" },
        "killall":             { tier: "optional", pkg: "psmisc",              repo: "pacman", feature: "Process cleanup" },
        "lspci":               { tier: "optional", pkg: "pciutils",            repo: "pacman", feature: "GPU hardware detection" },
        "iw":                  { tier: "optional", pkg: "iw",                  repo: "pacman", feature: "Wi-Fi signal diagnostics" },
        "curl":                { tier: "optional", pkg: "curl",                repo: "pacman", feature: "Weather & online search" },
        "cargo":               { tier: "optional", pkg: "rust",                repo: "pacman", feature: "Building qs-helper" }
    })

    function _getCandidates() {
        var home = Quickshell.env("HOME") || "";
        var list = [ConfigIO.shellDir + "/bin/qs-helper"];
        if (home !== "") {
            var localBin = home + "/.local/bin/qs-helper";
            if (localBin !== list[0]) list.push(localBin);
        }
        list.push("qs-helper");
        return list;
    }

    function _metaFor(binName, featureLabel) {
        var entry = root._binCatalog[binName];
        if (entry) {
            return {
                bin: binName,
                pkg: entry.pkg,
                repo: entry.repo,
                feature: (featureLabel && featureLabel !== "") ? featureLabel : entry.feature,
                tier: entry.tier
            };
        }
        return {
            bin: binName,
            pkg: binName,
            repo: "pacman",
            feature: (featureLabel && featureLabel !== "") ? featureLabel : binName,
            tier: "optional"
        };
    }

    function has(binName) {
        if (!binName || binName === "") return false;
        if (!root.ready) return true;
        return !!root.availableBins[binName];
    }

    function require(binOrList, featureLabel) {
        var list = Array.isArray(binOrList)
            ? binOrList
            : (binOrList ? [String(binOrList)] : []);
        if (list.length === 0) return true;
        if (!root.ready) return true;

        var missing = [];
        for (var i = 0; i < list.length; i++) {
            var b = String(list[i] || "").trim();
            if (b === "") continue;
            if (!root.has(b)) {
                missing.push(root._metaFor(b, featureLabel));
            }
        }
        if (missing.length === 0) return true;

        root.activeContextMissing = missing;
        root.bannerVisible = true;
        if (!root.dialogOpen && !root.hasCoreIssues) {
            bannerDismissTimer.restart();
        } else {
            bannerDismissTimer.stop();
        }
        return false;
    }

    function reportMissing(binName, featureLabel) {
        var b = String(binName || "").trim();
        if (b === "") return;

        var availCopy = Object.assign({}, root.availableBins || {});
        if (availCopy[b]) {
            delete availCopy[b];
            root.availableBins = availCopy;
        }

        var meta = root._metaFor(b, featureLabel);
        var item = { bin: meta.bin, pkg: meta.pkg, repo: meta.repo, feature: meta.feature };

        if (meta.tier === "core") {
            var coreList = (root.missingCore || []).slice();
            var existsCore = false;
            for (var i = 0; i < coreList.length; i++) {
                if (coreList[i] && coreList[i].bin === b) { existsCore = true; break; }
            }
            if (!existsCore) {
                coreList.push(item);
                root.missingCore = coreList;
            }
            root.hasCoreIssues = coreList.length > 0;
        } else {
            var optList = (root.missingOptional || []).slice();
            var existsOpt = false;
            for (var j = 0; j < optList.length; j++) {
                if (optList[j] && optList[j].bin === b) { existsOpt = true; break; }
            }
            if (!existsOpt) {
                optList.push(item);
                root.missingOptional = optList;
            }
        }

        root.activeContextMissing = [item];
        root.bannerVisible = true;
        if (!root.dialogOpen && !root.hasCoreIssues) {
            bannerDismissTimer.restart();
        } else {
            bannerDismissTimer.stop();
        }
    }

    function collectUniquePkgs(items) {
        var arr = Array.isArray(items) ? items : [];
        var seen = ({});
        var out = [];
        for (var i = 0; i < arr.length; i++) {
            var it = arr[i];
            var pkg = (it && it.pkg) ? String(it.pkg).trim() : (typeof it === "string" ? it.trim() : "");
            if (!pkg || !/^[A-Za-z0-9@._+-]+$/.test(pkg) || seen[pkg]) continue;
            seen[pkg] = true;
            out.push(pkg);
        }
        return out;
    }

    function buildInstallCommand(pkgs) {
        var list = root.collectUniquePkgs(pkgs);
        if (list.length === 0) return "";
        if (root.pkgManager === "paru" || root.pkgManager === "yay") {
            return root.pkgManager + " -S --needed " + list.join(" ");
        }
        return "sudo pacman -S --needed " + list.join(" ");
    }

    function openRepairTerminal(pkgs, rebuildHelper) {
        if (root.detectedTerminal === "") {
            root.dialogOpen = true;
            bannerDismissTimer.stop();
            return;
        }

        var cleanPkgs = root.collectUniquePkgs(pkgs);
        var openTermScript = ConfigIO.shellDir + "/scripts/lib/open-terminal.sh";
        var repairScript = ConfigIO.shellDir + "/scripts/setup/repair-deps.sh";
        var cmd = [openTermScript, "bash", repairScript];
        if (cleanPkgs.length > 0) {
            cmd.push("--pkgs");
            cmd.push(cleanPkgs.join(" "));
        }
        if (rebuildHelper) {
            cmd.push("--rebuild-helper");
        }
        if (cleanPkgs.length === 0 && !rebuildHelper) {
            cmd.push("--auto-check");
        }

        repairProc.running = false;
        repairProc._gotExit = false;
        repairProc.command = cmd;
        repairProc.running = true;
    }

    function pauseBannerDismiss() {
        bannerDismissTimer.stop();
    }

    function resumeBannerDismiss() {
        if (root.bannerVisible && !root.dialogOpen && !root.hasCoreIssues) {
            bannerDismissTimer.restart();
        }
    }

    function dismissBanner() {
        bannerDismissTimer.stop();
        root.bannerVisible = false;
    }

    function recheck() {
        if (root._destroyed || root._recheckInFlight) return;
        root._recheckInFlight = true;
        root._candidateIdx = 0;
        root._startDoctorCandidate();
    }

    function _startDoctorCandidate() {
        if (root._destroyed) return;
        var candidates = root._getCandidates();
        if (root._candidateIdx >= candidates.length) {
            root._runPosixFallback();
            return;
        }
        var binPath = candidates[root._candidateIdx];
        doctorProc.running = false;
        root._doctorGotExit = false;
        root._doctorOut = "";
        doctorProc.command = [binPath, "doctor", "--json"];
        doctorProc.running = true;
    }

    function _advanceDoctorCandidate() {
        if (root._destroyed) return;
        root._candidateIdx += 1;
        root._startDoctorCandidate();
    }

    function _applyDoctorReport(data, usedCandidate) {
        root.qsHelperBin = usedCandidate;
        root.qsHelperAvailable = true;

        var core = Array.isArray(data.missingCore) ? data.missingCore : [];
        var opt = Array.isArray(data.missingOptional) ? data.missingOptional : [];
        var assets = Array.isArray(data.missingAssets) ? data.missingAssets : [];
        var avail = (data.availableBins && typeof data.availableBins === "object") ? data.availableBins : ({});
        var terms = Array.isArray(data.terminals) ? data.terminals : [];

        root.missingCore = core;
        root.missingOptional = opt;
        root.missingAssets = assets;
        root.availableBins = avail;
        root.detectedTerminals = terms;
        root.detectedTerminal = terms.length > 0 ? String(terms[0]) : "";
        root.pkgManager = data.pkgManager ? String(data.pkgManager) : "";
        root.setupScriptPath = data.setupScript ? String(data.setupScript) : "";
        root.hasCoreIssues = core.length > 0;
        root.ready = true;
        root._recheckInFlight = false;

        if (root.hasCoreIssues) {
            root.activeContextMissing = core;
            root.bannerVisible = true;
            bannerDismissTimer.stop();
        }

        root._maybeAutoHealWal();
    }

    function _maybeAutoHealWal() {
        if (root._walAutoHealed || !root.qsHelperAvailable || !root.has("matugen")) return;
        var assets = root.missingAssets || [];
        var walMissing = false;
        for (var i = 0; i < assets.length; i++) {
            if (assets[i] && assets[i].id === "wal_colors") {
                walMissing = true;
                break;
            }
        }
        if (!walMissing) return;

        root._walAutoHealed = true;
        walHealProc.running = false;
        walHealProc.command = [
            ConfigIO.shellDir + "/scripts/runtime/wallpaper.sh",
            "--theme-only",
            "-q",
            ConfigIO.shellDir + "/assets/default-wallpaper.jpg"
        ];
        walHealProc.running = true;
    }

    function _runPosixFallback() {
        if (root._destroyed) return;
        var bins = Object.keys(root._binCatalog).filter(function(b) { return b !== "qs-helper"; });
        var terms = ["xdg-terminal-exec", "kitty", "ghostty", "alacritty", "foot", "wezterm", "konsole", "gnome-terminal", "xterm"];
        var pms = ["paru", "yay", "pacman"];

        var script = [
            "for b in " + bins.join(" ") + "; do",
            "  if command -v \"$b\" >/dev/null 2>&1; then printf 'BIN:%s\\n' \"$b\"; fi",
            "done",
            "if [ -n \"${TERMINAL:-}\" ] && command -v \"$TERMINAL\" >/dev/null 2>&1; then printf 'TERM:%s\\n' \"$TERMINAL\"; fi",
            "for t in " + terms.join(" ") + "; do",
            "  if command -v \"$t\" >/dev/null 2>&1; then printf 'TERM:%s\\n' \"$t\"; fi",
            "done",
            "for p in " + pms.join(" ") + "; do",
            "  if command -v \"$p\" >/dev/null 2>&1; then printf 'PM:%s\\n' \"$p\"; fi",
            "done"
        ].join("\n");

        fallbackProc.running = false;
        root._fallbackOut = "";
        fallbackProc.command = ["/bin/sh", "-c", script];
        fallbackProc.running = true;
    }

    function _applyFallbackOutput(rawText) {
        var lines = String(rawText || "").split(/\r?\n/);
        var avail = ({});
        var foundTerms = [];
        var seenTerms = ({});
        var pm = "";

        for (var i = 0; i < lines.length; i++) {
            var ln = lines[i].trim();
            if (ln.indexOf("BIN:") === 0) {
                var b = ln.substring(4).trim();
                if (b !== "") avail[b] = true;
            } else if (ln.indexOf("TERM:") === 0) {
                var t = ln.substring(5).trim();
                if (t !== "") {
                    avail[t] = true;
                    if (!seenTerms[t]) {
                        seenTerms[t] = true;
                        foundTerms.push(t);
                    }
                }
            } else if (ln.indexOf("PM:") === 0) {
                var p = ln.substring(3).trim();
                if (p !== "") {
                    avail[p] = true;
                    if (pm === "") pm = p;
                }
            }
        }

        var core = [{
            bin: "qs-helper",
            pkg: "rust",
            repo: "pacman",
            feature: I18n.t("common.deps.feature_qs_helper", "Helper nativo (qs-helper)")
        }];
        var opt = [];
        var hasMagickOrConvert = !!avail["magick"] || !!avail["convert"];

        var keys = Object.keys(root._binCatalog);
        for (var k = 0; k < keys.length; k++) {
            var binName = keys[k];
            if (binName === "qs-helper") continue;
            if (binName === "magick" || binName === "convert") continue;
            if (!avail[binName]) {
                var spec = root._binCatalog[binName];
                var item = { bin: binName, pkg: spec.pkg, repo: spec.repo, feature: spec.feature };
                if (spec.tier === "core") core.push(item);
                else opt.push(item);
            }
        }
        if (!hasMagickOrConvert) {
            var mSpec = root._binCatalog["magick"];
            opt.push({ bin: "magick", pkg: mSpec.pkg, repo: mSpec.repo, feature: mSpec.feature });
        }

        root.qsHelperAvailable = false;
        root.availableBins = avail;
        root.missingCore = core;
        root.missingOptional = opt;
        root.missingAssets = [];
        root.detectedTerminals = foundTerms;
        root.detectedTerminal = foundTerms.length > 0 ? foundTerms[0] : "";
        root.pkgManager = pm;
        root.hasCoreIssues = true;
        root.ready = true;
        root._recheckInFlight = false;

        root.activeContextMissing = core;
        root.bannerVisible = true;
        bannerDismissTimer.stop();
    }

    onDialogOpenChanged: {
        if (dialogOpen) {
            bannerDismissTimer.stop();
        } else if (bannerVisible && !hasCoreIssues) {
            bannerDismissTimer.restart();
        }
    }

    Timer {
        id: startupDelayTimer
        interval: 900
        repeat: false
        running: true
        onTriggered: root.recheck()
    }

    Timer {
        id: bannerDismissTimer
        interval: 8000
        repeat: false
        running: false
        onTriggered: {
            if (!root.dialogOpen && !root.hasCoreIssues) {
                root.bannerVisible = false;
            }
        }
    }

    Process {
        id: doctorProc
        running: false

        stdout: SplitParser {
            splitMarker: ""
            onRead: chunk => {
                root._doctorOut += chunk;
            }
        }

        onExited: (exitCode, exitStatus) => {
            root._doctorGotExit = true;
            if (root._destroyed) return;
            if (exitCode === 0) {
                var raw = (root._doctorOut || "").trim();
                root._doctorOut = "";
                if (raw !== "") {
                    try {
                        var parsed = JSON.parse(raw);
                        if (parsed && typeof parsed === "object") {
                            var candidates = root._getCandidates();
                            var used = (root._candidateIdx < candidates.length) ? candidates[root._candidateIdx] : ConfigIO.qsHelperBin;
                            root._applyDoctorReport(parsed, used);
                            return;
                        }
                    } catch (e) {
                        console.warn("[DependencyService] Failed to parse qs-helper doctor JSON:", e);
                    }
                }
            }
            root._doctorOut = "";
            root._advanceDoctorCandidate();
        }

        onRunningChanged: {
            if (!running && !root._doctorGotExit && root._recheckInFlight && !root._destroyed) {
                Qt.callLater(function() {
                    if (!doctorProc.running && !root._doctorGotExit && root._recheckInFlight && !root._destroyed) {
                        root._advanceDoctorCandidate();
                    }
                });
            }
        }
    }

    Process {
        id: fallbackProc
        running: false

        stdout: SplitParser {
            splitMarker: ""
            onRead: chunk => {
                root._fallbackOut += chunk;
            }
        }

        onExited: (exitCode, exitStatus) => {
            if (root._destroyed) return;
            var out = root._fallbackOut;
            root._fallbackOut = "";
            root._applyFallbackOutput(out);
        }
    }

    Process {
        id: walHealProc
        running: false
        onExited: (exitCode, exitStatus) => {
            if (root._destroyed) return;
            if (exitCode === 0) {
                root.recheck();
            }
        }
    }

    Process {
        id: repairProc
        property bool _gotExit: false
        running: false
        onExited: (exitCode, exitStatus) => {
            _gotExit = true;
            if (root._destroyed) return;
            if (exitCode === 127 || exitCode === 126) {
                root.dialogOpen = true;
            }
        }
        onRunningChanged: {
            if (!running && !_gotExit && !root._destroyed) {
                Qt.callLater(function() {
                    if (!repairProc.running && !repairProc._gotExit && !root._destroyed) {
                        root.dialogOpen = true;
                    }
                });
            }
        }
    }

    IpcHandler {
        target: "deps"
        function recheck() {
            root.recheck();
        }
        function open() {
            root.dialogOpen = true;
        }
    }

    Component.onDestruction: {
        root._destroyed = true;
        startupDelayTimer.stop();
        bannerDismissTimer.stop();
        if (doctorProc.running) doctorProc.running = false;
        if (fallbackProc.running) fallbackProc.running = false;
        if (walHealProc.running) walHealProc.running = false;
        if (repairProc.running) repairProc.running = false;
    }
}
