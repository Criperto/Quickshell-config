.pragma library

/**
 * Escapes HTML special characters for safe rendering inside Qt StyledText/RichText.
 * @param {*} str
 * @returns {string}
 */
function escapeHtml(str) {
    if (str === null || str === undefined) return "";
    return String(str)
        .replace(/&/g, "&amp;")
        .replace(/</g, "&lt;")
        .replace(/>/g, "&gt;")
        .replace(/"/g, "&quot;")
        .replace(/'/g, "&#39;");
}

function _isBoundaryChar(ch) {
    return ch === " " || ch === "\t" || ch === "/" || ch === "-" || ch === "_" || ch === "." || ch === ":";
}

function _isBoundaryAt(folded, idx) {
    return idx === 0 || _isBoundaryChar(folded.charAt(idx - 1));
}

function _foldChar(ch, stripAccents) {
    if (stripAccents) {
        return ch.normalize("NFD").replace(/[\u0300-\u036f]/g, "").toLowerCase();
    }
    return ch.toLowerCase();
}

function _foldQuery(str, stripAccents) {
    var s = String(str);
    if (stripAccents) {
        return s.normalize("NFD").replace(/[\u0300-\u036f]/g, "").toLowerCase();
    }
    return s.toLowerCase();
}

function _fuzzyBestIndices(folded, tok) {
    var N = folded.length;
    var M = tok.length;
    if (M === 0 || M > N) return null;

    // Fast O(N) feasibility check before allocating DP buffers.
    var ti = 0;
    for (var fi = 0; fi < N && ti < M; fi++) {
        if (folded.charAt(fi) === tok.charAt(ti)) ti++;
    }
    if (ti < M) return null;

    // Guard against huge strings by falling back to a bounded greedy pass.
    if (N * M > 16384) {
        var greedy = [];
        var gi = 0;
        for (var gj = 0; gj < N && gi < M; gj++) {
            if (folded.charAt(gj) === tok.charAt(gi)) {
                greedy.push(gj);
                gi++;
            }
        }
        return gi === M ? greedy : null;
    }

    var NEG_INF = -1e9;
    var prevScore = new Array(N);
    var prevConsec = new Array(N);
    var curScore = new Array(N);
    var curConsec = new Array(N);
    var parent = new Int32Array(M * N);

    var c0 = tok.charAt(0);
    for (var j = 0; j < N; j++) {
        parent[j] = -1;
        if (folded.charAt(j) === c0) {
            prevScore[j] = 10 + (_isBoundaryAt(folded, j) ? 30 : 0);
            prevConsec[j] = 0;
        } else {
            prevScore[j] = NEG_INF;
            prevConsec[j] = 0;
        }
    }

    for (var i = 1; i < M; i++) {
        var ch = tok.charAt(i);
        var bestPrefixScore = NEG_INF;
        var bestPrefixJ = -1;
        var rowOffset = i * N;

        for (var k = 0; k < N; k++) {
            if (k >= 2 && prevScore[k - 2] >= bestPrefixScore && prevScore[k - 2] > NEG_INF * 0.5) {
                bestPrefixScore = prevScore[k - 2];
                bestPrefixJ = k - 2;
            }

            parent[rowOffset + k] = -1;
            if (folded.charAt(k) !== ch) {
                curScore[k] = NEG_INF;
                curConsec[k] = 0;
                continue;
            }

            var bBonus = _isBoundaryAt(folded, k) ? 30 : 0;
            var candConsec = (k >= 1 && prevScore[k - 1] > NEG_INF * 0.5)
                ? (prevScore[k - 1] + 10 + bBonus + 20 * (prevConsec[k - 1] + 1))
                : NEG_INF;
            var candJump = (bestPrefixJ !== -1)
                ? (bestPrefixScore + 10 + bBonus)
                : NEG_INF;

            if (candConsec >= candJump && candConsec > NEG_INF * 0.5) {
                curScore[k] = candConsec;
                curConsec[k] = prevConsec[k - 1] + 1;
                parent[rowOffset + k] = k - 1;
            } else if (candJump > NEG_INF * 0.5) {
                curScore[k] = candJump;
                curConsec[k] = 0;
                parent[rowOffset + k] = bestPrefixJ;
            } else {
                curScore[k] = NEG_INF;
                curConsec[k] = 0;
            }
        }

        var tmpS = prevScore; prevScore = curScore; curScore = tmpS;
        var tmpC = prevConsec; prevConsec = curConsec; curConsec = tmpC;
    }

    var bestFinalScore = NEG_INF;
    var bestEndJ = -1;
    for (var e = 0; e < N; e++) {
        if (prevScore[e] <= NEG_INF * 0.5) continue;
        var finalScore = prevScore[e] - (e + 1);
        if (finalScore > bestFinalScore) {
            bestFinalScore = finalScore;
            bestEndJ = e;
        }
    }
    if (bestEndJ === -1) return null;

    var indices = new Array(M);
    var curJ = bestEndJ;
    for (var r = M - 1; r >= 0; r--) {
        indices[r] = curJ;
        curJ = parent[r * N + curJ];
    }
    return indices;
}

/**
 * Highlights query matches inside text using Qt StyledText markup.
 * Maps folded character offsets back to original text clusters.
 * @param {string} text
 * @param {string} query
 * @param {string} [mode="substring"] - "substring" | "prefix" | "fuzzy"
 * @param {boolean} [tokenize=false]
 * @param {boolean} [ignoreAccents=true]
 * @param {string} [accentHex="#ffffff"]
 * @returns {string}
 */
function highlightMatches(text, query, mode, tokenize, ignoreAccents, accentHex) {
    if (text === null || text === undefined) return "";
    var s = String(text);
    if (s === "") return "";
    if (s.length > 1024) return escapeHtml(s);
    if (query === null || query === undefined) return escapeHtml(s);

    var stripAccents = (ignoreAccents !== false);
    var foldedQuery = _foldQuery(query, stripAccents);
    if (foldedQuery.trim() === "") return escapeHtml(s);

    var matchMode = mode || "substring";
    var tokens = tokenize
        ? foldedQuery.trim().split(/\s+/).filter(function(t) { return t.length > 0; })
        : [foldedQuery];
    if (tokens.length === 0) return escapeHtml(s);

    // Build grapheme/surrogate clusters so combining marks stay attached to their base character.
    var clusters = [];
    var folded = "";
    var foldedToCluster = [];
    var i = 0;
    var len = s.length;

    while (i < len) {
        var start = i;
        var code = s.charCodeAt(i);
        if (code >= 0xD800 && code <= 0xDBFF && i + 1 < len) {
            var low = s.charCodeAt(i + 1);
            if (low >= 0xDC00 && low <= 0xDFFF) i += 2;
            else i += 1;
        } else {
            i += 1;
        }
        while (i < len) {
            var nextCode = s.charCodeAt(i);
            if (nextCode >= 0x0300 && nextCode <= 0x036F) i += 1;
            else break;
        }

        var clusterIdx = clusters.length;
        clusters.push({ start: start, end: i });
        var f = _foldChar(s.slice(start, i), stripAccents);
        for (var k = 0; k < f.length; k++) {
            folded += f.charAt(k);
            foldedToCluster.push(clusterIdx);
        }
    }

    if (folded.length === 0) return escapeHtml(s);

    var matchedClusters = new Array(clusters.length);
    for (var mc = 0; mc < clusters.length; mc++) matchedClusters[mc] = false;

    var anyMatched = false;

    for (var t = 0; t < tokens.length; t++) {
        var tok = tokens[t];
        if (tok === "") continue;

        if (matchMode === "prefix") {
            var prefixIdx = -1;
            if (t === 0) {
                if (folded.indexOf(tok) === 0) prefixIdx = 0;
            } else {
                var searchFrom = 0;
                while (searchFrom <= folded.length - tok.length) {
                    var idx = folded.indexOf(tok, searchFrom);
                    if (idx === -1) break;
                    if (_isBoundaryAt(folded, idx)) {
                        prefixIdx = idx;
                        break;
                    }
                    searchFrom = idx + 1;
                }
            }
            if (prefixIdx === -1) {
                if (tokenize) continue;
                return escapeHtml(s);
            }
            for (var p = prefixIdx; p < prefixIdx + tok.length; p++) {
                matchedClusters[foldedToCluster[p]] = true;
            }
            anyMatched = true;
        } else if (matchMode === "fuzzy") {
            var exactIdx = folded.indexOf(tok);
            if (exactIdx !== -1) {
                for (var e = exactIdx; e < exactIdx + tok.length; e++) {
                    matchedClusters[foldedToCluster[e]] = true;
                }
                anyMatched = true;
            } else {
                var bestIndices = _fuzzyBestIndices(folded, tok);
                if (!bestIndices) {
                    if (tokenize) continue;
                    return escapeHtml(s);
                }
                for (var b = 0; b < bestIndices.length; b++) {
                    matchedClusters[foldedToCluster[bestIndices[b]]] = true;
                }
                anyMatched = true;
            }
        } else {
            var subIdx = folded.indexOf(tok);
            if (subIdx === -1) {
                if (tokenize) continue;
                return escapeHtml(s);
            }
            for (var u = subIdx; u < subIdx + tok.length; u++) {
                matchedClusters[foldedToCluster[u]] = true;
            }
            anyMatched = true;
        }
    }

    if (!anyMatched) return escapeHtml(s);

    var safeAccent = escapeHtml(accentHex ? String(accentHex) : "#ffffff");
    var out = "";
    var c = 0;
    while (c < clusters.length) {
        var isMatch = matchedClusters[c];
        var spanStart = clusters[c].start;
        var spanEnd = clusters[c].end;
        c++;
        while (c < clusters.length && matchedClusters[c] === isMatch) {
            spanEnd = clusters[c].end;
            c++;
        }
        var chunk = escapeHtml(s.slice(spanStart, spanEnd));
        if (isMatch) {
            out += "<font color=\"" + safeAccent + "\"><b>" + chunk + "</b></font>";
        } else {
            out += chunk;
        }
    }
    return out;
}

function _clamp(v, minV, maxV) {
    return v < minV ? minV : (v > maxV ? maxV : v);
}

function _toHex2(n) {
    var h = _clamp(Math.round(n), 0, 255).toString(16);
    return h.length < 2 ? ("0" + h) : h;
}

function _parseStrictNumber(str) {
    var s = str.trim();
    if (!/^[+-]?(?:\d+\.?\d*|\.\d+)$/.test(s)) return NaN;
    return parseFloat(s);
}

function _parseRgbChannel(token) {
    var s = token.trim();
    if (s.endsWith("%")) {
        var pct = _parseStrictNumber(s.slice(0, -1));
        if (isNaN(pct)) return NaN;
        return Math.round((_clamp(pct, 0, 100) / 100.0) * 255.0);
    }
    var val = _parseStrictNumber(s);
    if (isNaN(val)) return NaN;
    return Math.round(_clamp(val, 0, 255));
}

function _parseAlpha(token) {
    var s = token.trim();
    if (s.endsWith("%")) {
        var pct = _parseStrictNumber(s.slice(0, -1));
        if (isNaN(pct)) return NaN;
        return _clamp(pct / 100.0, 0.0, 1.0);
    }
    var val = _parseStrictNumber(s);
    if (isNaN(val)) return NaN;
    return _clamp(val, 0.0, 1.0);
}

function _parseHueDeg(token) {
    var s = token.trim().toLowerCase();
    var m = s.match(/^([+-]?(?:\d+\.?\d*|\.\d+))(deg|rad|grad|turn)?$/);
    if (!m) return NaN;
    var num = parseFloat(m[1]);
    var unit = m[2] || "deg";
    var deg = num;
    if (unit === "rad") deg = num * (180.0 / Math.PI);
    else if (unit === "grad") deg = num * 0.9;
    else if (unit === "turn") deg = num * 360.0;
    return ((deg % 360.0) + 360.0) % 360.0;
}

function _parsePercentOrNumber(token) {
    var s = token.trim();
    var raw = s.endsWith("%") ? s.slice(0, -1) : s;
    var val = _parseStrictNumber(raw);
    if (isNaN(val)) return NaN;
    return _clamp(val, 0.0, 100.0);
}

function _hslToRgb(hDeg, sPct, lPct) {
    var s = sPct / 100.0;
    var l = lPct / 100.0;
    var c = (1.0 - Math.abs(2.0 * l - 1.0)) * s;
    var x = c * (1.0 - Math.abs(((hDeg / 60.0) % 2.0) - 1.0));
    var m = l - c / 2.0;
    var r1 = 0, g1 = 0, b1 = 0;

    if (hDeg < 60)       { r1 = c; g1 = x; b1 = 0; }
    else if (hDeg < 120) { r1 = x; g1 = c; b1 = 0; }
    else if (hDeg < 180) { r1 = 0; g1 = c; b1 = x; }
    else if (hDeg < 240) { r1 = 0; g1 = x; b1 = c; }
    else if (hDeg < 300) { r1 = x; g1 = 0; b1 = c; }
    else                 { r1 = c; g1 = 0; b1 = x; }

    return [
        Math.round(_clamp((r1 + m) * 255.0, 0, 255)),
        Math.round(_clamp((g1 + m) * 255.0, 0, 255)),
        Math.round(_clamp((b1 + m) * 255.0, 0, 255))
    ];
}

function _splitFuncArgs(inner) {
    if (inner.indexOf(",") !== -1) {
        var commaParts = inner.split(",");
        if (commaParts.length === 3 || commaParts.length === 4) {
            return { channels: commaParts.slice(0, 3), alpha: commaParts.length === 4 ? commaParts[3] : null };
        }
        return null;
    }
    var slashParts = inner.split("/");
    if (slashParts.length > 2) return null;
    var spaceChannels = slashParts[0].trim().split(/\s+/);
    if (spaceChannels.length !== 3) return null;
    return {
        channels: spaceChannels,
        alpha: slashParts.length === 2 ? slashParts[1] : null
    };
}

function _buildColorResult(r255, g255, b255, alphaNorm) {
    var r = _clamp(Math.round(r255), 0, 255);
    var g = _clamp(Math.round(g255), 0, 255);
    var b = _clamp(Math.round(b255), 0, 255);
    var aNorm = _clamp(alphaNorm, 0.0, 1.0);
    var a255 = _clamp(Math.round(aNorm * 255.0), 0, 255);

    var rHex = _toHex2(r);
    var gHex = _toHex2(g);
    var bHex = _toHex2(b);
    var aHex = _toHex2(a255);

    var qtHex = "#" + aHex + rHex + gHex + bHex;
    var hex = (a255 < 255)
        ? ("#" + rHex + gHex + bHex + aHex).toUpperCase()
        : ("#" + rHex + gHex + bHex).toUpperCase();
    var rgbText = (a255 < 255)
        ? ("rgba(" + r + ", " + g + ", " + b + ", " + Number(aNorm.toFixed(2)).toString() + ")")
        : ("rgb(" + r + ", " + g + ", " + b + ")");

    return {
        valid: true,
        r: r / 255.0,
        g: g / 255.0,
        b: b / 255.0,
        a: aNorm,
        r255: r,
        g255: g,
        b255: b,
        a255: a255,
        qtHex: qtHex,
        colorStr: qtHex,
        hex: hex,
        rgbText: rgbText
    };
}

/**
 * Parses CSS color literals (#RGB, #RGBA, #RRGGBB, #RRGGBBAA, rgb/rgba, hsl/hsla).
 * Converts CSS #RRGGBBAA (alpha last) to Qt #aarrggbb (alpha first).
 * @param {string} str
 * @returns {object|null}
 */
function parseCssColor(str) {
    if (typeof str !== "string") return null;
    var s = str.trim();
    if (s.length < 4 || s.length > 80) return null;

    if (s.charAt(0) === "#") {
        var hex = s.slice(1);
        if (!/^[0-9a-fA-F]+$/.test(hex)) return null;
        if (hex.length === 3) {
            return _buildColorResult(
                parseInt(hex.charAt(0) + hex.charAt(0), 16),
                parseInt(hex.charAt(1) + hex.charAt(1), 16),
                parseInt(hex.charAt(2) + hex.charAt(2), 16),
                1.0
            );
        }
        if (hex.length === 4) {
            return _buildColorResult(
                parseInt(hex.charAt(0) + hex.charAt(0), 16),
                parseInt(hex.charAt(1) + hex.charAt(1), 16),
                parseInt(hex.charAt(2) + hex.charAt(2), 16),
                parseInt(hex.charAt(3) + hex.charAt(3), 16) / 255.0
            );
        }
        if (hex.length === 6) {
            return _buildColorResult(
                parseInt(hex.slice(0, 2), 16),
                parseInt(hex.slice(2, 4), 16),
                parseInt(hex.slice(4, 6), 16),
                1.0
            );
        }
        if (hex.length === 8) {
            return _buildColorResult(
                parseInt(hex.slice(0, 2), 16),
                parseInt(hex.slice(2, 4), 16),
                parseInt(hex.slice(4, 6), 16),
                parseInt(hex.slice(6, 8), 16) / 255.0
            );
        }
        return null;
    }

    var rgbMatch = s.match(/^rgba?\(\s*([^)]+)\s*\)$/i);
    if (rgbMatch) {
        var parsedRgb = _splitFuncArgs(rgbMatch[1]);
        if (!parsedRgb) return null;
        var r = _parseRgbChannel(parsedRgb.channels[0]);
        var g = _parseRgbChannel(parsedRgb.channels[1]);
        var b = _parseRgbChannel(parsedRgb.channels[2]);
        if (isNaN(r) || isNaN(g) || isNaN(b)) return null;
        var aRgb = parsedRgb.alpha !== null ? _parseAlpha(parsedRgb.alpha) : 1.0;
        if (isNaN(aRgb)) return null;
        return _buildColorResult(r, g, b, aRgb);
    }

    var hslMatch = s.match(/^hsla?\(\s*([^)]+)\s*\)$/i);
    if (hslMatch) {
        var parsedHsl = _splitFuncArgs(hslMatch[1]);
        if (!parsedHsl) return null;
        var h = _parseHueDeg(parsedHsl.channels[0]);
        var sat = _parsePercentOrNumber(parsedHsl.channels[1]);
        var light = _parsePercentOrNumber(parsedHsl.channels[2]);
        if (isNaN(h) || isNaN(sat) || isNaN(light)) return null;
        var aHsl = parsedHsl.alpha !== null ? _parseAlpha(parsedHsl.alpha) : 1.0;
        if (isNaN(aHsl)) return null;
        var rgb = _hslToRgb(h, sat, light);
        return _buildColorResult(rgb[0], rgb[1], rgb[2], aHsl);
    }

    return null;
}

