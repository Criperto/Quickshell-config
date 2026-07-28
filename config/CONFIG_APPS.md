# Config App — Auditoría de candidatos a configuración

> Análisis exhaustivo de todos los `.qml` del proyecto. Cada módulo fue leído
> en profundidad para identificar qué estado es actualmente efímero/hardcodeado
> y debería persistir en un `.conf` con integración en la Config App.
>
> Ver `CONFIG_ARCHITECTURE.md` para el flujo de datos, la estructura de schema
> y el proceso paso a paso para agregar un módulo nuevo.

---

## Estado actual del ConfigRegistry

Los módulos ya integrados (no requieren trabajo):

| Módulo            | Singleton          | Archivo `.conf`      | Categoría      |
|-------------------|--------------------|----------------------|----------------|
| Overview          | `OverviewState`    | `overview.conf`      | Interfaz       |
| Notificaciones OSD| `NotifOsdConfig`   | `notifosd.conf`      | Interfaz       |
| General           | `GeneralConfig`    | `general.conf`       | Interfaz (Opacidad de paneles, `hideScrollbars`, `showScrollIndicators` con `ScrollIndicatorOverlay` con blur, scroll animado y teclas RePag/AvPag) |
| App Launcher      | `AppService`       | `applauncher.conf`   | Lanzador       |
| Reproductores     | `MediaPrefs`       | `mediapref.conf`     | Multimedia     |
| WiFi              | —                  | (vista custom)       | Conectividad   |
| Bluetooth         | —                  | (vista custom)       | Conectividad   |

---

## Candidatos prioritarios (alta ganancia, implementación directa)

---

### 1. `RecordingApplet` → `RecordingConfig`

**Archivo de estado:** `Singletons/RecordingState.qml`
**Problema:** Los toggles `highQuality`, `noAudio` y `useMic` son estado
*runtime* leído del archivo de status de grabación. Al terminar la grabación
(o al reiniciar el shell), el usuario pierde sus preferencias y tiene que
reconfigurar los toggles manualmente en cada sesión.

**`.conf` propuesto:** `config/recording.conf`

**Schema propuesto:**
```javascript
readonly property var schema: [
    { header: "Calidad",
      key: "highQuality", type: "bool", default: false,
      label: "Alta calidad",
      comment: "Graba en alta calidad (mayor resolución/bitrate). Requiere más CPU." },
    { header: "Audio",
      key: "noAudio", type: "bool", default: false,
      label: "Sin audio",
      comment: "Deshabilitar captura de audio del sistema." },
    { key: "useMic", type: "bool", default: false,
      label: "Usar micrófono",
      comment: "Incluir audio del micrófono en la grabación." },
    { header: "Salida",
      key: "outputDir", type: "string", default: "",
      label: "Carpeta de destino",
      comment: "Ruta de salida. Vacío = XDG_VIDEOS_DIR/screenrecord (auto-detectado)." },
    { key: "pollIntervalMs", type: "int", min: 100, max: 5000, default: 500,
      label: "Intervalo de polling (ms)",
      comment: "Frecuencia de lectura del archivo de estado de grabación (/dev/shm/rec-status)." },
]
```

**Singleton a crear:** `Singletons/RecordingConfig.qml`

**Integración en ConfigRegistry:**
```javascript
{
    id: "sistema",
    title: "Sistema",
    icon: "monitor.svg",
    modules: [
        { id: "recording", title: "Grabación", singleton: RecordingConfig },
    ]
}
```

**Cambios en `RecordingState.qml`:**
- Leer defaults desde `RecordingConfig` en lugar de hardcodear.
- `root.highQuality`, `root.noAudio`, `root.useMic` arrancan con los valores del config.
- El intervalo del polling timer lee `RecordingConfig.pollIntervalMs`.
- El `outputDir` usa `RecordingConfig.outputDir` si no está vacío (overrides el auto-detect).

---

### 2. `BatteryApplet` → `BatteryConfig`

