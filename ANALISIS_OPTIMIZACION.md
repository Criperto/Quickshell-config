# Análisis de Optimización — QuickShell

> Fecha: 2026-07-07
> Proyecto: `/home/tomas/.config/quickshell`

---

## Resumen Ejecutivo

El shell actual tiene **~164 wake-ups por minuto** en timers always-on más procesos spawn asociados. Las optimizaciones propuestas pueden reducir esto a **~18/min**, eliminando ~188 procesos/minuto.

---

## Auditoría Completa de Timers y Polling

### Timers Permanentes (repeat:true, siempre activos)

| # | Archivo | Intervalo | Procesos que spawnea | ¿Siempre activo? | Impacto |
|---|---------|-----------|---------------------|------------------|---------|
| 1 | `PrivacyState.qml` | **3000ms** | `lsof /dev/video*`, `pw-dump | python3` (mic), `loginctl + ps` (ssh), `pw-dump | python3` (cast) | **SÍ** | **🔥 ALTO** — el más pesado |
| 2 | `RecordingState.qml` | **500ms** | Bash: lee `/dev/shm/rec-pid` + `/dev/shm/rec-status`, `kill -0` | **SÍ** | **🔥 ALTO** — 120 spawns/min |
| 3 | `RecordingState.qml` | **3000ms** | Bash: `hyprctl monitors -j | jq` (FPS) | **SÍ** | BAJO |
| 4 | `CpuPowerService.qml` | **15000ms** | `cat /sys/devices/system/cpu/cpu0/cpufreq/scaling_governor` | **SÍ** | BAJO (pero innecesario) |
| 5 | `BatteryState.qml` | **1800000ms** (30min) | Push histórico (en memoria, sin proceso) | **SÍ** | INSIGNIFICANTE |
| 6 | `BatteryState.qml` | **3000ms** | `test -f ~/.config/quickshell/battery_sim.txt` | Condicional (no gamemode) | BAJO |
| 7 | `WifiMonitor.qml` | **5000ms** | `nmcli` list + `nmcli` status | Condicional (conectado + no gamemode) | BAJO |
| 8 | `MainPanel.qml` | **1000ms** | `Hyprland.refreshToplevels()` (en memoria) | Condicional (autoHide o privacyDot) | BAJO |
| 9 | `OverviewState.qml` | **500ms** | `hyprctl clients -j` | Solo cuando overview visible | BAJO |
| 10 | `DateTimeState.qml` | **5000ms** | `timedatectl show` | Solo cuando config datetime abierto | BAJO |

### Timers de Animación (esperados para UX, bien gateados)

- **WaveProgressBar.qml** — 16ms (~60fps), gateado por `playing && !dragging && visible && opacity > 0.01 && amplitude > 0.01 && window.visible`
- **AppletManager.qml** — 16ms, one-shot linger
- Varios debounce one-shot (polkit, emoji picker, shortcuts viewer)

---

## Plan de Optimización

### 🔴 Prioridad Alta

#### 1. PrivacyState.qml — 3s → 10s (o 15s)

**Problema:** Cada 3 segundos se ejecutan **4 procesos pesados** en secuencia:
- `lsof -F c /dev/video*` (cámara)
- `pw-dump | python3` ~40 líneas Python (micrófono vía PipeWire)
- `loginctl list-sessions` + loop `loginctl show-session` + `ps` (SSH)
- `pw-dump | python3` ~80 líneas Python (screencast con link-following)

**Impacto:** ~20-50ms de overhead de proceso cada 3s. ~400-1000 CPU wake-ups/minuto.

**Solución:** Aumentar `interval: 3000` → `interval: 10000`. El estado de cámara/mic/SSH/cast no cambia a granularidad de 3s para un simple punto indicador.

**Ahorro estimado:** ~56 procesos/minuto eliminados, ~14 wake-ups/min.

---

#### 2. RecordingState.qml — 500ms → inotifywait (0 polling)

