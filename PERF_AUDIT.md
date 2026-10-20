# Auditoría de Rendimiento de Recursos — Quickshell

## 1. Entorno de Medición
- **Versión de Quickshell:** 0.3.2 (rev 2b4501a2887d3edbeecefbdef0beceabfccec6b1)
- **Distribución:** CachyOS (Linux 6.17)
- **Allocator C:** `libjemalloc.so.2` (enlazado nativamente en `/usr/lib/libjemalloc.so.2`)
- **GPU:** AMD Radeon RX 570 (amdgpu) — VRAM 4GB
- **Monitor Principal:** HDMI-A-1 (1680x1050 @ 60Hz)

---

## 2. Línea Base Inicial (Pre-Optimización)

### 2.1 Shell Vacío vs Shell Principal (PID 1170, uptime ~2h15m)

| Métrica (`smaps_rollup`) | Shell Vacío (`/tmp/qs-empty`) | Shell Principal (PID 1170) | Delta Inicial |
| :--- | ---: | ---: | ---: |
| **VmRSS (`Rss`)** | 94,828 kB (~92.6 MB) | 220,484 kB (~215.3 MB) | +125,656 kB (+122.7 MB) |
| **PSS Total (`Pss`)** | 55,765 kB (~54.5 MB) | 164,722 kB (~160.9 MB) | +108,957 kB (+106.4 MB) |
| **PSS Anónima (`Pss_Anon`)** | 34,460 kB (~33.6 MB) | 121,628 kB (~118.8 MB) | +87,168 kB (+85.1 MB) |
| **PSS Archivos (`Pss_File`)** | 21,305 kB (~20.8 MB) | 43,094 kB (~42.1 MB) | +21,789 kB (+21.3 MB) |
| **`Private_Dirty`** | 34,460 kB | 121,628 kB | +87,168 kB |
| **`Shared_Clean`** | 70,004 kB | 70,004 kB | 0 kB |
| **Hilos (`Threads`) / FDs** | 14 hilos | 23 hilos / 210 FDs | +9 hilos |
| **CPU en Reposo** | 0.0% | 0.3% - 0.7% (despertares 5Hz `sleep 0.2`) | Despertares continuos |

### 2.2 Superficies Wayland Mapeadas Iniciales (`hyprctl layers`)
- `qs-wallpaper-bg` (1680x1050) — Layer 1 (bottom)
- `status_bar` (1680x42) — Layer 2 (top)
- `qs-dock` (1680x138) — Layer 2 (top)
- `qs-dock-edge` (1680x14) — Layer 2 (top)
- `qs-dock-icons` (1680x138) — Layer 2 (top)
- `notif_osd` (1680x1011) — Layer 3 (overlay) **[ANOMALÍA: siempre mapeado con 0 notifs]**

### 2.3 Procesos Hijos Iniciales (9 procesos persistentes)
1. `inotifywait` (`IconResolver.qml` - sin filtro `--include` en `~/.config` y `~/.cache`)
2. `sh -c while ... sleep 0.2` (`OsdManager.qml` - 5 forks/segundo de `/usr/bin/sleep`)
3. `inotifywait` (`NotificationStore.qml` - DND watcher)
4. `gdbus monitor` (`PrivacyState.qml` - login1)
5. `pactl subscribe` (`PrivacyState.qml`)
6. `inotifywait` (`PrivacyState.qml` - `/dev/video*`)
7. `inotifywait` (`RecordingState.qml` - `/run/user/1000`)
8. `gdbus monitor` (`BluetoothMonitor.qml` - login1 **[DUPLICADO]**)
9. `nmcli monitor` (`WifiMonitor.qml`)

---

## 3. Registro de Progreso por Lotes de Optimización

| Lote | Descripción | Rss Pre | Rss Post | Delta Rss | Pss_Anon Post | CPU Reposo | Estado |
| :---: | :--- | :---: | :---: | :---: | :---: | :---: | :---: |
| **1** | Procesos y timers (OsdManager, login1 gdbus, IconResolver, ClockWidget) | - | - | - | - | - | Pendiente |
| **2** | GameOverlay (statsProc, timers de fondo, MediaColorSource duplicado) | - | - | - | - | - | Pendiente |
| **3** | Imágenes y caches (Wallpapers sourceSize, MPRIS portadas, AppIcon, ListView) | - | - | - | - | - | Pendiente |
| **4** | Ventanas y LazyLoader (NotificationOsd unmap, PrivacyDotWindow, MediaPlayer) | - | - | - | - | - | Pendiente |
| **5** | Dock doble instanciación de iconos (DockIconVisual en clásico y macOS) | - | - | - | - | - | Pendiente |
| **6** | ContextMenu Lazy delegates y subpaneles FBO | - | - | - | - | - | Pendiente |
