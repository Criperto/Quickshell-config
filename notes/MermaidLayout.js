.pragma library

// MermaidLayout.js — Motor de layout geométrico nativo para diagramas Mermaid
// Recibe un AST y una función measure(text, fontPx) -> { width, height }
// Produce un objeto de geometría pura listo para renderizar sin lógica de dibujo

function layout(parsed, measureFn, options) {
    if (!parsed || !parsed.ok || !parsed.ast) {
        return { ok: false, error: parsed ? parsed.error : { msg: "AST inválido" } };
    }

    var opts = options || {};
    var maxW = opts.maxWidth || 800;
    var baseFontPx = opts.fontSize || 13;
    var mFn = typeof measureFn === "function" ? measureFn : function(t) {
        var lines = (t || "").split("\n");
        var maxL = 0;
        for (var i = 0; i < lines.length; i++) if (lines[i].length > maxL) maxL = lines[i].length;
        return { width: Math.max(30, maxL * baseFontPx * 0.6), height: lines.length * (baseFontPx * 1.35) };
    };

    switch (parsed.type) {
        case "flowchart":
            return _layoutFlowchart(parsed.ast, mFn, opts);
        case "sequenceDiagram":
            return _layoutSequence(parsed.ast, mFn, opts);
        case "pie":
            return _layoutPie(parsed.ast, mFn, opts);
        case "stateDiagram":
            return _layoutState(parsed.ast, mFn, opts);
        case "empty":
            return { ok: true, width: 200, height: 60, empty: true };
        default:
            return { ok: false, error: { msg: "Tipo no soportado: " + parsed.type } };
    }
}

// ── 1. FLOWCHART LAYOUT (Sugiyama simplificado) ─────────────────────────────

