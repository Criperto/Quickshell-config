.pragma library

/**
 * LockGeometry.js
 * Unificación de cálculos de posición y transformación mundial de grupos y objetos.
 * Soporta pivote personalizable (pivotX, pivotY) y renderizado sub-pixel durante animaciones activas (P5).
 */

/**
 * anchorToVisualCenter:
 * Convierte el punto de anclaje P=(anchorX, anchorY) al centro visual geométrico C=(centerX, centerY)
 * del elemento de dimensiones (width, height) rotado rotDeg grados con pivote normalizado (pivotX, pivotY).
 */
function anchorToVisualCenter(anchorX, anchorY, pivotX, pivotY, width, height, rotDeg) {
    var px = (pivotX !== undefined && pivotX !== null) ? Number(pivotX) : 0.5;
    var py = (pivotY !== undefined && pivotY !== null) ? Number(pivotY) : 0.5;
    var w = Number(width) || 0;
    var h = Number(height) || 0;
    var rad = (Number(rotDeg) || 0) * (Math.PI / 180.0);
    var uX = (0.5 - px) * w;
    var uY = (0.5 - py) * h;
    var rotX = uX * Math.cos(rad) - uY * Math.sin(rad);
    var rotY = uX * Math.sin(rad) + uY * Math.cos(rad);
    return {
        x: anchorX + rotX,
        y: anchorY + rotY
    };
}

/**
 * visualCenterToAnchor:
 * Convierte el centro visual geométrico C=(centerX, centerY) al punto de anclaje P=(anchorX, anchorY)
 * del elemento rotado rotDeg grados con pivote normalizado (pivotX, pivotY).
 */
function visualCenterToAnchor(centerX, centerY, pivotX, pivotY, width, height, rotDeg) {
    var px = (pivotX !== undefined && pivotX !== null) ? Number(pivotX) : 0.5;
    var py = (pivotY !== undefined && pivotY !== null) ? Number(pivotY) : 0.5;
    var w = Number(width) || 0;
    var h = Number(height) || 0;
    var rad = (Number(rotDeg) || 0) * (Math.PI / 180.0);
    var uX = (0.5 - px) * w;
    var uY = (0.5 - py) * h;
    var rotX = uX * Math.cos(rad) - uY * Math.sin(rad);
    var rotY = uX * Math.sin(rad) + uY * Math.cos(rad);
    return {
        x: centerX - rotX,
        y: centerY - rotY
    };
}

/**
 * pivotOffset:
 * Vector de desplazamiento (dx, dy) desde el centro visual hacia el punto de pivote en espacio rotado.
 */
function pivotOffset(pivotX, pivotY, width, height, rotDeg) {
    var px = (pivotX !== undefined && pivotX !== null) ? Number(pivotX) : 0.5;
    var py = (pivotY !== undefined && pivotY !== null) ? Number(pivotY) : 0.5;
    var w = Number(width) || 0;
    var h = Number(height) || 0;
    var rad = (Number(rotDeg) || 0) * (Math.PI / 180.0);
    var uX = (px - 0.5) * w;
    var uY = (py - 0.5) * h;
    return {
        x: uX * Math.cos(rad) - uY * Math.sin(rad),
        y: uX * Math.sin(rad) + uY * Math.cos(rad)
    };
}

/**
 * resolveScreenDisplayScale:
 * Obtiene la escala real del monitor desde HyprlandMonitor.scale (incluyendo fraccionales como 1.25 / 1.60),
 * con fallback a ShellScreen.devicePixelRatio y 1.0 como valor seguro.
 */
function resolveScreenDisplayScale(sc, hMon) {
    if (hMon && typeof hMon.scale === "number" && isFinite(hMon.scale) && hMon.scale > 0.1) {
        return Math.max(0.5, Math.min(3.0, Number(hMon.scale)));
    }
    if (sc && typeof sc.devicePixelRatio === "number" && isFinite(sc.devicePixelRatio) && sc.devicePixelRatio > 0.1) {
        return Math.max(0.5, Math.min(3.0, Number(sc.devicePixelRatio)));
    }
    return 1.0;
}

/**
 * resolveDisplayScaleFromState:
 * Resuelve la escala de visualización activa considerando simulación del editor o displayScale explícita.
 */
function resolveDisplayScaleFromState(editorState, displayScale) {
    if (displayScale !== undefined && displayScale !== null && isFinite(Number(displayScale)) && Number(displayScale) > 0.1) {
        return Math.max(0.5, Math.min(3.0, Number(displayScale)));
    }
    if (editorState) {
        if (editorState.isSimulatedViewport && editorState.previewScale !== undefined && Number(editorState.previewScale) > 0.1) {
            return Math.max(0.5, Math.min(3.0, Number(editorState.previewScale)));
        }
        if (editorState.displayScale !== undefined && Number(editorState.displayScale) > 0.1) {
            return Math.max(0.5, Math.min(3.0, Number(editorState.displayScale)));
        }
    }
    return 1.0;
}

