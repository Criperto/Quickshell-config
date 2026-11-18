#!/usr/bin/env -S python3 -B
"""Suite TDD de compilación, render GPU (grabToImage + PIL) y contratos del sistema de Degradados,
Máscaras Graduales (maskFeather) y Smart Cutout por Carácter.

Uso: python3 -B CripertoShell/modules/lockscreen/tools/check_gradients_and_masks.py [--gpu-only]
"""
import sys
sys.dont_write_bytecode = True
import os, re, subprocess
from PIL import Image

BASE = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
ROOT = os.path.dirname(os.path.dirname(BASE))
QSB = "/usr/lib/qt6/bin/qsb"

FAILS = []


def rd(rel, base=BASE):
    try:
        return open(os.path.join(base, rel), encoding="utf-8").read()
    except OSError:
        return ""


def check(name, cond, detail=""):
    print(("PASS " if cond else "FAIL ") + name + (f"  [{detail}]" if detail and not cond else ""))
    if not cond:
        FAILS.append(name)


def run_gpu_harness():
    out_img = "/tmp/qs_test_grad_render.png"
    if os.path.exists(out_img):
        os.remove(out_img)
    env = os.environ.copy()
    env["QS_LOCK_GRADIENT_TEST"] = "1"
    env["QML_IMPORT_PATH"] = os.path.dirname(ROOT)
    r = subprocess.run(
        ["timeout", "8", "qs", "-n", "-p", os.path.join(BASE, "shell.qml")],
        env=env, capture_output=True, text=True
    )
    check("GPU harness ejecuta limpiamente", r.returncode == 0 and os.path.exists(out_img),
          f"rc={r.returncode} {r.stderr.strip()[:200]}")
    if not os.path.exists(out_img):
        return

    im = Image.open(out_img).convert("RGBA")
    check("GPU imagen 1000x800", im.size == (1000, 800), f"size={im.size}")

    # Cell 1: Linear 3 stops (R -> G -> B)
    c1_top = im.getpixel((100, 2))
    c1_mid = im.getpixel((100, 100))
    c1_bot = im.getpixel((100, 198))
    check("C1 Lineal stop 0 rojo", c1_top[0] > 230 and c1_top[1] < 25 and c1_top[2] < 25, str(c1_top))
    check("C1 Lineal stop 1 verde", c1_mid[1] > 230 and c1_mid[0] < 25 and c1_mid[2] < 25, str(c1_mid))
    check("C1 Lineal stop 2 azul", c1_bot[2] > 230 and c1_bot[0] < 25 and c1_bot[1] < 25, str(c1_bot))

    # Cell 2: Radial (R centro -> B borde)
    c2_ctr = im.getpixel((300, 100))
    c2_edg = im.getpixel((395, 100))
    check("C2 Radial centro rojo", c2_ctr[0] > 230 and c2_ctr[2] < 25, str(c2_ctr))
    check("C2 Radial borde azul", c2_edg[2] > 230 and c2_edg[0] < 25, str(c2_edg))

    # Cell 3: Diamante (Blanco centro -> ~124 mid diag -> Negro borde)
    c3_ctr = im.getpixel((500, 100))
    c3_mid = im.getpixel((520, 120))
    c3_edg = im.getpixel((585, 100))
    check("C3 Diamante centro blanco", c3_ctr[0] > 240 and c3_ctr[1] > 240, str(c3_ctr))
    check("C3 Diamante L1 medio (~124)", 105 <= c3_mid[0] <= 145, str(c3_mid))
    check("C3 Diamante borde negro", c3_edg[0] < 15 and c3_edg[1] < 15, str(c3_edg))

    # Cell 4: Opacidad 100% -> 0% con LockAlphaMaskEffect lineal
    c4_top = im.getpixel((100, 202))
    c4_mid = im.getpixel((100, 300))
    c4_bot = im.getpixel((100, 398))
    check("C4 AlphaMask arriba opaco (>230)", c4_top[3] > 230, str(c4_top))
    check("C4 AlphaMask medio gradual (100..160)", 100 <= c4_mid[3] <= 160, str(c4_mid))
    check("C4 AlphaMask abajo transparente (<10)", c4_bot[3] < 10, str(c4_bot))

    # Cell 5: maskFeather=40 expansion monotona hacia la derecha
    c5_in = im.getpixel((250, 300))[3]
    c5_p10 = im.getpixel((310, 300))[3]
    c5_p30 = im.getpixel((330, 300))[3]
    c5_p50 = im.getpixel((350, 300))[3]
    check("C5 maskFeather interior=255 y decaimiento monotono",
          c5_in == 255 and c5_p10 > c5_p30 > c5_p50 and c5_p10 > 80 and c5_p50 == 0,
          f"{c5_in}, {c5_p10}, {c5_p30}, {c5_p50}")

    # Cell 6: strokeGradient Cyan->Magenta independiente de relleno Amarillo
    c6_l = im.getpixel((415, 300))
    c6_c = im.getpixel((500, 300))
    c6_r = im.getpixel((585, 300))
    check("C6 strokeGradient izquierdo cyan", c6_l[1] > 200 and c6_l[2] > 200 and c6_l[0] < 40, str(c6_l))
    check("C6 relleno centro amarillo", c6_c[0] > 230 and c6_c[1] > 230 and c6_c[2] < 20, str(c6_c))
    check("C6 strokeGradient derecho magenta", c6_r[0] > 200 and c6_r[2] > 200 and c6_r[1] < 40, str(c6_r))

    # Cell 10: stops via Repeater (QVariantList) conservan HEX personalizados
    c10_l = im.getpixel((405, 450))
    c10_r = im.getpixel((595, 450))
    check("C10 Repeater stops izquierdo rojo #ef4444", c10_l[0] > 200 and c10_l[1] < 110 and c10_l[2] < 110, str(c10_l))
    check("C10 Repeater stops derecho verde #22c55e", c10_r[1] > 150 and c10_r[0] < 90, str(c10_r))

    # Cell 11: stencil degradado alpha en contenedor visible:false
    c11_t = im.getpixel((700, 405))
    c11_b = im.getpixel((700, 595))
    check("C11 stencil gradiente arriba opaco", c11_t[3] > 220, str(c11_t))
    check("C11 stencil gradiente abajo transparente", c11_b[3] < 40, str(c11_b))

    # Cell 7: Angular 4 cuadrantes (R, G, B, Y)
    c7_r = im.getpixel((760, 100))
    c7_b = im.getpixel((700, 160))
    c7_l = im.getpixel((640, 100))
    c7_t = im.getpixel((700, 40))
    check("C7 Angular 0.0=rojo, 0.25=verde, 0.5=azul, 0.75=amarillo",
          c7_r[0] > 230 and c7_b[1] > 230 and c7_l[2] > 230 and c7_t[0] > 230 and c7_t[1] > 230,
          f"{c7_r}, {c7_b}, {c7_l}, {c7_t}")

    # Cell 8: Liquid Glass tintGradient
    c8_l = im.getpixel((620, 300))
    c8_r = im.getpixel((780, 300))
    check("C8 LiquidGlass tintGradient izq rojo / der azul",
          c8_l[0] > c8_l[2] + 100 and c8_r[2] > c8_r[0] + 100,
          f"{c8_l}, {c8_r}")

    # Cell 9: Smart Per-Char Split ("3" queda detras del verde, "4" salta encima del verde)
    c9_behind_top = im.getpixel((100, 450))
    c9_behind_covered = im.getpixel((100, 500))
    c9_front_covered = im.getpixel((280, 500))
    check("C9 PerChar '3' visible arriba pero cubierto detras del sujeto verde",
          c9_behind_top[0] > 230 and c9_behind_covered[1] > 230 and c9_behind_covered[0] < 20,
          f"{c9_behind_top}, {c9_behind_covered}")
    check("C9 PerChar '4' sobre limite salta al frente encima del sujeto verde",
          c9_front_covered[0] > 230 and c9_front_covered[1] < 20,
          str(c9_front_covered))

    # Cell 12: Regresión lqMaskWrap + hideSource con toggle false -> true
    c12_left = im.getpixel((50, 700))
    c12_right = im.getpixel((150, 700))
    check("C12 lqMaskWrap hideSource toggle conserva lado visible cyan",
          c12_left[2] > 220 and c12_left[3] > 220, str(c12_left))
    check("C12 lqMaskWrap hideSource toggle recorta lado oculto",
          c12_right[3] < 20, str(c12_right))

    # Cell 13: Regresión texto sólido normal con charPass toggle false -> true
    c13_left_box = [im.getpixel((x, y)) for x in range(215, 295, 5) for y in range(630, 770, 5)]
    c13_right_box = [im.getpixel((x, y)) for x in range(305, 385, 5) for y in range(630, 770, 5)]
    c13_left_max_r = max(p[0] for p in c13_left_box)
    c13_left_max_a = max(p[3] for p in c13_left_box)
    c13_right_max_a = max(p[3] for p in c13_right_box)
    check("C13 texto normal sólido izquierdo visible tras toggle false->true",
          c13_left_max_r > 220 and c13_left_max_a > 220,
          f"maxR={c13_left_max_r}, maxA={c13_left_max_a}")
    check("C13 lado derecho recortado tras toggle false->true",
          c13_right_max_a < 20,
          f"rightMaxA={c13_right_max_a}")

    # Cell 14: Círculo EditableShape con strokeGradient 6px sin aplanamiento en bordes cardinales
    c14_right_edge = sum(1 for y in range(625, 775) if im.getpixel((574, y))[3] > 200)
    c14_top_center = im.getpixel((500, 628))
    check("C14 círculo EditableShape stroke 6px sin corte plano derecho",
          c14_right_edge < 28, f"rightEdgeBrightPx={c14_right_edge}")
    check("C14 círculo EditableShape stroke 6px visible en polo superior",
          c14_top_center[1] > 200 and c14_top_center[2] > 200 and c14_top_center[3] > 200, str(c14_top_center))

    # Cell 15: Reloj en 4 dígitos independientes (timeFormat 7, 8, 9, 10)
    for label, x0, y0, ch_idx in [("h1(tf=7)", 600, 600, 0), ("h2(tf=8)", 700, 600, 1),
                                  ("m1(tf=9)", 600, 700, 2), ("m2(tf=10)", 700, 700, 0)]:
        box = [im.getpixel((x, y)) for x in range(x0 + 15, x0 + 85, 3) for y in range(y0 + 15, y0 + 85, 3)]
        max_a = max(p[3] for p in box)
        check(f"C15 dígito reloj {label} renderiza con píxeles visibles", max_a > 200, f"maxA={max_a}")

    # Cell 16 (800, 0): Loader false -> true para LockGradientEffect dentro de stencil
    c16_top = im.getpixel((900, 12))
    c16_bot = im.getpixel((900, 188))
    check("C16 stencil Loader dinámico conserva opacidad superior",
          c16_top[0] > 210 and c16_top[2] > 130 and c16_top[3] > 210, str(c16_top))
    check("C16 stencil Loader dinámico atenúa opacidad inferior",
          c16_bot[3] < 35, str(c16_bot))

    # Cell 17 (800, 200): Caché compartida LockMaskFeatherEffect (hideSource:true)
    c17_left = im.getpixel((840, 300))
    c17_e1 = im.getpixel((882, 300))[3]
    c17_e2 = im.getpixel((890, 300))[3]
    c17_e3 = im.getpixel((898, 300))[3]
    c17_right = im.getpixel((960, 300))
    check("C17 feather compartido conserva lado visible verde/cyan",
          c17_left[1] > 220 and c17_left[3] > 220, str(c17_left))
    check("C17 feather compartido suaviza borde central monotono",
          255 >= c17_e1 > c17_e2 > c17_e3 > 0, f"{c17_e1}, {c17_e2}, {c17_e3}")
    check("C17 feather compartido recorta lado enmascarado",
          c17_right[3] < 20, str(c17_right))

    # Cell 18 (800, 400): LockLiquidGlass con tintGradLoader activo desde frame inicial
    c18_left = im.getpixel((845, 500))
    c18_right = im.getpixel((955, 500))
    check("C18 LockLiquidGlass tiñe rojo en extremo izquierdo del degradado",
          c18_left[0] > 140 and c18_left[2] < 80, str(c18_left))
    check("C18 LockLiquidGlass tiñe azul en extremo derecho del degradado",
          c18_right[2] > 140 and c18_right[0] < 80, str(c18_right))