var _FILE_EXT_ICONS = {
    // Documents
    "pdf": "pdf.svg",
    "txt": "docs.svg", "md": "docs.svg", "markdown": "docs.svg", "rst": "docs.svg",
    "doc": "docs.svg", "docx": "docs.svg", "odt": "docs.svg", "rtf": "docs.svg",
    "tex": "docs.svg", "org": "docs.svg", "log": "docs.svg", "pages": "docs.svg", "epub": "docs.svg",
    // Spreadsheets
    "csv": "table.svg", "tsv": "table.svg", "xls": "table.svg", "xlsx": "table.svg",
    "ods": "table.svg", "numbers": "table.svg",
    // Presentations
    "ppt": "slideshow.svg", "pptx": "slideshow.svg", "odp": "slideshow.svg", "key": "slideshow.svg",
    // Images
    "png": "image.svg", "jpg": "image.svg", "jpeg": "image.svg", "gif": "image.svg",
    "webp": "image.svg", "svg": "image.svg", "bmp": "image.svg", "ico": "image.svg",
    "avif": "image.svg", "heic": "image.svg", "heif": "image.svg", "tiff": "image.svg",
    "tif": "image.svg", "jxl": "image.svg", "svgz": "image.svg", "qoi": "image.svg",
    "raw": "image.svg", "psd": "image.svg", "xcf": "image.svg", "kra": "image.svg",
    // Video
    "mp4": "movie.svg", "mkv": "movie.svg", "webm": "movie.svg", "avi": "movie.svg",
    "mov": "movie.svg", "wmv": "movie.svg", "flv": "movie.svg", "m4v": "movie.svg",
    "mpeg": "movie.svg", "mpg": "movie.svg", "3gp": "movie.svg", "ogv": "movie.svg", "ts": "movie.svg",
    // Audio
    "mp3": "library-music.svg", "flac": "library-music.svg", "wav": "library-music.svg",
    "ogg": "library-music.svg", "opus": "library-music.svg", "aac": "library-music.svg",
    "m4a": "library-music.svg", "wma": "library-music.svg", "aiff": "library-music.svg",
    "alac": "library-music.svg", "mid": "library-music.svg", "midi": "library-music.svg",
    // Archives
    "zip": "folder-zip.svg", "tar": "folder-zip.svg", "gz": "folder-zip.svg",
    "bz2": "folder-zip.svg", "xz": "folder-zip.svg", "zst": "folder-zip.svg",
    "7z": "folder-zip.svg", "rar": "folder-zip.svg", "tgz": "folder-zip.svg",
    "tbz2": "folder-zip.svg", "txz": "folder-zip.svg", "lz4": "folder-zip.svg",
    "lzma": "folder-zip.svg", "cab": "folder-zip.svg", "iso": "folder-zip.svg",
    "deb": "folder-zip.svg", "rpm": "folder-zip.svg", "apk": "folder-zip.svg", "appimage": "folder-zip.svg",
    // Code & Config
    "qml": "code.svg", "js": "code.svg", "mjs": "code.svg", "cjs": "code.svg",
    "jsx": "code.svg", "tsx": "code.svg", "py": "code.svg", "rs": "code.svg",
    "go": "code.svg", "c": "code.svg", "h": "code.svg", "cpp": "code.svg",
    "hpp": "code.svg", "cc": "code.svg", "hh": "code.svg", "cxx": "code.svg",
    "cs": "code.svg", "java": "code.svg", "kt": "code.svg", "kts": "code.svg",
    "swift": "code.svg", "rb": "code.svg", "php": "code.svg", "lua": "code.svg",
    "sh": "code.svg", "bash": "code.svg", "zsh": "code.svg", "fish": "code.svg",
    "ps1": "code.svg", "html": "code.svg", "htm": "code.svg", "css": "code.svg",
    "scss": "code.svg", "sass": "code.svg", "less": "code.svg", "xml": "code.svg",
    "json": "code.svg", "jsonc": "code.svg", "json5": "code.svg", "yaml": "code.svg",
    "yml": "code.svg", "toml": "code.svg", "ini": "code.svg", "conf": "code.svg",
    "cfg": "code.svg", "sql": "code.svg", "graphql": "code.svg", "proto": "code.svg",
    "vue": "code.svg", "svelte": "code.svg", "astro": "code.svg", "zig": "code.svg",
    "nim": "code.svg", "ex": "code.svg", "exs": "code.svg", "erl": "code.svg",
    "hs": "code.svg", "ml": "code.svg", "mli": "code.svg", "clj": "code.svg",
    "scala": "code.svg", "r": "code.svg", "jl": "code.svg", "dart": "code.svg",
    "cmake": "code.svg", "makefile": "code.svg", "mk": "code.svg", "nix": "code.svg",
    "diff": "code.svg", "patch": "code.svg"
};