/**
 * getScreenScaleFactors:
 * Calcula factores de escala respecto a la resolución de referencia (refW x refH) preservando
 * la escala HiDPI/fraccional del compositor (displayScale) con límite seguro anti-recorte en lógicos.
 */
function getScreenScaleFactors(sw, sh, refW, refH, displayScale) {
    var rw = (refW && refW > 0) ? Number(refW) : 1920.0;
    var rh = (refH && refH > 0) ? Number(refH) : 1080.0;
    var cw = (sw && sw > 0) ? Number(sw) : rw;
    var ch = (sh && sh > 0) ? Number(sh) : rh;
    var dpr = (displayScale !== undefined && displayScale !== null && isFinite(Number(displayScale)) && Number(displayScale) > 0.1)
        ? Math.max(0.5, Math.min(3.0, Number(displayScale)))
        : 1.0;

    var physW = cw * dpr;
    var physH = ch * dpr;
    var sx = physW / rw;
    var sy = physH / rh;
    var rawFit = Math.min(sx, sy);

    if (dpr > 1.001) {
        var safeW = cw / (0.60 * rw);
        var safeH = ch / (0.52 * rh);
        var safeFit = Math.min(safeW, safeH);
        return {
            fitMin: Math.min(rawFit, safeFit),
            height: Math.min(sy, safeH),
            width:  Math.min(sx, safeW),
            none:   1.0
        };
    }

    return {
        fitMin: rawFit,
        height: sy,
        width:  sx,
        none:   1.0
    };
}

function getEffectiveMonitorScale(obj, parentGroup, sw, sh, editorState, displayScale) {
    var refW = (editorState && editorState.refWidth > 0) ? editorState.refWidth : 1920.0;
    var refH = (editorState && editorState.refHeight > 0) ? editorState.refHeight : 1080.0;
    var isSel = Boolean(editorState && obj && editorState.selectedObjectId === obj.id);
    var isGrpSel = Boolean(editorState && parentGroup && editorState.selectedObjectId === parentGroup.id);

    var resp;
    var mode;
    if (parentGroup) {
        var rootGrp = parentGroup;
        if (editorState && typeof editorState.getObjectById === "function") {
            var hops = 0;
            while (rootGrp && rootGrp.groupId && hops++ < 64) {
                var pGrp = editorState.getObjectById(rootGrp.groupId);
                if (!pGrp) break;
                rootGrp = pGrp;
            }
        }
        var isRootSel = Boolean(editorState && rootGrp && editorState.selectedObjectId === rootGrp.id);
        resp = isRootSel ? (editorState.responsiveScale ?? true) : (rootGrp.responsiveScale ?? true);
        mode = isRootSel ? (editorState.scaleMode ?? "fitMin") : (rootGrp.scaleMode ?? "fitMin");
    } else if (obj) {
        resp = isSel ? (editorState.responsiveScale ?? true) : (obj.responsiveScale ?? true);
        mode = isSel ? (editorState.scaleMode ?? "fitMin") : (obj.scaleMode ?? "fitMin");
    } else {
        resp = true;
        mode = "fitMin";
    }

    if (!resp || mode === "none") return 1.0;
    var dpr = resolveDisplayScaleFromState(editorState, displayScale);
    var factors = getScreenScaleFactors(sw, sh, refW, refH, dpr);
    if (mode === "height") return factors.height;
    if (mode === "width") return factors.width;
    return factors.fitMin;
}

function resolveTopLevelPos(item, isSel, sw, sh, editorState, animating, displayScale) {
    var monScale = getEffectiveMonitorScale(item, null, sw, sh, editorState, displayScale);
    var posMode = isSel ? (editorState.positionMode ?? "ratio") : (item ? (item.positionMode ?? "ratio") : "ratio");
    var rawX, rawY;
    if (posMode === "anchor") {
        var ax = isSel ? (editorState.anchorX ?? 0.5) : (item ? (item.anchorX ?? 0.5) : 0.5);
        var ay = isSel ? (editorState.anchorY ?? 0.5) : (item ? (item.anchorY ?? 0.5) : 0.5);
        var ox = isSel ? (editorState.anchorOffsetX ?? 0.0) : (item ? (item.anchorOffsetX ?? 0.0) : 0.0);
        var oy = isSel ? (editorState.anchorOffsetY ?? 0.0) : (item ? (item.anchorOffsetY ?? 0.0) : 0.0);
        rawX = ax * sw + ox * monScale;
        rawY = ay * sh + oy * monScale;
    } else {
        var rx = isSel ? (editorState.posX_ratio ?? 0.5) : (item ? (item.posX_ratio ?? 0.5) : 0.5);
        var ry = isSel ? (editorState.posY_ratio ?? 0.5) : (item ? (item.posY_ratio ?? 0.5) : 0.5);
        rawX = rx * sw;
        rawY = ry * sh;
    }
    return {
        x: animating ? rawX : Math.round(rawX),
        y: animating ? rawY : Math.round(rawY),
        monScale: monScale
    };
}