function _layoutFlowchart(ast, measure, opts) {
    var rawNodes = ast.nodes || {};
    var rawEdges = ast.edges || [];
    var dir = ast.direction || "TD";
    var isHorizontal = (dir === "LR" || dir === "RL");
    var isReverse = (dir === "BT" || dir === "RL");
    var baseFontPx = (opts && opts.fontSize) ? opts.fontSize : 13;

    var nodeIds = Object.keys(rawNodes);
    if (nodeIds.length > 300 || rawEdges.length > 800) {
        return { ok: false, error: { msg: "Diagrama excede el límite máximo (300 nodos / 800 aristas)" } };
    }

    // A. Medir dimensiones de cada nodo
    var nodes = {};
    var padX = 36;
    var padY = 20;

    for (var i = 0; i < nodeIds.length; i++) {
        var id = nodeIds[i];
        var n = rawNodes[id];
        var textDim = measure(n.label || id, baseFontPx);
        if (n.shape === "start") {
            nodes[id] = Object.assign({}, n, { w: 22, h: 22, labelDim: { width: 0, height: 0 } });
        } else if (n.shape === "end") {
            nodes[id] = Object.assign({}, n, { w: 24, h: 24, labelDim: { width: 0, height: 0 } });
        } else if (n.shape === "circle" || n.shape === "doublecircle") {
            var d = Math.max(textDim.width, textDim.height) + 32;
            nodes[id] = Object.assign({}, n, { w: d, h: d, labelDim: textDim });
        } else if (n.shape === "diamond") {
            var dw = Math.max(88, textDim.width * 1.5 + 40);
            var dh = Math.max(52, textDim.height * 1.5 + 28);
            nodes[id] = Object.assign({}, n, { w: dw, h: dh, labelDim: textDim });
        } else if (n.shape === "cylinder") {
            nodes[id] = Object.assign({}, n, {
                w: Math.max(84, textDim.width + padX + 8),
                h: Math.max(50, textDim.height + padY + 14),
                labelDim: textDim
            });
        } else {
            nodes[id] = Object.assign({}, n, {
                w: Math.max(76, textDim.width + padX),
                h: Math.max(42, textDim.height + padY),
                labelDim: textDim
            });
        }
    }

    // B. Construir grafo de adyacencias
    var adj = {};
    var inDegree = {};
    for (var ni = 0; ni < nodeIds.length; ni++) {
        adj[nodeIds[ni]] = [];
        inDegree[nodeIds[ni]] = 0;
    }
    for (var ei = 0; ei < rawEdges.length; ei++) {
        var edge = rawEdges[ei];
        if (adj[edge.from] && adj[edge.to]) {
            adj[edge.from].push(edge.to);
            inDegree[edge.to] = (inDegree[edge.to] || 0) + 1;
        }
    }

    // C. Detección y rotura de ciclos (DFS Coloring: 0=blanco, 1=gris, 2=negro)
    var color = {};
    for (var ci = 0; ci < nodeIds.length; ci++) color[nodeIds[ci]] = 0;
    var treeEdges = [];
    var backEdges = [];
    function dfs(u) {
        color[u] = 1;
        var neighbors = adj[u] || [];
        for (var vi = 0; vi < neighbors.length; vi++) {
            var v = neighbors[vi];
            if (color[v] === 1) {
                backEdges.push({ from: u, to: v });
            } else if (color[v] === 0) {
                treeEdges.push({ from: u, to: v });
                dfs(v);
            }
        }
        color[u] = 2;
    }
    for (var di = 0; di < nodeIds.length; di++) {
        if (color[nodeIds[di]] === 0) dfs(nodeIds[di]);
    }

    // D. Asignación de capas (Longest path en DAG)
    var layerOf = {};
    var sorted = _topologicalSort(nodeIds, treeEdges);
    for (var si = 0; si < sorted.length; si++) {
        var uNode = sorted[si];
        if (layerOf[uNode] === undefined) layerOf[uNode] = 0;
        var targets = adj[uNode] || [];
        for (var ti = 0; ti < targets.length; ti++) {
            var vNode = targets[ti];
            var isBack = false;
            for (var bi = 0; bi < backEdges.length; bi++) {
                if (backEdges[bi].from === uNode && backEdges[bi].to === vNode) {
                    isBack = true; break;
                }
            }
            if (!isBack) {
                layerOf[vNode] = Math.max(layerOf[vNode] || 0, layerOf[uNode] + 1);
            }
        }
    }

    // Asegurar que estados terminales "end" queden en la última capa
    var maxAssignedLayer = 0;
    for (var lk in layerOf) {
        if (layerOf[lk] > maxAssignedLayer) maxAssignedLayer = layerOf[lk];
    }
    for (var ei2 = 0; ei2 < nodeIds.length; ei2++) {
        var eNodeId = nodeIds[ei2];
        if (rawNodes[eNodeId] && rawNodes[eNodeId].shape === "end") {
            layerOf[eNodeId] = Math.max(layerOf[eNodeId] || 0, maxAssignedLayer);
        }
    }

    // Agrupar nodos por capa
    var layers = [];
    for (var li = 0; li < nodeIds.length; li++) {
        var nId = nodeIds[li];
        var lIdx = layerOf[nId] || 0;
        while (layers.length <= lIdx) layers.push([]);
        layers[lIdx].push(nId);
    }

    // E. Ordenamiento dentro de capas (heurística de baricentro)
    for (var iter = 0; iter < 12; iter++) {
        for (var lay = 1; lay < layers.length; lay++) {
            _barycenterSort(layers[lay], layers[lay - 1], rawEdges, true);
        }
        for (var lay2 = layers.length - 2; lay2 >= 0; lay2--) {
            _barycenterSort(layers[lay2], layers[lay2 + 1], rawEdges, false);
        }
    }

    // F. Medir etiquetas de aristas y asignar coordenadas X e Y
    var edgeLabelDims = [];
    for (var ei = 0; ei < rawEdges.length; ei++) {
        var elbl = rawEdges[ei].label || "";
        edgeLabelDims[ei] = (elbl && elbl.trim() !== "") ? measure(elbl, 11) : { width: 0, height: 0 };
    }

    var baseNodeGap = 44;
    var baseRankGap = 64;
    var currentY = 24;
    var maxLayerW = 0;

    for (var l = 0; l < layers.length; l++) {
        var layerNodes = layers[l];
        var layerH = 0;
        var layerTotalW = 0;

        for (var nIdx = 0; nIdx < layerNodes.length; nIdx++) {
            var item = nodes[layerNodes[nIdx]];
            var nw = isHorizontal ? item.h : item.w;
            var nh = isHorizontal ? item.w : item.h;
            layerTotalW += nw + (nIdx > 0 ? baseNodeGap : 0);
            if (nh > layerH) layerH = nh;
        }
        if (layerTotalW > maxLayerW) maxLayerW = layerTotalW;

        // Posicionar nodos horizontalmente centrados en su capa
        var currentX = 24;
        for (var nIdx2 = 0; nIdx2 < layerNodes.length; nIdx2++) {
            var curItem = nodes[layerNodes[nIdx2]];
            var curW = isHorizontal ? curItem.h : curItem.w;
            var curH = isHorizontal ? curItem.w : curItem.h;

            if (!isHorizontal) {
                curItem.x = currentX;
                curItem.y = currentY + (layerH - curH) / 2;
            } else {
                curItem.x = currentY + (layerH - curH) / 2;
                curItem.y = currentX;
            }
            currentX += curW + baseNodeGap;
        }

        // Espacio hacia la siguiente capa considerando etiquetas de aristas
        var nextLayerGap = baseRankGap;
        if (l < layers.length - 1) {
            for (var rei = 0; rei < rawEdges.length; rei++) {
                var reEdge = rawEdges[rei];
                var fL = layerOf[reEdge.from];
                var tL = layerOf[reEdge.to];
                if ((fL === l && tL === l + 1) || (fL === l + 1 && tL === l)) {
                    var lDim = edgeLabelDims[rei];
                    if (lDim && lDim.height > 0) {
                        if (!isHorizontal) {
                            nextLayerGap = Math.max(nextLayerGap, lDim.height + 38);
                        } else {
                            nextLayerGap = Math.max(nextLayerGap, lDim.width + 38);
                        }
                    }
                }
            }
        }
        currentY += layerH + nextLayerGap;
    }

    // Centrar capas angostas respecto a la más ancha
    for (var l2 = 0; l2 < layers.length; l2++) {
        var lNodes = layers[l2];
        if (lNodes.length === 0) continue;
        var first = nodes[lNodes[0]];
        var last = nodes[lNodes[lNodes.length - 1]];
        var curLayerSpan = (isHorizontal ? (last.y + last.h - first.y) : (last.x + last.w - first.x));
        var shift = Math.max(0, (maxLayerW - curLayerSpan) / 2);
        for (var sIdx = 0; sIdx < lNodes.length; sIdx++) {
            if (!isHorizontal) nodes[lNodes[sIdx]].x += shift;
            else nodes[lNodes[sIdx]].y += shift;
        }
    }

    // G. Ruteo de aristas con curvas cúbicas suaves y canales de bypass para multi-capa
    var layoutEdges = [];
    var multiLayerCounter = 0;
    var incomingMultiCounts = {};

    for (var e = 0; e < rawEdges.length; e++) {
        var origEdge = rawEdges[e];
        var nFrom = nodes[origEdge.from];
        var nTo = nodes[origEdge.to];
        if (!nFrom || !nTo) continue;

        var fromLayer = layerOf[origEdge.from] !== undefined ? layerOf[origEdge.from] : 0;
        var toLayer = layerOf[origEdge.to] !== undefined ? layerOf[origEdge.to] : 0;
        var layerDiff = Math.abs(toLayer - fromLayer);
        var eLabelDim = edgeLabelDims[e] || { width: 0, height: 0 };

        // Caso 1: Arista multi-capa en flujo vertical (!isHorizontal && layerDiff > 1 && hacia adelante)
        // Se rutea por un canal lateral para no atravesar cajas intermedias (ej. A->C, A->D, B->D en 1.3)
        if (!isHorizontal && layerDiff > 1 && toLayer > fromLayer) {
            var minL = fromLayer;
            var maxL = toLayer;
            var maxRight = Math.max(nFrom.x + nFrom.w, nTo.x + nTo.w);
            for (var lk = minL + 1; lk < maxL; lk++) {
                var lNodesArr = layers[lk] || [];
                for (var ln = 0; ln < lNodesArr.length; ln++) {
                    var midNode = nodes[lNodesArr[ln]];
                    if (midNode && midNode.x + midNode.w > maxRight) {
                        maxRight = midNode.x + midNode.w;
                    }
                }
            }

            var corridorX = maxRight + 26 + (multiLayerCounter * 18);
            multiLayerCounter++;

            var incIdx = incomingMultiCounts[origEdge.to] || 0;
            incomingMultiCounts[origEdge.to] = incIdx + 1;
            var targetFraction = Math.min(0.90, 0.68 + (incIdx * 0.12));

            var startPtMulti = { x: nFrom.x + nFrom.w * 0.76, y: nFrom.y + nFrom.h };
            var endPtMulti = { x: nTo.x + nTo.w * targetFraction, y: nTo.y };
            var midYMulti = (startPtMulti.y + endPtMulti.y) / 2;

            // Puntos de control garantizando tangentes puramente verticales en salida y llegada
            var cp1xMulti = startPtMulti.x;
            var cp1yMulti = startPtMulti.y + Math.min(36, (midYMulti - startPtMulti.y) * 0.5);
            var cp2xMulti = corridorX;
            var cp2yMulti = startPtMulti.y + Math.min(54, (midYMulti - startPtMulti.y) * 0.7);

            var cp3xMulti = corridorX;
            var cp3yMulti = endPtMulti.y - Math.min(54, (endPtMulti.y - midYMulti) * 0.7);
            var cp4xMulti = endPtMulti.x;
            var cp4yMulti = endPtMulti.y - Math.min(36, (endPtMulti.y - midYMulti) * 0.5);

            var pathStrMulti = "M " + Math.round(startPtMulti.x) + " " + Math.round(startPtMulti.y) + " " +
                               "C " + Math.round(cp1xMulti) + " " + Math.round(cp1yMulti) + ", " +
                                      Math.round(cp2xMulti) + " " + Math.round(cp2yMulti) + ", " +
                                      Math.round(corridorX) + " " + Math.round(midYMulti) + " " +
                               "C " + Math.round(cp3xMulti) + " " + Math.round(cp3yMulti) + ", " +
                                      Math.round(cp4xMulti) + " " + Math.round(cp4yMulti) + ", " +
                                      Math.round(endPtMulti.x) + " " + Math.round(endPtMulti.y);

            layoutEdges.push({
                path: pathStrMulti,
                from: origEdge.from,
                to: origEdge.to,
                type: origEdge.type,
                strokeDash: origEdge.strokeDash,
                thick: !!origEdge.thick,
                label: origEdge.label,
                labelDim: eLabelDim,
                labelX: corridorX,
                labelY: midYMulti,
                endX: endPtMulti.x,
                endY: endPtMulti.y,
                endAngle: Math.PI / 2,
                corridorX: corridorX
            });
            continue;
        }

        // Caso 2: Aristas estándar (adyacentes o horizontales)
        var fromCenterX = nFrom.x + nFrom.w / 2;
        var fromCenterY = nFrom.y + nFrom.h / 2;
        var toCenterX = nTo.x + nTo.w / 2;
        var toCenterY = nTo.y + nTo.h / 2;

        var angle = Math.atan2(toCenterY - fromCenterY, toCenterX - fromCenterX);
        var startPt = _getBoundaryPoint(nFrom, angle);
        var endPt = _getBoundaryPoint(nTo, angle + Math.PI);

        // Detectar si existe arista inversa entre los mismos dos nodos
        var hasReverse = false;
        for (var re = 0; re < rawEdges.length; re++) {
            if (rawEdges[re].from === origEdge.to && rawEdges[re].to === origEdge.from) {
                hasReverse = true;
                break;
            }
        }

        var isBackEdge = false;
        for (var be = 0; be < backEdges.length; be++) {
            if (backEdges[be].from === origEdge.from && backEdges[be].to === origEdge.to) {
                isBackEdge = true;
                break;
            }
        }

        var curveOffset = 0;
        if (hasReverse) {
            curveOffset = (origEdge.from < origEdge.to) ? 58 : -58;
        } else if (isBackEdge) {
            if (layerDiff > 1) {
                var minLeft = Math.min(nFrom.x, nTo.x);
                var lStart = Math.min(fromLayer, toLayer);
                var lEnd = Math.max(fromLayer, toLayer);
                for (var lk2 = lStart + 1; lk2 < lEnd; lk2++) {
                    var lNodes = layers[lk2] || [];
                    for (var lni = 0; lni < lNodes.length; lni++) {
                        var mnd = nodes[lNodes[lni]];
                        if (mnd && mnd.x < minLeft) minLeft = mnd.x;
                    }
                }
                var clearance = Math.max(88, (nFrom.x - minLeft) + 70 + (eLabelDim.width / 2));
                curveOffset = -clearance;
            } else {
                curveOffset = -54;
            }
        }

        var dx = endPt.x - startPt.x;
        var dy = endPt.y - startPt.y;
        var cp1x, cp1y, cp2x, cp2y;

        if (!isHorizontal) {
            cp1x = startPt.x + curveOffset;
            cp1y = startPt.y + dy * 0.45;
            cp2x = endPt.x + curveOffset;
            cp2y = endPt.y - dy * 0.45;
            if (Math.abs(dy) < 14) {
                var archY = (curveOffset !== 0 ? curveOffset : -36);
                cp1y += archY;
                cp2y += archY;
            }
        } else {
            cp1x = startPt.x + dx * 0.45;
            cp1y = startPt.y + curveOffset;
            cp2x = endPt.x - dx * 0.45;
            cp2y = endPt.y + curveOffset;
            if (Math.abs(dx) < 14) {
                var archX = (curveOffset !== 0 ? curveOffset : 36);
                cp1x += archX;
                cp2x += archX;
            }
        }

        var pathStr = "M " + Math.round(startPt.x) + " " + Math.round(startPt.y) + " " +
                      "C " + Math.round(cp1x) + " " + Math.round(cp1y) + ", " +
                             Math.round(cp2x) + " " + Math.round(cp2y) + ", " +
                             Math.round(endPt.x) + " " + Math.round(endPt.y);

        var midX, midY;
        if (hasReverse) {
            // Evaluar a t=0.33 a lo largo de cada curva: dado que fluyen en sentidos opuestos,
            // una etiqueta queda cerca del nodo superior y la otra cerca del nodo inferior,
            // logrando separación vertical completa sin colisiones.
            var tPos = 0.33;
            var mt = 1 - tPos;
            midX = mt * mt * mt * startPt.x + 3 * mt * mt * tPos * cp1x + 3 * mt * tPos * tPos * cp2x + tPos * tPos * tPos * endPt.x;
            midY = mt * mt * mt * startPt.y + 3 * mt * mt * tPos * cp1y + 3 * mt * tPos * tPos * cp2y + tPos * tPos * tPos * endPt.y;
        } else {
            midX = (startPt.x + endPt.x) / 2 + (isHorizontal ? 0 : curveOffset);
            midY = (startPt.y + endPt.y) / 2 + (isHorizontal ? curveOffset : (Math.abs(dy) < 14 ? -26 : 0));
        }

        layoutEdges.push({
            path: pathStr,
            from: origEdge.from,
            to: origEdge.to,
            type: origEdge.type,
            strokeDash: origEdge.strokeDash,
            thick: !!origEdge.thick,
            label: origEdge.label,
            labelDim: eLabelDim,
            labelX: midX,
            labelY: midY,
            endX: endPt.x,
            endY: endPt.y,
            endAngle: Math.atan2(endPt.y - cp2y, endPt.x - cp2x)
        });
    }

    // Calcular cajas delimitadoras de subgrafos con márgenes generosos
    var subgraphs = [];
    var rawSubs = ast.subgraphs || [];
    for (var s = 0; s < rawSubs.length; s++) {
        var sub = rawSubs[s];
        var sNodeIds = sub.nodeIds || [];
        var sMinX = Infinity, sMinY = Infinity, sMaxX = -Infinity, sMaxY = -Infinity;
        var foundAny = false;
        for (var sn = 0; sn < sNodeIds.length; sn++) {
            var nPos = nodes[sNodeIds[sn]];
            if (nPos) {
                foundAny = true;
                if (nPos.x < sMinX) sMinX = nPos.x;
                if (nPos.y < sMinY) sMinY = nPos.y;
                if (nPos.x + nPos.w > sMaxX) sMaxX = nPos.x + nPos.w;
                if (nPos.y + nPos.h > sMaxY) sMaxY = nPos.y + nPos.h;
            }
        }
        if (foundAny) {
            var padH = 18;
            var padTop = 32;
            var padBottom = 16;
            var subTitle = sub.title || sub.id;
            var titleDim = measure(subTitle);
            var contentW = (sMaxX - sMinX) + padH * 2;
            var minSubW = Math.max(contentW, (titleDim ? titleDim.width : 50) + 44);
            if (minSubW > contentW) {
                var diff = minSubW - contentW;
                sMinX -= diff / 2;
                sMaxX += diff / 2;
            }
            subgraphs.push({
                id: sub.id,
                title: subTitle,
                x: sMinX - padH,
                y: sMinY - padTop,
                w: (sMaxX - sMinX) + padH * 2,
                h: (sMaxY - sMinY) + padTop + padBottom
            });
        }
    }

    // Normalización de coordenadas y límites reales del bounding box abarcando todo el contenido
    var minX = Infinity, minY = Infinity, maxX = -Infinity, maxY = -Infinity;
    for (var k in nodes) {
        var nd = nodes[k];
        if (nd.x < minX) minX = nd.x;
        if (nd.y < minY) minY = nd.y;
        if (nd.x + nd.w > maxX) maxX = nd.x + nd.w;
        if (nd.y + nd.h > maxY) maxY = nd.y + nd.h;
    }
    for (var sIdx = 0; sIdx < subgraphs.length; sIdx++) {
        var sg = subgraphs[sIdx];
        if (sg.x < minX) minX = sg.x;
        if (sg.y < minY) minY = sg.y;
        if (sg.x + sg.w > maxX) maxX = sg.x + sg.w;
        if (sg.y + sg.h > maxY) maxY = sg.y + sg.h;
    }
    for (var eIdx = 0; eIdx < layoutEdges.length; eIdx++) {
        var le = layoutEdges[eIdx];
        if (le.label && le.label.trim() !== "") {
            var lw = (le.labelDim ? le.labelDim.width : 50) + 12;
            var lh = (le.labelDim ? le.labelDim.height : 16) + 6;
            var lx1 = le.labelX - lw / 2;
            var lx2 = le.labelX + lw / 2;
            var ly1 = le.labelY - lh / 2;
            var ly2 = le.labelY + lh / 2;
            if (lx1 < minX) minX = lx1;
            if (ly1 < minY) minY = ly1;
            if (lx2 > maxX) maxX = lx2;
            if (ly2 > maxY) maxY = ly2;
        }
        if (le.corridorX !== undefined) {
            if (le.corridorX - 16 < minX) minX = le.corridorX - 16;
            if (le.corridorX + 16 > maxX) maxX = le.corridorX + 16;
        }
    }

    var targetMargin = 16;
    var shiftX = minX < targetMargin ? (targetMargin - minX) : 0;
    var shiftY = minY < targetMargin ? (targetMargin - minY) : 0;

    if (shiftX !== 0 || shiftY !== 0) {
        for (var k2 in nodes) {
            nodes[k2].x += shiftX;
            nodes[k2].y += shiftY;
        }
        for (var s2 = 0; s2 < subgraphs.length; s2++) {
            subgraphs[s2].x += shiftX;
            subgraphs[s2].y += shiftY;
        }
        for (var e2 = 0; e2 < layoutEdges.length; e2++) {
            var le2 = layoutEdges[e2];
            le2.labelX += shiftX;
            le2.labelY += shiftY;
            le2.endX += shiftX;
            le2.endY += shiftY;
            if (le2.corridorX !== undefined) le2.corridorX += shiftX;
            le2.path = _shiftSvgPath(le2.path, shiftX, shiftY);
        }
        maxX += shiftX;
        maxY += shiftY;
    }

    var totalW = Math.max(180, Math.ceil(maxX + targetMargin));
    var totalH = Math.max(100, Math.ceil(maxY + targetMargin));

    return {
        ok: true,
        type: "flowchart",
        title: ast.title || "",
        width: totalW,
        height: totalH,
        nodes: nodes,
        edges: layoutEdges,
        subgraphs: subgraphs
    };
}