def main():
    gpu_only = "--gpu-only" in sys.argv

    # 1. Compilación QSB de todos los shaders
    for s in ["gradient_fill", "alpha_mask", "mask_feather", "liquid_glass"]:
        frag = os.path.join(ROOT, f"Services/shaders/{s}.frag")
        qsb = os.path.join(ROOT, f"Services/shaders/{s}.frag.qsb")
        check(f"shader {s}.frag existe", os.path.exists(frag))
        check(f"shader {s}.frag.qsb existe", os.path.exists(qsb))
        if os.path.exists(frag) and os.path.exists(QSB):
            tmp = f"/tmp/check_{s}.qsb"
            r = subprocess.run([QSB, "--glsl", "100 es,120,150", "--hlsl", "50", "--msl", "12", "-o", tmp, frag],
                               capture_output=True, text=True)
            check(f"shader {s}.frag compila con qsb", r.returncode == 0, r.stderr.strip()[:200])
            if os.path.exists(tmp):
                os.remove(tmp)

    # 2. Render GPU real
    run_gpu_harness()

    if not gpu_only:
        # 3. Contratos de integración (deben pasar al concluir la implementación)
        ls, es = rd("LockscreenState.qml"), rd("editor/EditorState.qml")
        pm, cp = rd("editor/PresetManager.qml"), rd("tools/check_preset.py")
        for prop in ["gradient", "strokeGradient", "maskFeather"]:
            check(f"LockscreenState declara '{prop}'", re.search(rf"property\s+\w+\s+{prop}\b", ls) is not None)
            check(f"EditorState declara '{prop}'", re.search(rf"property\s+\w+\s+{prop}\b", es) is not None)
            check(f"PresetManager persiste '{prop}'", prop in pm)

        check("check_preset VALID_EXPR_KEYS incluye 'maskFeather'",
              '"maskFeather"' in cp or "'maskFeather'" in cp)
        check("LockGradientUtils existe y usa clone()", "function clone(" in rd("LockGradientUtils.qml"))
        check("ShapeGeometrySection permite relleno/degradado cuando isMask=true",
              "isMask" in rd("editor/inspector/ShapeGeometrySection.qml") and "GradientEditorSection" in rd("editor/inspector/ShapeGeometrySection.qml"))
        check("GradientGizmoOverlay existe", bool(rd("editor/GradientGizmoOverlay.qml")))
        check("TransformGizmo monta GradientGizmoOverlay", "GradientGizmoOverlay" in rd("editor/TransformGizmo.qml"))
        check("WallpaperMaskSection expone slider maskFeather", "maskFeather" in rd("editor/inspector/WallpaperMaskSection.qml"))

        layer = rd("LockscreenObjectsLayer.qml")
        clk = rd("widgets/EditableClock.qml")
        check("LockscreenObjectsLayer usa LockAlphaMaskEffect", "LockAlphaMaskEffect" in layer)
        check("LockscreenObjectsLayer usa LockMaskFeatherEffect", "LockMaskFeatherEffect" in layer)
        check("EditableClock soporta per-character depth cutout (charPassMode)", "charPassMode" in clk)
        check("LockscreenObjectsLayer renderiza frontCharRepeater para caracteres sobre límite", "frontCharRepeater" in layer)
        check("LockscreenObjectsLayer usa wpFeatherCacheRepeater compartido y maxActiveWpMaskZ",
              "wpFeatherCacheRepeater" in layer and "maxActiveWpMaskZ" in layer)
        check("EditorState expone copyGradient, pasteGradient, gradientGizmoVisible e isCompositeClock2x2",
              "copiedGradient" in es and "function copyGradient(" in es and "function pasteGradient(" in es
              and "gradientGizmoVisible" in es and "isCompositeClock2x2" in es)
        lg = rd("widgets/LockLiquidGlass.qml")
        check("LockLiquidGlass usa tintGradLoader bajo demanda", "tintGradLoader" in lg)
        typo = rd("editor/inspector/TypographySection.qml")
        lp = rd("editor/LayersPanel.qml")
        check("LayersPanel expone plantilla compuesta Reloj 2x2", "isCompositeClock2x2" in lp)
        for fmt in (7, 8, 9, 10):
            check(f"EditableClock soporta timeFormat === {fmt}", f"tf === {fmt}" in clk)
            check(f"TypographySection expone formatIndex: {fmt}", f"formatIndex: {fmt}" in typo)
            check(f"LayersPanel expone plantilla timeFormat: {fmt}", f"timeFormat: {fmt}" in lp)

    print(f"\n{len(FAILS)} checks fallidos")
    return 1 if FAILS else 0


if __name__ == "__main__":
    sys.exit(main())