**Archivo de estado:** `Singletons/BatteryState.qml`
**Problema:** El `BatteryApplet.qml` tiene un selector de governor de CPU
(`currentGovernor`) que es estado completamente efímero: se pierde al cerrar
el popup. No hay forma de configurar el governor preferido por defecto, ni
el umbral de alerta de batería baja, ni el intervalo de polling de sysfs.

**`.conf` propuesto:** `config/battery.conf`

**Schema propuesto:**
```javascript
readonly property var schema: [
    { header: "CPU Governor",
      key: "defaultGovernor", type: "string", default: "",
      label: "Governor por defecto",
      comment: "Governor preferido al iniciar (ej: powersave, performance, schedutil). Vacío = no cambiar." },
    { header: "Alertas",
      key: "lowBatteryThreshold", type: "int", min: 1, max: 50, default: 20,
      label: "Umbral batería baja (%)",
      comment: "Porcentaje de batería al cual mostrar alerta de nivel bajo." },
    { key: "criticalBatteryThreshold", type: "int", min: 1, max: 30, default: 10,
      label: "Umbral batería crítica (%)",
      comment: "Porcentaje de batería al cual mostrar alerta crítica." },
    { header: "Polling",
      key: "sysfsIntervalMs", type: "int", min: 1000, max: 60000, default: 5000,
      label: "Intervalo polling sysfs (ms)",
      comment: "Frecuencia de lectura de /sys/class/power_supply/ en modo fallback." },
    { key: "popupIntervalMs", type: "int", min: 500, max: 10000, default: 1000,
      label: "Intervalo con popup abierto (ms)",
      comment: "Frecuencia de actualización cuando el applet está abierto." },
    { header: "Historial",
      key: "showChangeRate", type: "bool", default: true,
      label: "Mostrar tasa de cambio (W)",
      comment: "Mostrar consumo/carga en watts en el popup de batería." },
    { key: "showHealthPercentage", type: "bool", default: true,
      label: "Mostrar salud de batería",
      comment: "Mostrar el porcentaje de salud (capacidad actual vs. capacidad de fábrica)." },
]
```

**Singleton a crear:** `Singletons/BatteryConfig.qml`

**Integración en ConfigRegistry:**
```javascript
// Añadir a la categoría "sistema" (misma que Recording):
{ id: "battery", title: "Batería", singleton: BatteryConfig }
```

**Cambios en `BatteryState.qml`:**
- Los timers `_sysfsTimer.interval` leen `BatteryConfig.sysfsIntervalMs` y `BatteryConfig.popupIntervalMs`.
- Al iniciar, si `BatteryConfig.defaultGovernor !== ""`, aplicar el governor con `cpupower`.
- Los umbrales de alerta se exponen como properties reactivas para que `BatteryApplet` las use.

**Nota de seguridad:** El cambio de governor vía `cpupower` requiere `sudo` sin
contraseña para ese comando específico (ya está configurado en `/etc/sudoers`
según arquitectura existente del BatteryApplet).

---

### 3. `CalendarApplet` → `CalendarConfig`

**Problema:** El `CalendarApplet.qml` tiene varias opciones hardcodeadas:
formato de la hora (12h/24h), idioma/locale de la fecha, primer día de la
semana (lunes vs domingo), y si se muestra el número de semana ISO.
Actualmente el formato está hardcodeado en español y en 24h.

**`.conf` propuesto:** `config/calendar.conf`