function _topologicalSort(nodeIds, edges) {
    var inDeg = {};
    var adj = {};
    for (var i = 0; i < nodeIds.length; i++) {
        inDeg[nodeIds[i]] = 0;
        adj[nodeIds[i]] = [];
    }
    for (var j = 0; j < edges.length; j++) {
        adj[edges[j].from].push(edges[j].to);
        inDeg[edges[j].to] = (inDeg[edges[j].to] || 0) + 1;
    }
    var q = [];
    for (var k in inDeg) if (inDeg[k] === 0) q.push(k);
    var res = [];
    while (q.length > 0) {
        var u = q.shift();
        res.push(u);
        var nbrs = adj[u] || [];
        for (var n = 0; n < nbrs.length; n++) {
            inDeg[nbrs[n]]--;
            if (inDeg[nbrs[n]] === 0) q.push(nbrs[n]);
        }
    }
    // Si hubo nodos no ordenados por ciclos, agregarlos al final
    for (var x = 0; x < nodeIds.length; x++) {
        if (res.indexOf(nodeIds[x]) === -1) res.push(nodeIds[x]);
    }
    return res;
}

function _barycenterSort(layer, refLayer, edges, isDown) {
    var posMap = {};
    for (var r = 0; r < refLayer.length; r++) posMap[refLayer[r]] = r;

    var weights = {};
    for (var l = 0; l < layer.length; l++) {
        var u = layer[l];
        var sum = 0;
        var count = 0;
        for (var e = 0; e < edges.length; e++) {
            var edge = edges[e];
            var ref = isDown ? edge.from : edge.to;
            var target = isDown ? edge.to : edge.from;
            if (target === u && posMap[ref] !== undefined) {
                sum += posMap[ref];
                count++;
            }
        }
        weights[u] = count > 0 ? (sum / count) : l;
    }
    layer.sort(function(a, b) { return weights[a] - weights[b]; });
}

