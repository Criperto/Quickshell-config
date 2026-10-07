.pragma library

// History.js — Pila de historial de snapshots para undo/redo a nivel de documento
var MAX_HISTORY = 100;

function createHistory(initialText) {
    return {
        stack: [initialText || ""],
        index: 0
    };
}

function pushState(hist, text) {
    if (!hist || typeof text !== "string") return;
    if (hist.stack[hist.index] === text) return;
    hist.stack = hist.stack.slice(0, hist.index + 1);
    hist.stack.push(text);
    if (hist.stack.length > MAX_HISTORY) {
        hist.stack.shift();
    }
    hist.index = hist.stack.length - 1;
}

function canUndo(hist) {
    return !!(hist && hist.index > 0);
}

function canRedo(hist) {
    return !!(hist && hist.index < hist.stack.length - 1);
}

function undo(hist) {
    if (!canUndo(hist)) return null;
    hist.index--;
    return hist.stack[hist.index];
}

function redo(hist) {
    if (!canRedo(hist)) return null;
    hist.index++;
    return hist.stack[hist.index];
}
