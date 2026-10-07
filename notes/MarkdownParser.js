// MarkdownParser.js — Parser y serializador de notas Markdown con YAML frontmatter
.pragma library

/**
 * Extrae de forma segura el bloque frontmatter si y solo si todas sus líneas son pares clave: valor válidos.
 */
function _extractFrontmatter(text) {
    if (!text || typeof text !== "string") return null;
    var fmMatch = text.match(/^---\s*\r?\n([\s\S]*?)\r?\n---\s*(\r?\n|$)/);
    if (!fmMatch) return null;

    var fmText = fmMatch[1];
    var lines = fmText.split(/\r?\n/);
    var validMeta = {};
    var foundAnyKey = false;
    for (var i = 0; i < lines.length; i++) {
        var line = lines[i].trim();
        if (line === "") continue;
        var colonIdx = line.indexOf(":");
        if (colonIdx === -1) return null;
        var k = line.substring(0, colonIdx).trim().toLowerCase();
        var v = line.substring(colonIdx + 1).trim();
        if (k === "title" || k === "subtitle" || k === "created" || k === "modified" || k === "type" || k === "pinned" || k === "tags") {
            if ((v.startsWith('"') && v.endsWith('"')) || (v.startsWith("'") && v.endsWith("'"))) {
                v = v.substring(1, v.length - 1);
            }
            v = v.replace(/\\"/g, '"');
            validMeta[k] = v;
            foundAnyKey = true;
        } else {
            return null;
        }
    }
    if (!foundAnyKey) return null;
    return {
        matchedLength: fmMatch[0].length,
        meta: validMeta
    };
}

/**
 * Sanitiza documentos de texto generados por Qt RichText para extraer texto plano o cadena vacía.
 */
function sanitizeQtHtml(str) {
    if (!str || typeof str !== "string") return "";
    if (str.indexOf("<!DOCTYPE HTML") !== -1 || str.indexOf("<meta name=\"qrichtext\"") !== -1) {
        if (str.indexOf("-qt-paragraph-type:empty") !== -1 && str.replace(/<[^>]+>/g, "").trim() === "") {
            return "";
        }
        return str.replace(/<style[\s\S]*?<\/style>/gi, "")
                  .replace(/<head[\s\S]*?<\/head>/gi, "")
                  .replace(/<p[^>]*>/gi, "")
                  .replace(/<\/p>/gi, "\n")
                  .replace(/<br\s*\/?>/gi, "\n")
                  .replace(/<[^>]+>/g, "")
                  .replace(/&amp;/g, "&")
                  .replace(/&lt;/g, "<")
                  .replace(/&gt;/g, ">")
                  .replace(/&quot;/g, '"')
                  .replace(/&#39;/g, "'")
                  .trim();
    }
    return str;
}

/**
 * Parsea el contenido crudo de una nota Markdown y extrae metadatos y cuerpo.
 */
function parseNote(fileName, filePath, fileIsDir, rawContent) {
    var meta = {
        title: "",
        subtitle: "",
        created: "",
        modified: "",
        type: "text",
        pinned: false
    };

    var content = rawContent || "";
    var body = content;

    // 1. Extraer YAML Frontmatter delimitado por '---' (máximo un bloque, al inicio)
    var hadFm = false;
    var fm = _extractFrontmatter(content);
    if (fm) {
        hadFm = true;
        body = content.substring(fm.matchedLength);
        if (fm.meta.title) meta.title = fm.meta.title;
        if (fm.meta.subtitle) meta.subtitle = fm.meta.subtitle;
        if (fm.meta.created) meta.created = fm.meta.created;
        if (fm.meta.modified) meta.modified = fm.meta.modified;
        if (fm.meta.type) meta.type = fm.meta.type.toLowerCase();
        if (fm.meta.pinned) meta.pinned = (fm.meta.pinned.toLowerCase() === "true" || fm.meta.pinned === "1" || fm.meta.pinned.toLowerCase() === "yes");
    }

    body = sanitizeQtHtml(body);

    if (!hadFm) {
        // Fallback: extraer títulos de encabezados Markdown (# Título, ## Subtítulo)
        var bodyLines = body.split(/\r?\n/).filter(function(l) { return l.trim().length > 0; });
        for (var j = 0; j < bodyLines.length; j++) {
            var l = bodyLines[j].trim();
            if (l.startsWith("# ") && !meta.title) {
                meta.title = l.substring(2).trim();
            } else if ((l.startsWith("## ") || !l.startsWith("#")) && meta.title && !meta.subtitle) {
                meta.subtitle = l.replace(/^#+\s*/, "").trim();
                break;
            }
        }
    }

    var rawName = fileName.replace(/\.md$/i, "");
    var baseName = rawName.indexOf("/") !== -1 ? rawName.substring(rawName.lastIndexOf("/") + 1) : rawName;
    var slug = rawName.toLowerCase();
    if (!meta.title || meta.title === "") {
        meta.title = baseName.replace(/[_-]/g, " ").replace(/\b\w/g, function(c) { return c.toUpperCase(); });
    }

    // 2. Extraer assets e imágenes referenciadas en el Markdown
    var assets = [];
    var imgRegex = /!\[.*?\]\((.*?)\)/g;
    var match;
    while ((match = imgRegex.exec(body)) !== null) {
        if (match[1] && match[1].trim().length > 0) {
            assets.push(match[1].trim());
        }
    }

    var baseFolder = filePath;
    if (!fileIsDir) {
        var lastSlash = filePath.lastIndexOf("/");
        baseFolder = lastSlash !== -1 ? filePath.substring(0, lastSlash) : filePath;
    }

    // Previsualización limpia para la tarjeta (sin etiquetas de imagen para evitar advertencias de carga)
    var cleanBodyForPreview = body.replace(/!\[.*?\]\(.*?\)/g, "").trim();
    var firstH1Match = cleanBodyForPreview.match(/^#+\s*(.+)\r?\n+/);
    if (firstH1Match) {
        var h1Text = firstH1Match[1].trim().toLowerCase();
        var titleText = (meta.title || "").trim().toLowerCase();
        if (titleText && (h1Text === titleText || h1Text.indexOf(titleText) === 0 || titleText.indexOf(h1Text) === 0)) {
            cleanBodyForPreview = cleanBodyForPreview.substring(firstH1Match[0].length).trim();
        }
    }
    var cleanPreview = cleanBodyForPreview.substring(0, 350).trim();
    var searchBlob = normalizeSearchText((meta.title || "") + " " + (meta.subtitle || "") + " " + body);

    return {
        id: slug,
        slug: slug,
        fileName: fileName,
        filePath: filePath,
        baseFolder: baseFolder,
        isFolderNote: fileIsDir,
        title: meta.title,
        subtitle: meta.subtitle,
        created: meta.created,
        modified: meta.modified,
        type: meta.type || "text",
        pinned: meta.pinned === true,
        content: content,
        body: body,
        preview: cleanPreview,
        searchBlob: searchBlob,
        hasImages: assets.length > 0,
        assets: assets
    };
}

/**
 * Serializa metadatos y cuerpo en un documento Markdown con frontmatter estructurado.
 */
function serializeNote(meta, body) {
    meta = meta || {};
    var cleanBody = (body !== undefined && body !== null ? body : "");
    cleanBody = sanitizeQtHtml(cleanBody);
    cleanBody = cleanBody.replace(/[\u200B\uFEFF]/g, "");

    var fmCheck = _extractFrontmatter(cleanBody);
    if (fmCheck) {
        cleanBody = cleanBody.substring(fmCheck.matchedLength);
    }
    cleanBody = cleanBody.replace(/^\r?\n+/, "");

    var fmLines = [];
    if (meta.pinned === true) {
        fmLines.push("pinned: true");
    }
    if (meta.tags && Array.isArray(meta.tags) && meta.tags.length > 0) {
        fmLines.push("tags: [" + meta.tags.map(function(t) { return '"' + t + '"'; }).join(", ") + "]");
    }
    if (meta.created && typeof meta.created === "string" && meta.created.trim().length > 0) {
        fmLines.push('created: "' + meta.created.trim().replace(/"/g, '\\"') + '"');
    }

    if (fmLines.length === 0) {
        return cleanBody.endsWith("\n") ? cleanBody : cleanBody + "\n";
    }

    var lines = [
        "---",
        fmLines.join("\n"),
        "---",
        cleanBody
    ];

    var out = lines.join("\n");
    return out.endsWith("\n") ? out : out + "\n";
}

/**
 * Sanitiza un título a slug para nombre de archivo en Linux.
 */
function slugify(text) {
    function _pad2(n) { return n < 10 ? "0" + n : "" + n; }
    function _genFallback() {
        var now = new Date();
        return "nota_" + now.getFullYear() + _pad2(now.getMonth() + 1) + _pad2(now.getDate()) + "_" +
               _pad2(now.getHours()) + _pad2(now.getMinutes()) + _pad2(now.getSeconds());
    }

    if (!text || typeof text !== "string") return _genFallback();
    var s = text.trim();
    if (typeof s.normalize === "function") {
        s = s.normalize("NFD").replace(/[\u0300-\u036f]/g, "");
    }
    s = s.toLowerCase();
    // Reemplazar caracteres prohibidos del sistema de archivos por espacio
    s = s.replace(/[\/\\:*?"<>|\x00-\x1f\x7f]/g, " ");
    s = s.replace(/[\s\-_]+/g, "_");
    s = s.replace(/^_+|_+$/g, "");
    s = s.substring(0, 80);
    if (!s || s.length === 0) {
        return _genFallback();
    }
    return s;
}

/**
 * Extrae de forma segura el cuerpo limpio sin ningún frontmatter YAML.
 */
function getCleanBody(note) {
    if (!note) return "";
    var body = (note.body !== undefined && note.body !== null) ? note.body : (note.content || "");
    var fm = _extractFrontmatter(body);
    if (fm) {
        body = body.substring(fm.matchedLength);
    }
    return sanitizeQtHtml(body);
}

/**
 * Genera una previsualización limpia de texto plano lista para renderizar en NoteCard.
 */
function getCleanPreview(rawContent) {
    if (!rawContent || typeof rawContent !== "string") return "";
    var body = rawContent;
    var fm = _extractFrontmatter(body);
    if (fm) {
        body = body.substring(fm.matchedLength);
    }
    return body.replace(/!\[.*?\]\(.*?\)/g, "").substring(0, 350).trim();
}

/**
 * Normaliza texto para búsqueda: minúsculas, sin diacríticos (NFD) ni espacios sobrantes.
 */
function normalizeSearchText(text) {
    if (!text || typeof text !== "string") return "";
    var s = text.trim();
    if (typeof s.normalize === "function") {
        s = s.normalize("NFD").replace(/[\u0300-\u036f]/g, "");
    }
    return s.toLowerCase();
}