function _getBoundaryPoint(node, angleRad) {
    var cx = node.x + node.w / 2;
    var cy = node.y + node.h / 2;
    var halfW = node.w / 2;
    var halfH = node.h / 2;
    var cos = Math.cos(angleRad);
    var sin = Math.sin(angleRad);

    if (node.shape === "circle" || node.shape === "doublecircle" || node.shape === "start" || node.shape === "end") {
        var r = Math.min(halfW, halfH);
        return { x: cx + r * cos, y: cy + r * sin };
    }

    var tx = (cos > 0) ? (halfW / cos) : (-halfW / cos);
    var ty = (sin > 0) ? (halfH / sin) : (-halfH / sin);
    var t = Math.min(Math.abs(tx), Math.abs(ty));

    return { x: cx + t * cos, y: cy + t * sin };
}

// ── 2. SEQUENCE DIAGRAM LAYOUT ──────────────────────────────────────────────

function _layoutSequence(ast, measure, opts) {
    var participants = ast.participants || [];
    var events = ast.events || [];
    var autonumber = !!ast.autonumber;

    var pWidth = 110;
    var pHeight = 36;
    var pGap = 52;
    var startX = 28;
    var headerY = 24;

    // Ajustar pGap si hay mensajes con texto largo para evitar solapamientos
    for (var mi = 0; mi < events.length; mi++) {
        if (events[mi].kind === "message") {
            var mDim = measure(events[mi].text, 11);
            if (mDim.width + 36 > pWidth + pGap) {
                pGap = Math.max(pGap, mDim.width + 36 - pWidth);
            }
        }
    }

    // Calcular posiciones X de cada participante
    var pLayout = {};
    var currentX = startX;

    for (var i = 0; i < participants.length; i++) {
        var p = participants[i];
        var labelDim = measure(p.label, 13);
        var w = Math.max(pWidth, labelDim.width + 24);
        pLayout[p.id] = {
            id: p.id,
            label: p.label,
            isActor: p.isActor,
            x: currentX,
            y: headerY,
            w: w,
            h: pHeight,
            centerX: currentX + w / 2
        };
        currentX += w + pGap;
    }

    var currentY = headerY + pHeight + 36;
    var layoutMessages = [];
    var layoutNotes = [];
    var msgIndex = 1;

    for (var j = 0; j < events.length; j++) {
        var ev = events[j];
        if (ev.kind === "message") {
            var fromP = pLayout[ev.from];
            var toP = pLayout[ev.to];
            if (!fromP || !toP) continue;

            var msgNum = autonumber ? (msgIndex++ + ". ") : "";
            var fullText = msgNum + ev.text;
            var textDim = measure(fullText, 12);

            var startXMsg = fromP.centerX;
            var endXMsg = toP.centerX;
            var isSelf = (ev.from === ev.to);

            layoutMessages.push({
                from: ev.from,
                to: ev.to,
                isSelf: isSelf,
                startX: startXMsg,
                endX: endXMsg,
                y: currentY,
                text: fullText,
                textDim: textDim,
                arrow: ev.arrow,
                dotted: ev.dotted
            });
            currentY += isSelf ? 54 : Math.max(46, textDim.height + 30);
        } else if (ev.kind === "note") {
            var targetP = pLayout[ev.targets[0]];
            if (targetP) {
                var noteDim = measure(ev.text, 12);
                var noteW = Math.max(80, noteDim.width + 16);
                var noteH = Math.max(28, noteDim.height + 12);
                var noteX = targetP.centerX - noteW / 2;

                layoutNotes.push({
                    x: noteX,
                    y: currentY,
                    w: noteW,
                    h: noteH,
                    text: ev.text
                });
                currentY += noteH + 20;
            }
        }
    }

    var totalW = Math.max(260, currentX + 24);
    var lifeLineEndY = currentY + 16;
    var totalH = lifeLineEndY + pHeight + 24;

    return {
        ok: true,
        type: "sequenceDiagram",
        title: ast.title || "",
        width: totalW,
        height: totalH,
        participants: pLayout,
        messages: layoutMessages,
        notes: layoutNotes,
        lifeLineEndY: lifeLineEndY
    };
}

