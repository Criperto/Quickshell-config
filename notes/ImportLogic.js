.pragma library

// ImportLogic.js — Lógica pura de importación de archivos arrastrados.
// Decide qué hacer con cada URL soltada sobre la ventana, sin tocar disco ni QML.
// El ejecutor (NotesService) usa estas decisiones con Process argv y verifica.
// Testeable con node (tests/run.js).

var MAX_IMPORT_BYTES = 5 * 1024 * 1024;
var MAX_DOCX_IMPORT_BYTES = 50 * 1024 * 1024;

// Decodifica una URL de drop ("file:///home/u/Mi%20nota%20ñ.md") a ruta local.
// Devuelve "" si no es un archivo local válido.
function decodeDropUrl(url) {
    if (url === undefined || url === null) return "";
    var s = (typeof url === "string") ? url : String(url);
    s = s.trim();
    if (s.startsWith("file://localhost/")) s = s.substring("file://localhost".length);
    else if (s.startsWith("file://")) s = s.substring("file://".length);
    else if (s.startsWith("/")) return (s.indexOf("\0") === -1) ? s : "";
    else return "";
    try {
        if (typeof decodeURIComponent === "function") s = decodeURIComponent(s);
    } catch (e) {
        return "";
    }
    if (s === "" || s.indexOf("\0") !== -1) return "";
    return s;
}

// Extensión en minúsculas del nombre base ("NOTA.MD" → "md", sin ext → "")
function getExtension(filePath) {
    if (!filePath || typeof filePath !== "string") return "";
    var base = filePath;
    var slash = Math.max(base.lastIndexOf("/"), base.lastIndexOf("\\"));
    if (slash !== -1) base = base.substring(slash + 1);
    var dot = base.lastIndexOf(".");
    if (dot <= 0 || dot === base.length - 1) return "";
    return base.substring(dot + 1).toLowerCase();
}

function isDocx(filePath) {
    return getExtension(filePath) === "docx";
}

function isImportable(filePath) {
    var ext = getExtension(filePath);
    return ext === "md" || ext === "txt" || ext === "docx";
}

// Separa un array de URLs en notas normales (.md/.txt) y documentos .docx
function partitionDroppedUrls(urls) {
    var normal = [];
    var docx = [];
    var list = urls || [];
    for (var i = 0; i < list.length; i++) {
        var raw = (list[i] && list[i].toString) ? list[i].toString() : String(list[i]);
        var local = decodeDropUrl(raw);
        if (!local) continue;
        var ext = getExtension(local);
        if (ext === "docx") {
            docx.push({ url: list[i], localPath: local });
        } else if (ext === "md" || ext === "txt") {
            normal.push(list[i]);
        }
    }
    return { normalUrls: normal, docxItems: docx };
}

function baseName(filePath) {
    if (!filePath || typeof filePath !== "string") return "";
    var slash = Math.max(filePath.lastIndexOf("/"), filePath.lastIndexOf("\\"));
    return slash !== -1 ? filePath.substring(slash + 1) : filePath;
}

// ¿La ruta ya está dentro de la carpeta de notas (o subcarpeta)?
function isInsideDir(filePath, dir) {
    if (!filePath || !dir) return false;
    var d = dir;
    while (d.length > 1 && (d.endsWith("/"))) d = d.substring(0, d.length - 1);
    return filePath === d || filePath.startsWith(d + "/");
}

// Nombre único estilo "nombre (2).md" sin pisar nada existente.
// existingLower: array de nombres existentes en minúsculas. Compara insensitive.
function uniqueFileName(desired, existingLower) {
    if (!desired) return "nota.md";
    var set = {};
    for (var i = 0; i < (existingLower || []).length; i++) set[String(existingLower[i]).toLowerCase()] = true;
    if (!set[String(desired).toLowerCase()]) return desired;
    var dot = desired.lastIndexOf(".");
    var stem = dot !== -1 ? desired.substring(0, dot) : desired;
    var ext = dot !== -1 ? desired.substring(dot) : "";
    var n = 2;
    while (set[(stem + " (" + n + ")" + ext).toLowerCase()]) n++;
    return stem + " (" + n + ")" + ext;
}

// Valida tamaño y tipo antes de importar. Recibe lo que reporta `stat`
// (con LC_ALL=C, %F da "regular file"). Devuelve {ok} o {ok:false, reason}.
function validateImport(fileKind, fileSize, ext) {
    if (fileKind !== "regular file" && fileKind !== "regular") return { ok: false, reason: "type" };
    if (typeof fileSize !== "number" || !(fileSize >= 0)) return { ok: false, reason: "size" };
    var maxAllowed = (ext === "docx") ? MAX_DOCX_IMPORT_BYTES : MAX_IMPORT_BYTES;
    if (fileSize > maxAllowed) return { ok: false, reason: "size" };
    return { ok: true };
}

// Cambia la extensión conservando el resto ("notas.txt" → "notas.md")
function replaceExtension(fileName, newExt) {
    if (!fileName || typeof fileName !== "string") return "";
    var dot = fileName.lastIndexOf(".");
    var stem = (dot > 0) ? fileName.substring(0, dot) : fileName;
    return stem + "." + newExt;
}

// Resume un lote: [{status}] donde status ∈ copied|moved|already|skipped|error
function summarizeImport(outcomes) {
    var s = { copied: 0, moved: 0, already: 0, skipped: 0, errors: 0, total: 0 };
    for (var i = 0; i < (outcomes || []).length; i++) {
        var st = outcomes[i] ? outcomes[i].status : "error";
        s.total++;
        if (st === "copied") s.copied++;
        else if (st === "moved") s.moved++;
        else if (st === "already") s.already++;
        else if (st === "skipped") s.skipped++;
        else s.errors++;
    }
    return s;
}