function computeAnchorOffsetsFromPos(pxX, pxY, ax, ay, sw, sh, monScale) {
    var safeMon = Math.max(0.01, Number(monScale) || 1.0);
    var ancX = (ax !== undefined && ax !== null) ? Number(ax) : 0.5;
    var ancY = (ay !== undefined && ay !== null) ? Number(ay) : 0.5;
    return {
        x: Number((((Number(pxX) || 0) - ancX * (Number(sw) || 1920)) / safeMon).toFixed(1)),
        y: Number((((Number(pxY) || 0) - ancY * (Number(sh) || 1080)) / safeMon).toFixed(1))
    };
}

function resolvePrimaryScreen(screens) {
    if (!screens || screens.length === 0) return null;
    for (var i = 0; i < screens.length; i++) {
        var sc = screens[i];
        if (sc && sc.x === 0 && sc.y === 0) return sc;
    }
    return screens[0];
}

function isScreenTargetMatch(targetScreen, sc, screens, targetScreenDesc, hMon) {
    var ts = (targetScreen !== undefined && targetScreen !== null && targetScreen !== "") ? String(targetScreen) : "all";
    if (ts === "all") return true;

    var scList = screens || [];
    var primarySc = resolvePrimaryScreen(scList);
    var scName = (sc && sc.name) ? String(sc.name) : "";
    var isPrimary = Boolean(primarySc && (sc === primarySc || (scName !== "" && primarySc.name && scName === primarySc.name)));

    if (ts === "primary") return isPrimary;
    if (ts === "secondary") {
        if (scList.length > 1) {
            var secSc = null;
            for (var s = 0; s < scList.length; s++) {
                if (scList[s] && scList[s] !== primarySc) { secSc = scList[s]; break; }
            }
            if (secSc) return (sc === secSc) || (scName !== "" && secSc.name && scName === secSc.name);
        }
        return isPrimary;
    }
    if (ts === "portrait") return Boolean(sc && sc.height > sc.width);
    if (ts === "landscape") return Boolean(sc && sc.width >= sc.height);
    if (scName !== "" && ts === scName) return true;

    var exists = false;
    for (var i = 0; i < scList.length; i++) {
        if (scList[i] && scList[i].name === ts) {
            exists = true;
            break;
        }
    }
    if (exists) return false;

    if (targetScreenDesc && targetScreenDesc !== "") {
        var scDesc = (sc && sc.description) ? String(sc.description) : ((hMon && hMon.description) ? String(hMon.description) : "");
        var scModel = (sc && sc.model) ? String(sc.model) : ((hMon && hMon.model) ? String(hMon.model) : "");
        if ((scDesc !== "" && scDesc === targetScreenDesc) || (scModel !== "" && scModel === targetScreenDesc)) {
            return true;
        }
        for (var j = 0; j < scList.length; j++) {
            var cand = scList[j];
            if (!cand) continue;
            var cd = cand.description ? String(cand.description) : "";
            var cm = cand.model ? String(cand.model) : "";
            if ((cd !== "" && cd === targetScreenDesc) || (cm !== "" && cm === targetScreenDesc)) {
                return false;
            }
        }
    }

    return isPrimary;
}

