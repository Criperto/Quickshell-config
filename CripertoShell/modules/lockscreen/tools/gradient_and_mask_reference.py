#!/usr/bin/env -S python3 -B
"""Modelo de referencia matemático (CPU/NumPy) para:
1. Degradados estilo Figma (Lineal, Radial, Angular, Diamante) con matriz 2x2 [P0, P1, P2].
2. Interpolación de stops en espacio RGBA premultiplicado (sin halos oscuros hacia alpha=0).
3. Expansión y difuminado gradual de máscara de profundidad (maskFeather).
4. Evaluación por carácter para Depth Cutout inteligente ('limit_50' por glifo).

Ejecución sin GPU: python3 -B CripertoShell/modules/lockscreen/tools/gradient_and_mask_reference.py
"""
import sys
sys.dont_write_bytecode = True
import math
import numpy as np


def compute_perpendicular_p2(p0, p1, width, height):
    """Calcula P2 perpendicular a (P1 - P0) con igual longitud en píxeles (círculo/rombo 1:1)."""
    w = max(1.0, float(width))
    h = max(1.0, float(height))
    dx_px = (p1[0] - p0[0]) * w
    dy_px = (p1[1] - p0[1]) * h
    if math.hypot(dx_px, dy_px) < 1e-4:
        return (p0[0] + 0.5, p0[1])
    # Rotar +90 grados en espacio de pantalla (x, y hacia abajo): (-dy, dx)
    p2x = p0[0] + (-dy_px) / w
    p2y = p0[1] + (dx_px) / h
    return (p2x, p2y)


def eval_figma_t(uv_grid, p0, p1, p2, grad_type):
    """Evalúa parámetro t in [0, 1] con la matriz afín 2x2 de Figma [P1 - P0, P2 - P0]."""
    uv = np.asarray(uv_grid, dtype=float)
    p0 = np.asarray(p0, dtype=float)
    d1 = np.asarray(p1, dtype=float) - p0
    d2 = np.asarray(p2, dtype=float) - p0

    det = d1[0] * d2[1] - d2[0] * d1[1]
    rel = uv - p0
    if abs(det) < 1e-6:
        denom = max(float(np.dot(d1, d1)), 1e-6)
        local_x = np.sum(rel * d1, axis=-1) / denom
        local_y = np.zeros_like(local_x)
    else:
        inv_det = 1.0 / det
        # inverse([[d1.x, d2.x], [d1.y, d2.y]]) * rel
        local_x = (d2[1] * rel[..., 0] - d2[0] * rel[..., 1]) * inv_det
        local_y = (-d1[1] * rel[..., 0] + d1[0] * rel[..., 1]) * inv_det

    if grad_type == 0:  # Linear
        return np.clip(local_x, 0.0, 1.0)
    if grad_type == 1:  # Radial
        return np.clip(np.hypot(local_x, local_y), 0.0, 1.0)
    if grad_type == 2:  # Angular (t=0 sobre eje P0->P1)
        ang = np.arctan2(local_y, local_x)
        t = (ang / (2.0 * math.pi)) % 1.0
        zero_mask = (np.hypot(local_x, local_y) < 1e-6)
        return np.where(zero_mask, 0.0, t)
    if grad_type == 3:  # Diamond (norma L1)
        return np.clip(np.abs(local_x) + np.abs(local_y), 0.0, 1.0)
    raise ValueError(f"Tipo de degradado inválido: {grad_type}")


def eval_stops_premul(t_grid, stops):
    """Interpola stops (pos, (r,g,b,a)) en espacio premultiplicado RGBA."""
    sorted_stops = sorted(stops, key=lambda s: float(s[0]))
    t = np.asarray(t_grid, dtype=float)
    premul_cols = []
    positions = []
    for pos, (r, g, b, a) in sorted_stops:
        positions.append(float(pos))
        premul_cols.append(np.array([r * a, g * a, b * a, a], dtype=float))

    out = np.broadcast_to(premul_cols[0], t.shape + (4,)).copy()
    for i in range(len(positions) - 1):
        p_a, p_b = positions[i], positions[i + 1]
        c_a, c_b = premul_cols[i], premul_cols[i + 1]
        span = p_b - p_a
        mask = t >= p_a
        if span <= 1e-6:
            f = np.where(mask, 1.0, 0.0)[..., None]
        else:
            f = np.clip((t - p_a) / span, 0.0, 1.0)[..., None]
        interp = c_a * (1.0 - f) + c_b * f
        out = np.where(mask[..., None], interp, out)
    return np.clip(out, 0.0, 1.0)