// ── 3. PIE CHART LAYOUT ─────────────────────────────────────────────────────

function _layoutPie(ast, measure, opts) {
    var slices = ast.slices || [];
    var total = ast.total || 0;
    if (total <= 0) {
        return { ok: false, error: { msg: "Gráfico de torta sin valores válidos" } };
    }

    var chartSize = 220;
    var radius = chartSize / 2;
    var cx = radius + 24;
    var cy = radius + (ast.title ? 42 : 24);

    var currentAngle = -Math.PI / 2; // Empezar en las 12 en punto
    var layoutSlices = [];

    // Colores semánticos estándar para las porciones
    var palette = ["#33ccff", "#ff9933", "#33cc66", "#cc66ff", "#ff3366", "#ffcc00", "#00cccc", "#ff66cc"];

    for (var i = 0; i < slices.length; i++) {
        var sl = slices[i];
        var angleSpan = (sl.value / total) * 2 * Math.PI;
        var endAngle = currentAngle + angleSpan;
        var percent = Math.round((sl.value / total) * 100);

        var x1 = cx + radius * Math.cos(currentAngle);
        var y1 = cy + radius * Math.sin(currentAngle);
        var x2 = cx + radius * Math.cos(endAngle);
        var y2 = cy + radius * Math.sin(endAngle);

        var largeArc = angleSpan > Math.PI ? 1 : 0;
        var pathStr = "M " + cx + " " + cy + " L " + x1 + " " + y1 + " " +
                      "A " + radius + " " + radius + " 0 " + largeArc + " 1 " + x2 + " " + y2 + " Z";

        var midAngle = currentAngle + angleSpan / 2;
        var labelR = radius * 0.68;
        var labelX = Math.round(cx + labelR * Math.cos(midAngle));
        var labelY = Math.round(cy + labelR * Math.sin(midAngle));

        layoutSlices.push({
            label: sl.label,
            value: sl.value,
            percent: percent,
            color: palette[i % palette.length],
            path: pathStr,
            labelX: labelX,
            labelY: labelY
        });

        currentAngle = endAngle;
    }

    // Layout de leyenda al lado derecho
    var legendX = cx + radius + 32;
    var legendY = cy - radius + 10;
    var totalW = legendX + 160;
    var totalH = Math.max(cy + radius + 32, legendY + slices.length * 24 + 20);

    return {
        ok: true,
        type: "pie",
        title: ast.title || "",
        showData: !!ast.showData,
        width: totalW,
        height: totalH,
        cx: cx,
        cy: cy,
        radius: radius,
        slices: layoutSlices,
        legendX: legendX,
        legendY: legendY
    };
}