function getGroupWorldPos(grp, screenW, screenH, editorState, isAnimating, displayScale) {
    var sw = (screenW && screenW > 0) ? screenW : 1920;
    var sh = (screenH && screenH > 0) ? screenH : 1080;
    var animating = Boolean(isAnimating);

    if (!grp) {
        return {
            x: animating ? (sw * 0.5) : Math.round(sw * 0.5),
            y: animating ? (sh * 0.5) : Math.round(sh * 0.5),
            rot: 0.0,
            scaleX: 1.0,
            scaleY: 1.0,
            monScale: 1.0
        };
    }

    var isGrpSel = Boolean(editorState && editorState.selectedObjectId === grp.id);
    if (grp.groupId && editorState && typeof editorState.getObjectById === "function") {
        var p = editorState.getObjectById(grp.groupId);
        if (p) {
            var pPos = getGroupWorldPos(p, sw, sh, editorState, animating, displayScale);
            var pMonScale = (pPos.monScale !== undefined) ? pPos.monScale : 1.0;
            var offX = (isGrpSel ? (editorState.groupOffsetX ?? 0) : (grp.groupOffsetX ?? 0)) * pPos.scaleX * pMonScale;
            var offY = (isGrpSel ? (editorState.groupOffsetY ?? 0) : (grp.groupOffsetY ?? 0)) * pPos.scaleY * pMonScale;
            var rad = pPos.rot * (Math.PI / 180.0);
            var rotX = offX * Math.cos(rad) - offY * Math.sin(rad);
            var rotY = offX * Math.sin(rad) + offY * Math.cos(rad);
            var wx = pPos.x + (animating ? rotX : Math.round(rotX));
            var wy = pPos.y + (animating ? rotY : Math.round(rotY));
            var myRot = pPos.rot + (isGrpSel ? (editorState.rotation ?? 0.0) : (grp.rotation ?? 0.0));
            var mySx = pPos.scaleX * ((isGrpSel ? (editorState.scaleX ?? 1.0) : (grp.scaleX ?? 1.0)) * (isGrpSel ? (editorState.uniformScale ?? 1.0) : (grp.uniformScale ?? 1.0)));
            var mySy = pPos.scaleY * ((isGrpSel ? (editorState.scaleY ?? 1.0) : (grp.scaleY ?? 1.0)) * (isGrpSel ? (editorState.uniformScale ?? 1.0) : (grp.uniformScale ?? 1.0)));
            return { x: wx, y: wy, rot: myRot, scaleX: mySx, scaleY: mySy, monScale: pMonScale };
        }
    }

    var topPos = resolveTopLevelPos(grp, isGrpSel, sw, sh, editorState, animating, displayScale);
    var rot = isGrpSel ? (editorState.rotation ?? 0.0) : (grp.rotation ?? 0.0);
    var sx = (isGrpSel ? (editorState.scaleX ?? 1.0) : (grp.scaleX ?? 1.0)) * (isGrpSel ? (editorState.uniformScale ?? 1.0) : (grp.uniformScale ?? 1.0));
    var sy = (isGrpSel ? (editorState.scaleY ?? 1.0) : (grp.scaleY ?? 1.0)) * (isGrpSel ? (editorState.uniformScale ?? 1.0) : (grp.uniformScale ?? 1.0));

    return { x: topPos.x, y: topPos.y, rot: rot, scaleX: sx, scaleY: sy, monScale: topPos.monScale };
}

function getObjectWorldPos(obj, screenW, screenH, editorState, isAnimating, displayScale) {
    var sw = (screenW && screenW > 0) ? screenW : 1920;
    var sh = (screenH && screenH > 0) ? screenH : 1080;
    var animating = Boolean(isAnimating);

    if (!obj) {
        return {
            x: animating ? (sw * 0.5) : Math.round(sw * 0.5),
            y: animating ? (sh * 0.5) : Math.round(sh * 0.5),
            rot: 0.0,
            scaleX: 1.0,
            scaleY: 1.0,
            monScale: 1.0
        };
    }

    var isSel = Boolean(editorState && editorState.selectedObjectId === obj.id);
    if (obj.groupId && editorState && typeof editorState.getObjectById === "function") {
        var grp = editorState.getObjectById(obj.groupId);
        if (grp) {
            var grpPos = getGroupWorldPos(grp, sw, sh, editorState, animating, displayScale);
            var gMonScale = (grpPos.monScale !== undefined) ? grpPos.monScale : 1.0;
            var offX = (isSel ? (editorState.groupOffsetX ?? 0) : (obj.groupOffsetX ?? 0)) * grpPos.scaleX * gMonScale;
            var offY = (isSel ? (editorState.groupOffsetY ?? 0) : (obj.groupOffsetY ?? 0)) * grpPos.scaleY * gMonScale;
            var rad = grpPos.rot * (Math.PI / 180.0);
            var rotX = offX * Math.cos(rad) - offY * Math.sin(rad);
            var rotY = offX * Math.sin(rad) + offY * Math.cos(rad);
            var wx = grpPos.x + (animating ? rotX : Math.round(rotX));
            var wy = grpPos.y + (animating ? rotY : Math.round(rotY));
            return { x: wx, y: wy, rot: grpPos.rot + (isSel ? (editorState.rotation ?? 0.0) : (obj.rotation ?? 0.0)), scaleX: grpPos.scaleX, scaleY: grpPos.scaleY, monScale: gMonScale };
        }
    }

    var topPos = resolveTopLevelPos(obj, isSel, sw, sh, editorState, animating, displayScale);
    return {
        x: topPos.x,
        y: topPos.y,
        rot: isSel ? (editorState.rotation ?? 0.0) : (obj.rotation ?? 0.0),
        scaleX: 1.0,
        scaleY: 1.0,
        monScale: topPos.monScale
    };
}
