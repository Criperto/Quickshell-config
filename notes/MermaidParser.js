.pragma library

// MermaidParser.js — Parser nativo ligero para sintaxis estándar de Mermaid
// Soporta Fase 1: flowchart/graph, sequenceDiagram, pie, stateDiagram-v2
// Detecta con elegancia formatos Fase 2/3 devolviendo { supported: false }

function _stripFences(src) {
    if (!src || typeof src !== "string") return "";
    var lines = src.split(/\r?\n/);
    if (lines.length >= 2 && /^[ \t]*(`{3,}|~{3,})/.test(lines[0])) {
        lines.shift();
        if (lines.length > 0 && /^[ \t]*(`{3,}|~{3,})[ \t]*$/.test(lines[lines.length - 1])) {
            lines.pop();
        }
    }
    return lines.join("\n");
}

function detect(src) {
    if (!src || typeof src !== "string") return { type: "unknown", supported: false };
    var unfenced = _stripFences(src);
    var cleaned = _cleanDirectivesAndComments(unfenced).trim();
    if (cleaned === "") return { type: "empty", supported: true };

    var firstLine = cleaned.split("\n")[0].trim();

    // 1. Flowchart / Graph
    if (/^(flowchart|graph)\b/i.test(firstLine)) {
        return { type: "flowchart", supported: true };
    }
    // 2. Sequence Diagram
    if (/^sequenceDiagram\b/i.test(firstLine)) {
        return { type: "sequenceDiagram", supported: true };
    }
    // 3. Pie Chart
    if (/^pie\b/i.test(firstLine)) {
        return { type: "pie", supported: true };
    }
    // 4. State Diagram
    if (/^stateDiagram(-v2)?\b/i.test(firstLine)) {
        return { type: "stateDiagram", supported: true };
    }

    // Fase 2 & 3: detectados como no soportados aún para fallback con aviso
    if (/^classDiagram(-v2)?\b/i.test(firstLine)) return { type: "classDiagram", supported: false, phase: 2 };
    if (/^erDiagram\b/i.test(firstLine)) return { type: "erDiagram", supported: false, phase: 2 };
    if (/^gantt\b/i.test(firstLine)) return { type: "gantt", supported: false, phase: 2 };
    if (/^mindmap\b/i.test(firstLine)) return { type: "mindmap", supported: false, phase: 2 };
    if (/^timeline\b/i.test(firstLine)) return { type: "timeline", supported: false, phase: 2 };
    if (/^gitGraph\b/i.test(firstLine)) return { type: "gitGraph", supported: false, phase: 3 };
    if (/^quadrantChart\b/i.test(firstLine)) return { type: "quadrantChart", supported: false, phase: 3 };
    if (/^journey\b/i.test(firstLine)) return { type: "journey", supported: false, phase: 3 };
    if (/^xychart-beta\b/i.test(firstLine)) return { type: "xychart", supported: false, phase: 3 };

    return { type: "unknown", supported: false };
}

