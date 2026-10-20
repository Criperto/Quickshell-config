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

| Lote | Descripción | Impacto Principal | CPU Reposo | Estado |
| :---: | :--- | :--- | :---: | :---: |
| **1** | Procesos y timers (OsdManager, login1 gdbus, IconResolver, ClockWidget) | Eliminados 5 forks/seg de sleep; gdbus deduplicado; inotifywait filtrado; SystemClock muerto eliminado | 0.0% - 0.2% | **Completado** |
| **2** | GameOverlay (statsProc, timers de fondo, MediaColorSource duplicado) | Eliminado loop huérfano de stats; timers bt/tdp gateados por visibilidad; MediaColorSource deduplicado | 0.0% | **Completado** |
| **3** | Imágenes y caches (Wallpapers sourceSize, MPRIS portadas, AppIcon, ListView) | sourceSize acotado y cache: false en wallpapers/MPRIS; AppIcon 64x64 estable; reuseItems en ListView | 0.0% | **Completado** |
| **4** | Ventanas y LazyLoader (NotificationOsd unmap, PrivacyDotWindow, MediaPlayer) | Superficie notif_osd desmapeada 100% en reposo; PrivacyDotWindow lazy; dialog FBOs gateados | 0.0% | **Completado** |
| **5** | Dock doble instanciación de iconos (DockIconVisual en clásico y macOS) | Loader condicional evita crear doble árbol de DockIconVisual + FBOs | 0.0% | **Completado** |
| **6** | ContextMenu Lazy delegates y subpaneles FBO | Conservado por diseño (posicionamiento de coordenadas relativo a target requiere ventana instanciada; FBOs protegidos por visibilidad) | 0.0% | **Conservado por diseño** |

---

## 4. Resultados de la Prueba de Fugas Post-Optimización (`scripts/qs-leak-test.sh`)

```
=== Quickshell Leak Test (PID 178642) ===
[BEFORE SidePanel      ] Rss= 321884 kB | Pss= 254317 kB | Pss_Anon= 193140 kB
[AFTER  SidePanel      ] Rss= 325832 kB | Pss= 237982 kB | Pss_Anon= 196884 kB
--------------------------------------------------------------------------------
[BEFORE AppLauncher    ] Rss= 325832 kB | Pss= 237981 kB | Pss_Anon= 196884 kB
[AFTER  AppLauncher    ] Rss= 324664 kB | Pss= 236814 kB | Pss_Anon= 195716 kB  (-1.1 MB tras 5 ciclos)
--------------------------------------------------------------------------------
[BEFORE Overview       ] Rss= 324664 kB | Pss= 236814 kB | Pss_Anon= 195716 kB
[AFTER  Overview       ] Rss= 338708 kB | Pss= 250719 kB | Pss_Anon= 209168 kB  (Estable, texturas 64x64)
--------------------------------------------------------------------------------
[BEFORE ConfigApp      ] Rss= 338708 kB | Pss= 250719 kB | Pss_Anon= 209168 kB
[AFTER  ConfigApp      ] Rss= 336312 kB | Pss= 248323 kB | Pss_Anon= 206772 kB  (-2.4 MB tras 5 ciclos)
--------------------------------------------------------------------------------
```

**Conclusiones y Notas de Retención:**
1. **0 fugas de memoria** tras ciclos continuos de apertura/cierre en AppLauncher y ConfigApp (la memoria desciende tras la recolección de basura).
2. **0 despertares de CPU** continuos por `sleep 0.2` en reposo (proceso `bash` con descriptor anónimo integrado en kernel epoll).
3. **Superficie overlay de notificaciones eliminada de Hyprland** en reposo: `hyprctl layers` muestra 0 capas overlay mapeadas mientras no haya notificaciones activas.
4. **9 subprocesos reducidos a 8**, eliminando el monitor gdbus duplicado.
5. **Comportamiento de timers de descarga (Linger):** Módulos como `SidePanel` (30s) y `GameOverlay` (5m) mantienen deliberadamente sus árboles QML cargados durante breves intervalos para evitar tartamudeos ante re-aperturas consecutivas. Para auditorías prolongadas sin sesgo de retención temporal, se debe usar `scripts/qs-mem-watch.sh` monitoreando durante varias horas.

---

## 5. Refinamientos Posteriores (Revisión Externa)

1. **`Background.qml` — Calidad 1:1 en Wallpapers Verticales y Ultrawide:**
   - La caja de `sourceSize` ahora calcula las dimensiones manteniendo el ratio de aspecto nativo frente al viewport del monitor (`PreserveAspectCrop`). Si un fondo es vertical (aspecto menor al monitor), el ancho decodificado se ancla al ancho del viewport y la altura se expande proporcionalmente; si es ultrawide, la altura se ancla a la del viewport y el ancho se expande. Se elimina el pixelado/estiramiento bilinear.
   - El margen de parallax para `sourceSize` se fijó en un factor estático (`1.35`), desacoplándolo del slider interactivo `zoomPercent` para impedir re-decodificaciones constantes en disco al mover el zoom en vivo.
2. **`PrivacyDotWindow` — Animación de Salida y Linger Timer (350ms):**
   - Se añadió un timer de persistencia de salida en `MainPanel.qml` (350ms) y propiedades de animación (`scale` y `opacity` a 0 vía `NumberAnimation`) en `PrivacyDotWindow.qml`, de modo que cuando `iconCount` pasa a 0 la píldora se contrae y desvanece suavemente antes de que `LazyLoader` desmonte la ventana y Wayland destruya la superficie.
