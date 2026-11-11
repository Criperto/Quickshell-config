#!/usr/bin/env -S python3 -B
"""Contrato de integración de Liquid Glass / Desenfoque en modules/lockscreen.

TDD: estos checks deben FALLAR antes de implementar y PASAR al terminar.
Uso: python3 -B modules/lockscreen/tools/check_liquid_glass.py
"""
import sys
sys.dont_write_bytecode = True
import os, re, subprocess, json, glob

BASE = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
ROOT = os.path.dirname(os.path.dirname(BASE))
QSB = "/usr/lib/qt6/bin/qsb"
LIQUID_KEYS = ["liquidGlassEnabled", "liquidBezel", "liquidThickness", "liquidIor", "liquidDispersion",
               "liquidFrost", "liquidSaturation", "liquidRim", "liquidLightAngle", "liquidTintAmount"]
SLIDER_KEYS = LIQUID_KEYS[1:]
WIDGETS = ["EditableShape", "EditableClock", "EditableBattery", "EditableMedia", "EditablePasswordInput",
           "EditablePowerButton", "EditableMediaButton", "EditablePasswordSubmit", "EditableWeatherIcon"]
SHADER_UNIFORMS = ["itemSize", "cornerRadii", "bezel", "ior", "thickness", "dispersion", "frost", "saturation",
                   "tintAmount", "rim", "shapeMode", "rotationRad", "centerPos", "screenSize", "lightDir"]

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