var _SPECIAL_FILENAMES = {
    "makefile": "code.svg",
    "gnumakefile": "code.svg",
    "dockerfile": "code.svg",
    "cmakelists.txt": "code.svg",
    "qmldir": "code.svg",
    ".bashrc": "code.svg",
    ".zshrc": "code.svg",
    ".profile": "code.svg",
    ".gitignore": "code.svg",
    ".gitconfig": "code.svg",
    ".env": "code.svg"
};

/**
 * Returns the CripertoShell icon filename for a file or directory name.
 * @param {string} name
 * @param {boolean} isDir
 * @returns {string}
 */
function fileIconForName(name, isDir) {
    if (isDir) return "folder.svg";
    if (!name || typeof name !== "string") return "draft.svg";
    var slash = name.lastIndexOf("/");
    var base = (slash >= 0 ? name.slice(slash + 1) : name).toLowerCase();
    if (_SPECIAL_FILENAMES[base]) return _SPECIAL_FILENAMES[base];

    var dot = base.lastIndexOf(".");
    if (dot > 0 && dot < base.length - 1) {
        var ext = base.slice(dot + 1);
        if (_FILE_EXT_ICONS[ext]) return _FILE_EXT_ICONS[ext];
    }
    return "draft.svg";
}

/**
 * Replaces a leading homeDir prefix in absPath with "~".
 * @param {string} absPath
 * @param {string} homeDir
 * @returns {string}
 */