**Schema propuesto:**
```javascript
readonly property var schema: [
    { header: "Reloj",
      key: "use24h", type: "bool", default: true,
      label: "Formato 24 horas",
      comment: "true = 24h (14:30), false = 12h AM/PM (2:30 PM)." },
    { key: "showSeconds", type: "bool", default: false,
      label: "Mostrar segundos",
      comment: "Incluir segundos en el reloj del calendario (ej: 14:30:45)." },
    { header: "Calendario",
      key: "firstDayOfWeek", type: "enum", values: ["monday","sunday","saturday"], default: "monday",
      label: "Primer día de la semana",
      comment: "monday (ISO 8601/Europa), sunday (EEUU/estándar), saturday (algunas regiones)." },
    { key: "showWeekNumbers", type: "bool", default: false,
      label: "Mostrar números de semana",
      comment: "Mostrar número de semana ISO en la columna izquierda del calendario." },
    { key: "showLunarPhase", type: "bool", default: false,
      label: "Mostrar fase lunar",
      comment: "Mostrar ícono de fase lunar junto a la fecha actual." },
    { header: "Eventos",
      key: "showHolidays", type: "bool", default: false,
      label: "Marcar festivos",
      comment: "Marcar días festivos nacionales (requiere datos de locale)." },
]
```

**Singleton a crear:** `Singletons/CalendarConfig.qml`

**Integración en ConfigRegistry:**
```javascript
// Añadir a la categoría "interface" existente:
{ id: "calendar", title: "Calendario", singleton: CalendarConfig }
```

---

### 4. `MediaPlayerApplet` → ampliar `MediaPrefs`

**Problema:** `MediaPrefs` solo persiste la prioridad de reproductores (`app`).
El `MediaPlayerApplet.qml` tiene varias opciones visuales hardcodeadas:
si se muestra el blur de portada como fondo, si se muestran los controles
de shuffle/repeat, y el comportamiento de scroll en la barra de progreso.

**Propuesta:** Ampliar el schema de `MediaPrefs` (sin crear un nuevo singleton):

```javascript
// Entries adicionales al schema existente de MediaPrefs:
{ header: "Visual",
  key: "showCoverBlur", type: "bool", default: true,
  label: "Blur de portada como fondo",
  comment: "Usar la portada del álbum como fondo difuminado del applet." },
{ key: "showShuffleRepeat", type: "bool", default: true,
  label: "Mostrar shuffle y repeat",
  comment: "Mostrar botones de aleatorio y repetición en los controles." },
{ key: "showVolumeSlider", type: "bool", default: true,
  label: "Mostrar slider de volumen",
  comment: "Mostrar control de volumen deslizable en el applet de media." },
{ header: "Comportamiento",
  key: "scrollSeeksTrack", type: "bool", default: true,
  label: "Scroll busca posición",
  comment: "Scroll con la rueda sobre la barra de progreso avanza/retrocede en la pista." },
{ key: "marqueeSpeed", type: "int", min: 4, max: 30, default: 12,
  label: "Velocidad del marquee (ms/px)",
  comment: "Velocidad del texto deslizante de título/artista. Menor = más rápido." },
```

**Archivo `.conf`:** Ya existe `config/mediapref.conf` — se amplía automáticamente.

**Integración:** Ya está en ConfigRegistry. El schema se amplía en `MediaPrefs.qml`
y las properties nuevas se agregan al mismo singleton.

---

## Candidatos secundarios (mejora moderada)

---

### 5. `NotificationApplet` → ampliar `NotifOsdConfig`

**Problema:** `NotificationApplet.qml` gestiona el historial de notificaciones
y el estado de Do Not Disturb (DND). El límite máximo de notificaciones en
historial está hardcodeado, y el estado DND no persiste entre reinicios del shell.

**Propuesta:** Ampliar el schema de `NotifOsdConfig`:

```javascript
// Entries adicionales:
{ header: "Historial",
  key: "maxHistory", type: "int", min: 10, max: 500, default: 100,
  label: "Máximo en historial",
  comment: "Máximo de notificaciones guardadas en el historial del applet." },
{ key: "persistDnd", type: "bool", default: false,
  label: "Persistir modo No Molestar",
  comment: "Recordar el estado de No Molestar entre reinicios del shell." },
{ key: "dndDefault", type: "bool", default: false,
  label: "No Molestar por defecto",
  comment: "Si persistDnd=false, arranca siempre con este estado de DND." },
{ header: "Filtros",
  key: "muteUrgencyLow", type: "bool", default: false,
  label: "Silenciar urgencia baja",
  comment: "Suprimir notificaciones con urgencia Low (ej: status de apps en background)." },
```