def main():
    # 1. Shader fuente + QSB compilable
    frag_path = os.path.join(ROOT, "Services/shaders/liquid_glass.frag")
    qsb_path = os.path.join(ROOT, "Services/shaders/liquid_glass.frag.qsb")
    frag = rd("Services/shaders/liquid_glass.frag", base=ROOT)
    check("shader liquid_glass.frag existe", bool(frag))
    for u in SHADER_UNIFORMS:
        check(f"shader declara uniform '{u}'", re.search(rf"\b{u}\b", frag) is not None)
    check("shader usa sdRoundedBox4", "sdRoundedBox4" in frag)
    check("shader tiene sampler maskSrc (binding 2)", re.search(r"binding\s*=\s*2\)\s*uniform sampler2D maskSrc", frag) is not None)
    if frag and os.path.exists(QSB):
        out = "/tmp/lg_contract_check.qsb"
        r = subprocess.run([QSB, "--glsl", "100 es,120,150", "--hlsl", "50", "--msl", "12", "-o", out,
                            frag_path], capture_output=True, text=True)
        check("shader compila con qsb", r.returncode == 0, r.stderr.strip()[:200])
        if os.path.exists(out):
            os.remove(out)
    else:
        check("shader compila con qsb", False, "sin fuente o sin qsb")
    check("liquid_glass.frag.qsb versionado", os.path.exists(qsb_path))

    # 2. Componente registrado
    check("LockLiquidGlass.qml existe", bool(rd("widgets/LockLiquidGlass.qml")))
    check("LockLiquidGlass registrado en qmldir", "LockLiquidGlass" in rd("widgets/qmldir"))
    llg = rd("widgets/LockLiquidGlass.qml")
    check("LockLiquidGlass gateado por gamemode", "gamemodeActive" in llg)
    check("LockLiquidGlass sin imports relativos de singletons", not re.search(r'import\s+"\.\.', llg))

    # 3. Estado: paridad LockscreenState / EditorState
    ls, es = rd("LockscreenState.qml"), rd("editor/EditorState.qml")
    for k in LIQUID_KEYS + ["blurEnabled", "blurAmount", "blurMax", "glassTintOpacity"]:
        check(f"LockscreenState declara '{k}'", re.search(rf"property\s+\w+\s+{k}\b", ls) is not None)
        check(f"EditorState maneja '{k}'", k in es)
    check("exclusión mutua blur<->liquid en EditorState",
          re.search(r"liquidGlassEnabled[^\n]*\n?[^\n]*blurEnabled\s*=\s*false", es) is not None
          or re.search(r"blurEnabled[^\n]*\n?[^\n]*liquidGlassEnabled\s*=\s*false", es) is not None)

    # 4. Presets / validador
    pm = rd("editor/PresetManager.qml")
    cp = rd("tools/check_preset.py")
    for k in LIQUID_KEYS:
        check(f"PresetManager persiste '{k}'", k in pm)
    for k in SLIDER_KEYS + ["blurAmount", "blurMax", "glassTintOpacity"]:
        check(f"check_preset VALID_EXPR_KEYS incluye '{k}'", f"'{k}'" in cp or f'"{k}"' in cp)

    # 5. Inspector: renombrado + controles
    fx = rd("editor/inspector/EffectsSection.qml")
    check("inspector sin 'Frosted Glass'", "Frosted Glass" not in fx and "frosted" not in fx.lower().replace("frosted_glass", ""))
    check("inspector tiene 'Desenfoque'", "Desenfoque" in fx)
    check("inspector tiene 'Liquid Glass'", "Liquid Glass" in fx)
    for k in LIQUID_KEYS:
        check(f"inspector expone '{k}'", k in fx)

    # 6. Capa compartida + wrapper
    layer, wrap = rd("LockscreenObjectsLayer.qml"), rd("widgets/WidgetWrapper.qml")
    check("capa define sharedWallpaperGlassSource", "sharedWallpaperGlassSource" in layer)
    check("capa define hasActiveLiquidGlass", "hasActiveLiquidGlass" in layer)
    check("wrapper recibe sharedWallpaperGlassSource", "sharedWallpaperGlassSource" in wrap)
    check("wrapper resuelve liquidBezel", "liquidBezel" in wrap)

    # 7. Cada widget integra Liquid Glass
    for w in WIDGETS:
        src = rd(f"widgets/{w}.qml")
        check(f"{w} integra LockLiquidGlass", "LockLiquidGlass" in src)

    # 7.1 EditableShape: evaluación analítica directa en shader (sin máscara rasterizada)
    shape_src = rd("widgets/EditableShape.qml")
    check("EditableShape shapeMode analítico para círculo (2.0)", "2.0" in shape_src)
    check("EditableShape shapeMode analítico para polígono (3.0)", "3.0" in shape_src)
    check("EditableShape shapeMode analítico para estrella (4.0)", "4.0" in shape_src)
    check("EditableShape pasa shapeParams a LockLiquidGlass", "shapeParams:" in shape_src)

    # 7.2 EditableClock.qml: máscara local sin desfases de pantalla, con clip y mipmap
    clock_src = rd("widgets/EditableClock.qml")
    clk_mask_match = re.search(r"id:\s*clockLiquidMask[\s\S]*?LockLiquidGlass", clock_src)
    clk_mask_block = clk_mask_match.group(0) if clk_mask_match else ""
    check("EditableClock clockLiquidMask con clip para textos con viewport",
          "clip: root.isViewportConstrainedText" in clk_mask_block)
    check("EditableClock clockLiquidMask sin x/y en espacio de pantalla",
          not re.search(r"id:\s*clockLiquidMask\s*\n\s*x:\s*root\.", clk_mask_block))
    check("EditableClock clockLiquidMask con layer.mipmap para filtrado suave",
          "layer.mipmap: true" in clk_mask_block)

    # 7.3 liquid_glass.frag: uniform shapeParams y SDFs analíticos para figuras
    check("liquid_glass.frag declara uniform 'shapeParams'", "vec4 shapeParams;" in frag)
    check("liquid_glass.frag declara sdCircleArc", "sdCircleArc(" in frag)
    check("liquid_glass.frag declara sdRegularPolygon", "sdRegularPolygon(" in frag)
    check("liquid_glass.frag declara sdStar", "sdStar(" in frag)
    check("LockLiquidGlass expone shapeParams", "shapeParams" in llg)

    # 7.4 LockscreenObjectsLayer fija textureSize nativo en sharedWallpaperGlassSourceItem
    layer_src = rd("LockscreenObjectsLayer.qml")
    check("LockscreenObjectsLayer fija textureSize en sharedWallpaperGlassSourceItem",
          "textureSize:" in layer_src and "sharedWallpaperGlassSourceItem" in layer_src)

    # 7.6 Preset por_defecto_liquid.json: SF Pro Display en reloj y blur restaurado
    preset_path = os.path.join(ROOT, "presets/lockscreens/por_defecto_liquid.json")
    if os.path.exists(preset_path):
        try:
            with open(preset_path, "r", encoding="utf-8") as pf:
                pdata = json.load(pf)
            objs = {o.get("id"): o for o in pdata.get("objects", [])}
            w_icon = objs.get("weather_icon_1", {})
            clock_o = objs.get("clock_1", {})
            check("weather_icon_1 desactivado en por_defecto_liquid", w_icon.get("liquidGlassEnabled") is False)
            check("clock_1 usa SF Pro Display", clock_o.get("customFontFamily") == "SF Pro Display")
            check("clock_1 useSystemFont activo", clock_o.get("useSystemFont") is True)
            check("clock_1 liquidFrost restaurado (>= 1.0)", clock_o.get("liquidFrost", 0) >= 1.0)
            check("clock_1 preserva fontWeight == 400", clock_o.get("fontWeight") == 400)
        except Exception as e:
            check("preset por_defecto_liquid legible", False, str(e))
    else:
        check("preset por_defecto_liquid existe", False)

    # 8. Higiene (reglas AGENTS.md)
    for f in glob.glob(os.path.join(BASE, "widgets/**/*.qml"), recursive=True) + [os.path.join(BASE, "widgets/LockLiquidGlass.qml")]:
        t = open(f, encoding="utf-8").read() if os.path.exists(f) else ""
        if re.search(r"\b(RotationAnimator|OpacityAnimator|ScaleAnimator)\s*\{", t):
            check(f"sin animadores render-thread en {os.path.basename(f)}", False)
    check("sin /home/tomas/ hardcodeado en LockLiquidGlass", "/home/tomas/" not in llg)

    # 9. Textos i18n: ya no debe quedar 'Frosted' en traducciones del editor
    leftovers = []
    for f in glob.glob(os.path.join(ROOT, "languages/*/*.json")):
        if re.search(r"frosted", open(f, encoding="utf-8").read(), re.I):
            leftovers.append(os.path.relpath(f, ROOT))
    check("sin 'Frosted' en languages/*", not leftovers, ",".join(leftovers[:3]))

    print(f"\n{len(FAILS)} checks fallidos")
    return 1 if FAILS else 0


if __name__ == "__main__":
    sys.exit(main())
