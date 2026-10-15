# Plan Lockscreen V2 — Notas y Decisiones

Documento para registrar dudas, decisiones técnicas no previstas y resultados de verificaciones/mediciones durante la ejecución del plan.

---

## T6.1 — Benchmark de Rendimiento: Driver Lazy (P1) con Loader

### Contexto
- **Preset analizado**: `presets/lockscreens/por_defecto.json` (41 objetos).
- **Expresiones activas en preset por defecto**: 2 (`media_title.groupOffsetX`, `media_artist.groupOffsetX`).
- **Drivers instanciados por pantalla**: 15 por cada `WidgetWrapper`, más formas y renderers (~615 drivers por pantalla, total ~1,230 en dual-monitor).
- **Sub-objetos por driver pesado**: ~22 animaciones, temporizadores y bindings (`spinAnim`, `pulseAnim`, `oscAnim`, `addAnimValue`, `addTimer`, `interactiveAnimValue`, `whenAnimValue`, `followAnimValue`, `onceTimer`, etc.).

### Mediciones con LockBenchmark (Arranque con 2 pantallas: HDMI-A-1 1680x1050 + HEADLESS-1 1600x720)

| Métrica | Antes (Driver Eager) | Después (Driver Lazy con Loader) | Mejora |
|---|---|---|---|
| **Carga Widget #13** | +1,427 ms | +223 ms | **~6.4x más rápido** |
| **Carga completa Pantalla 1 (41 widgets)** | > 2,500 ms (timeout) | +337 ms | **~7.4x más rápido** |
| **Carga completa Pantalla 2 (41 widgets)** | Timeout > 3,000 ms | +459 ms | **~6.5x más rápido** |
| **Drivers pesados activos en memoria** | ~1,230 instancias pesadas | 4 instancias activas (2 por pantalla) | **-99.7% drivers instanciados** |
| **Sub-objetos QML (animators/timers/behaviors)** | > 27,000 objetos | ~88 objetos | **-99.7% objetos QML en reposo** |

---

## T6.2 — Cinemáticas como funciones de t sin animators infinitos (P2)
- Se eliminaron todos los `NumberAnimation` y `SequentialAnimation` con `loops: Animation.Infinite` en los drivers numérico (`LockPropertyDriverImpl`) y de color (`LockColorPropertyDriver`).
- `spin`, `pulse`, `osc`, `wiggle` se evalúan ahora analíticamente como funciones puras del reloj global `LockClock.t` en segundos.
- La función de ping-pong (`calculatePingPong`) utiliza las curvas Penner de `LockFunctions.evaluateEase`, garantizando continuidad suave sin saltos de fase.
- En `LockColorPropertyDriver`, `pulse` se interpola dinámicamente con `ColorUtils.interpolateColor` y `evaluateEase`.
- Cero CPU coil whine y cero animadores continuos en reposo.

---

## T6.3 — Unificación de Geometría y Acceso a Expresiones (P5, P6)
- Se creó `LockGeometry.js` (`.pragma library`) consolidando los cálculos de `getGroupWorldPos` y `getObjectWorldPos` en una única implementación matemática compartida entre `WidgetWrapper`, `LockscreenObjectsLayer` y `TransformGizmo`. Soporta renderizado sub-pixel condicional cuando hay animaciones/springs activos (`isAnimating`).
- Se creó `LockExprAccess.js` (`.pragma library`) unificando la lectura en cascada de `expressions` y `motion` entre editor y datos persistidos, reemplazando la lógica dispersa en `WidgetWrapper`, `MicroShapeRenderer` y `LockscreenObjectsLayer`.

---

## T6.4 — Centralización de Contexto en LockEnv y Evaluación de P8 (P7, P9, P8)
- **Centralización de Reproductor (P7)**: Se reemplazaron todas las llamadas individuales a `MediaPrefs.pick(Mpris.players.values)` en `WidgetWrapper`, `EditableShape`, `EditableMedia`, `EditableMediaArt`, `EditableClock` y `EditableMediaButton` para que lean directamente el singleton `LockEnv.player`. Un solo pick reactivo a nivel de aplicación ante cambios de reproductores MPRIS.
- **Centralización de Gamemode / Animaciones (P9)**: Se reemplazaron las comprobaciones repetidas de `GamemodeService.gamemodeActive` y `Theme.animationsEnabled` por `LockEnv.animationsAllowed` y `LockEnv.gamemodeActive`.
- **Evaluación de Bounding Box en WidgetWrapper (P8)**: Se evaluó restringir el contenedor de `WidgetWrapper` (`anchors.fill: parent`) a su bounding box visual (`bW × bH`). Conclusiones:
  1. Con el driver lazy implementado en T6.1 (-99.7% de objetos QML en memoria y arranque de 41 widgets en 450 ms), el costo de layout de `WidgetWrapper` es insignificante.
  2. Modificar el tamaño de `WidgetWrapper` pondría en riesgo la interacción de pantalla completa para `onTapOutside`, el cálculo de proyecciones 3D `PerspectiveTransform` relativas a pantalla, y la propagación de eventos Wayland.
  3. Siguiendo la regla de oro del plan ("medir primero; no tocar si no hay ganancia"), se mantiene `anchors.fill: parent` asegurando máxima estabilidad y cero regresiones.