**Archivo `.conf`:** Ya existe `config/notifosd.conf` — se amplía.

**Cambios en `NotificationApplet.qml`:**
- El `ListView { model: notifStore }` limita a `NotifOsdConfig.maxHistory` entradas.
- El estado DND se inicializa desde `NotifOsdConfig.dndDefault` (o el valor persistido).
- Al cambiar el toggle DND, si `persistDnd=true`, guardar el estado en el `.conf`.

---

### 6. `VolumeApplet` → `AudioConfig`

**Problema:** `VolumeApplet.qml` tiene hardcodeados: el paso del scroll de
volumen (actualmente 5%), si se muestra el medidor de VU (level meter),
y el threshold de lo que se considera "volumen alto" (> 100% en overboost).

**`.conf` propuesto:** `config/audio.conf`

**Schema propuesto:**
```javascript
readonly property var schema: [
    { header: "Control de volumen",
      key: "scrollStep", type: "int", min: 1, max: 20, default: 5,
      label: "Paso de scroll (%)",
      comment: "Cuánto sube/baja el volumen con un tick del scroll." },
    { key: "allowOverboost", type: "bool", default: true,
      label: "Permitir overboost (>100%)",
      comment: "Permitir subir el volumen por encima del 100% (hasta 150%)." },
    { key: "overboostMax", type: "int", min: 101, max: 200, default: 150,
      label: "Límite de overboost (%)",
      comment: "Porcentaje máximo alcanzable en modo overboost." },
    { header: "Visual",
      key: "showVuMeter", type: "bool", default: true,
      label: "Mostrar nivel de audio (VU)",
      comment: "Mostrar el medidor de nivel de audio en el applet de volumen." },
    { key: "showDeviceList", type: "bool", default: true,
      label: "Mostrar lista de dispositivos",
      comment: "Mostrar selector de dispositivo de salida de audio." },
]
```

**Singleton a crear:** `Singletons/AudioConfig.qml`

**Integración en ConfigRegistry:**
```javascript
// Añadir a la categoría "sistema":
{ id: "audio", title: "Audio", singleton: AudioConfig }
```

---

### 7. `PrivacyApplet` → `PrivacyConfig`

**Problema:** `PrivacyState.qml` hace polling cada **3 segundos** de forma fija.
En laptops con batería, esto es un costo innecesario si el usuario no usa
cámara ni micrófono frecuentemente. Además, la lista de dispositivos de video
a monitorear (`/dev/video0`, `/dev/video1`, `/dev/video2`) está hardcodeada.

**`.conf` propuesto:** `config/privacy.conf`

**Schema propuesto:**
```javascript
readonly property var schema: [
    { header: "Polling",
      key: "pollIntervalMs", type: "int", min: 1000, max: 30000, default: 3000,
      label: "Intervalo de polling (ms)",
      comment: "Frecuencia de detección de cámara/mic/SSH/cast. Menor = más responsivo pero más CPU." },
    { header: "Dispositivos",
      key: "videoDevices", type: "string", default: "/dev/video0 /dev/video1 /dev/video2",
      label: "Dispositivos de video",
      comment: "Lista de dispositivos de cámara a monitorear (separados por espacio)." },
    { header: "Indicadores",
      key: "showSshIndicator", type: "bool", default: true,
      label: "Mostrar indicador SSH",
      comment: "Mostrar la píldora de privacidad cuando hay sesiones SSH activas." },
    { key: "showCastIndicator", type: "bool", default: true,
      label: "Mostrar indicador de cast",
      comment: "Mostrar indicador cuando se comparte pantalla vía xdg-desktop-portal." },
]
```