function shortenHomePath(absPath, homeDir) {
    if (!absPath) return "";
    var p = String(absPath);
    if (!homeDir) return p;
    var h = String(homeDir).replace(/\/+$/, "");
    if (h === "") return p;
    if (p === h) return "~";
    if (p.indexOf(h + "/") === 0) return "~" + p.slice(h.length);
    return p;
}

var _PREVIEWABLE_IMAGE_EXTS = {
    "png": true, "jpg": true, "jpeg": true, "jpe": true, "jfif": true,
    "gif": true, "webp": true, "svg": true, "svgz": true,
    "bmp": true, "ico": true, "icns": true, "cur": true,
    "avif": true, "heic": true, "heif": true, "jxl": true, "jp2": true, "jxr": true,
    "tga": true, "tif": true, "tiff": true, "wbmp": true, "qoi": true,
    "xbm": true, "xpm": true, "ppm": true, "pgm": true, "pbm": true,
    "exr": true, "hdr": true, "psd": true, "xcf": true, "kra": true, "dds": true, "pcx": true
};

/**
 * Returns true if the filename/path has a Qt/Quickshell-supported image extension.
 * @param {string} nameOrPath
 * @returns {boolean}
 */
function isImageFileName(nameOrPath) {
    if (!nameOrPath || typeof nameOrPath !== "string") return false;
    var slash = nameOrPath.lastIndexOf("/");
    var base = (slash >= 0 ? nameOrPath.slice(slash + 1) : nameOrPath).toLowerCase();
    var dot = base.lastIndexOf(".");
    if (dot <= 0 || dot >= base.length - 1) return false;
    return Boolean(_PREVIEWABLE_IMAGE_EXTS[base.slice(dot + 1)]);
}
