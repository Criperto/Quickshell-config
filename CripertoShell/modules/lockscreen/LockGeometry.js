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

function getGroupWorldPos(grp, screenW, screenH, editorState, isAnimating) {
    var sw = (screenW && screenW > 0) ? screenW : 1920;
    var sh = (screenH && screenH > 0) ? screenH : 1080;
    var animating = Boolean(isAnimating);

    if (!grp) {
        return {
            x: animating ? (sw * 0.5) : Math.round(sw * 0.5),
            y: animating ? (sh * 0.5) : Math.round(sh * 0.5),
            rot: 0.0,
            scaleX: 1.0,
            scaleY: 1.0
        };
    }

    var isGrpSel = editorState && editorState.selectedObjectId === grp.id;
    if (grp.groupId && editorState && typeof editorState.getObjectById === "function") {
        var p = editorState.getObjectById(grp.groupId);
        if (p) {
            var pPos = getGroupWorldPos(p, sw, sh, editorState, animating);
            var offX = (isGrpSel ? (editorState.groupOffsetX ?? 0) : (grp.groupOffsetX ?? 0)) * pPos.scaleX;
            var offY = (isGrpSel ? (editorState.groupOffsetY ?? 0) : (grp.groupOffsetY ?? 0)) * pPos.scaleY;
            var rad = pPos.rot * (Math.PI / 180.0);
            var rotX = offX * Math.cos(rad) - offY * Math.sin(rad);
            var rotY = offX * Math.sin(rad) + offY * Math.cos(rad);
            var wx = pPos.x + (animating ? rotX : Math.round(rotX));
            var wy = pPos.y + (animating ? rotY : Math.round(rotY));
            var myRot = pPos.rot + (isGrpSel ? (editorState.rotation ?? 0.0) : (grp.rotation ?? 0.0));
            var mySx = pPos.scaleX * ((isGrpSel ? (editorState.scaleX ?? 1.0) : (grp.scaleX ?? 1.0)) * (isGrpSel ? (editorState.uniformScale ?? 1.0) : (grp.uniformScale ?? 1.0)));
            var mySy = pPos.scaleY * ((isGrpSel ? (editorState.scaleY ?? 1.0) : (grp.scaleY ?? 1.0)) * (isGrpSel ? (editorState.uniformScale ?? 1.0) : (grp.uniformScale ?? 1.0)));
            return { x: wx, y: wy, rot: myRot, scaleX: mySx, scaleY: mySy };
        }
    }

    var rx = isGrpSel ? (editorState.posX_ratio ?? 0.5) : (grp.posX_ratio ?? 0.5);
    var ry = isGrpSel ? (editorState.posY_ratio ?? 0.5) : (grp.posY_ratio ?? 0.5);
    var rot = isGrpSel ? (editorState.rotation ?? 0.0) : (grp.rotation ?? 0.0);
    var sx = (isGrpSel ? (editorState.scaleX ?? 1.0) : (grp.scaleX ?? 1.0)) * (isGrpSel ? (editorState.uniformScale ?? 1.0) : (grp.uniformScale ?? 1.0));
    var sy = (isGrpSel ? (editorState.scaleY ?? 1.0) : (grp.scaleY ?? 1.0)) * (isGrpSel ? (editorState.uniformScale ?? 1.0) : (grp.uniformScale ?? 1.0));
    var gx = animating ? (rx * sw) : Math.round(rx * sw);
    var gy = animating ? (ry * sh) : Math.round(ry * sh);

    return { x: gx, y: gy, rot: rot, scaleX: sx, scaleY: sy };
}

function getObjectWorldPos(obj, screenW, screenH, editorState, isAnimating) {
    var sw = (screenW && screenW > 0) ? screenW : 1920;
    var sh = (screenH && screenH > 0) ? screenH : 1080;
    var animating = Boolean(isAnimating);

    if (!obj) {
        return {
            x: animating ? (sw * 0.5) : Math.round(sw * 0.5),
            y: animating ? (sh * 0.5) : Math.round(sh * 0.5),
            rot: 0.0,
            scaleX: 1.0,
            scaleY: 1.0
        };
    }

    var isSel = editorState && editorState.selectedObjectId === obj.id;
    if (obj.groupId && editorState && typeof editorState.getObjectById === "function") {
        var grp = editorState.getObjectById(obj.groupId);
        if (grp) {
            var grpPos = getGroupWorldPos(grp, sw, sh, editorState, animating);
            var offX = (isSel ? (editorState.groupOffsetX ?? 0) : (obj.groupOffsetX ?? 0)) * grpPos.scaleX;
            var offY = (isSel ? (editorState.groupOffsetY ?? 0) : (obj.groupOffsetY ?? 0)) * grpPos.scaleY;
            var rad = grpPos.rot * (Math.PI / 180.0);
            var rotX = offX * Math.cos(rad) - offY * Math.sin(rad);
            var rotY = offX * Math.sin(rad) + offY * Math.cos(rad);
            var wx = grpPos.x + (animating ? rotX : Math.round(rotX));
            var wy = grpPos.y + (animating ? rotY : Math.round(rotY));
            return { x: wx, y: wy, rot: grpPos.rot, scaleX: grpPos.scaleX, scaleY: grpPos.scaleY };
        }
    }

    var rx = isSel ? ((editorState.posX !== undefined ? editorState.posX / sw : editorState.posX_ratio) ?? 0.5) : (obj.posX_ratio ?? 0.5);
    var ry = isSel ? ((editorState.posY !== undefined ? editorState.posY / sh : editorState.posY_ratio) ?? 0.5) : (obj.posY_ratio ?? 0.5);
    var ox = animating ? (rx * sw) : Math.round(rx * sw);
    var oy = animating ? (ry * sh) : Math.round(ry * sh);

    return {
        x: ox,
        y: oy,
        rot: isSel ? (editorState.rotation ?? 0.0) : (obj.rotation ?? 0.0),
        scaleX: 1.0,
        scaleY: 1.0
    };
}