def eval_mask_feather(mask_grid, feather_px):
    """Modelo de dilatación + caída suave gradual (1 -> 0) hasta +feather_px hacia afuera."""
    m = np.asarray(mask_grid, dtype=float)
    if feather_px <= 0.5:
        return m.copy()
    h, w = m.shape
    out = m.copy()
    r_ceil = int(math.ceil(feather_px))
    yy, xx = np.mgrid[-r_ceil:r_ceil + 1, -r_ceil:r_ceil + 1]
    dist = np.hypot(xx, yy) / float(feather_px)
    valid = (dist > 0.0) & (dist <= 1.0)
    # smoothstep falloff inverse: 1.0 at dist=0, 0.0 at dist=1
    ss = np.clip(dist, 0.0, 1.0)
    ss = ss * ss * (3.0 - 2.0 * ss)
    weights = np.where(valid, 1.0 - ss, 0.0)

    offsets = np.argwhere(weights > 0.001)
    for dy, dx in offsets:
        oy, ox = dy - r_ceil, dx - r_ceil
        w_val = weights[dy, dx]
        y_src0 = max(0, -oy)
        y_src1 = min(h, h - oy)
        x_src0 = max(0, -ox)
        x_src1 = min(w, w - ox)
        y_dst0 = max(0, oy)
        y_dst1 = min(h, h + oy)
        x_dst0 = max(0, ox)
        x_dst1 = min(w, w + ox)
        if y_src1 > y_src0 and x_src1 > x_src0:
            shifted = m[y_src0:y_src1, x_src0:x_src1] * w_val
            out[y_dst0:y_dst1, x_dst0:x_dst1] = np.maximum(out[y_dst0:y_dst1, x_dst0:x_dst1], shifted)
    return out


def eval_per_char_depth_split(char_occlusions, threshold):
    """Determina qué caracteres superan threshold y si existe partición mixta behind/front."""
    over = [bool(occ > threshold + 0.005) for occ in char_occlusions]
    any_over = any(over)
    all_over = len(over) > 0 and all(over)
    mixed = any_over and not all_over
    return {"over": over, "any_over": any_over, "all_over": all_over, "mixed": mixed}


FAILS = []


def check(name, cond):
    print(("PASS " if cond else "FAIL ") + name)
    if not cond:
        FAILS.append(name)