// ── 4. STATE DIAGRAM LAYOUT ─────────────────────────────────────────────────

function _layoutState(ast, measure, opts) {
    // Convierte el AST de state a un formato compatible con flowchart para reusar el layout en capas
    var flowNodes = {};
    for (var sId in ast.states) {
        var st = ast.states[sId];
        var shp = "round";
        if (st.isStart) shp = "start";
        else if (st.isEnd) shp = "end";
        else if (st.isChoice) shp = "choice";
        else if (st.isFork || st.isJoin) shp = "fork";

        flowNodes[sId] = {
            id: sId,
            label: st.label,
            shape: shp,
            classNames: [],
            style: {}
        };
    }

    var flowEdges = [];
    var trans = ast.transitions || [];
    for (var i = 0; i < trans.length; i++) {
        flowEdges.push({
            from: trans[i].from,
            to: trans[i].to,
            type: "arrow",
            label: trans[i].label,
            style: {},
            strokeDash: false
        });
    }

    var flowAst = {
        title: ast.title,
        direction: "TD",
        nodes: flowNodes,
        edges: flowEdges,
        subgraphs: []
    };

    var res = _layoutFlowchart(flowAst, measure, opts);
    if (res.ok) res.type = "stateDiagram";
    return res;
}

function _shiftSvgPath(pathStr, sx, sy) {
    if (!pathStr || (sx === 0 && sy === 0)) return pathStr;
    var res = pathStr.replace(/([MCLS])\s*([^MCLS]+)/g, function(match, cmd, coords) {
        var nums = coords.trim().split(/[\s,]+/);
        var shifted = [];
        for (var i = 0; i < nums.length; i += 2) {
            if (i + 1 < nums.length) {
                var x = parseFloat(nums[i]) + sx;
                var y = parseFloat(nums[i + 1]) + sy;
                shifted.push(Math.round(x) + " " + Math.round(y));
            }
        }
        return cmd + " " + shifted.join(" ") + " ";
    });
    return res.trim();
}
