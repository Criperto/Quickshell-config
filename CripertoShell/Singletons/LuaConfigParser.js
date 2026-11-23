.pragma library

function hyprColorToQtHex(raw, def) {
    if (!raw) return def || "#ffffffff";
    var s = String(raw).trim();
    var mRgba = s.match(/^rgba\(\s*([0-9a-fA-F]{8})\s*\)$/);
    if (mRgba) {
        var h = mRgba[1];
        return ("#" + h.slice(6, 8) + h.slice(0, 2) + h.slice(2, 4) + h.slice(4, 6)).toLowerCase();
    }
    var mRgb6 = s.match(/^rgba\(\s*([0-9a-fA-F]{6})\s*\)$/);
    if (mRgb6) return ("#ff" + mRgb6[1]).toLowerCase();
    var m0x = s.match(/^0x([0-9a-fA-F]{8})$/);
    if (m0x) return ("#" + m0x[1]).toLowerCase();
    if (s.startsWith("#")) return s.toLowerCase();
    return def || "#ffffffff";
}

function qtHexToHyprRgba(qtHex) {
    if (!qtHex) return "rgba(ffffffff)";
    var clean = String(qtHex).trim().replace(/^#/, "");
    if (clean.length === 8) {
        return "rgba(" + (clean.slice(2, 4) + clean.slice(4, 6) + clean.slice(6, 8) + clean.slice(0, 2)).toLowerCase() + ")";
    }
    if (clean.length === 6) return "rgba(" + clean.toLowerCase() + "ff)";
    return "rgba(" + clean + ")";
}

function stripLuaComment(line) {
    var inStr = false;
    var quoteChar = "";
    for (var i = 0; i < line.length; i++) {
        var c = line[i];
        if (inStr) {
            if (c === "\\") { i++; continue; }
            if (c === quoteChar) inStr = false;
        } else {
            if (c === "\"" || c === "'") {
                inStr = true;
                quoteChar = c;
            } else if (c === "-" && line[i + 1] === "-") {
                return line.slice(0, i);
            }
        }
    }
    return line;
}

function findTableSpan(src, path) {
    if (!src || !path || path.length === 0) return null;

    var curStart = 0;
    var curEnd = src.length;
    var tableSpan = null;

    for (var step = 0; step < path.length; step++) {
        var name = path[step];
        var sub = src.slice(curStart, curEnd);

        var tableHeaderRegex = (name === "hl.config")
            ? /(?:hl\s*\.\s*config\s*\(\s*\{)/g
            : new RegExp("(?:(?:^|[,;\\s])" + name + "\\s*=\\s*\\{)", "g");

        var m = null;
        while ((m = tableHeaderRegex.exec(sub)) !== null) {
            var lineStartCheck = sub.lastIndexOf("\n", m.index);
            var linePrefix = sub.slice(lineStartCheck + 1, m.index);
            if (stripLuaComment(linePrefix) === linePrefix && linePrefix.indexOf("--") === -1) {
                break;
            }
        }
        if (!m) return null;

        var openBraceIdx = curStart + m.index + m[0].lastIndexOf("{");
        var depth = 1;
        var inString = false;
        var quoteChar = "";
        var inComment = false;
        var inBlockComment = false;
        var closeBraceIdx = -1;

        for (var i = openBraceIdx + 1; i < curEnd; i++) {
            var ch = src[i];
            var next = i + 1 < curEnd ? src[i + 1] : "";

            if (inBlockComment) {
                if (ch === "]" && next === "]") {
                    inBlockComment = false;
                    i++;
                }
                continue;
            }
            if (inComment) {
                if (ch === "\n") inComment = false;
                continue;
            }
            if (inString) {
                if (ch === "\\") { i++; continue; }
                if (ch === quoteChar) inString = false;
                continue;
            }
            if (ch === "-" && next === "-") {
                if (i + 3 < curEnd && src[i + 2] === "[" && src[i + 3] === "[") {
                    inBlockComment = true;
                    i += 3;
                } else {
                    inComment = true;
                    i++;
                }
                continue;
            }
            if (ch === "\"" || ch === "'") {
                inString = true;
                quoteChar = ch;
                continue;
            }
            if (ch === "{") {
                depth++;
            } else if (ch === "}") {
                depth--;
                if (depth === 0) {
                    closeBraceIdx = i;
                    break;
                }
            }
        }

        if (closeBraceIdx === -1) return null;

        var lineStart = src.lastIndexOf("\n", openBraceIdx);
        var indent = "\t";
        if (lineStart !== -1) {
            var spaceMatch = src.slice(lineStart + 1, openBraceIdx).match(/^([ \t]*)/);
            if (spaceMatch) indent = spaceMatch[1] + (spaceMatch[1].indexOf("\t") !== -1 ? "\t" : "    ");
        }

        tableSpan = { start: openBraceIdx + 1, end: closeBraceIdx, indent: indent };
        curStart = tableSpan.start;
        curEnd = tableSpan.end;
    }

    return tableSpan;
}

function readLuaField(src, path, key, defVal) {
    var span = findTableSpan(src, path);
    if (!span) return defVal;

    var block = src.slice(span.start, span.end);
    var depth = 0;
    var inString = false;
    var quoteChar = "";
    var currentLine = "";

    for (var i = 0; i <= block.length; i++) {
        var ch = i < block.length ? block[i] : "\n";
        if (ch === "\n") {
            if (depth === 0) {
                var line = stripLuaComment(currentLine);
                var reg = new RegExp("^\\s*" + key + "\\s*=\\s*(.*?)[,\\s]*$");
                var m = line.match(reg);
                if (m) {
                    var val = m[1].trim();
                    if (val.endsWith(",")) val = val.slice(0, -1).trim();
                    if ((val.startsWith("\"") && val.endsWith("\"")) || (val.startsWith("'") && val.endsWith("'")))
                        return val.slice(1, -1);
                    if (val === "true") return true;
                    if (val === "false") return false;
                    var num = Number(val);
                    if (!isNaN(num)) return num;
                    return val;
                }
            }
            currentLine = "";
            continue;
        }

        currentLine += ch;
        if (inString) {
            if (ch === "\\") { i++; if (i < block.length) currentLine += block[i]; continue; }
            if (ch === quoteChar) inString = false;
            continue;
        }
        if (ch === "\"" || ch === "'") {
            inString = true;
            quoteChar = ch;
            continue;
        }
        if (ch === "{") depth++;
        else if (ch === "}") depth--;
    }

    return defVal;
}

function writeLuaField(src, path, key, valStr) {
    if (!path || path.length === 0) return src;

    if (path[0] === "hl.config" && !findTableSpan(src, ["hl.config"])) {
        var sep = (src.length > 0 && !src.endsWith("\n")) ? "\n" : "";
        src = src + sep + (src.length > 0 ? "\n" : "") + "hl.config({\n})\n";
    }

    var span = findTableSpan(src, path);
    if (!span) {
        var prefixLen = path.length - 1;
        var parentSpan = null;
        while (prefixLen >= 1) {
            parentSpan = findTableSpan(src, path.slice(0, prefixLen));
            if (parentSpan) break;
            prefixLen--;
        }
        if (!parentSpan) return src;

        var missing = path.slice(prefixLen);
        var indentUnit = parentSpan.indent.indexOf("\t") !== -1 ? "\t" : "    ";
        var curIndent = parentSpan.indent;
        var openLines = "";
        for (var mIdx = 0; mIdx < missing.length; mIdx++) {
            openLines += "\n" + curIndent + missing[mIdx] + " = {";
            curIndent += indentUnit;
        }
        var bodyLine = "\n" + curIndent + key + " = " + valStr + ",";
        var closeLines = "";
        for (var cIdx = missing.length - 1; cIdx >= 0; cIdx--) {
            curIndent = curIndent.slice(0, curIndent.length - indentUnit.length);
            closeLines += "\n" + curIndent + "},";
        }
        var snippet = openLines + bodyLine + closeLines;
        var innerSlice = src.slice(parentSpan.start, parentSpan.end);
        if (innerSlice.indexOf("\n") === -1 && innerSlice.trim() === "") {
            var outerIndent = parentSpan.indent.length >= indentUnit.length
                ? parentSpan.indent.slice(0, parentSpan.indent.length - indentUnit.length)
                : "";
            return src.slice(0, parentSpan.start) + snippet + "\n" + outerIndent + src.slice(parentSpan.end);
        }
        return src.slice(0, parentSpan.start) + snippet + src.slice(parentSpan.start);
    }

    var block = src.slice(span.start, span.end);
    var depth = 0;
    var inString = false;
    var quoteChar = "";
    var lineIdxStart = 0;

    for (var i = 0; i <= block.length; i++) {
        var ch = i < block.length ? block[i] : "\n";
        if (ch === "\n") {
            if (depth === 0) {
                var line = block.slice(lineIdxStart, i);
                var clean = stripLuaComment(line);
                var reg = new RegExp("^([ \\t]*)" + key + "(\\s*=\\s*)(.*?)([,\\s]*)$");
                var m = clean.match(reg);
                if (m) {
                    var globalMatchStart = span.start + lineIdxStart;
                    var globalMatchEnd = span.start + i;
                    var newLine = m[1] + key + " = " + valStr + ",";
                    return src.slice(0, globalMatchStart) + newLine + src.slice(globalMatchEnd);
                }
            }
            lineIdxStart = i + 1;
            continue;
        }

        if (inString) {
            if (ch === "\\") { i++; continue; }
            if (ch === quoteChar) inString = false;
            continue;
        }
        if (ch === "\"" || ch === "'") {
            inString = true;
            quoteChar = ch;
            continue;
        }
        if (ch === "{") depth++;
        else if (ch === "}") depth--;
    }

    var addition = "\n" + span.indent + key + " = " + valStr + ",";
    return src.slice(0, span.start) + addition + src.slice(span.start);
}

function writeLuaFieldIfModified(src, path, key, valStr, defValStr) {
    var existing = readLuaField(src, path, key, undefined);
    if (existing !== undefined || valStr !== defValStr) {
        return writeLuaField(src, path, key, valStr);
    }
    return src;
}
