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
