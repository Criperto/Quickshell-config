// MarkdownParser.js — Parser y serializador de notas Markdown con YAML frontmatter
.pragma library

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

    // 1. Extraer YAML Frontmatter delimitado por '---' (bucle por si hay bloques repetidos)
    var hadFm = false;
    while (true) {
        var fmMatch = body.match(/^---\s*\r?\n([\s\S]*?)\r?\n---\s*\r?\n([\s\S]*)$/);
        if (fmMatch) {
            hadFm = true;
            var fmText = fmMatch[1];
            body = fmMatch[2];

            var lines = fmText.split(/\r?\n/);
            for (var i = 0; i < lines.length; i++) {
                var line = lines[i];
                var colonIdx = line.indexOf(":");
                if (colonIdx !== -1) {
                    var k = line.substring(0, colonIdx).trim().toLowerCase();
                    var v = line.substring(colonIdx + 1).trim();
                    // Quitar comillas iniciales y finales si las tiene
                    if ((v.startsWith('"') && v.endsWith('"')) || (v.startsWith("'") && v.endsWith("'"))) {
                        v = v.substring(1, v.length - 1);
                    }

                    if (k === "title" && !meta.title) meta.title = v;
                    else if (k === "subtitle" && !meta.subtitle) meta.subtitle = v;
                    else if (k === "created" && !meta.created) meta.created = v;
                    else if (k === "modified" && !meta.modified) meta.modified = v;
                    else if (k === "type" && meta.type === "text") meta.type = v.toLowerCase();
                    else if (k === "pinned" && !meta.pinned) meta.pinned = (v.toLowerCase() === "true" || v === "1" || v.toLowerCase() === "yes");
                }
            }
        } else {
            break;
        }
    }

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

    var slug = fileName.replace(/\.md$/i, "");
    if (!meta.title || meta.title === "") {
        meta.title = slug.replace(/[_-]/g, " ").replace(/\b\w/g, function(c) { return c.toUpperCase(); });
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
    var cleanPreview = body.replace(/!\[.*?\]\(.*?\)/g, "").substring(0, 350).trim();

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
        hasImages: assets.length > 0,
        assets: assets
    };
}

/**
 * Serializa metadatos y cuerpo en un documento Markdown con frontmatter estructurado.
 */
function serializeNote(meta, body) {
    var now = new Date().toISOString().replace("T", " ").substring(0, 19);
    var created = meta.created || now;
    var modified = now;
    var title = (meta.title || "Sin título").replace(/\r?\n/g, " ").trim();
    var subtitle = (meta.subtitle || "").replace(/\r?\n/g, " ").trim();
    var type = meta.type || "text";
    var pinned = meta.pinned === true ? "true" : "false";

    var cleanBody = (body !== undefined && body !== null ? body : "").trim();
    while (true) {
        var fmCheck = cleanBody.match(/^---\s*\r?\n([\s\S]*?)\r?\n---\s*\r?\n([\s\S]*)$/);
        if (fmCheck) {
            cleanBody = fmCheck[2].trim();
        } else {
            break;
        }
    }

    var lines = [
        "---",
        'title: "' + title + '"',
        'subtitle: "' + subtitle + '"',
        'created: "' + created + '"',
        'modified: "' + modified + '"',
        'type: "' + type + '"',
        'pinned: ' + pinned,
        "---",
        cleanBody
    ];

    return lines.join("\n") + "\n";
}

/**
 * Sanitiza un título a slug para nombre de archivo en Linux.
 */
function slugify(text) {
    if (!text || typeof text !== "string") return "nota";
    var s = text.toLowerCase().trim();
    s = s.replace(/[^\w\s-]/g, "");
    s = s.replace(/[\s_-]+/g, "_");
    return s.substring(0, 40) || "nota";
}

/**
 * Extrae de forma segura el cuerpo limpio sin ningún frontmatter YAML.
 */
function getCleanBody(note) {
    if (!note) return "";
    var body = (note.body !== undefined && note.body !== null) ? note.body : (note.content || "");
    while (true) {
        var m = body.match(/^---\s*\r?\n([\s\S]*?)\r?\n---\s*\r?\n([\s\S]*)$/);
        if (m) {
            body = m[2];
        } else {
            break;
        }
    }
    return body;
}

/**
 * Genera una previsualización limpia de texto plano lista para renderizar en NoteCard.
 */
function getCleanPreview(rawContent) {
    if (!rawContent || typeof rawContent !== "string") return "";
    var body = rawContent;
    while (true) {
        var m = body.match(/^---\s*\r?\n([\s\S]*?)\r?\n---\s*\r?\n([\s\S]*)$/);
        if (m) {
            body = m[2];
        } else {
            break;
        }
    }
    return body.replace(/!\[.*?\]\(.*?\)/g, "").substring(0, 350).trim();
}

