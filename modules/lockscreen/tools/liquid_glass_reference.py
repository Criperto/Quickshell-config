#!/usr/bin/env -S python3 -B
"""Modelo de referencia (CPU/numpy) del shader liquid_glass y sus invariantes.

Define el contrato matemático que debe cumplir `widgets/shaders/liquid_glass.frag`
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


if __name__ == "__main__":
    run()
    print(f"\n{len(FAILS)} fallos")
    sys.exit(1 if FAILS else 0)