def run():
    # 1. Lineal: t(P0)=0, t(P1)=1, invarianza perpendicular a P1-P0
    p0 = (0.2, 0.3)
    p1 = (0.8, 0.3)
    p2 = compute_perpendicular_p2(p0, p1, 400, 200)
    check("linear t(P0) == 0.0", abs(float(eval_figma_t([p0], p0, p1, p2, 0)[0]) - 0.0) < 1e-6)
    check("linear t(P1) == 1.0", abs(float(eval_figma_t([p1], p0, p1, p2, 0)[0]) - 1.0) < 1e-6)
    mid_top = (0.5, 0.0)
    mid_bot = (0.5, 1.0)
    check("linear constante perpendicular a eje", abs(float(eval_figma_t([mid_top], p0, p1, p2, 0)[0]) - float(eval_figma_t([mid_bot], p0, p1, p2, 0)[0])) < 1e-6)

    # 2. Radial: simetría 1:1 en píxeles sobre rectángulo 400x100
    rp0 = (0.5, 0.5)
    rp1 = (0.625, 0.5)  # 50px right en width=400
    rp2 = compute_perpendicular_p2(rp0, rp1, 400, 100)  # +50px down -> (0.5, 1.0)
    check("radial P2 ortogonal 1:1 px -> (0.5, 1.0)", abs(rp2[0] - 0.5) < 1e-6 and abs(rp2[1] - 1.0) < 1e-6)
    check("radial t(P0) == 0.0", abs(float(eval_figma_t([rp0], rp0, rp1, rp2, 1)[0])) < 1e-6)
    check("radial t(P1) == 1.0", abs(float(eval_figma_t([rp1], rp0, rp1, rp2, 1)[0]) - 1.0) < 1e-6)
    check("radial t(P2) == 1.0", abs(float(eval_figma_t([rp2], rp0, rp1, rp2, 1)[0]) - 1.0) < 1e-6)
    check("radial simetría inversa -dP1 == 1.0", abs(float(eval_figma_t([(0.375, 0.5)], rp0, rp1, rp2, 1)[0]) - 1.0) < 1e-6)

    # 3. Angular: costura 0.0 sobre P0->P1, 0.25 hacia P2, 0.5 opuesto, 0.75 cuarto cuadrante
    ap0, ap1, ap2 = (0.5, 0.5), (1.0, 0.5), (0.5, 1.0)
    check("angular t sobre P0->P1 == 0.0", abs(float(eval_figma_t([(0.8, 0.5)], ap0, ap1, ap2, 2)[0]) - 0.0) < 1e-6)
    check("angular t hacia P2 == 0.25", abs(float(eval_figma_t([(0.5, 0.8)], ap0, ap1, ap2, 2)[0]) - 0.25) < 1e-6)
    check("angular t opuesto == 0.5", abs(float(eval_figma_t([(0.2, 0.5)], ap0, ap1, ap2, 2)[0]) - 0.5) < 1e-6)
    check("angular t cuarto cuadrante == 0.75", abs(float(eval_figma_t([(0.5, 0.2)], ap0, ap1, ap2, 2)[0]) - 0.75) < 1e-6)

    # 4. Diamante: norma L1
    dp0, dp1, dp2 = (0.5, 0.5), (1.0, 0.5), (0.5, 1.0)
    check("diamante centro == 0.0", abs(float(eval_figma_t([dp0], dp0, dp1, dp2, 3)[0])) < 1e-6)
    check("diamante diagonal (0.75, 0.75) == 1.0", abs(float(eval_figma_t([(0.75, 0.75)], dp0, dp1, dp2, 3)[0]) - 1.0) < 1e-6)
    check("diamante media diagonal (0.625, 0.625) == 0.5", abs(float(eval_figma_t([(0.625, 0.625)], dp0, dp1, dp2, 3)[0]) - 0.5) < 1e-6)

    # 5. Premultiplied RGBA: blanco (1,1,1,1) -> transparente (0,0,0,0) al 50% mantiene RGB puro
    stops_fade = [(0.0, (1.0, 1.0, 1.0, 1.0)), (1.0, (0.0, 0.0, 0.0, 0.0))]
    mid_rgba = eval_stops_premul([0.5], stops_fade)[0]
    unpremul_rgb = mid_rgba[:3] / mid_rgba[3]
    check("premul fade 50% alpha == 0.5", abs(float(mid_rgba[3]) - 0.5) < 1e-6)
    check("premul fade 50% rgb des-premultiplicado es blanco puro (sin gris)", np.allclose(unpremul_rgb, [1.0, 1.0, 1.0], atol=1e-6))

    # 6. Mask Feather: expansión hacia afuera con decaimiento monótono 1 -> 0
    mask = np.zeros((100, 100), dtype=float)
    mask[:, :50] = 1.0
    feathered = eval_mask_feather(mask, feather_px=20.0)
    check("maskFeather interior permanece 1.0", float(feathered[50, 25]) >= 0.999)
    check("maskFeather borde+1px > borde+10px > borde+18px > borde+25px",
          feathered[50, 51] > feathered[50, 60] > feathered[50, 68] > feathered[50, 75])
    check("maskFeather mas alla de +featherPx cae a 0.0", float(feathered[50, 75]) < 1e-6)

    # 7. Per-character smart depth cutout ("12:34" con threshold 0.50: '3' en 35% behind, '4' en 72% front)
    split = eval_per_char_depth_split([0.0, 0.10, 0.15, 0.35, 0.72], 0.50)
    check("per-char split detecta modo mixto en '12:34'", split["mixed"] is True)
    check("per-char solo caracter '4' salta al frente", split["over"] == [False, False, False, False, True])

    print(f"\n{len(FAILS)} checks fallidos")
    return 1 if FAILS else 0


if __name__ == "__main__":
    sys.exit(run())
