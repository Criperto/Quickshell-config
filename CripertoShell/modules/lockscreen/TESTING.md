# Guía de Pruebas y Validación (TESTING.md)

Documento generado en la Fase 0 para estandarizar la ejecución y validación del módulo `lockscreen`.

---

## 1. Comandos de Ejecución

El punto de entrada del módulo es `modules/lockscreen/shell.qml`. Quickshell permite invocar paquetes usando `-p <directorio>`.

### 1.1 Modo Test (Recomendado para pruebas sin bloquear la sesión)
Ejecuta el lockscreen como un overlay de Wayland (`WlrLayer.Overlay`) sin invocar el protocolo `WlSessionLock`.
```bash
QS_LOCK_TEST=1 quickshell -p modules/lockscreen
```

### 1.2 Modo Editor
Carga el editor visual (`EditorState.qml`) permitiendo inspeccionar y modificar presets e inspectores.
```bash
QS_LOCK_EDIT=1 quickshell -p modules/lockscreen
```
Para abrir un preset específico directamente:
```bash
QS_LOCK_EDIT=1 QS_LOCK_PRESET=por_defecto quickshell -p modules/lockscreen
```

### 1.3 Modo Producción (WlSessionLock real)
> [!WARNING]
> Bloquea la sesión de Wayland. Para recuperar la sesión en Hyprland si ocurre un fallo:
> `hyprctl --instance 0 eval 'hl.clear_crashed_lockscreen()'`
```bash
quickshell -p modules/lockscreen
```

---

## 2. Pruebas Automáticas

### 2.1 Verificación de API de Estado (`LockscreenState.qml`)
Debe ejecutarse antes de cada commit. No debe aumentar el número de miembros faltantes respecto a la línea base.
```bash
python3 tools/check_state_api.py
```

### 2.2 Suite de Expresiones (Fase 1 en adelante)
```bash
node tools/run_expr_tests.mjs
# o desde el directorio test/
node test/lockscreen_expr.test.js
```

### 2.3 Validación de Presets (Fase 7 en adelante)
```bash
python3 tools/check_preset.py presets/lockscreens/por_defecto.json presets/lockscreens/por_defecto_2.json
```

---

## 3. Línea Base de `check_state_api.py` (Fase 0)

Salida inicial de `python3 tools/check_state_api.py` (35 miembros faltantes):

```text
baseHeight                       ['LockscreenObjectsLayer.qml']
baseWidth                        ['LockscreenObjectsLayer.qml']
circleRatio                      ['LockscreenObjectsLayer.qml']
circleStart                      ['LockscreenObjectsLayer.qml']
circleSweep                      ['LockscreenObjectsLayer.qml']
elementOpacity                   ['LockscreenObjectsLayer.qml']
expressions                      ['LockscreenObjectsLayer.qml']
groupOffsetX                     ['LockscreenObjectsLayer.qml']
groupOffsetY                     ['LockscreenObjectsLayer.qml']
parallaxFactor                   ['LockscreenObjectsLayer.qml']
parallaxFollow                   ['LockscreenObjectsLayer.qml']
perspectiveDistance              ['LockscreenObjectsLayer.qml']
perspectiveX                     ['LockscreenObjectsLayer.qml']
perspectiveY                     ['LockscreenObjectsLayer.qml']
polygonRadius                    ['LockscreenObjectsLayer.qml']
polygonSides                     ['LockscreenObjectsLayer.qml']
posX                             ['LockscreenObjectsLayer.qml']
posX_ratio                       ['LockscreenObjectsLayer.qml']
posY                             ['LockscreenObjectsLayer.qml']
posY_ratio                       ['LockscreenObjectsLayer.qml']
radiusBottomLeft                 ['LockscreenObjectsLayer.qml']
radiusBottomRight                ['LockscreenObjectsLayer.qml']
radiusIndependent                ['LockscreenObjectsLayer.qml']
radiusTopLeft                    ['LockscreenObjectsLayer.qml']
radiusTopRight                   ['LockscreenObjectsLayer.qml']
radiusUniform                    ['LockscreenObjectsLayer.qml']
rotation                         ['LockscreenObjectsLayer.qml']
scaleX                           ['LockscreenObjectsLayer.qml']
scaleY                           ['LockscreenObjectsLayer.qml']
shapeType                        ['LockscreenObjectsLayer.qml']
starPoints                       ['LockscreenObjectsLayer.qml']
starRadius                       ['LockscreenObjectsLayer.qml']
starRatio                        ['LockscreenObjectsLayer.qml']
uniformScale                     ['LockscreenObjectsLayer.qml']
visible                          ['LockSurface.qml', 'LockscreenObjectsLayer.qml']

35 miembros usados en producción sin declarar en LockscreenState
```

