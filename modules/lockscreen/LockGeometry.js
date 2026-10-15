.pragma library

/**
 * LockGeometry.js
 * Unificación de cálculos de posición y transformación mundial de grupos y objetos.
 * Soporta renderizado sub-pixel durante animaciones activas (P5).
 */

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
