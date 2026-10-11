.pragma library

// FolderNotes.js — Identidad de notas por clave (slug + extensión) (F15/F19).
//
// La clave interna es `slug + NUL + ext` (el NUL no puede aparecer en nombres
// de archivo). NUNCA se concatena una clave donde se espera un slug o una
// ruta: para eso está slugOfKey(). Funciones puras y testeadas; NotesService
// delega en ellas con wrappers del mismo nombre (cero cambios en llamadas).
//
// F19 extiende este archivo (isFolderNotePath, slugForPath, ...).

function keySep() {
    return String.fromCharCode(0);
}

function canonSlug(s) {
    if (!s) return "";
    return String(s).trim().toLowerCase();
}

function canonExt(fileName) {
    return /\.txt$/i.test(fileName || "") ? "txt" : "md";
}

function dictKey(slugCanon, ext) {
    return (slugCanon || "") + keySep() + ((ext === "txt") ? "txt" : "md");
}

// Clave para un fileName tal como lo reporta el descubrimiento (%P de find:
// ruta relativa con subcarpetas, p. ej. "sub/nota.md"). Preserva la ruta:
// dos homónimos en distintas carpetas son notas distintas.
function keyForFileName(fileName) {
    var fn = (fileName || "").toString();
    return dictKey(canonSlug(fn.replace(/\.(md|txt)$/i, "")), canonExt(fn));
}

function isKey(s) {
    return !!s && String(s).indexOf(keySep()) !== -1;
}

function slugOfKey(key) {
    var k = key || "";
    var i = k.indexOf(keySep());
    return i === -1 ? k : k.substring(0, i);
}

function extOfKey(key) {
    var k = key || "";
    var i = k.indexOf(keySep());
    return (i !== -1 && k.substring(i + 1) === "txt") ? "txt" : "md";
}

// Aserción defensiva (F15.1): ninguna ruta pasada a un Process puede contener
// NUL (execv la truncaría en silencio). Devuelve la primera ruta mala o "".
function firstNulPath(paths) {
    var list = paths || [];
    for (var i = 0; i < list.length; i++) {
        var p = list[i];
        if (typeof p === "string" && p.indexOf(keySep()) !== -1) return p;
    }
    return "";
}
