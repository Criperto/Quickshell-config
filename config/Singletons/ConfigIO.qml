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
    // Genera el contenido completo del .conf. Cada entry del schema puede
    // tener `header` (cabecera de sección) y `comment` (línea descriptiva
    // arriba del key). Garantiza orden estable y comentarios legibles.

    readonly property string encryptionKey: {
        var machineId = machineIdFile.text().trim();
        if (machineId === "")
            machineId = dbusMachineIdFile.text().trim();

        if (machineId === "")
            machineId = "fallback-key-" + (Quickshell.env("USER") || "user");

        return machineId + "-" + (Quickshell.env("USER") || "user");
    }

    // SHA-256 implementation
    function sha256(m) {
        function r(n, c) {
            return (n >>> c) | (n << (32 - c));
        }

        var k = [1.11635e+09, 1.89945e+09, 3.04932e+09, 3.92101e+09, 9.61987e+08, 1.50897e+09, 2.45364e+09, 2.87076e+09, 3.62438e+09, 3.10598e+08, 6.07225e+08, 1.42688e+09, 1.92508e+09, 2.16208e+09, 2.61489e+09, 3.24822e+09, 3.83539e+09, 4.02222e+09, 2.64347e+08, 6.04808e+08, 7.70256e+08, 1.24915e+09, 1.55508e+09, 1.99606e+09, 2.55422e+09, 2.82183e+09, 2.953e+09, 3.21031e+09, 3.33657e+09, 3.58453e+09, 1.13927e+08, 3.38242e+08, 6.66307e+08, 7.7353e+08, 1.29476e+09, 1.39618e+09, 1.69518e+09, 1.98666e+09, 2.17703e+09, 2.45696e+09, 2.73049e+09, 2.8203e+09, 3.25973e+09, 3.34576e+09, 3.51607e+09, 3.60035e+09, 4.09457e+09, 2.75423e+08, 4.30228e+08, 5.06949e+08, 6.59061e+08, 8.83998e+08, 9.5814e+08, 1.32282e+09, 1.537e+09, 1.74787e+09, 1.95556e+09, 2.0241e+09, 2.22773e+09, 2.36185e+09, 2.42844e+09, 2.75673e+09, 3.20403e+09, 3.32933e+09];
        var h = [1.77903e+09, 3.14413e+09, 1.0139e+09, 2.77348e+09, 1.35989e+09, 2.60082e+09, 5.28735e+08, 1.54146e+09];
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

    // SHA-256 CTR Mode stream cipher
    function encryptSha256Ctr(key, plaintext) {
        if (plaintext === "")
            return "";

        var iv = "";
        for (var i = 0; i < 16; i++) {
            iv += Math.floor(Math.random() * 16).toString(16);
        }
        var ciphertextBytes = [];
        var blockIdx = 0;
        var keystreamHex = "";
        var keystreamIdx = 0;
        for (var i = 0; i < plaintext.length; i++) {
            if (keystreamIdx >= 32) {
                blockIdx++;
                keystreamHex = "";
                keystreamIdx = 0;
            }
            if (keystreamHex === "")
                keystreamHex = sha256(key + "-" + iv + "-" + blockIdx);

            var kByte = parseInt(keystreamHex.substr(keystreamIdx * 2, 2), 16);
            keystreamIdx++;
            var pByte = plaintext.charCodeAt(i);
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
        var plaintext = "";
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
            plaintext += String.fromCharCode(pByte);
        }
        return plaintext;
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

    // ── Parseo ───────────────────────────────────────────────────────────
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

    // ── Conversores tolerantes (devuelven def si la conversión falla) ──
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
            return toReal(raw, def);
        case "bool":
            return toBool(raw, def);
        case "enum":
            return toEnum(raw, def, entry.values);
        case "list":
            return toList(raw, entry.separator || ";", def);
        case "string":
            return toString_(raw, def);
        case "range":
            return toRange(raw, def);
        case "password":
            var val = toString_(raw, def);
            if (val.startsWith("enc:")) {
                try {
                    return decryptSha256Ctr(encryptionKey, val.substring(4));
                } catch (e) {
                    return def;
                }
            }
            return val;
        default:
            return def;
        }
    }

    // ── Serialización ────────────────────────────────────────────────────
    // Formatea un valor según su tipo para escribirlo al .conf.
    function formatValue(entry, value) {
        if (value === undefined || value === null)
            return "";

        switch (entry.type) {
        case "bool":
            return value ? "true" : "false";
        case "list":
            return (value || []).join((entry.separator || ";") + " ");
        case "real":
            return Number(value).toString();
        case "int":
            return Math.round(Number(value)).toString();
        case "range":
            return (value || []).join("; ");
        case "password":
            var plain = value.toString();
            if (plain === "")
                return "";

            try {
                return "enc:" + encryptSha256Ctr(encryptionKey, plain);
            } catch (e) {
                return "";
            }
        default:
            return value.toString();
        }
    }

    // schema: lista de { key, type, label?, comment?, header?, ... }
    // values: dict { key: value }
    // headerText: string opcional con el título del archivo (decorativo).
    function serializeIni(schema, values, headerText) {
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
            out.push(s.key + " = " + formatValue(s, values[s.key]));
            out.push("");
        }
        return out.join("\n");
    }

    FileView {
        id: machineIdFile

        path: "/etc/machine-id"
        preload: true
    }

    FileView {
        id: dbusMachineIdFile

        path: "/var/lib/dbus/machine-id"
        preload: true
    }

}
