#!/usr/bin/env -S python3 -B
"""Modelo de referencia (CPU/numpy) del shader liquid_glass y sus invariantes.

Define el contrato matemático que debe cumplir `Services/shaders/liquid_glass.frag`
(modo shapeMode=0, SDF analítico de caja con 4 radios independientes TL,TR,BR,BL).
Se ejecuta sin GPU:  python3 -B tools/liquid_glass_reference.py
"""
import sys
sys.dont_write_bytecode = True
import numpy as np


def sd_rounded_box4(p, size, radii):
    """SDF de caja redondeada centrada en el origen. radii=(TL,TR,BR,BL). y hacia abajo."""
    p = np.asarray(p, dtype=float)
    x, y = p[..., 0], p[..., 1]
    tl, tr, br, bl = radii
    r = np.where(x > 0, np.where(y > 0, br, tr), np.where(y > 0, bl, tl))
    qx = np.abs(x) - size[0] * 0.5 + r
    qy = np.abs(y) - size[1] * 0.5 + r
    outside = np.hypot(np.maximum(qx, 0), np.maximum(qy, 0))
    return np.minimum(np.maximum(qx, qy), 0) + outside - r


def sd_circle_arc(p, size, start_deg, sweep_deg, ratio):
    p = np.asarray(p, dtype=float)
    rx = max(1.0, size[0] * 0.5)
    ry = max(1.0, size[1] * 0.5)
    q = p / np.array([rx, ry])
    r_norm = np.linalg.norm(q, axis=-1)
    d_out = (r_norm - 1.0) * min(rx, ry)
    if ratio > 0.001:
        d_in = (r_norm - ratio) * min(rx, ry)
        d = np.maximum(d_out, -d_in)
    else:
        d = d_out
    return d


def sd_regular_polygon(p, size, sides, corner_radius):
    p = np.asarray(p, dtype=float)
    rx = max(1.0, size[0] * 0.5)
    ry = max(1.0, size[1] * 0.5)
    R = min(rx, ry)
    an = np.pi / float(sides)
    acs = np.array([np.cos(an), np.sin(an)])
    a = np.arctan2(p[..., 0], -p[..., 1])
    a_shifted = a + an
    bn = (a_shifted + an) % (2.0 * an) - an
    pw = np.linalg.norm(p, axis=-1, keepdims=True) * np.stack([np.cos(bn), np.abs(np.sin(bn))], axis=-1)
    cr = max(0.0, corner_radius)
    pw -= (R - cr) * acs
    pw[..., 1] += np.clip(-pw[..., 1], 0.0, (R - cr) * acs[1])
    return np.linalg.norm(pw, axis=-1) * np.sign(pw[..., 0]) - cr


def sd_star(p, size, points, ratio, corner_radius):
    p = np.asarray(p, dtype=float)
    rx = max(1.0, size[0] * 0.5)
    ry = max(1.0, size[1] * 0.5)
    R = min(rx, ry)
    an = np.pi / float(points)
    a = (np.arctan2(p[..., 0], -p[..., 1])) % (2.0 * an)
    bn = np.where(a > an, 2.0 * an - a, a)
    pw = np.linalg.norm(p, axis=-1, keepdims=True) * np.stack([np.sin(bn), np.cos(bn)], axis=-1)
    A = np.array([0.0, R])
    B = ratio * R * np.array([np.sin(an), np.cos(an)])
    e = B - A
    w = pw - A
    t = np.clip(np.sum(w * e, axis=-1, keepdims=True) / np.dot(e, e), 0.0, 1.0)
    pq = w - e * t
    s = -np.sign(w[..., 0] * e[1] - w[..., 1] * e[0])
    cr = max(0.0, corner_radius)
    return np.linalg.norm(pq, axis=-1) * s - cr


def displacement(p, size, radii, bezel, thickness, ior):
    """Desplazamiento de refracción (px) en p. Cero en el centro, máximo en el borde."""
    d = sd_rounded_box4(p, size, radii)
    t = np.maximum(-d, 0.0)
    om = 1.0 - np.clip(t / max(bezel, 1.0), 0.0, 1.0)
    e = 0.75
    gx = sd_rounded_box4(p + [e, 0], size, radii) - sd_rounded_box4(p - [e, 0], size, radii)
    gy = sd_rounded_box4(p + [0, e], size, radii) - sd_rounded_box4(p - [0, e], size, radii)
    g = np.stack([gx, gy], -1)
    n = np.linalg.norm(g, axis=-1, keepdims=True)
    g = np.where(n > 1e-4, g / np.maximum(n, 1e-9), np.array([0.0, -1.0]))
    nv = np.concatenate([g * 3.0 * om[..., None] ** 3, np.ones_like(om[..., None])], -1)
    nv /= np.linalg.norm(nv, axis=-1, keepdims=True)
    eta = 1.0 / ior
    i = np.array([0.0, 0.0, -1.0])
    ndi = nv @ i
    k = 1.0 - eta * eta * (1.0 - ndi * ndi)
    rz = -(eta * ndi + np.sqrt(np.maximum(k, 0)))  # componente z de refract
    rxy = eta * i[:2] - (eta * ndi + np.sqrt(np.maximum(k, 0)))[..., None] * nv[..., :2]
    rz = eta * i[2] - (eta * ndi + np.sqrt(np.maximum(k, 0))) * nv[..., 2]
    disp = rxy / np.maximum(-rz, 0.2)[..., None] * thickness
    return np.where((k > 0)[..., None], disp, 0.0)


