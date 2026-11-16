// DistroInfo.qml — parsea /etc/os-release para la vista "Acerca de → Distribución".
//
// Campos relevantes: PRETTY_NAME, NAME, ID, ID_LIKE, VERSION, VERSION_ID,
// BUILD_ID, ANSI_COLOR, HOME_URL, DOCUMENTATION_URL, SUPPORT_URL,
// BUG_REPORT_URL, PRIVACY_POLICY_URL, LOGO. Botones con URL vacía se ocultan.

pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

Singleton {
    id: root

    property string prettyName: ""
    property string name: ""
    property string id: ""
    property string idLike: ""
    property string version: ""
    property string ansiColorRaw: ""
    property string ansiColor: ""
    property var ansiGradientColors: []
    property var svgColors: []
    property string svgTopColor: ""
    property string homeUrl: ""
    property string docsUrl: ""
    property string supportUrl: ""
    property string bugUrl: ""
    property string privacyUrl: ""
    property string logoName: ""
    property string logoPath: ""
    property string kernelVersion: ""
    property string packageCount: ""
    property bool _extrasLoaded: false

    // Carga perezosa de extras pesados (paquetes instalados) al abrir AboutDistro.
    function loadExtras() {
        if (root._extrasLoaded)
            return;
        root._extrasLoaded = true;
        pkgProc.running = true;
    }

    function _clamp255(n) {
        return Math.max(0, Math.min(255, Math.round(n)));
    }

    function _rgbToHex(r, g, b) {
        var rh = _clamp255(r).toString(16).padStart(2, "0");
        var gh = _clamp255(g).toString(16).padStart(2, "0");
        var bh = _clamp255(b).toString(16).padStart(2, "0");
        return ("#" + rh + gh + bh).toLowerCase();
    }

    // Parsea ANSI_COLOR de /etc/os-release (ej. "38;2;23;147;209", "38;5;39", "0;34", "1;36").
    function _parseAnsiColor(raw) {
        if (!raw)
            return "";
        var parts = String(raw).trim().split(";");
        var nums = [];
        for (var i = 0; i < parts.length; i++) {
            var v = parseInt(parts[i], 10);
            if (!isNaN(v))
                nums.push(v);
        }
        if (nums.length === 0)
            return "";

        // 1. SGR TrueColor: 38;2;R;G;B (o 48;2;R;G;B)
        for (var j = 0; j + 4 < nums.length; j++) {
            if ((nums[j] === 38 || nums[j] === 48) && nums[j + 1] === 2) {
                return _rgbToHex(nums[j + 2], nums[j + 3], nums[j + 4]);
            }
        }

        // 2. SGR 256 colores: 38;5;N (o 48;5;N)
        var basic16 = [
            "#2e3436", "#cc0000", "#4e9a06", "#c4a000",
            "#3465a4", "#75507b", "#06989a", "#d3d7cf",
            "#555753", "#ef2929", "#8ae234", "#fce94f",
            "#729fcf", "#ad7fa8", "#34e2e2", "#eeeeec"
        ];
        for (var k = 0; k + 2 < nums.length; k++) {
            if ((nums[k] === 38 || nums[k] === 48) && nums[k + 1] === 5) {
                var idx = nums[k + 2];
                if (idx >= 0 && idx < 16)
                    return basic16[idx];
                if (idx >= 16 && idx <= 231) {
                    var n = idx - 16;
                    var r6 = Math.floor(n / 36);
                    var g6 = Math.floor((n % 36) / 6);
                    var b6 = n % 6;
                    var lvl = [0, 95, 135, 175, 215, 255];
                    return _rgbToHex(lvl[r6], lvl[g6], lvl[b6]);
                }
                if (idx >= 232 && idx <= 255) {
                    var gray = 8 + (idx - 232) * 10;
                    return _rgbToHex(gray, gray, gray);
                }
            }
        }

        // 3. SGR estándar (30..37, 90..97, 40..47, 100..107)
        var isBold = nums.indexOf(1) >= 0;
        for (var m = nums.length - 1; m >= 0; m--) {
            var code = nums[m];
            if (code >= 30 && code <= 37)
                return basic16[(code - 30) + (isBold ? 8 : 0)];
            if (code >= 90 && code <= 97)
                return basic16[(code - 90) + 8];
            if (code >= 40 && code <= 47)
                return basic16[(code - 40) + (isBold ? 8 : 0)];
            if (code >= 100 && code <= 107)
                return basic16[(code - 100) + 8];
        }
        return "";
    }

    // Genera 3 variaciones armónicas vibrantes (sin tonos oscuros) para degradado.
    function _buildVariations(hexStr) {
        if (!hexStr)
            return [];
        var c = Qt.color(hexStr);
        if (!c || !c.valid)
            return [];
        var h = c.hsvHue >= 0 ? c.hsvHue : 0;
        var s = c.hsvSaturation;
        var v = c.hsvValue;

        var deep = Qt.hsva(h, Math.min(1, s * 1.05), Math.max(0.55, v * 0.80), 1).toString();
        var mid = Qt.hsva(h, s, Math.max(0.65, v), 1).toString();
        var light = Qt.hsva((h + 0.05) % 1.0, Math.max(0.18, s * 0.85), Math.min(1.0, Math.max(0.75, v * 1.18 + 0.08)), 1).toString();
        return [deep, mid, light];
    }

    // Excluye blancos/negros puros o casi puros (#ffffff / #000000), permitiendo
    // tonos monocromáticos alejados de los extremos puros.
    function _isPureBlackOrWhite(hexStr) {
        var c = Qt.color(hexStr);
        if (!c || !c.valid)
            return true;
        var maxCh = Math.max(c.r, c.g, c.b);
        var minCh = Math.min(c.r, c.g, c.b);
        var isNearWhite = minCh >= 0.95; // ~#f2f2f2 .. #ffffff
        var isNearBlack = maxCh <= 0.05; // ~#000000 .. #0d0d0d
        return isNearWhite || isNearBlack;
    }

    function _isDarkColor(hexStr) {
        var c = Qt.color(hexStr);
        if (!c || !c.valid)
            return true;
        var lum = 0.2126 * c.r + 0.7152 * c.g + 0.0722 * c.b;
        return c.hsvValue < 0.55 || lum < 0.20;
    }

    // Extrae colores #RRGGBB del SVG ordenados por frecuencia descendente.
    function _extractSvgColors(svgText) {
        if (!svgText || svgText.trim() === "") {
            root.svgColors = [];
            root.svgTopColor = "";
            return;
        }
        var matches = svgText.match(/#[0-9a-fA-F]{6}/g);
        if (!matches || matches.length === 0) {
            root.svgColors = [];
            root.svgTopColor = "";
            return;
        }

        var counts = ({});
        for (var i = 0; i < matches.length; i++) {
            var hx = matches[i].toLowerCase();
            counts[hx] = (counts[hx] || 0) + 1;
        }

        var entries = [];
        var brightChromatic = [];
        var chromaticEntries = [];
        var brightAny = [];
        for (var key in counts) {
            if (!root._isPureBlackOrWhite(key)) {
                var item = { hex: key, count: counts[key] };
                entries.push(item);
                var c = Qt.color(key);
                var isDark = root._isDarkColor(key);
                if (!isDark)
                    brightAny.push(item);
                if (c && c.valid && c.hsvSaturation >= 0.12) {
                    chromaticEntries.push(item);
                    if (!isDark)
                        brightChromatic.push(item);
                }
            }
        }
        var byCount = function(a, b) { return b.count - a.count; };
        entries.sort(byCount);
        brightChromatic.sort(byCount);
        chromaticEntries.sort(byCount);
        brightAny.sort(byCount);

        var chosen = brightChromatic.length >= 2
            ? brightChromatic
            : (brightAny.length >= 2
                ? brightAny
                : (chromaticEntries.length >= 2 ? chromaticEntries : entries));
        var topList = [];
        for (var j = 0; j < chosen.length && j < 4; j++) {
            topList.push(chosen[j].hex);
        }

        root.svgTopColor = topList.length > 0 ? topList[0] : (entries.length > 0 ? entries[0].hex : "");
        root.svgColors = topList.length >= 2 ? topList : [];
    }

    // Resuelve logo probando (directorios estándar) × (extensiones).
    // Usa Process + shell `[ -f ]` por candidate. Primer hit imprime el path.
    function _resolveLogo() {
        if (logoName === "")
            return;
        var dirs = [
            "/usr/share/icons/",
            "/usr/share/pixmaps/",
            "/usr/share/icons/hicolor/scalable/apps/",
            "/usr/share/icons/hicolor/512x512/apps/",
            "/usr/share/icons/hicolor/256x256/apps/",
            "/usr/share/icons/hicolor/128x128/apps/"
        ];
        var exts = [".svg", ".png", ".webp", ".jpg", ".jpeg", ".xpm", ".ico"];
        var paths = [];
        for (var d = 0; d < dirs.length; d++)
            for (var e = 0; e < exts.length; e++)
                paths.push(dirs[d] + logoName + exts[e]);

        var script = "";
        for (var i = 0; i < paths.length; i++)
            script += '[ -f "' + paths[i] + '" ] && echo "' + paths[i] + '" && exit 0\n';
        script += "exit 1";

        logoProbe.command = ["sh", "-c", script];
        logoProbe.running = true;
    }

    Process {
        id: logoProbe

        running: false
        stdout: StdioCollector {
            onStreamFinished: {
                var p = text.trim();
                root.logoPath = p !== "" ? "file://" + p : "";
            }
        }
    }

    FileView {
        id: svgFile

        path: root.logoPath.toLowerCase().endsWith(".svg") ? root.logoPath.replace("file://", "") : ""
        preload: true
        printErrors: false
        onLoaded: root._extractSvgColors(text())
        onLoadFailed: {
            root.svgColors = [];
            root.svgTopColor = "";
        }
    }

    FileView {
        id: kernelFile

        path: "/proc/sys/kernel/osrelease"
        preload: true
        printErrors: false
        onLoaded: root.kernelVersion = text().trim()
    }

    Process {
        id: pkgProc

        running: false
        command: [
            "sh", "-c",
            "if [ -d /var/lib/pacman/local ]; then " +
                "set -- /var/lib/pacman/local/*/desc; " +
                "[ -e \"$1\" ] && echo $# || echo 0; " +
            "elif command -v dpkg-query >/dev/null 2>&1; then " +
                "dpkg-query -f '.\\n' -W 2>/dev/null | awk 'END{print NR}'; " +
            "elif command -v rpm >/dev/null 2>&1; then " +
                "rpm -qa 2>/dev/null | awk 'END{print NR}'; " +
            "elif command -v apk >/dev/null 2>&1; then " +
                "apk info 2>/dev/null | awk 'END{print NR}'; " +
            "fi"
        ]
        stdout: StdioCollector {
            onStreamFinished: {
                var c = text.trim();
                if (c !== "" && /^[0-9]+$/.test(c))
                    root.packageCount = c;
            }
        }
    }

    function _unquote(v) {
        v = v.trim();
        if (v.length >= 2 && (v.charAt(0) === "\"" || v.charAt(0) === "'") &&
            v.charAt(v.length - 1) === v.charAt(0)) {
            return v.substring(1, v.length - 1);
        }
        return v;
    }

    function _parse(src) {
        var lines = (src || "").split("\n");
        var map = ({});
        for (var i = 0; i < lines.length; i++) {
            var line = lines[i].trim();
            if (line === "" || line.charAt(0) === "#")
                continue;
            var eq = line.indexOf("=");
            if (eq < 0)
                continue;
            var key = line.substring(0, eq).trim();
            var val = _unquote(line.substring(eq + 1));
            map[key] = val;
        }
        root.prettyName   = map["PRETTY_NAME"]        ?? "";
        root.name         = map["NAME"]               ?? "";
        root.id           = map["ID"]                 ?? "";
        var rawLike       = (map["ID_LIKE"]           ?? "").trim();
        root.idLike       = rawLike !== "" ? rawLike.split(/\s+/)[0] : "";
        root.version      = map["VERSION"] || map["VERSION_ID"] || map["BUILD_ID"] || "";
        root.ansiColorRaw = map["ANSI_COLOR"]         ?? "";
        root.ansiColor    = _parseAnsiColor(root.ansiColorRaw);
        root.ansiGradientColors = root.ansiColor !== "" ? _buildVariations(root.ansiColor) : [];
        root.homeUrl      = map["HOME_URL"]           ?? "";
        root.docsUrl      = map["DOCUMENTATION_URL"]  ?? "";
        root.supportUrl   = map["SUPPORT_URL"]        ?? "";
        root.bugUrl       = map["BUG_REPORT_URL"]     ?? "";
        root.privacyUrl   = map["PRIVACY_POLICY_URL"] ?? "";
        root.logoName     = map["LOGO"]               ?? (map["ID"] ?? "");
        _resolveLogo();
    }

    FileView {
        path: "/etc/os-release"
        preload: true
        onLoaded: root._parse(text())
        onLoadFailed: { /* sin /etc/os-release → propiedades quedan vacías */ }
    }

    Component.onDestruction: {
        logoProbe.running = false;
        pkgProc.running = false;
    }
}