---

## 4. Chequeos Manuales por Fase (Sección 8)

1. **Aspecto visual**: `por_defecto.json` se ve exactamente igual que en la línea base.
2. **Mini-reproductor**:
   - Con música y sin música.
   - Con portada (`hasCover`) y sin portada.
3. **Editor**:
   - Seleccionar objetos.
   - Editar una expresión.
   - Deshacer / rehacer (`Ctrl+Z` / `Ctrl+Y`).
   - Guardar y recargar preset.
4. **Multi-monitor**:
   - Estados y animaciones no se mezclan entre pantallas.
   - Estado de variables es por preset (compartido); hover/press es por pantalla.
5. **Autenticación / Contraseña**:
   - Escritura, feedback de error, indicador de caps lock, desbloqueo exitoso.
   - `LockContext.qml` intacto.

---

## 5. Resultados Finales de Validación (Fase 8)

### 5.1 Salida Final de `check_state_api.py`
```text
0 miembros usados en producción sin declarar en LockscreenState
```
> [!NOTE]
> Se redujeron los 35 miembros faltantes de la línea base a **0 miembros faltantes**, garantizando total consistencia estática y paridad 1:1 entre `LockscreenState` y `EditorState`.

### 5.2 Salida Final de `run_expr_tests.mjs`
```text
=== Ejecutando runner de expresiones (LockExprCore.js) ===

  ✓ [PASS] cond_hasCover: hasCover
  ✓ [PASS] cond_not_hasCover: !hasCover
  ✓ [PASS] cond_hasMedia_and_isPlaying: hasMedia && isPlaying
  ✓ [PASS] cond_battery_lt_20: battery < 20
  ✓ [PASS] cond_battery_gte_50: battery >= 50
  ✓ [PASS] cond_isCapsLock: isCapsLock
  ✓ [PASS] cond_isCharging_or_hasBattery: !hasBattery || isCharging
  ✓ [PASS] cond_complex_logic: (battery > 20) && (hasCover || isPlaying)
  ✓ [PASS] math_cad_add: +15
  ✓ [PASS] math_cad_sub_assign: -=20
  ✓ [PASS] math_cad_sub: -20
  ✓ [PASS] math_cad_mul: *1.5
  ✓ [PASS] math_cad_div: /2
  ✓ [PASS] math_cad_infix_add: 50 + 25
  ✓ [PASS] math_cad_neg_sub: -32 - 50
  ✓ [PASS] math_clamp_normal: clamp(50, 0, 100)
  ✓ [PASS] math_clamp_low: clamp(-10, 0, 100)
  ✓ [PASS] math_clamp_high: clamp(150, 0, 100)
  ✓ [PASS] math_lerp: lerp(10, 100, 0.5)
  ✓ [PASS] math_map: map(battery, 0, 100, 20, 200)
  ✓ [PASS] math_min: min(10, 20)
  ✓ [PASS] math_max: max(10, 20)
  ✓ [PASS] math_abs: abs(-45)
  ✓ [PASS] math_round: round(12.7)
  ✓ [PASS] math_cos: cos(0, 50)
  ✓ [PASS] when_basic: when(hasCover, -32, -82)
  ✓ [PASS] when_baseValue: when(!hasCover, baseValue - 50, baseValue)
  ✓ [PASS] nested_when_map: when(hasMedia, map(battery, 0, 100, 10, 60), 0)
  ✓ [PASS] fail_clamp_battery_mult: clamp(battery * 3.6, 0, 360)
  ✓ [PASS] fail_min_battery_mult: min(battery * 2, 100)
  ✓ [PASS] fail_precedence_mult_add: 2 + 3 * 4
  ✓ [PASS] fail_ternary_operator: hasCover ? -32 : -82
  ✓ [PASS] fail_scientific_notation: 1e-3
  ✓ [PASS] fail_parse_quoted_easing_commas: when(hasCover, -32, -82, 350, "0.2, 0.0, 0.0, 1.0")
  ✓ [PASS] state_expanded_in_when: when(expanded, 120, 0)
  ✓ [PASS] state_expanded_in_cond: hasMedia && expanded
  ✓ [PASS] state_func_call: state('expanded')
  ✓ [PASS] anim_basic_true: anim(expanded, spring(10, 0.65, 1, 0.5))
  ✓ [PASS] anim_basic_false: anim(expanded, spring(10, 0.65, 1, 0.5))
  ✓ [PASS] anim_lerp_usage: lerp(56, 176, anim(expanded, spring(10, 0.65, 1, 0.5)))
  ✓ [PASS] anim_lerp_usage_false: lerp(56, 176, anim(expanded, spring(10, 0.65, 1, 0.5)))
  ✓ [PASS] ctx_clock_t: t * 2
  ✓ [PASS] ctx_screenW_screenH: screenW / 2
  ✓ [PASS] ctx_hour_condition: hour >= 6 && hour < 22
  ✓ [PASS] ctx_volume_lerp: lerp(0, 100, volume)
  ✓ [PASS] ctx_mpris_flags: canNext && !isShuffle
  ✓ [PASS] ctx_media_progress: lerp(0, 440, mediaProgress)
  ✓ [PASS] ctx_media_position_length: mediaPosition > 30 && mediaLength > 120
  ✓ [PASS] math_step_0: step(50, 20)
  ✓ [PASS] math_step_1: step(50, 70)
  ✓ [PASS] math_smoothstep_mid: smoothstep(0, 10, 5)
  ✓ [PASS] math_smoothstep_low: smoothstep(0, 10, -5)
  ✓ [PASS] math_smoothstep_high: smoothstep(0, 10, 15)
  ✓ [PASS] math_mod: mod(17, 5)
  ✓ [PASS] math_pow: pow(2, 4)
  ✓ [PASS] math_sqrt: sqrt(64)
  ✓ [PASS] math_floor: floor(7.9)
  ✓ [PASS] math_ceil: ceil(7.1)
  ✓ [PASS] math_sign_pos: sign(42)
  ✓ [PASS] math_sign_neg: sign(-15)
  ✓ [PASS] math_ease_inquad: ease('inQuad', 0.5)
  ✓ [PASS] math_ease_linear: ease('linear', 0.75)
  ✓ [PASS] math_ease_args_flipped: ease(0.5, 'inQuad')
  ✓ [PASS] elem_prop_read: prop('player_bg', 'width') + 10

------------------------------------------------------------
Resumen: 64 pasados, 0 fallos conocidos esperados, 0 fallos inesperados.
------------------------------------------------------------
```

### 5.3 Salida Final de `check_preset.py`
```text
Verificando preset: presets/lockscreens/por_defecto.json
  ✓ PRESET VÁLIDO (41 objetos analizados, 0 errores).

Verificando preset: presets/lockscreens/por_defecto_2.json
  ✓ PRESET VÁLIDO (46 objetos analizados, 0 errores).

============================================================
TODOS LOS PRESETS PASARON LA VALIDACIÓN CON ÉXITO.
```