**Singleton a crear:** `Singletons/PrivacyConfig.qml`

**Integración en ConfigRegistry:**
```javascript
// Añadir a la categoría "sistema":
{ id: "privacy", title: "Privacidad", singleton: PrivacyConfig }
```

**Cambios en `PrivacyState.qml`:**
- `Timer { interval: 3000 }` → `interval: PrivacyConfig.pollIntervalMs`.
- El comando de `camProc` construye la lista de dispositivos desde `PrivacyConfig.videoDevices`.
- `PrivacyState.sshActive` se suprime si `!PrivacyConfig.showSshIndicator`.
- `PrivacyState.castActive` se suprime si `!PrivacyConfig.showCastIndicator`.

---

### 8. `LockSurface` → `LockscreenConfig`

**Archivo:** `lockscreen/LockSurface.qml`
**Problema:** El lockscreen tiene varias preferencias hardcodeadas: el tamaño
de la fuente del reloj (`font.pointSize: 150`), el radio del blur del panel
principal (`blurMax: 48`), el idioma de la fecha (hardcodeado en español),
y si se muestra el widget compacto de MPRIS.

**`.conf` propuesto:** `config/lockscreen.conf`

**Schema propuesto:**
```javascript
readonly property var schema: [
    { header: "Reloj",
      key: "clockFontSize", type: "int", min: 60, max: 250, default: 150,
      label: "Tamaño de fuente del reloj (pt)",
      comment: "Tamaño de la tipografía del reloj principal en la pantalla de bloqueo." },
    { key: "dateLocale", type: "enum",
      values: ["es","en","fr","de","pt","it","ja","zh"], default: "es",
      label: "Idioma de la fecha",
      comment: "Idioma para mostrar el día de la semana y el mes." },
    { header: "Blur",
      key: "panelBlurRadius", type: "int", min: 8, max: 96, default: 48,
      label: "Radio de blur del panel (px)",
      comment: "Radio del kernel de desenfoque del panel de contraseña y widget de media." },
    { key: "backgroundBlurRadius", type: "int", min: 0, max: 96, default: 64,
      label: "Radio de blur del fondo (px)",
      comment: "Radio del blur del fondo del wallpaper (blurOverlay)." },
    { header: "Multimedia",
      key: "showMediaWidget", type: "bool", default: true,
      label: "Mostrar widget de media",
      comment: "Mostrar el widget compacto de reproducción MPRIS en la pantalla de bloqueo." },
    { key: "allowMediaExpand", type: "bool", default: true,
      label: "Permitir expandir reproductor",
      comment: "Permitir hacer clic en el widget compacto para expandir el reproductor completo." },
]
```

**Singleton a crear:** `lockscreen/LockscreenConfig.qml` (o `Singletons/LockscreenConfig.qml`).

**Integración en ConfigRegistry:**
```javascript
// Añadir a la categoría "interface":
{ id: "lockscreen", title: "Pantalla de bloqueo", singleton: LockscreenConfig }
```

---

## Módulos que NO necesitan configuración (y por qué)

| Módulo                  | Razón                                                                                                     |
|-------------------------|-----------------------------------------------------------------------------------------------------------|
| `SystemTrayApplet.qml`  | Puramente reactivo a las apps del sistema que exponen tray icons. Sin estado ni preferencias propias.    |
| `BluetoothApplet.qml`   | Ya tiene su vista custom completa en `BluetoothManager`. Lógica de pairing delegada a `bluetoothctl`.   |
| `WifiApplet.qml`        | Ya tiene su vista custom completa en `WifiManager`. Lógica de red delegada a `nmcli`.                   |
| `AppletManager.qml`     | Solo gestiona estado efímero de qué popup está abierto. No hay preferencias persistentes.               |
| `BatteryState.qml`      | Proveedor de datos puro (UPower/sysfs/sim). Configuración va en el nuevo `BatteryConfig`.               |
| `PrivacyState.qml`      | Proveedor de datos puro (polling). Configuración va en el nuevo `PrivacyConfig`.                        |
| `RecordingState.qml`    | Proveedor de estado de la grabación activa. Preferencias van en el nuevo `RecordingConfig`.             |
| `game_overlay/`         | Panel independiente con su propio módulo. Integración separada al ser un overlay de juego aislado.      |

