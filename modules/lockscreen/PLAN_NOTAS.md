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

