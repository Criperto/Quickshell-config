.pragma library

// Anchors.js — Índice y resolución de anclas internas y slugs de encabezados

function githubSlug(text) {
    if (!text || typeof text !== "string") return "";
    var s = text.trim().toLowerCase();
    // Quitar sintaxis de formato markdown básica
    s = s.replace(/[*_~`]/g, "");
    // Quitar caracteres de puntuación especiales pero mantener letras, números, espacios y guiones
    s = s.replace(/[^\p{L}\p{N}\s-]/gu, "");
    // Espacios a guiones
    s = s.replace(/\s+/g, "-");
    // Colapsar guiones múltiples
    s = s.replace(/-+/g, "-");
    // Quitar guiones iniciales o finales
    s = s.replace(/^-+|-+$/g, "");
    return s;
}

function buildAnchorIndex(blocks) {
    var index = {};
    var counts = {};
    if (!blocks || !Array.isArray(blocks)) return index;

    for (var i = 0; i < blocks.length; i++) {
        var b = blocks[i];
        if (!b || !b.raw) continue;

        // 1. Encabezados
        if (b.type === "heading") {
            var m = b.raw.match(/^[ \t]*#{1,6}[ \t]+(.*?)(?:[ \t]+#+)?$/);
            var titleText = m ? m[1] : b.raw;
            // Verificar si tiene id explícito {#mi-id}
            var customMatch = titleText.match(/\{#([a-zA-Z0-9_-]+)\}/);
            if (customMatch) {
                var cId = customMatch[1].toLowerCase();
                index[cId] = { bid: b.bid, blockIndex: i, type: "heading_custom" };
                titleText = titleText.replace(/\{#([a-zA-Z0-9_-]+)\}/, "").trim();
            }

            var baseSlug = githubSlug(titleText);
            if (baseSlug) {
                var finalSlug = baseSlug;
                if (counts[baseSlug] !== undefined) {
                    counts[baseSlug]++;
                    finalSlug = baseSlug + "-" + counts[baseSlug];
                } else {
                    counts[baseSlug] = 0;
                }
                index[finalSlug] = { bid: b.bid, blockIndex: i, type: "heading" };
            }
        }

        // 2. Anclas explícitas HTML: <a id="x"></a> o <a name="x"></a>
        var anchorRegex = /<a\s+(?:id|name)=["']([^"']+)["']/gi;
        var aMatch;
        while ((aMatch = anchorRegex.exec(b.raw)) !== null) {
            var aid = aMatch[1].toLowerCase();
            index[aid] = { bid: b.bid, blockIndex: i, type: "html_anchor" };
        }
    }

    return index;
}