function parse(src) {
    if (!src || typeof src !== "string") {
        return { ok: false, type: "empty", error: { line: 1, msg: "Diagrama vacío" } };
    }

    src = _stripFences(src);

    // Extraer título de frontmatter YAML (--- title: ... ---) si existe
    var title = "";
    var content = src;
    var fmMatch = src.match(/^[ \t]*---\r?\n([\s\S]*?)\r?\n---[ \t]*\r?\n?/);
    if (fmMatch) {
        var fmBody = fmMatch[1];
        var titleMatch = fmBody.match(/^[ \t]*title:[ \t]*(.+)$/m);
        if (titleMatch) title = titleMatch[1].trim().replace(/^["']|["']$/g, "");
        content = src.substring(fmMatch[0].length);
    }

    var d = detect(content);
    if (!d.supported) {
        return {
            ok: false,
            type: d.type,
            unsupported: true,
            phase: d.phase || 0,
            error: { line: 1, msg: "Tipo de diagrama no soportado en esta versión: " + d.type }
        };
    }

    var lines = _splitLines(content);

    try {
        switch (d.type) {
            case "flowchart":
                return _parseFlowchart(content, lines, title);
            case "sequenceDiagram":
                return _parseSequence(content, lines, title);
            case "pie":
                return _parsePie(content, lines, title);
            case "stateDiagram":
                return _parseState(content, lines, title);
            case "empty":
                return { ok: true, type: "empty", ast: { title: title, empty: true } };
            default:
                return { ok: false, type: "unknown", error: { line: 1, msg: "Diagrama no reconocido" } };
        }
    } catch (e) {
        return { ok: false, type: d.type, error: { line: 1, msg: e.message || "Error al parsear diagrama" } };
    }
}

// ── Sanitización y utilidades de texto ────────────────────────────────────────

function _cleanDirectivesAndComments(src) {
    return src
        .replace(/^[ \t]*%%[\s\S]*?$/gm, "") // comentarios de línea %%
        .replace(/^[ \t]*---\r?\n[\s\S]*?\r?\n---[ \t]*\r?\n?/g, ""); // frontmatter
}

function _splitLines(src) {
    var rawLines = src.split(/\r?\n/);
    var res = [];
    for (var i = 0; i < rawLines.length; i++) {
        var l = rawLines[i];
        var c = l.replace(/%%.*$/, "").trim(); // Quitar comentarios
        if (c.length > 0) {
            res.push({ text: c, orig: l, lineNum: i + 1 });
        }
    }
    return res;
}

function sanitizeLabel(text) {
    if (!text || typeof text !== "string") return "";
    var s = text.trim();
    // Quitar comillas envolventes si las tiene
    if ((s.startsWith('"') && s.endsWith('"')) || (s.startsWith("'") && s.endsWith("'"))) {
        s = s.substring(1, s.length - 1);
    }
    // Entidades HTML comunes de Mermaid
    s = s.replace(/#quot;/gi, '"')
         .replace(/&quot;/gi, '"')
         .replace(/&lt;/gi, '<')
         .replace(/&gt;/gi, '>')
         .replace(/&amp;/gi, '&')
         .replace(/#38;/gi, '&')
         .replace(/#9829;/gi, '♥');

    // Saltos de línea HTML y escapados
    s = s.replace(/<br\s*\/?>/gi, "\n")
         .replace(/\\n/g, "\n");

    // Eliminar etiquetas script/style y atributos peligrosos
    s = s.replace(/<\/?(script|style|iframe|object|embed)[^>]*>/gi, "");
    s = s.replace(/\s*on\w+\s*=\s*(["'][^"']*["']|[^\s>]+)/gi, "");

    return s;
}

// ── PARSER 1: Flowchart / Graph ─────────────────────────────────────────────

function _parseFlowchart(raw, lines, title) {
    if (lines.length === 0) {
        return { ok: false, type: "flowchart", error: { line: 1, msg: "Diagrama de flujo vacío" } };
    }

    var header = lines[0].text;
    var dirMatch = header.match(/^(?:flowchart|graph)[ \t]+(TB|TD|BT|LR|RL)\b/i);
    var direction = dirMatch ? dirMatch[1].toUpperCase() : "TD";
    if (direction === "TB") direction = "TD";

    var nodes = {};        // id -> { id, label, shape, classNames, style }
    var edges = [];        // [{ from, to, type, label, style, strokeDash }]
    var subgraphs = [];    // [{ id, title, nodeIds: [] }]
    var currentSub = null;
    var classes = {};      // name -> style object
    var lineIndex = 1;

    for (var i = 1; i < lines.length; i++) {
        var lineObj = lines[i];
        var line = lineObj.text;
        lineIndex = lineObj.lineNum;

        // Subgraph start: subgraph id [title], subgraph id[title] o subgraph title
        var subStart = line.match(/^subgraph[ \t]+([a-zA-Z0-9_-]+)[ \t]*(?:\[(.*)\])?[ \t]*$/i);
        if (subStart && subStart[1]) {
            var subId = subStart[1];
            var subTitle = subStart[2] ? subStart[2].trim() : subId;
            var newSub = { id: subId, title: sanitizeLabel(subTitle), nodeIds: [] };
            subgraphs.push(newSub);
            currentSub = newSub;
            continue;
        }
        var subStartFallback = line.match(/^subgraph[ \t]+(?:"([^"]+)"|'([^']+)'|([^[\]\r\n]+))[ \t]*$/i);
        if (subStartFallback) {
            var rawTitle = subStartFallback[1] || subStartFallback[2] || subStartFallback[3] || ("sub_" + subgraphs.length);
            rawTitle = rawTitle.trim();
            var fallbackId = rawTitle.replace(/[^a-zA-Z0-9_-]/g, "_").toLowerCase();
            var newSub2 = { id: fallbackId, title: sanitizeLabel(rawTitle), nodeIds: [] };
            subgraphs.push(newSub2);
            currentSub = newSub2;
            continue;
        }

        // Subgraph end
        if (/^end\b/i.test(line)) {
            currentSub = null;
            continue;
        }

        // classDef
        var classDefMatch = line.match(/^classDef[ \t]+([a-zA-Z0-9_-]+)[ \t]+(.*)$/i);
        if (classDefMatch) {
            classes[classDefMatch[1]] = _parseStyleString(classDefMatch[2]);
            continue;
        }

        // class aplicador: class A,B className
        var classApplyMatch = line.match(/^class[ \t]+([a-zA-Z0-9_,-]+)[ \t]+([a-zA-Z0-9_-]+)$/i);
        if (classApplyMatch) {
            var targetIds = classApplyMatch[1].split(",");
            var cName = classApplyMatch[2];
            for (var cIdx = 0; cIdx < targetIds.length; cIdx++) {
                var tid = targetIds[cIdx].trim();
                _ensureNode(nodes, tid, currentSub);
                nodes[tid].classNames.push(cName);
            }
            continue;
        }

        // style individual: style A fill:#f9f,stroke:#333
        var styleMatch = line.match(/^style[ \t]+([a-zA-Z0-9_-]+)[ \t]+(.*)$/i);
        if (styleMatch) {
            var sId = styleMatch[1];
            _ensureNode(nodes, sId, currentSub);
            var parsedSt = _parseStyleString(styleMatch[2]);
            Object.assign(nodes[sId].style, parsedSt);
            continue;
        }

        // linkStyle: linkStyle 0 stroke:#ff3
        var linkStyleMatch = line.match(/^linkStyle[ \t]+(\d+)[ \t]+(.*)$/i);
        if (linkStyleMatch) {
            var edgeIdx = parseInt(linkStyleMatch[1], 10);
            if (edgeIdx >= 0 && edgeIdx < edges.length) {
                Object.assign(edges[edgeIdx].style, _parseStyleString(linkStyleMatch[2]));
            }
            continue;
        }

        // Procesar declaraciones de nodos y conexiones en la línea
        _parseFlowchartStatement(line, nodes, edges, currentSub, classes);
    }

    return {
        ok: true,
        type: "flowchart",
        ast: {
            title: title,
            direction: direction,
            nodes: nodes,
            edges: edges,
            subgraphs: subgraphs,
            classes: classes
        }
    };
}

function _parseStyleString(str) {
    var res = {};
    if (!str) return res;
    var parts = str.split(",");
    for (var i = 0; i < parts.length; i++) {
        var p = parts[i].split(":");
        if (p.length === 2) {
            var k = p[0].trim().toLowerCase();
            var v = p[1].trim();
            res[k] = v;
        }
    }
    return res;
}

function _ensureNode(nodes, id, currentSub) {
    if (!nodes[id]) {
        nodes[id] = {
            id: id,
            label: id,
            shape: "rect",
            classNames: [],
            style: {}
        };
        if (currentSub && currentSub.nodeIds.indexOf(id) === -1) {
            currentSub.nodeIds.push(id);
        }
    }
}

// Tokenizador de statement en flowchart: A["label"] -->|txt| B & C
function _parseFlowchartStatement(line, nodes, edges, currentSub, classes) {
    // Regex para operadores de flecha Mermaid, con posible etiqueta pipe |texto|
    // Orden prioritario: expresiones con etiqueta inline primero, seguidas de flechas compuestas y simples
    var edgeRegex = /(--[ \t]*[^\->\s|].*?[ \t]*-->|==[ \t]*[^\=>\s|].*?[ \t]*==>|-\.[ \t]*[^\.\s|].*?[ \t]*\.->|--[ \t]*[^\->\s|].*?[ \t]*---|==[ \t]*[^\=>\s|].*?[ \t]*===|-\.[ \t]*[^\.\s|].*?[ \t]*\.-\.|<-->|o--o|x--x|--o|--x|==+>|==+|-\.->|-\.-+|--+>|--+)(?:\|([^|]+)\|)?/g;

    var parts = [];
    var lastIdx = 0;
    var match;
    var edgeTokens = [];

    while ((match = edgeRegex.exec(line)) !== null) {
        var before = line.substring(lastIdx, match.index).trim();
        if (before) parts.push(before);
        edgeTokens.push({
            arrow: match[1],
            pipeLabel: match[2] || ""
        });
        lastIdx = edgeRegex.lastIndex;
    }
    var remaining = line.substring(lastIdx).trim();
    if (remaining) parts.push(remaining);

    // Si no hay flechas, es solo declaración de nodo o nodos separados por &
    if (edgeTokens.length === 0) {
        if (parts.length > 0) {
            _parseNodeSegment(parts[0], nodes, currentSub, classes);
        }
        return;
    }

    // Si hay flechas encadenadas: P0 E0 P1 E1 P2 ...
    for (var i = 0; i < edgeTokens.length; i++) {
        var fromSeg = parts[i];
        var toSeg = parts[i + 1];
        var edgeToken = edgeTokens[i];

        if (!fromSeg || !toSeg) continue;

        var fromNodes = _parseNodeSegment(fromSeg, nodes, currentSub, classes);
        var toNodes = _parseNodeSegment(toSeg, nodes, currentSub, classes);
        var edgeInfo = _extractEdgeInfo(edgeToken.arrow);
        if (edgeToken.pipeLabel) {
            edgeInfo.label = sanitizeLabel(edgeToken.pipeLabel);
        }

        // Múltiples nodos: A & B --> C & D
        for (var f = 0; f < fromNodes.length; f++) {
            for (var t = 0; t < toNodes.length; t++) {
                edges.push({
                    from: fromNodes[f].id,
                    to: toNodes[t].id,
                    type: edgeInfo.type,
                    label: edgeInfo.label,
                    style: {},
                    strokeDash: edgeInfo.strokeDash,
                    thick: edgeInfo.thick
                });
            }
        }
    }
}

function _extractEdgeInfo(edgeStr) {
    var label = "";
    var type = "arrow"; // arrow | open | circle | cross | double_arrow
    var strokeDash = false;
    var thick = false;

    // Detectar etiqueta inline: -- texto -->, == texto ==>, -. texto .->
    var inlineLbl = edgeStr.match(/^(?:--|-\.|\=\=)[ \t]*(.+?)[ \t]*(?:-->|\.->|==>|---|===|-\.-)$/);
    if (inlineLbl) {
        label = sanitizeLabel(inlineLbl[1]);
    }

    if (edgeStr.indexOf("-.") !== -1) strokeDash = true;
    if (edgeStr.indexOf("==") !== -1) thick = true;

    if (edgeStr.indexOf("<-->") !== -1 || edgeStr.indexOf("o--o") !== -1 || edgeStr.indexOf("x--x") !== -1) {
        type = "bidirectional";
    } else if (edgeStr.indexOf("--o") !== -1) {
        type = "circle";
    } else if (edgeStr.indexOf("--x") !== -1) {
        type = "cross";
    } else if (edgeStr.endsWith(">")) {
        type = "arrow";
    } else {
        type = "open";
    }

    return {
        type: type,
        label: label,
        strokeDash: strokeDash,
        thick: thick
    };
}

function _splitAmpersand(seg) {
    var parts = [];
    var cur = "";
    var inQuotes = false;
    var bracketDepth = 0;
    for (var i = 0; i < seg.length; i++) {
        var ch = seg[i];
        if (ch === '"' && (i === 0 || seg[i - 1] !== '\\')) {
            inQuotes = !inQuotes;
        } else if (!inQuotes) {
            if (ch === '[' || ch === '(' || ch === '{') bracketDepth++;
            else if (ch === ']' || ch === ')' || ch === '}') bracketDepth--;
            else if (ch === '&' && bracketDepth === 0) {
                parts.push(cur.trim());
                cur = "";
                continue;
            }
        }
        cur += ch;
    }
    if (cur.trim()) parts.push(cur.trim());
    return parts;
}

// Parsea un segmento de nodos: A["Hola"] & B(("Mundo")):::myClass
function _parseNodeSegment(seg, nodes, currentSub, classes) {
    var rawItems = _splitAmpersand(seg);
    var res = [];

    for (var i = 0; i < rawItems.length; i++) {
        var itemStr = rawItems[i].trim();
        if (!itemStr) continue;

        // Separar posible clase adjunta: id:::className
        var classPart = "";
        var colCol = itemStr.indexOf(":::");
        if (colCol !== -1) {
            classPart = itemStr.substring(colCol + 3).trim();
            itemStr = itemStr.substring(0, colCol).trim();
        }

        // Sintaxis v11+: id@{ shape: rect, label: "hola" }
        var v11Match = itemStr.match(/^([a-zA-Z0-9_-]+)@\{[\s\S]*\}$/);
        if (v11Match) {
            var nId = v11Match[1];
            var shapeM = itemStr.match(/shape:\s*([a-zA-Z0-9_-]+)/);
            var labelM = itemStr.match(/label:\s*["']([^"']*)["']/);
            var nodeObj = {
                id: nId,
                label: labelM ? sanitizeLabel(labelM[1]) : nId,
                shape: shapeM ? shapeM[1].toLowerCase() : "rect",
                classNames: classPart ? [classPart] : [],
                style: {}
            };
            nodes[nId] = nodeObj;
            if (currentSub && currentSub.nodeIds.indexOf(nId) === -1) currentSub.nodeIds.push(nId);
            res.push(nodeObj);
            continue;
        }

        // Detección de formas clásicas con delimitadores
        var parsed = _parseNodeShape(itemStr);
        if (parsed) {
            if (classPart) parsed.classNames.push(classPart);
            nodes[parsed.id] = parsed;
            if (currentSub && currentSub.nodeIds.indexOf(parsed.id) === -1) currentSub.nodeIds.push(parsed.id);
            res.push(parsed);
        } else {
            // Nodo simple sin delimitadores: A
            var simpleId = itemStr;
            _ensureNode(nodes, simpleId, currentSub);
            if (classPart) nodes[simpleId].classNames.push(classPart);
            res.push(nodes[simpleId]);
        }
    }
    return res;
}

function _parseNodeShape(str) {
    var m;
    // Doble círculo: A(((label)))
    if ((m = str.match(/^([a-zA-Z0-9_-]+)\(\(\(([\s\S]*?)\)\)\)$/))) {
        return { id: m[1], label: sanitizeLabel(m[2]), shape: "doublecircle", classNames: [], style: {} };
    }
    // Subrutina: A[[label]]
    if ((m = str.match(/^([a-zA-Z0-9_-]+)\[\[([\s\S]*?)\]\]$/))) {
        return { id: m[1], label: sanitizeLabel(m[2]), shape: "subroutine", classNames: [], style: {} };
    }
    // Cilindro: A[(label)]
    if ((m = str.match(/^([a-zA-Z0-9_-]+)\[\(([\s\S]*?)\)\]$/))) {
        return { id: m[1], label: sanitizeLabel(m[2]), shape: "cylinder", classNames: [], style: {} };
    }
    // Estadio: A([label])
    if ((m = str.match(/^([a-zA-Z0-9_-]+)\(\[([\s\S]*?)\]\)$/))) {
        return { id: m[1], label: sanitizeLabel(m[2]), shape: "stadium", classNames: [], style: {} };
    }
    // Círculo: A((label))
    if ((m = str.match(/^([a-zA-Z0-9_-]+)\(\(([\s\S]*?)\)\)$/))) {
        return { id: m[1], label: sanitizeLabel(m[2]), shape: "circle", classNames: [], style: {} };
    }
    // Hexágono: A{{label}}
    if ((m = str.match(/^([a-zA-Z0-9_-]+)\{\{([\s\S]*?)\}\}$/))) {
        return { id: m[1], label: sanitizeLabel(m[2]), shape: "hexagon", classNames: [], style: {} };
    }
    // Rombo / Decisión: A{label}
    if ((m = str.match(/^([a-zA-Z0-9_-]+)\{([\s\S]*?)\}$/))) {
        return { id: m[1], label: sanitizeLabel(m[2]), shape: "diamond", classNames: [], style: {} };
    }
    // Paralelogramo: A[/label/] o A[\label\]
    if ((m = str.match(/^([a-zA-Z0-9_-]+)\[\/([\s\S]*?)\/\]$/))) {
        return { id: m[1], label: sanitizeLabel(m[2]), shape: "parallelogram", classNames: [], style: {} };
    }
    if ((m = str.match(/^([a-zA-Z0-9_-]+)\[\\([\s\S]*?)\\\]$/))) {
        return { id: m[1], label: sanitizeLabel(m[2]), shape: "parallelogram_alt", classNames: [], style: {} };
    }
    // Trapecio: A[/label\] o A[\label/]
    if ((m = str.match(/^([a-zA-Z0-9_-]+)\[\/([\s\S]*?)\\\]$/))) {
        return { id: m[1], label: sanitizeLabel(m[2]), shape: "trapezoid", classNames: [], style: {} };
    }
    if ((m = str.match(/^([a-zA-Z0-9_-]+)\[\\([\s\S]*?)\/\]$/))) {
        return { id: m[1], label: sanitizeLabel(m[2]), shape: "trapezoid_alt", classNames: [], style: {} };
    }
    // Asimétrico: A>label]
    if ((m = str.match(/^([a-zA-Z0-9_-]+)>([\s\S]*?)\]$/))) {
        return { id: m[1], label: sanitizeLabel(m[2]), shape: "asym", classNames: [], style: {} };
    }
    // Redondeado: A(label)
    if ((m = str.match(/^([a-zA-Z0-9_-]+)\(([\s\S]*?)\)$/))) {
        return { id: m[1], label: sanitizeLabel(m[2]), shape: "round", classNames: [], style: {} };
    }
    // Rectángulo estándar: A[label]
    if ((m = str.match(/^([a-zA-Z0-9_-]+)\[([\s\S]*?)\]$/))) {
        return { id: m[1], label: sanitizeLabel(m[2]), shape: "rect", classNames: [], style: {} };
    }
    return null;
}

// ── PARSER 2: Sequence Diagram ──────────────────────────────────────────────

function _parseSequence(raw, lines, title) {
    var participants = []; // [{ id, label, isActor }]
    var pMap = {};
    var events = [];       // [{ kind: "message"|"note"|"activate"|"deactivate"|"block_start"|"block_end", ... }]
    var autonumber = false;

    function ensureParticipant(id, label, isActor) {
        if (!pMap[id]) {
            var p = { id: id, label: label || id, isActor: !!isActor };
            participants.push(p);
            pMap[id] = p;
        }
    }

    for (var i = 1; i < lines.length; i++) {
        var line = lines[i].text;

        if (/^autonumber\b/i.test(line)) {
            autonumber = true;
            continue;
        }

        // participant A as Alice o actor A as Alice
        var pMatch = line.match(/^(participant|actor)[ \t]+([a-zA-Z0-9_-]+)(?:[ \t]+as[ \t]+(["']?)(.*?)\3)?$/i);
        if (pMatch) {
            var pType = pMatch[1].toLowerCase();
            var pId = pMatch[2];
            var pLbl = pMatch[4] ? sanitizeLabel(pMatch[4]) : pId;
            ensureParticipant(pId, pLbl, pType === "actor");
            continue;
        }

        // activate A / deactivate A
        var actMatch = line.match(/^(activate|deactivate)[ \t]+([a-zA-Z0-9_-]+)$/i);
        if (actMatch) {
            var aKind = actMatch[1].toLowerCase();
            var aId = actMatch[2];
            ensureParticipant(aId);
            events.push({ kind: aKind, target: aId });
            continue;
        }

        // Note [left of|right of|over] A[,B]: Note text
        var noteMatch = line.match(/^Note[ \t]+(left of|right of|over)[ \t]+([a-zA-Z0-9_,-]+)[ \t]*:[ \t]*(.*)$/i);
        if (noteMatch) {
            var nPos = noteMatch[1].toLowerCase();
            var nTargets = noteMatch[2].split(",").map(function(s) { return s.trim(); });
            for (var nt = 0; nt < nTargets.length; nt++) ensureParticipant(nTargets[nt]);
            events.push({
                kind: "note",
                position: nPos,
                targets: nTargets,
                text: sanitizeLabel(noteMatch[3])
            });
            continue;
        }

        // Bloques de control: loop, alt, else, opt, par, and, critical, end, break
        var blockMatch = line.match(/^(loop|alt|else|opt|par|and|critical|option|break)\b[ \t]*(.*)$/i);
        if (blockMatch) {
            var bType = blockMatch[1].toLowerCase();
            var bLbl = sanitizeLabel(blockMatch[2]);
            events.push({ kind: "control", controlType: bType, label: bLbl });
            continue;
        }
        if (/^end\b/i.test(line)) {
            events.push({ kind: "control", controlType: "end", label: "" });
            continue;
        }

        // Mensajes: A->>+B: Hola o A-->>-B: Chau
        // Flechas soportadas: ->>, -->>, ->, -->, -x, --x, -), --)
        var msgMatch = line.match(/^([a-zA-Z0-9_]+)[ \t]*(-->>|->>|-->|->|--x|-x|--\)|-\))[ \t]*([+-]?)([a-zA-Z0-9_]+)[ \t]*:[ \t]*(.*)$/);
        if (msgMatch) {
            var from = msgMatch[1];
            var arrow = msgMatch[2];
            var modifier = msgMatch[3]; // + activa, - desactiva
            var to = msgMatch[4];
            var msgText = sanitizeLabel(msgMatch[5]);

            ensureParticipant(from);
            ensureParticipant(to);

            var isDotted = arrow.indexOf("--") !== -1;
            var arrowKind = "arrow";
            if (arrow.indexOf("x") !== -1) arrowKind = "cross";
            else if (arrow.indexOf(")") !== -1) arrowKind = "open";

            events.push({
                kind: "message",
                from: from,
                to: to,
                arrow: arrowKind,
                dotted: isDotted,
                text: msgText,
                modifier: modifier
            });
            continue;
        }
    }

    return {
        ok: true,
        type: "sequenceDiagram",
        ast: {
            title: title,
            autonumber: autonumber,
            participants: participants,
            events: events
        }
    };
}

// ── PARSER 3: Pie Chart ─────────────────────────────────────────────────────

function _parsePie(raw, lines, title) {
    var showData = false;
    var pieTitle = title;
    var slices = []; // [{ label, value }]
    var total = 0;

    for (var i = 0; i < lines.length; i++) {
        var line = lines[i].text;
        if (i === 0) {
            if (/showData\b/i.test(line)) showData = true;
            var tMatch = line.match(/title[ \t]+(["']?)(.*?)\1$/i);
            if (tMatch && !pieTitle) pieTitle = sanitizeLabel(tMatch[2]);
            continue;
        }

        // Título en línea separada
        var titleLine = line.match(/^title[ \t]+(["']?)(.*?)\1$/i);
        if (titleLine) {
            pieTitle = sanitizeLabel(titleLine[2]);
            continue;
        }

        // Slice: "Etiqueta" : 45.5 o Etiqueta : 45.5
        var sliceMatch = line.match(/^(?:["'](.*?)["']|([^:]+?))[ \t]*:[ \t]*([0-9]+(?:\.[0-9]+)?)$/);
        if (sliceMatch) {
            var lbl = sanitizeLabel(sliceMatch[1] || sliceMatch[2]);
            var val = parseFloat(sliceMatch[3]);
            if (!isNaN(val) && val > 0) {
                slices.push({ label: lbl, value: val });
                total += val;
            }
        }
    }

    return {
        ok: true,
        type: "pie",
        ast: {
            title: pieTitle,
            showData: showData,
            slices: slices,
            total: total
        }
    };
}

// ── PARSER 4: State Diagram (stateDiagram / stateDiagram-v2) ─────────────────

function _parseState(raw, lines, title) {
    var states = {};      // id -> { id, label, isStart, isEnd, isComposite, isChoice, isFork, isJoin }
    var transitions = []; // [{ from, to, label }]
    var notes = [];

    function ensureState(id, label) {
        if (!states[id]) {
            states[id] = {
                id: id,
                label: label || id,
                isStart: id === "[*]",
                isEnd: false,
                isChoice: false,
                isFork: false,
                isJoin: false
            };
        }
    }

    for (var i = 1; i < lines.length; i++) {
        var line = lines[i].text;

        // state "Desc" as id
        var asMatch = line.match(/^state[ \t]+["'](.*?)["'][ \t]+as[ \t]+([a-zA-Z0-9_*-]+)$/i);
        if (asMatch) {
            ensureState(asMatch[2], sanitizeLabel(asMatch[1]));
            continue;
        }

        // id: Desc
        var colonMatch = line.match(/^([a-zA-Z0-9_*-]+)[ \t]*:[ \t]*(.*)$/);
        if (colonMatch && line.indexOf("-->") === -1) {
            ensureState(colonMatch[1], sanitizeLabel(colonMatch[2]));
            continue;
        }

        // <<choice>>, <<fork>>, <<join>>
        var stereoMatch = line.match(/^state[ \t]+([a-zA-Z0-9_*-]+)[ \t]+<<(choice|fork|join)>>$/i);
        if (stereoMatch) {
            var stId = stereoMatch[1];
            var kind = stereoMatch[2].toLowerCase();
            ensureState(stId);
            if (kind === "choice") states[stId].isChoice = true;
            if (kind === "fork") states[stId].isFork = true;
            if (kind === "join") states[stId].isJoin = true;
            continue;
        }

        // Transición: A --> B: label o [*] --> A
        var transMatch = line.match(/^([a-zA-Z0-9_*-]+|\[\*\])[ \t]*-->[ \t]*([a-zA-Z0-9_*-]+|\[\*\])(?:[ \t]*:[ \t]*(.*))?$/);
        if (transMatch) {
            var from = transMatch[1];
            var to = transMatch[2];
            var lbl = transMatch[3] ? sanitizeLabel(transMatch[3]) : "";

            var actualFrom = from;
            var actualTo = to;

            // Manejo de [*] como inicio y fin
            if (from === "[*]") {
                actualFrom = "start_" + transitions.length;
                states[actualFrom] = { id: actualFrom, label: "", isStart: true };
            }
            if (to === "[*]") {
                actualTo = "end_" + transitions.length;
                states[actualTo] = { id: actualTo, label: "", isEnd: true };
            }

            ensureState(actualFrom);
            ensureState(actualTo);

            transitions.push({
                from: actualFrom,
                to: actualTo,
                label: lbl
            });
            continue;
        }
    }

    return {
        ok: true,
        type: "stateDiagram",
        ast: {
            title: title,
            states: states,
            transitions: transitions
        }
    };
}
