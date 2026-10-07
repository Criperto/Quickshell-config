.pragma library

// PreviewLogic.js — Lógica pura de extracción de imágenes, filtrado de badges y masonry

var PREVIEW_IMG_MIN_W = 320;
var PREVIEW_IMG_MIN_H = 120;
var PREVIEW_IMG_MAX_ASPECT = 6;
var CARD_MIN_H = 110;
var CARD_MAX_H = 316;

/**
 * Extrae todas las imágenes de una lista de bloques o markdown crudo en orden de aparición.
 * @param {Array|string} blocksOrMd
 * @returns {Array<{ alt: string, url: string, link: string }>}
 */
function extractImages(blocksOrMd) {
    var rawText = "";
    if (typeof blocksOrMd === "string") {
        rawText = blocksOrMd;
    } else if (Array.isArray(blocksOrMd)) {
        for (var i = 0; i < blocksOrMd.length; i++) {
            var b = blocksOrMd[i];
            if (b && b.type === "code") {
                continue;
            }
            if (b && b.raw) {
                rawText += b.raw + "\n";
            }
        }
    }

    var images = [];
    if (!rawText) return images;

    // Ignorar bloques de código cercados (```...```) y fragmentos inline (`...`)
    var cleanText = rawText
        .replace(/```[\s\S]*?```/g, "")
        .replace(/`[^`\n]+`/g, "");

    // Patrón 1: [![alt](img)](link)
    // Patrón 2: ![alt](img)
    var imgRegex = /(?:\[!\[([^\]]*)\]\(([^)]+)\)\]\(([^)]+)\)|!\[([^\]]*)\]\(([^)]+)\))/g;
    var match;
    while ((match = imgRegex.exec(cleanText)) !== null) {
        var alt = match[1] || match[4] || "";
        var url = match[2] || match[5] || "";
        var link = match[3] || "";
        url = url.trim().replace(/^<|>$/g, "").split(/\s+/)[0];
        images.push({
            alt: alt.trim(),
            url: url,
            link: link.trim()
        });
    }

    return images;
}

/**
 * Determina si una imagen es probablemente un badge / escudo / icono de status.
 * @param {string} url
 * @param {string} alt
 * @returns {boolean}
 */
function isBadgeLike(url, alt) {
    if (!url) return true;

    var lowUrl = url.toLowerCase();
    var lowAlt = (alt || "").toLowerCase();

    if (lowAlt.indexOf("badge") !== -1 || lowAlt.indexOf("shield") !== -1 || lowAlt.indexOf("build status") !== -1) {
        return true;
    }

    var badgeDomains = [
        "img.shields.io",
        "badgen.net",
        "shield.deno.dev",
        "codecov.io",
        "travis-ci.org",
        "travis-ci.com",
        "coveralls.io",
        "badge.fury.io",
        "nodei.co",
        "flat.badgen.net"
    ];

    for (var i = 0; i < badgeDomains.length; i++) {
        if (lowUrl.indexOf(badgeDomains[i]) !== -1) {
            return true;
        }
    }

    if (lowUrl.indexOf("/workflows/") !== -1 && lowUrl.indexOf("/badge.svg") !== -1) {
        return true;
    }
    if (lowUrl.indexOf("badge.svg") !== -1 || lowUrl.indexOf("-badge.svg") !== -1) {
        return true;
    }
    if (lowUrl.indexOf("/actions/workflows/") !== -1) {
        return true;
    }
    if (lowUrl.indexOf("/badge/") !== -1) {
        return true;
    }

    return false;
}

/**
 * Obtiene la primera imagen candidata válida (no badge) para la preview de una nota.
 * @param {Object} noteData
 * @returns {string} url o ""
 */
function getPreviewImage(noteData) {
    if (!noteData) return "";
    var images = [];

    if (Array.isArray(noteData.assets) && noteData.assets.length > 0) {
        for (var i = 0; i < noteData.assets.length; i++) {
            var a = noteData.assets[i];
            if (!isBadgeLike(a, "")) {
                return a;
            }
        }
    }

    if (noteData.body) {
        images = extractImages(noteData.body);
    }

    for (var j = 0; j < images.length; j++) {
        if (!isBadgeLike(images[j].url, images[j].alt)) {
            return images[j].url;
        }
    }

    return "";
}

/**
 * Estima la altura de una tarjeta para distribuir en columnas de masonry sin ciclos.
 * @param {Object} noteData
 * @returns {number} altura estimada entre CARD_MIN_H y CARD_MAX_H (316)
 */
function estimateCardHeight(noteData) {
    if (!noteData) return CARD_MIN_H;

    var baseH = 80;
    if (noteData.subtitle) baseH += 18;

    var preview = noteData.preview || "";
    var textH = 0;
    if (preview.length > 0) {
        var lines = Math.ceil(preview.length / 38);
        lines = Math.max(1, Math.min(lines, 6));
        textH = lines * 18 + 8;
    }

    var hasImg = !!getPreviewImage(noteData);
    var imgH = hasImg ? 120 : 0;

    var total = baseH + textH + imgH;
    return Math.max(CARD_MIN_H, Math.min(CARD_MAX_H, total));
}

/**
 * Distribuye una lista de notas en N columnas para masonry.
 * @param {Array} notes
 * @param {number} numCols
 * @returns {Array<Array>} columnas con notas
 */
function distributeToColumns(notes, numCols) {
    var cols = Math.max(1, numCols || 2);
    var result = [];
    var heights = [];
    for (var i = 0; i < cols; i++) {
        result.push([]);
        heights.push(0);
    }

    if (!Array.isArray(notes)) return result;

    for (var n = 0; n < notes.length; n++) {
        var note = notes[n];
        var minCol = 0;
        var minH = heights[0];
        for (var c = 1; c < cols; c++) {
            if (heights[c] < minH) {
                minH = heights[c];
                minCol = c;
            }
        }

        result[minCol].push(note);
        var cardH = estimateCardHeight(note);
        heights[minCol] += cardH + 14;
    }

    return result;
}
