// ConfigIO.qml — utilidades compartidas de parseo/serialización INI.
//
// Reemplaza los parsers duplicados en NotifOsdConfig, OverviewState,
// MediaPrefs y AppService._searchConf. Funciones puras, sin estado.
//
// Schema-aware: serializeIni(schema, values) genera el .conf usando
// comentarios + cabeceras del schema → archivos legibles y consistentes.

pragma Singleton
import QtQuick

QtObject {
    // ── Parseo ───────────────────────────────────────────────────────────
    // Devuelve { key: "value" } ignorando líneas vacías y comentarios (#).
    function parseIni(src) {
        var lines = (src || "").split("\n")
        var cfg = ({})
        for (var i = 0; i < lines.length; i++) {
            var line = lines[i].trim()
            if (line === "" || line.charAt(0) === "#") continue
            var eq = line.indexOf("=")
            if (eq < 0) continue
            var key = line.substring(0, eq).trim()
            var val = line.substring(eq + 1).trim()
            cfg[key] = val
        }
        return cfg
    }

    // ── Conversores tolerantes (devuelven def si la conversión falla) ──
    function toInt(v, def) {
        var n = parseInt(v, 10)
        return isNaN(n) ? def : n
    }

    function toReal(v, def) {
        var n = parseFloat(v)
        return isNaN(n) ? def : n
    }

    function toBool(v, def) {
        var s = (v || "").toString().toLowerCase().trim()
        if (s === "true" || s === "1" || s === "yes" || s === "on") return true
        if (s === "false" || s === "0" || s === "no" || s === "off") return false
        return def
    }

    function toEnum(v, def, allowed) {
        var s = (v || "").toString().toLowerCase().trim()
        if (!allowed) return def
        for (var i = 0; i < allowed.length; i++)
            if (allowed[i].toLowerCase() === s) return allowed[i]
        return def
    }

    function toString_(v, def) {
        return v === undefined || v === null ? def : v.toString()
    }

    function toList(v, sep, def) {
        if (v === undefined || v === null) return def
        var parts = v.toString().split(sep || ";")
        var out = []
        for (var i = 0; i < parts.length; i++) {
            var p = parts[i].trim()
            if (p !== "") out.push(p)
        }
        return out
    }

    // Convierte un valor de schema según su `type`. Devuelve `def` si falla.
    function convert(entry, raw, def) {
        switch (entry.type) {
            case "int":    return toInt(raw, def)
            case "real":   return toReal(raw, def)
            case "bool":   return toBool(raw, def)
            case "enum":   return toEnum(raw, def, entry.values)
            case "list":   return toList(raw, entry.separator || ";", def)
            case "string": return toString_(raw, def)
            default:       return def
        }
    }

    // ── Serialización ────────────────────────────────────────────────────
    // Formatea un valor según su tipo para escribirlo al .conf.
    function formatValue(entry, value) {
        if (value === undefined || value === null) return ""
        switch (entry.type) {
            case "bool":   return value ? "true" : "false"
            case "list":   return (value || []).join((entry.separator || ";") + " ")
            case "real":   return Number(value).toString()
            case "int":    return Math.round(Number(value)).toString()
            default:       return value.toString()
        }
    }

    // Genera el contenido completo del .conf. Cada entry del schema puede
    // tener `header` (cabecera de sección) y `comment` (línea descriptiva
    // arriba del key). Garantiza orden estable y comentarios legibles.
    //
    // schema: lista de { key, type, label?, comment?, header?, ... }
    // values: dict { key: value }
    // headerText: string opcional con el título del archivo (decorativo).
    function serializeIni(schema, values, headerText) {
        var out = []
        if (headerText) {
            out.push("# ─────────────────────────────────────────────────────────────")
            out.push("# " + headerText)
            out.push("# ─────────────────────────────────────────────────────────────")
            out.push("# Editá los valores; Quickshell recarga en vivo.")
            out.push("")
        }
        for (var i = 0; i < schema.length; i++) {
            var s = schema[i]
            if (s.header) {
                out.push("")
                out.push("# ── " + s.header + " " + "─".repeat(Math.max(2, 60 - s.header.length)))
            }
            if (!s.key) continue
            if (s.comment) {
                var clines = s.comment.split("\n")
                for (var j = 0; j < clines.length; j++)
                    out.push("# " + clines[j])
            } else if (s.label && !s.header) {
                out.push("# " + s.label)
            }
            out.push(s.key + " = " + formatValue(s, values[s.key]))
            out.push("")
        }
        return out.join("\n")
    }
}