---

## Mapa de integración final en ConfigRegistry

Una vez implementados todos los candidatos, el `ConfigRegistry` quedaría así:

```javascript
readonly property var categories: [
    {
        id: "connectivity",
        title: "Conectividad",
        icon: "devices.svg",
        modules: [
            { id: "wifi",      title: "WiFi",      view: "WifiManager" },
            { id: "bluetooth", title: "Bluetooth", view: "BluetoothManager" },
        ]
    },
    {
        id: "interface",
        title: "Interfaz",
        icon: "wallpaper.svg",
        modules: [
            { id: "overview",   title: "Overview",              singleton: OverviewState    },
            { id: "notifosd",   title: "Notificaciones",        singleton: NotifOsdConfig   },
            { id: "calendar",   title: "Calendario",            singleton: CalendarConfig   }, // ← NUEVO
            { id: "lockscreen", title: "Pantalla de bloqueo",   singleton: LockscreenConfig }, // ← NUEVO
        ]
    },
    {
        id: "launcher",
        title: "Lanzador",
        icon: "rocket-launch.svg",
        modules: [
            { id: "applauncher", title: "App Launcher", singleton: AppService },
        ]
    },
    {
        id: "media",
        title: "Multimedia",
        icon: "music-note.svg",
        modules: [
            { id: "mediapref", title: "Reproductores MPRIS", singleton: MediaPrefs }, // schema ampliado
        ]
    },
    {
        id: "sistema",
        title: "Sistema",
        icon: "monitor.svg",          // ← NUEVA CATEGORÍA
        modules: [
            { id: "battery",   title: "Batería",    singleton: BatteryConfig   }, // ← NUEVO
            { id: "audio",     title: "Audio",      singleton: AudioConfig     }, // ← NUEVO
            { id: "recording", title: "Grabación",  singleton: RecordingConfig }, // ← NUEVO
            { id: "privacy",   title: "Privacidad", singleton: PrivacyConfig   }, // ← NUEVO
        ]
    },
    {
        id: "about",
        title: "Acerca de",
        icon: "lightbulb.svg",
        modules: [
            { id: "thispc",   title: "Esta PC",                 view: "AboutThisPC"   },
            { id: "distro",   title: "Distribución",            view: "AboutDistro"   },
            { id: "dotfiles", title: "Capa de personalización", view: "AboutDotfiles" },
        ]
    },
]
```

---

## Prioridad de implementación recomendada

| Prioridad | Módulo                   | Esfuerzo | Impacto en UX                                         |
|-----------|--------------------------|----------|-------------------------------------------------------|
| 🔴 Alta   | `RecordingConfig`        | Bajo     | Los toggles de grabación se pierden en cada sesión.  |
| 🔴 Alta   | `BatteryConfig`          | Bajo     | El governor preferido no se restaura al reiniciar.   |
| 🟡 Media  | `AudioConfig`            | Bajo     | Personalización del paso de scroll y overboost.      |
| 🟡 Media  | Ampliar `MediaPrefs`     | Bajo     | Opciones visuales del media player hardcodeadas.     |
| 🟡 Media  | `CalendarConfig`         | Bajo     | Formato de hora y primer día de semana hardcodeados. |
| 🟢 Baja   | `PrivacyConfig`          | Medio    | Intervalo de polling configurable (ahorro de CPU).   |
| 🟢 Baja   | `LockscreenConfig`       | Medio    | Estética del lockscreen (fuente, blur).              |
| 🟢 Baja   | Ampliar `NotifOsdConfig` | Bajo     | Historial máximo y persistencia del DND.             |
