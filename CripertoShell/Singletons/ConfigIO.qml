// ConfigIO.qml — utilidades compartidas de parseo/serialización INI.
// Reemplaza los parsers duplicados en NotifOsdConfig, OverviewState,
// MediaPrefs y AppService._searchConf. Funciones puras, sin estado.
// Schema-aware: serializeIni(schema, values) genera el .conf usando
// comentarios + cabeceras del schema → archivos legibles y consistentes.

import QtQuick
import Quickshell
import Quickshell.Io
pragma Singleton

QtObject {
    readonly property string shellDir: {
        if (Quickshell.shellDir) {
            var p = Quickshell.shellDir.toString().replace("file://", "");
            var modIdx = p.lastIndexOf("/modules");
            if (modIdx > 0) p = p.substring(0, modIdx);
            while (p.endsWith("/Singletons") || p.endsWith("/Services")) {
                p = p.substring(0, p.lastIndexOf("/"));
            }
            if (p) return p;
        }
        return (Quickshell.env("XDG_CONFIG_HOME") || (Quickshell.env("HOME") + "/.config")) + "/quickshell/CripertoShell";
    }
    property string _resolvedHelperPath: ""
    readonly property string qsHelperBin: _resolvedHelperPath !== "" ? _resolvedHelperPath : (shellDir + "/bin/qs-helper")

    function resolveHelperCommand(args) {
        var list = Array.isArray(args) ? args : [];
        if (_resolvedHelperPath !== "")
            return [_resolvedHelperPath].concat(list);
        return [
            "/bin/sh", "-c",
            "bin=\"$1\"; shift; " +
            "if [ -x \"$bin\" ]; then exec \"$bin\" \"$@\"; fi; " +
            "if command -v qs-helper >/dev/null 2>&1; then exec qs-helper \"$@\"; fi; " +
            "exit 127",
            "_", shellDir + "/bin/qs-helper"
        ].concat(list);
    }

    property Process _qsHelperProbe

    _qsHelperProbe: Process {
        command: [
            "/bin/sh", "-c",
            "if [ -x \"$1\" ]; then printf '%s' \"$1\"; else command -v qs-helper 2>/dev/null || true; fi",
            "_", shellDir + "/bin/qs-helper"
        ]
        Component.onCompleted: running = true
        stdout: StdioCollector {
            onStreamFinished: {
                var p = (text || "").trim();
                if (p !== "")
                    _resolvedHelperPath = p;
                else
                    console.warn("[ConfigIO] qs-helper no encontrado en shellDir ni en PATH");
            }
        }
    }

    // Keyring (secret-tool)
    property bool secretToolAvailable: false
    property bool _secretToolChecked: false
    // Cola de operaciones pendientes de keyring
    property var _keyringStoreQueue: []
    property var _keyringLookupQueue: []
    property var _keyringClearQueue: []
    property bool _storeRunning: false
    property bool _lookupRunning: false
    // Detectar si secret-tool está instalado
    property Process _secretToolCheck

    _secretToolCheck: Process {
        command: ["/bin/sh", "-c", "command -v secret-tool >/dev/null 2>&1"]
        Component.onCompleted: running = true
        onExited: (code, status) => {
            secretToolAvailable = (code === 0);
            _secretToolChecked = true;
            if (secretToolAvailable) {
                if (!_storeRunning && _keyringStoreQueue.length > 0)
                    _processNextStore();
                if (!_lookupRunning && _keyringLookupQueue.length > 0)
                    _processNextLookup();
                while (_keyringClearQueue.length > 0) {
                    var c = _keyringClearQueue.shift();
                    Quickshell.execDetached(["secret-tool", "clear", "app", "quickshell", "module", c.moduleId, "key", c.key]);
                }
            } else {
                _keyringStoreQueue = [];
                _keyringLookupQueue = [];
                _keyringClearQueue = [];
            }
        }
    }

    // Proceso para guardar en keyring
    property Process _keyringStoreProc

    _keyringStoreProc: Process {
        property string pendingPassword: ""

        stdinEnabled: true
        onStarted: {
            write(pendingPassword);
            pendingPassword = "";
            // Cerrar stdin (EOF) para que secret-tool lea y termine
            stdinEnabled = false;
        }
        onExited: (exitCode, exitStatus) => {
            _storeRunning = false;
            // Re-habilitar stdin para la próxima ejecución
            stdinEnabled = true;
            if (exitCode !== 0)
                console.warn("[ConfigIO] secret-tool store failed, code:", exitCode);

            _processNextStore();
        }
    }

    // Proceso para leer del keyring
    property Process _keyringLookupProc

    _keyringLookupProc: Process {
        property string pendingModuleId: ""
        property string pendingKey: ""
        property string _stdoutCache: ""

        onExited: (exitCode, exitStatus) => {
            if (exitCode !== 0) {
                console.warn("[ConfigIO] secret-tool lookup failed for", pendingModuleId + "/" + pendingKey);
            } else {
                var pw = _stdoutCache;
                if (pw !== "")
                    keyringPasswordResolved(pendingModuleId, pendingKey, pw);
            }
            _stdoutCache = "";
            _lookupRunning = false;
            _processNextLookup();
        }

        stdout: StdioCollector {
            onStreamFinished: {
                _keyringLookupProc._stdoutCache = (text || "").trim();
            }
        }

    }

    property string _machineIdRaw: ""
    property string _dbusMachineIdRaw: ""
    property string _userDirsRaw: ""

    readonly property string encryptionKey: {
        var machineId = _machineIdRaw.trim();
        if (machineId === "")
            machineId = _dbusMachineIdRaw.trim();

        if (machineId === "")
            machineId = "fallback-key-" + (Quickshell.env("USER") || "user");

        return machineId + "-" + (Quickshell.env("USER") || "user");
    }
    // SHA-256: constantes como hex strings para evitar que qmlformat las convierta a floats
    readonly property var _sha256K: {
        var s = "428a2f98,71374491,b5c0fbcf,e9b5dba5,3956c25b,59f111f1,923f82a4,ab1c5ed5,d807aa98,12835b01,243185be,550c7dc3,72be5d74,80deb1fe,9bdc06a7,c19bf174,e49b69c1,efbe4786,0fc19dc6,240ca1cc,2de92c6f,4a7484aa,5cb0a9dc,76f988da,983e5152,a831c66d,b00327c8,bf597fc7,c6e00bf3,d5a79147,06ca6351,14292967,27b70a85,2e1b2138,4d2c6dfc,53380d13,650a7354,766a0abb,81c2c92e,92722c85,a2bfe8a1,a81a664b,c24b8b70,c76c51a3,d192e819,d6990624,f40e3585,106aa070,19a4c116,1e376c08,2748774c,34b0bcb5,391c0cb3,4ed8aa4a,5b9cca4f,682e6ff3,748f82ee,78a5636f,84c87814,8cc70208,90befffa,a4506ceb,bef9a3f7,c67178f2";
        var arr = s.split(",");
        var out = [];
        for (var i = 0; i < arr.length; i++) out.push(parseInt(arr[i], 16))
        return out;
    }
    readonly property var _sha256H0: {
        var s = "6a09e667,bb67ae85,3c6ef372,a54ff53a,510e527f,9b05688c,1f83d9ab,5be0cd19";
        var arr = s.split(",");
        var out = [];
        for (var i = 0; i < arr.length; i++) out.push(parseInt(arr[i], 16))
        return out;
    }
    property FileView machineIdFile

    machineIdFile: FileView {
        path: "/etc/machine-id"
        preload: true
        printErrors: false
        onLoaded: _machineIdRaw = text() || ""
        onLoadFailed: function(error) {}
    }

    property FileView dbusMachineIdFile

    dbusMachineIdFile: FileView {
        path: "/var/lib/dbus/machine-id"
        preload: true
        printErrors: false
        onLoaded: _dbusMachineIdRaw = text() || ""
        onLoadFailed: function(error) {}
    }

    property FileView userDirsFile

    userDirsFile: FileView {
        path: (Quickshell.env("XDG_CONFIG_HOME") || ((Quickshell.env("HOME") || "") + "/.config")) + "/user-dirs.dirs"
        preload: true
        watchChanges: true
        printErrors: false
        onLoaded: _userDirsRaw = text() || ""
        onFileChanged: reload()
    }

    readonly property var xdgDirs: {
        var dirs = {};
        var home = Quickshell.env("HOME") || "";
        var content = _userDirsRaw;
        if (content !== "") {
            var lines = content.split("\n");
            for (var i = 0; i < lines.length; i++) {
                var line = lines[i].trim();
                var match = line.match(/^XDG_([A-Z_]+)_DIR\s*=\s*"([^"]+)"/);
                if (match) {
                    var val = match[2].replace("$HOME", home).replace("${HOME}", home);
                    if (val.length > 1) val = val.replace(/\/+$/, "");
                    dirs[match[1]] = val;
                }
            }
        }
        return dirs;
    }

    function _normalizeAbsPath(p) {
        if (!p) return "";
        var s = String(p).trim();
        if (s.length > 1) s = s.replace(/\/+$/, "");
        return s;
    }

    function resolvePath(path) {
        if (!path) return "";
        var p = String(path).trim();
        var home = Quickshell.env("HOME") || "";
        if (p === "~") return home;
        if (p.startsWith("~/")) p = home + p.substring(1);
        p = p.replace(/\$HOME/g, home).replace(/\$\{HOME\}/g, home);
        for (var key in xdgDirs) {
            var val = xdgDirs[key];
            var regex = new RegExp("\\$XDG_" + key + "_DIR", "g");
            var regexCurly = new RegExp("\\$\\{XDG_" + key + "_DIR\\}", "g");
            p = p.replace(regex, val).replace(regexCurly, val);
        }
        p = p.replace(/\$([A-Za-z0-9_]+)/g, function(match, name) {
            var envVal = Quickshell.env(name);
            return envVal ? envVal : match;
        });
        return _normalizeAbsPath(p);
    }

    function resolvePaths(rawDirs) {
        if (!rawDirs) return [];
        var parts = String(rawDirs).split(/[:;]/);
        var out = [];
        for (var i = 0; i < parts.length; i++) {
            var resolved = resolvePath(parts[i]);
            if (resolved !== "") out.push(resolved);
        }
        return out;
    }

    function contractPath(rawPath) {
        var norm = _normalizeAbsPath(rawPath);
        if (norm === "") return "";

        var home = _normalizeAbsPath(Quickshell.env("HOME") || "");
        var bestKey = "";
        var bestPath = "";

        for (var key in xdgDirs) {
            var xdgPath = _normalizeAbsPath(xdgDirs[key]);
            if (!xdgPath || xdgPath === home) continue;
            if (norm === xdgPath || norm.startsWith(xdgPath + "/")) {
                if (xdgPath.length > bestPath.length) {
                    bestKey = key;
                    bestPath = xdgPath;
                }
            }
        }

        if (bestKey !== "") {
            return "$XDG_" + bestKey + "_DIR" + norm.substring(bestPath.length);
        }
        if (home !== "" && (norm === home || norm.startsWith(home + "/"))) {
            return "~" + norm.substring(home.length);
        }
        return norm;
    }

    function mergePickedPaths(currentValue, rawOutput, multiPath) {
        var rawLines = String(rawOutput || "").split(/\r?\n/);
        var picked = [];
        for (var i = 0; i < rawLines.length; i++) {
            var line = rawLines[i].trim();
            if (line !== "") {
                var resolvedLine = resolvePath(line);
                var c = contractPath(resolvedLine);
                if (c !== "") picked.push({ "saved": c, "resolved": resolvedLine });
            }
        }
        if (picked.length === 0) return "";

        if (!multiPath) {
            return picked[0].saved;
        }

        var cur = String(currentValue || "").trim();
        var appendMode = /[:;]$/.test(cur);
        var resultParts = [];
        var seenResolved = {};

        if (appendMode) {
            var baseVal = cur.replace(/[:;]+$/, "");
            if (baseVal !== "") {
                var existing = baseVal.split(/[:;]/);
                for (var e = 0; e < existing.length; e++) {
                    var part = existing[e].trim();
                    if (part === "") continue;
                    resultParts.push(part);
                    var resPart = resolvePath(part);
                    if (resPart !== "") seenResolved[resPart] = true;
                    seenResolved[part] = true;
                }
            }
        }

        for (var p = 0; p < picked.length; p++) {
            var item = picked[p];
            if (seenResolved[item.resolved] || seenResolved[item.saved]) continue;
            seenResolved[item.resolved] = true;
            seenResolved[item.saved] = true;
            resultParts.push(item.saved);
        }

        return resultParts.join(":");
    }

    // Señal emitida cuando un lookup del keyring se resuelve
    signal keyringPasswordResolved(string moduleId, string key, string password)

    function storePassword(moduleId, key, password) {
        if (_secretToolChecked && !secretToolAvailable)
            return ;

        _keyringStoreQueue.push({
            "moduleId": moduleId,
            "key": key,
            "password": password
        });
        if (_secretToolChecked && secretToolAvailable && !_storeRunning)
            _processNextStore();

    }

    function _processNextStore() {
        if (_keyringStoreQueue.length === 0)
            return ;

        var item = _keyringStoreQueue.shift();
        _storeRunning = true;
        _keyringStoreProc.pendingPassword = item.password;
        _keyringStoreProc.command = ["secret-tool", "store", "--label", "Quickshell: " + item.moduleId + "/" + item.key, "app", "quickshell", "module", item.moduleId, "key", item.key];
        _keyringStoreProc.running = true;
    }

    function lookupPassword(moduleId, key) {
        if (_secretToolChecked && !secretToolAvailable)
            return ;

        _keyringLookupQueue.push({
            "moduleId": moduleId,
            "key": key
        });
        if (_secretToolChecked && secretToolAvailable && !_lookupRunning)
            _processNextLookup();

    }

    function _processNextLookup() {
        if (_keyringLookupQueue.length === 0)
            return ;

        var item = _keyringLookupQueue.shift();
        _lookupRunning = true;
        _keyringLookupProc._stdoutCache = "";
        _keyringLookupProc.pendingModuleId = item.moduleId;
        _keyringLookupProc.pendingKey = item.key;
        _keyringLookupProc.command = ["secret-tool", "lookup", "app", "quickshell", "module", item.moduleId, "key", item.key];
        _keyringLookupProc.running = true;
    }

    function clearPassword(moduleId, key) {
        if (!_secretToolChecked) {
            _keyringClearQueue.push({
                "moduleId": moduleId,
                "key": key
            });
            return ;
        }
        if (!secretToolAvailable)
            return ;

        Quickshell.execDetached(["secret-tool", "clear", "app", "quickshell", "module", moduleId, "key", key]);
    }

    function sha256(m) {
        function r(n, c) {
            return (n >>> c) | (n << (32 - c));
        }

        var k = _sha256K;
        var h = [];
        for (var hi = 0; hi < 8; hi++) h.push(_sha256H0[hi])
        var b = [];
        for (var i = 0; i < m.length; i++) {
            var c = m.charCodeAt(i);
            if (c < 128) {
                b.push(c);
            } else if (c < 2048) {
                b.push((c >> 6) | 192);
                b.push((c & 63) | 128);
            } else {
                b.push((c >> 12) | 224);
                b.push(((c >> 6) & 63) | 128);
                b.push((c & 63) | 128);
            }
        }
        var l = b.length;
        b.push(128);
        while ((b.length + 8) % 64 !== 0)b.push(0)
        var bits = l * 8;
        var lenBytes = [];
        for (var i = 7; i >= 0; i--) {
            lenBytes[i] = bits & 255;
            bits = bits >>> 8;
        }
        b = b.concat(lenBytes);
        for (var chunk = 0; chunk < b.length; chunk += 64) {
            var w = [];
            for (var i = 0; i < 16; i++) {
                w[i] = (b[chunk + i * 4] << 24) | (b[chunk + i * 4 + 1] << 16) | (b[chunk + i * 4 + 2] << 8) | b[chunk + i * 4 + 3];
            }
            for (var i = 16; i < 64; i++) {
                var s0 = r(w[i - 15], 7) ^ r(w[i - 15], 18) ^ (w[i - 15] >>> 3);
                var s1 = r(w[i - 2], 17) ^ r(w[i - 2], 19) ^ (w[i - 2] >>> 10);
                w[i] = (w[i - 16] + s0 + w[i - 7] + s1) | 0;
            }
            var a = h[0], d = h[1], e = h[2], f = h[3], g = h[4], o = h[5], p = h[6], q = h[7];
            for (var i = 0; i < 64; i++) {
                var S1 = r(g, 6) ^ r(g, 11) ^ r(g, 25);
                var ch = (g & o) ^ (~g & p);
                var temp1 = (q + S1 + ch + k[i] + w[i]) | 0;
                var S0 = r(a, 2) ^ r(a, 13) ^ r(a, 22);
                var maj = (a & d) ^ (a & e) ^ (d & e);
                var temp2 = (S0 + maj) | 0;
                q = p;
                p = o;
                o = g;
                g = (f + temp1) | 0;
                f = e;
                e = d;
                d = a;
                a = (temp1 + temp2) | 0;
            }
            h[0] = (h[0] + a) | 0;
            h[1] = (h[1] + d) | 0;
            h[2] = (h[2] + e) | 0;
            h[3] = (h[3] + f) | 0;
            h[4] = (h[4] + g) | 0;
            h[5] = (h[5] + o) | 0;
            h[6] = (h[6] + p) | 0;
            h[7] = (h[7] + q) | 0;
        }
        var hex = "";
        for (var i = 0; i < 8; i++) {
            var val = h[i];
            for (var j = 3; j >= 0; j--) {
                var bVal = (val >>> (j * 8)) & 255;
                hex += (bVal < 16 ? "0" : "") + bVal.toString(16);
            }
        }
        return hex;
    }

    function _utf8Encode(str) {
        var bytes = [];
        for (var i = 0; i < str.length; i++) {
            var c = str.charCodeAt(i);
            if (c < 0x80) {
                bytes.push(c);
            } else if (c < 0x800) {
                bytes.push((c >> 6) | 0xC0);
                bytes.push((c & 0x3F) | 0x80);
            } else if (c >= 0xD800 && c <= 0xDBFF && i + 1 < str.length) {
                var c2 = str.charCodeAt(i + 1);
                if (c2 >= 0xDC00 && c2 <= 0xDFFF) {
                    var cp = ((c - 0xD800) << 10) + (c2 - 0xDC00) + 0x10000;
                    bytes.push((cp >> 18) | 0xF0);
                    bytes.push(((cp >> 12) & 0x3F) | 0x80);
                    bytes.push(((cp >> 6) & 0x3F) | 0x80);
                    bytes.push((cp & 0x3F) | 0x80);
                    i++;
                } else {
                    bytes.push(0xEF, 0xBF, 0xBD);
                }
            } else {
                bytes.push((c >> 12) | 0xE0);
                bytes.push(((c >> 6) & 0x3F) | 0x80);
                bytes.push((c & 0x3F) | 0x80);
            }
        }
        return bytes;
    }

    function _utf8Decode(bytes) {
        var out = "";
        var i = 0;
        while (i < bytes.length) {
            var b0 = bytes[i++];
            if (b0 < 0x80) {
                out += String.fromCharCode(b0);
            } else if ((b0 & 0xE0) === 0xC0 && i < bytes.length) {
                var b1 = bytes[i++];
                out += String.fromCharCode(((b0 & 0x1F) << 6) | (b1 & 0x3F));
            } else if ((b0 & 0xF0) === 0xE0 && i + 1 < bytes.length) {
                var b1 = bytes[i++];
                var b2 = bytes[i++];
                out += String.fromCharCode(((b0 & 0x0F) << 12) | ((b1 & 0x3F) << 6) | (b2 & 0x3F));
            } else if ((b0 & 0xF8) === 0xF0 && i + 2 < bytes.length) {
                var b1 = bytes[i++];
                var b2 = bytes[i++];
                var b3 = bytes[i++];
                var cp = ((b0 & 0x07) << 18) | ((b1 & 0x3F) << 12) | ((b2 & 0x3F) << 6) | (b3 & 0x3F);
                cp -= 0x10000;
                out += String.fromCharCode((cp >> 10) + 0xD800, (cp & 0x3FF) + 0xDC00);
            } else {
                out += String.fromCharCode(0xFFFD);
            }
        }
        return out;
    }

    // SHA-256 CTR Mode stream cipher
    function encryptSha256Ctr(key, plaintext) {
        if (plaintext === "")
            return "";

        var iv = "";
        for (var i = 0; i < 16; i++) {
            iv += Math.floor(Math.random() * 16).toString(16);
        }
        var plainBytes = _utf8Encode(plaintext);
        var ciphertextBytes = [];
        var blockIdx = 0;
        var keystreamHex = "";
        var keystreamIdx = 0;
        for (var i = 0; i < plainBytes.length; i++) {
            if (keystreamIdx >= 32) {
                blockIdx++;
                keystreamHex = "";
                keystreamIdx = 0;
            }
            if (keystreamHex === "")
                keystreamHex = sha256(key + "-" + iv + "-" + blockIdx);

            var kByte = parseInt(keystreamHex.substr(keystreamIdx * 2, 2), 16);
            keystreamIdx++;
            var pByte = plainBytes[i];
            var cByte = pByte ^ kByte;
            ciphertextBytes.push(cByte);
        }
        var hexCiphertext = "";
        for (var i = 0; i < ciphertextBytes.length; i++) {
            var b = ciphertextBytes[i];
            hexCiphertext += (b < 16 ? "0" : "") + b.toString(16);
        }
        return iv + hexCiphertext;
    }

    function decryptSha256Ctr(key, encryptedHex) {
        if (encryptedHex.length < 16)
            return "";

        var iv = encryptedHex.substring(0, 16);
        var hexCiphertext = encryptedHex.substring(16);
        var plainBytes = [];
        var blockIdx = 0;
        var keystreamHex = "";
        var keystreamIdx = 0;
        for (var i = 0; i < hexCiphertext.length; i += 2) {
            if (keystreamIdx >= 32) {
                blockIdx++;
                keystreamHex = "";
                keystreamIdx = 0;
            }
            if (keystreamHex === "")
                keystreamHex = sha256(key + "-" + iv + "-" + blockIdx);

            var kByte = parseInt(keystreamHex.substr(keystreamIdx * 2, 2), 16);
            keystreamIdx++;
            var cByte = parseInt(hexCiphertext.substr(i, 2), 16);
            var pByte = cByte ^ kByte;
            plainBytes.push(pByte);
        }
        return _utf8Decode(plainBytes);
    }

    function toRange(v, def) {
        if (v === undefined || v === null)
            return def;

        if (Array.isArray(v))
            return v;

        var parts = v.toString().split(";");
        if (parts.length < 2)
            return def;

        var min = parseFloat(parts[0].trim());
        var max = parseFloat(parts[1].trim());
        return isNaN(min) || isNaN(max) ? def : [min, max];
    }

    // Parseo
    // Devuelve { key: "value" } ignorando líneas vacías y comentarios (#).
    function parseIni(src) {
        var lines = (src || "").split("\n");
        var cfg = ({
        });
        for (var i = 0; i < lines.length; i++) {
            var line = lines[i].trim();
            if (line === "" || line.charAt(0) === "#")
                continue;

            var eq = line.indexOf("=");
            if (eq < 0)
                continue;

            var key = line.substring(0, eq).trim();
            var val = line.substring(eq + 1).trim();
            cfg[key] = val;
        }
        return cfg;
    }

    // Conversores tolerantes (devuelven def si la conversión falla)
    function toInt(v, def) {
        var n = parseInt(v, 10);
        return isNaN(n) ? def : n;
    }

    function toReal(v, def) {
        var n = parseFloat(v);
        return isNaN(n) ? def : n;
    }

    function toBool(v, def) {
        var s = (v || "").toString().toLowerCase().trim();
        if (s === "true" || s === "1" || s === "yes" || s === "on")
            return true;

        if (s === "false" || s === "0" || s === "no" || s === "off")
            return false;

        return def;
    }

    function toEnum(v, def, allowed) {
        var s = (v || "").toString().toLowerCase().trim();
        if (!allowed)
            return def;

        for (var i = 0; i < allowed.length; i++) if (allowed[i].toLowerCase() === s) {
            return allowed[i];
        }
        return def;
    }

    function toString_(v, def) {
        return v === undefined || v === null ? def : v.toString();
    }

    function toList(v, sep, def) {
        if (v === undefined || v === null)
            return def;

        var parts = v.toString().split(sep || ";");
        var out = [];
        for (var i = 0; i < parts.length; i++) {
            var p = parts[i].trim();
            if (p !== "")
                out.push(p);

        }
        return out;
    }

    // Convierte un valor de schema según su `type`. Devuelve `def` si falla.
    function convert(entry, raw, def) {
        switch (entry.type) {
        case "int":
            return toInt(raw, def);
        case "real":
        case "double":
        case "float":
            return toReal(raw, def);
        case "bool":
            return toBool(raw, def);
        case "enum":
            return toEnum(raw, def, entry.values);
        case "list":
            return toList(raw, entry.separator || ";", def);
        case "string":
        case "color":
        case "file":
        case "directory":
            return toString_(raw, def);
        case "range":
            return toRange(raw, def);
        case "password":
            var val = toString_(raw, def);
            if (val.startsWith("keyring:"))
                // El valor real se resolverá async via lookupPassword()
                // Retornar def como placeholder temporal
                return def;

            if (val.startsWith("enc:")) {
                try {
                    return decryptSha256Ctr(encryptionKey, val.substring(4));
                } catch (e) {
                    console.warn("[ConfigIO] Failed to decrypt config value for", entry.key, e);
                    return def;
                }
            }
            return val;
        default:
            return def;
        }
    }

    // Serialización
    // Formatea un valor según su tipo para escribirlo al .conf.
    function formatValue(entry, value, moduleId) {
        if (value === undefined || value === null)
            return "";

        switch (entry.type) {
        case "bool":
            return value ? "true" : "false";
        case "list":
            return (value || []).join((entry.separator || ";") + " ");
        case "real":
        case "double":
            return Number(value).toString();
        case "int":
            return Math.round(Number(value)).toString();
        case "range":
            return (value || []).join("; ");
        case "password":
            var plain = value.toString();
            if (plain === "")
                return "";

            // Si hay keyring disponible, la contraseña se almacena ahí
            // y en el .conf solo va la referencia
            if (secretToolAvailable && moduleId)
                return "keyring:" + moduleId + "/" + entry.key;

            // Fallback: cifrado local
            try {
                return "enc:" + encryptSha256Ctr(encryptionKey, plain);
            } catch (e) {
                console.warn("[ConfigIO] Failed to encrypt config value for", entry.key, e);
                return "";
            }
        default:
            return value.toString();
        }
    }

    // schema: lista de { key, type, label?, comment?, header?, ... }
    // values: dict { key: value }
    // headerText: string opcional con el título del archivo (decorativo).
    // moduleId: string opcional para la ruta del keyring.
    function serializeIni(schema, values, headerText, moduleId) {
        var out = [];
        if (headerText) {
            out.push("# ─────────────────────────────────────────────────────────────");
            out.push("# " + headerText);
            out.push("# ─────────────────────────────────────────────────────────────");
            out.push("# Editá los valores; Quickshell recarga en vivo.");
            out.push("");
        }
        for (var i = 0; i < schema.length; i++) {
            var s = schema[i];
            if (s.header) {
                out.push("");
                out.push("# ── " + s.header + " " + "─".repeat(Math.max(2, 60 - s.header.length)));
            }
            if (!s.key)
                continue;

            if (s.comment) {
                var clines = s.comment.split("\n");
                for (var j = 0; j < clines.length; j++) out.push("# " + clines[j])
            } else if (s.label && !s.header) {
                out.push("# " + s.label);
            }
            out.push(s.key + " = " + formatValue(s, values[s.key], moduleId));
            out.push("");
        }
        return out.join("\n");
    }

    Component.onDestruction: {
        if (_qsHelperProbe.running) _qsHelperProbe.running = false;
        if (_secretToolCheck.running) _secretToolCheck.running = false;
        if (_keyringStoreProc.running) _keyringStoreProc.running = false;
        if (_keyringLookupProc.running) _keyringLookupProc.running = false;
    }

}