**Problema:** Cada 500ms se ejecuta `bash -c` para:
1. Leer `$XDG_RUNTIME_DIR/rec-pid` (fallback `/dev/shm/rec-pid`) y hacer `kill -0 "$pid"`
2. Leer `$XDG_RUNTIME_DIR/rec-status` (fallback `/dev/shm/rec-status`) y buscar status line

**Impacto:** 120 procesos/minuto.

**Solución:** Reemplazar con `inotifywait -m -e close_write` persistente sobre ambos archivos. Patrón ya probado en `NotificationStore.qml:356`:

```qml
command: ["sh", "-c", "touch " + dndFilePath + " && exec inotifywait -m -q -e close_write --format '%e' " + dndFilePath]
```

**Ahorro estimado:** 120 procesos/minuto eliminados, 120 wake-ups/min.

---

### 🟡 Prioridad Media

#### 3. CpuPowerService.qml — Eliminar timer 15s

**Problema:** Cada 15s se lee `scaling_governor` vía `cat`. El governor **solo cambia cuando el usuario explícitamente lo cambia** desde la UI o vía `setGovernor()`. Entre cambios, se lee el mismo valor miles de veces.

**Solución:** 
- Remover el timer completamente
- Refrescar `currentGovernor` solo en `Component.onCompleted` + después de que `setGovernor()` complete
- `GamemodeService` depende de `currentGovernor === "powersave"`, pero sabemos exactamente cuándo cambia

**Alternativa (si se necesitan cambios externos):** Aumentar a 60s o 5min, o intentar `inotifywait` sobre el sysfs (no soportado en todos los kernels).

**Ahorro estimado:** ~4 procesos/minuto eliminados.

---

### 🟢 Prioridad Baja

#### 4. WifiMonitor.qml — Fallback 5s → 30s

**Problema:** Ya existe un proceso persistente `nmcli monitor` (línea 61, `running: true`) que emite eventos de NetworkManager en tiempo real. El timer de 5s es un **fallback defensivo** por si `nmcli monitor` falla.

**Solución:** Aumentar `interval: 5000` → `interval: 30000`. El monitor reactivo maneja cambios reales; el timer es solo red de seguridad.

**Nota:** El timer ya está gateado por `WifiState.isConnected && !GamemodeService.gamemodeActive` — bien.

**Ahorro estimado:** ~8 procesos/minuto eliminados.

---

## Buenas Prácticas Observadas (mantener)

- ✅ **Gamemode gating**: Múltiples timers se suprimen durante gamemode
- ✅ **Popup-gated intervals**: BatteryState aumenta frecuencia solo cuando el popup está abierto
- ✅ **Visibility gating**: WaveProgressBar solo corre animación cuando visible
- ✅ **Timer guarding**: Todos los timers checkean `if (!proc.running)` antes de spawnear
- ✅ **Alternativas reactivas**: UPower (DBus), `nmcli monitor`, `inotifywait`, `FileView` usados donde es posible

---

## Resumen de Impacto

| Cambio | Procesos/min ahorrados | Wake-ups/min ahorrados |
|--------|------------------------|------------------------|
| PrivacyState 3s→10s | ~56 | ~14 |
| RecordingState inotify | ~120 | ~120 |
| CpuPowerService sin timer | ~4 | ~4 |
| WifiMonitor 5s→30s | ~8 | ~8 |
| **Total** | **~188/min** | **~146/min** |

**Estado final estimado:** de ~164 wake-ups/min a ~18 wake-ups/min.

---

## Archivos a Modificar

| Archivo | Cambio |
|---------|--------|
| `src/controls/privacy/PrivacyState.qml` | `interval: 3000` → `interval: 10000` |
| `src/controls/recording/RecordingState.qml` | Timer 500ms → `inotifywait` persistente |
| `src/services/CpuPowerService.qml` | Eliminar timer, refrescar solo en eventos |
| `src/controls/wifi/WifiMonitor.qml` | `interval: 5000` → `interval: 30000` |
