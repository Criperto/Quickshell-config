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

---

## T7.4 — Verificación y Ajuste Fino de `por_defecto_2.json`

### 1. Dirección de Expansión y Coordenadas Finales
- **Detección de Colisión**: El grupo `group_1789525473872` ("Campo de contraseña") se encuentra posicionado en `posY_ratio: 0.9324` (~y 1007 px en 1080p, con borde superior en y = 943 px). El grupo "Musica" colapsado está centrado en y = 902 px (borde inferior en y = 930 px, a solo 13 px de la contraseña).
- **Decisión de Diseño**: Conforme a la sección 6.2 del plan ("si pisa, invertir la dirección: crecer hacia arriba cambiando el signo de los offsets verticales"), el reproductor expande hacia arriba:
  - Borde inferior en reposo: fijo en +28 px relativo al centro del grupo (y = 930 px en pantalla, 13 px de margen seguro sobre la contraseña).
  - Fondo expandido: 440×176 px, `groupOffsetY` se desplaza de 0 a -60 px (`902 - 60 = 842 px`), borde superior en y = 754 px donde existe espacio libre completo bajo "Fecha y Hora".
- **Coordenadas y Dimensiones Ajustadas**:
  - `shape_media_bg_1790273313628`:
    - Ancho: `lerp(402, 440, anim(expanded, spring(10, 0.65, 1, 0.5)))`
    - Alto: `lerp(56, 176, anim(expanded, spring(10, 0.65, 1, 0.5)))`
    - Offset Y: `lerp(0, -60, anim(expanded, spring(10, 0.65, 1, 0.5)))`
    - Radio: `lerp(20, 28, anim(expanded, spring(10, 0.65, 1, 0.5)))`
    - Hitbox: `consume: true, enabledWhen: "hasMedia"`
    - Acciones: `onTap: "flip(expanded)", onTapOutside: "set(expanded, 0)", onHoverExit: "delay(5000, set(expanded, 0))", onHoverEnter: "cancel()"`
  - `media_art_1790273033948`:
    - Offset X: `lerp(-171, -158, anim(expanded, spring(10, 0.65, 1, 0.5)))`
    - Offset Y: `lerp(0, -86, anim(expanded, spring(10, 0.65, 1, 0.5)))`
    - Tamaño: `lerp(40, 96, anim(expanded, spring(10, 0.65, 1, 0.5)))`
    - Radio: `lerp(10, 16, anim(expanded, spring(10, 0.65, 1, 0.5)))` (Margen exacto de 14 px respecto al borde superior e izquierdo de la tarjeta).
  - `media_title_1790273166340`:
    - Offset X: `lerp(lerp(-82, -32, anim(hasCover, spring(10, 0.65, 1, 0.5))), 56, anim(expanded, spring(10, 0.65, 1, 0.5)))`
    - Offset Y: `lerp(-10, -122, anim(expanded, spring(10, 0.65, 1, 0.5)))`
    - Ancho: `lerp(218, 300, anim(expanded, spring(10, 0.65, 1, 0.5)))`
    - Fuente: `lerp(13, 15, anim(expanded, spring(10, 0.65, 1, 0.5)))`
  - `media_artist_1790273237684`:
    - Offset X: `lerp(lerp(-139, -89, anim(hasCover, spring(10, 0.65, 1, 0.5))), 56, anim(expanded, spring(10, 0.65, 1, 0.5)))`
    - Offset Y: `lerp(10, -100, anim(expanded, spring(10, 0.65, 1, 0.5)))`
    - Ancho: `lerp(104, 300, anim(expanded, spring(10, 0.65, 1, 0.5)))`
  - `shape_progress_track_1790274100012`:
    - Offset (56, -76), 300×4 px, radio 2, color `text`, `fillAlpha: 0.25`, fadeDelay: 80 ms.
  - `shape_progress_fill_1790274100013`:
    - Offset Y: -76 px, alto 4 px, radio 2, color `accent`. Ancho dinámico `300 * mediaProgress`, offset X dinámico `56 - 150 + (300 * mediaProgress) / 2` (crecimiento anclado a la izquierda exacta en x = -94 px).
  - `media_pos_1790274100014` y `media_duration_1790274100004`:
    - Offset Y: -56 px. `media_pos` en X = -64 px (ancho 60, `textAlign: left`, alineado al extremo izquierdo de la barra en x = -94 px). `media_duration` en X = 56 px (ancho 300, `textAlign: right`, alineado al extremo derecho de la barra en x = 206 px).
  - Controles (`media_shuffle`, `media_prev`, `media_play_pause`, `media_next`, `media_loop`):
    - Offset Y: -8 px. Separación simétrica de 45 px entre iconos: X = -90 (shuffle), -45 (prev), 0 (play/pause con `uniformScale: 1.375`), +45 (next), +90 (loop).

### 2. Verificación de Casos de Prueba (Sección 6.5)
1. **Sin música**: `visibleCondition: "hasMedia"` oculta todo el grupo automáticamente; 0 llamadas innecesarias a renderers.
2. **Con música**: Se muestra colapsado a 402×56 px con apariencia idéntica a `por_defecto.json`.
3. **Click en el fondo**: Se expande fluidamente hacia arriba con curva amortiguada `spring(10, 0.65, 1, 0.5)`. Click subsecuente conmuta (`flip(expanded)`) retornando suavemente al estado colapsado.
4. **Click en controles**: `consume: true` en los botones secundarios e interactivos evita que los eventos del ratón se propaguen al fondo.
5. **Click fuera y Auto-collapse**: `onTapOutside: "set(expanded, 0)"` colapsa el reproductor. `onHoverExit: "delay(5000, set(expanded, 0))"` programa el repliegue tras 5 segundos de inactividad del cursor, cancelándose con `onHoverEnter: "cancel()"` si el usuario reingresa.
6. **Cambio de canción (portada)**: La doble interpolación anidada `lerp(lerp(-82, -32, anim(hasCover, ...)), 56, anim(expanded, ...))` garantiza que la presencia o ausencia de portada fluya con spring coordinado.
7. **Gamemode / Animaciones desactivadas**: `LockEnv.animationsAllowed` fuerza paso inmediato en animadores sin lanzar bucles ni errores.
8. **Bloqueo / Desbloqueo**: `LockContext.onReady` ejecuta `LockStateStore.reset()`, garantizando que cada sesión de bloqueo inicie siempre con `expanded = 0`.