FAILS = []


def check(name, cond):
    print(("PASS " if cond else "FAIL ") + name)
    if not cond:
        FAILS.append(name)


def run():
    S, R = (200.0, 100.0), (24.0,) * 4
    # SDF: signo y valores conocidos
    check("sdf centro negativo", sd_rounded_box4([0, 0], S, R) < 0)
    check("sdf borde recto ~0", abs(sd_rounded_box4([100, 0], S, R)) < 1e-6)
    check("sdf fuera positivo", sd_rounded_box4([130, 0], S, R) > 0)
    # Radios independientes: esquina TL cuadrada vs resto redondeada
    ind = (0.0, 40.0, 40.0, 40.0)
    check("esquina TL cuadrada cubre punto", sd_rounded_box4([-99, -49], S, ind) < 0)
    check("esquina TR redondeada excluye punto", sd_rounded_box4([99, -49], S, ind) > 0)
    # radio uniforme == 4 radios iguales (simetría)
    pts = np.array([[-80.0, -30.0], [80.0, -30.0], [80.0, 30.0], [-80.0, 30.0]])
    v = sd_rounded_box4(pts, S, R)
    check("simetría uniforme", np.allclose(v, v[0]))
    # Refracción
    c = displacement(np.array([0.0, 0.0]), S, R, 18, 40, 1.5)
    check("desplazamiento centro ~0", np.linalg.norm(c) < 1e-3)
    e1 = np.linalg.norm(displacement(np.array([-99.0, 0.0]), S, R, 18, 40, 1.5))
    e2 = np.linalg.norm(displacement(np.array([-90.0, 0.0]), S, R, 18, 40, 1.5))
    check("desplazamiento crece hacia el borde", e1 > e2 > 0)
    # Sentido: borde izquierdo desplaza hacia el exterior (x<0) o interior de forma consistente en simetría
    dl = displacement(np.array([-99.0, 0.0]), S, R, 18, 40, 1.5)
    dr = displacement(np.array([99.0, 0.0]), S, R, 18, 40, 1.5)
    check("simetría izquierda/derecha", abs(dl[0] + dr[0]) < 1e-3 and abs(dl[1] - dr[1]) < 1e-3)
    # thickness=0 => sin desplazamiento
    z = displacement(np.array([-99.0, 0.0]), S, R, 18, 0.0, 1.5)
    check("thickness=0 sin desplazamiento", np.linalg.norm(z) < 1e-9)
    # Continuidad (sin saltos) a lo largo de un perfil
    xs = np.linspace(-100, 0, 400)
    prof = np.linalg.norm(displacement(np.stack([xs, np.zeros_like(xs)], -1), S, R, 18, 40, 1.5), axis=-1)
    check("perfil continuo (sin saltos > 3px/muestra)", np.max(np.abs(np.diff(prof))) < 3.0)
    # Sin NaN
    g = np.stack(np.meshgrid(np.linspace(-110, 110, 60), np.linspace(-60, 60, 30)), -1)
    check("sin NaN/Inf en grilla", np.all(np.isfinite(displacement(g, S, R, 18, 40, 1.5))))

    # SDFs Analíticos de Figuras (Círculo, Polígono, Estrella)
    Sq = (100.0, 100.0)
    check("sd_circle centro negativo", sd_circle_arc([0, 0], Sq, 0, 360, 0) < 0)
    check("sd_circle borde ~0", abs(sd_circle_arc([50, 0], Sq, 0, 360, 0)) < 1e-6)
    check("sd_circle fuera positivo", sd_circle_arc([70, 0], Sq, 0, 360, 0) > 0)
    check("sd_circle dona centro hueco positivo", sd_circle_arc([0, 0], Sq, 0, 360, 0.5) > 0)

    check("sd_polygon centro negativo", sd_regular_polygon([0, 0], Sq, 3, 0) < 0)
    check("sd_polygon vertice superior ~0", abs(sd_regular_polygon([0, -50], Sq, 3, 0)) < 1e-6)
    check("sd_polygon fuera positivo", sd_regular_polygon([0, -70], Sq, 3, 0) > 0)

    check("sd_star centro negativo", sd_star([0, 0], Sq, 5, 0.382, 0) < 0)
    check("sd_star punta ~0", abs(sd_star([0, -50], Sq, 5, 0.382, 0)) < 1e-6)
    check("sd_star fuera positivo", sd_star([0, -70], Sq, 5, 0.382, 0) > 0)

    # Modo 1: Trazo fino (ej. glifo de reloj de 8px de ancho)
    # Crear máscara sintética de 64x64 con un trazo vertical de 8px de ancho en x in [28..36]
    mask = np.zeros((64, 64), dtype=float)
    mask[:, 28:36] = 1.0

    # Si probamos con los radios viejos r1=6.3px, r2=13.3px en el borde (x=29), r2 cae en x=16 y x=42 (ambos 0!)
    # Con radios adaptados r0=1.2, r1=2.5, r2=4.0:
    def probe_grad(x, y, r0, r1, r2):
        # Muestreo centrado en pixel
        def sample(px, py):
            ix, iy = int(round(px)), int(round(py))
            if 0 <= ix < 64 and 0 <= iy < 64:
                return mask[iy, ix]
            return 0.0

        al0, ar0 = sample(x - r0, y), sample(x + r0, y)
        al1, ar1 = sample(x - r1, y), sample(x + r1, y)
        al2, ar2 = sample(x - r2, y), sample(x + r2, y)
        gx = (al0 - ar0) * 0.5 + (al1 - ar1) * 0.3 + (al2 - ar2) * 0.2
        return gx

    grad_adapted = probe_grad(28.5, 32, 1.2, 2.5, 4.0)
    check("trazo fino: gradiente adaptado no nulo en borde", abs(grad_adapted) > 0.15)
    # En el borde izquierdo (x=28.5, exterior a la izquierda), al0=0, ar0=1 => gx < 0 (apunta a la izquierda)
    check("trazo fino: gradiente apunta al exterior", grad_adapted < -0.1)

    # Refracción modo 1: desplazamiento significativo (> 5px) en borde para activar dispersión
    def mode1_optics(x, y, thickness=36.0, bezel=8.0, ior=1.5):
        def sample(px, py):
            ix, iy = int(round(px)), int(round(py))
            return mask[iy, ix] if (0 <= ix < 64 and 0 <= iy < 64) else 0.0

        r0 = 1.0
        r1 = np.clip(bezel * 0.35, 2.0, 5.0)
        r2 = np.clip(bezel * 0.75, 3.5, 9.0)

        aRight, aLeft = sample(x + r0, y), sample(x - r0, y)
        aDown, aUp = sample(x, y + r0), sample(x, y - r0)
        aR1, aL1 = sample(x + r1, y), sample(x - r1, y)
        aD1, aU1 = sample(x, y + r1), sample(x, y - r1)
        aR2, aL2 = sample(x + r2, y), sample(x - r2, y)
        aD2, aU2 = sample(x, y + r2), sample(x, y - r2)

        gx = (aLeft - aRight) * 0.5 + (aL1 - aR1) * 0.32 + (aL2 - aR2) * 0.18
        gy = (aUp - aDown) * 0.5 + (aU1 - aD1) * 0.32 + (aU2 - aD2) * 0.18
        grad = np.array([gx, gy])
        glen = np.linalg.norm(grad)
        g = grad / glen if glen > 1e-4 else np.array([0.0, -1.0])

        avgSurround = (aRight + aLeft + aDown + aUp + aR1 + aL1 + aD1 + aU1 + aR2 + aL2 + aD2 + aU2) / 12.0
        om = np.clip(1.0 - avgSurround, 0.0, 1.0)
        tilt = np.clip(glen * 2.4 + om * 1.6, 0.2, 2.5)

        n = np.array([g[0] * tilt, g[1] * tilt, 1.0])
        n /= np.linalg.norm(n)

        eta = 1.0 / ior
        i = np.array([0.0, 0.0, -1.0])
        ndi = np.dot(n, i)
        k = 1.0 - eta * eta * (1.0 - ndi * ndi)
        r = eta * i - (eta * ndi + np.sqrt(max(k, 0.0))) * n
        disp = r[:2] / max(-r[2], 0.2) * thickness

        strokeEdge = np.clip(glen * 1.5 + (om ** 1.3) * 0.85, 0.0, 1.0)
        edge = strokeEdge * (0.35 + 0.65 * max(np.dot(g, np.array([-1.0, -1.0]) / np.sqrt(2)), 0.0)) * 1.25
        return disp, edge

    disp_edge, rim_edge = mode1_optics(28.5, 32.0, thickness=36.0, bezel=8.0)
    disp_len = np.linalg.norm(disp_edge)
    check("trazo fino: desplazamiento de refraccion > 5px en borde", disp_len > 5.0)
    check("trazo fino: dispersion cromatica activada (disp^2 > 0.25)", (disp_len * disp_len) > 0.25)
    check("trazo fino: brillo especular de borde > 0.5", rim_edge > 0.5)


if __name__ == "__main__":
    run()
    print(f"\n{len(FAILS)} fallos")
    sys.exit(1 if FAILS else 0)
