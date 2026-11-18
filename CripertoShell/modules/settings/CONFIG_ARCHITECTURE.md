# Config App — Arquitectura y flujo de trabajo

> Documentación interna del sistema de configuración centralizado de Quickshell.
> Leé este archivo antes de modificar o agregar módulos de configuración.

---

## Resumen en una frase

La **Config App** es una ventana flotante tipo "panel de control" con estética unificada (fondo único de ventana con 0.90 de opacidad, sin subfondos sólidos intermedios) que expone las propiedades configurables de cada singleton de feature del shell, las renderiza dinámicamente a partir de un **schema declarativo** y las persiste en archivos `.conf` planos con formato INI.

---

## Árbol de archivos

```
config/
├── ConfigApp.qml              ← Ventana principal (Scope + LazyLoader + FloatingWindow)
├── SchemaForm.qml             ← Generador dinámico de controles a partir del schema
├── AboutCard.qml              ← Card reusable (logo + nombre + botones URL)
├── SpecCard.qml               ← Card reusable de specs (label/value rows)
├── AboutDistro.qml            ← Vista "Acerca de → Distribución" (lee /etc/os-release)
├── AboutDotfiles.qml          ← Vista "Acerca de → Dotfiles" (datos hardcoded/placeholder)
├── AboutThisPC.qml            ← Vista "Acerca de → Esta PC" (hardware vía HardwareInfo)
├── WifiManager.qml            ← Vista completa de WiFi (nmcli, hotspot, QR, WiFi Direct)
├── BluetoothManager.qml       ← Vista completa de Bluetooth (bluetoothctl, pairing, scan)
├── applauncher.conf            ← Datos persistidos del módulo AppLauncher
├── mediapref.conf              ← Datos persistidos del módulo MediaPrefs (prioridad MPRIS)
├── notifosd.conf               ← Datos persistidos del módulo NotifOsdConfig
├── overview.conf               ← Datos persistidos del módulo OverviewState
└── Singletons/
    ├── ConfigAppState.qml      ← Estado UI: visible, activeModuleId, contexto WiFi
    ├── ConfigIO.qml            ← Funciones puras de parseo/serialización INI
    ├── ConfigRegistry.qml      ← Catálogo de categorías → módulos (el "índice")
    ├── UserInfo.qml            ← Username + avatar para el sidebar header
    ├── DistroInfo.qml          ← Parsea /etc/os-release para AboutDistro
    └── HardwareInfo.qml        ← Specs de hardware (lscpu, lspci, lsblk, /proc/meminfo)
```

---

## Flujo de datos completo

El corazón del sistema es un **ciclo reactivo de 5 pasos** que conecta la UI
gráfica con archivos `.conf` en disco:

```
┌─────────────────────────────────────────────────────────────────┐
│                      FLUJO PRINCIPAL                            │
│                                                                 │
│  ① .conf en disco                                               │
│     │                                                           │
│     ▼                                                           │
│  ② FileView (preload + watchChanges)                            │
│     │  onLoaded → ConfigIO.parseIni(text())                     │
│     ▼                                                           │
│  ③ Singleton de feature (ej: NotifOsdConfig)                    │
│     │  applyConfig(raw) → asigna properties                     │
│     │                                                           │
│     │  ◄── SchemaForm lee ConfigRegistry.getValue()             │
│     │  ◄── Otros consumidores bindean directo                   │
│     │                                                           │
│     ▼                                                           │
│  ④ UI modifica → ConfigRegistry.setValue()                      │
│     │  → singleton[key] = value                                 │
│     │  → dispara onXChanged                                     │
│     ▼                                                           │
│  ⑤ saveConfig()                                                 │
│     │  ConfigIO.serializeIni(schema, values)                    │
│     │  → FileView.setText(contenido)                            │
│     │  → escribe al .conf en disco                              │
│     │                                                           │
│     └── FileView.onFileChanged → reload() → vuelve a ②         │
│         (hot-reload para editores externos)                     │
└─────────────────────────────────────────────────────────────────┘
```

### Paso a paso

1. **Archivo `.conf` en disco** — Formato INI simple (`key = value`), con
   comentarios `#` y cabeceras decorativas. Ejemplo: `notifosd.conf`.

2. **`FileView`** — Componente de Quickshell que lee el archivo y lo vigila
   con `watchChanges: true`. Cuando detecta cambios (editor externo, otro
   proceso), dispara `onFileChanged → reload()`.

3. **Singleton de feature** — Cada módulo configurable (NotifOsdConfig,
   OverviewState, AppService, MediaPrefs) es un `pragma Singleton` que:
   - Declara un `readonly property var schema` (lista de entradas).
   - Expone `property` por cada key tunable.
   - Implementa `applyConfig(raw)` que usa `ConfigIO.convert()` para
     mapear strings del `.conf` a tipos QML.
   - Implementa `saveConfig()` que serializa con `ConfigIO.serializeIni()`.
   - Conecta cada `onXChanged` a `saveConfig()`.
   - Usa un flag `_loading` para evitar escrituras durante la carga inicial.

4. **UI / SchemaForm** — `SchemaForm.qml` itera el `schema` del módulo y
   genera el control visual correcto por cada entrada (switch, slider, pills,
   text input, etc). Los cambios llaman a `ConfigRegistry.setValue()`.

5. **Persistencia** — `saveConfig()` reescribe el `.conf` completo usando
   el schema como plantilla (preserva orden, comentarios y cabeceras).

---

## Singletons clave (config/Singletons/)

### ConfigAppState

- **Qué hace:** Mantiene el estado UI de la ventana (visible/oculta,
  módulo activo seleccionado).
- **Properties importantes:**
  - `visible: bool` — controla si la ventana se muestra.
  - `activeModuleId: string` — ID del módulo seleccionado en el sidebar
    (default: `"overview"`).
  - `wifiAutoSelectSsid / wifiAutoOpenPassword` — contexto efímero para
    que el IPC pueda abrir la Config App con una red WiFi preseleccionada.
  - `hotspotEditSsid / hotspotEditPass` — estado del formulario de hotspot
    que sobrevive recargas del módulo WiFi.
- **Funciones:** `open()`, `close()`, `toggle()`, `select(moduleId)`,
  `selectWifi(ssid, requiresPassword)`.

### ConfigIO

- **Qué hace:** Funciones puras (sin estado) para parsear y serializar
  archivos `.conf` en formato INI.
- **Funciones de parseo:**
  - `parseIni(src)` → `{ key: "value" }` — ignora líneas vacías y `#`.
  - `convert(entry, raw, def)` — convierte un string crudo al tipo
    declarado en el schema (`int`, `real`, `bool`, `enum`, `list`, `string`).
  - Conversores individuales: `toInt`, `toReal`, `toBool`, `toEnum`,
    `toString_`, `toList`.
- **Funciones de serialización:**
  - `formatValue(entry, value)` — formatea un valor QML al string del `.conf`.
  - `serializeIni(schema, values, headerText)` — genera el contenido completo
    del archivo `.conf` usando el schema como plantilla. Incluye cabeceras
    (`header`), comentarios (`comment`) y labels decorativos.

### ConfigRegistry

- **Qué hace:** Es el **índice central** que mapea categorías → módulos.
  Alimenta el sidebar de la Config App.
- **Estructura de datos:**
  ```javascript
  categories: [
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
        { id: "overview",   title: "Overview",       singleton: OverviewState },
        { id: "notifosd",   title: "Notificaciones", singleton: NotifOsdConfig },
      ]
    },
    // ... más categorías
  ]
  ```
- **Dos tipos de módulos:**
  - **Con `singleton`** → se renderiza con `SchemaForm` (formulario auto-generado
    desde el `schema` del singleton).
  - **Con `view`** → se renderiza con un componente visual dedicado
    (`WifiManager`, `BluetoothManager`, `AboutDistro`, etc).
- **Funciones:**
  - `findModule(moduleId)` → busca un módulo por ID.
  - `schemaOf(moduleId)` → devuelve el schema del singleton del módulo.
  - `getValue(moduleId, key)` → lee una property del singleton.
  - `setValue(moduleId, key, value)` → escribe una property del singleton
    (dispara `onXChanged → saveConfig()`).
  - `resetModule(moduleId)` → restaura todos los defaults del schema.

### UserInfo

- **Qué hace:** Obtiene el username del sistema (`$USER`) y busca la foto
  de perfil en `/var/lib/AccountsService/icons/` o `~/.face`.
- **Fallback:** Si no hay avatar, la UI muestra un círculo accent con la
  inicial del username.

### DistroInfo

- **Qué hace:** Parsea `/etc/os-release` y expone nombre, URLs
  (home, docs, soporte, bugs, privacidad) y logo de la distribución.
- **Logo:** Intenta resolver el nombre del logo en múltiples directorios
  (`/usr/share/icons/`, `/usr/share/pixmaps/`, hicolor) × extensiones
  (`.svg`, `.png`, etc).

### HardwareInfo

- **Qué hace:** Lee specs estáticas del hardware sin privilegios:
  - **Mobo:** `/sys/devices/virtual/dmi/id/board_*`
  - **CPU:** `lscpu -J` (JSON)
  - **GPU:** `lspci -mm` filtrado por VGA/3D/Display
  - **RAM total:** `/proc/meminfo`
  - **RAM módulos:** `sudo -n dmidecode -t 17` (si hay sudo sin password)
  - **Discos:** `lsblk -dJ`

---

## La ventana: ConfigApp.qml

### Patrón de instanciación

```
Scope (root)
├── IpcHandler (target: "configApp")   ← toggle/open/close/select desde CLI
├── Linger Timer (250ms)               ← mantiene vivo el loader para animación de cierre
├── LazyLoader
│   └── FloatingWindow (920×620)       ← solo existe cuando keepActive=true
│       └── RowLayout
│           ├── Sidebar (260px)        ← header usuario + lista categorías/módulos
│           └── Content Panel          ← Pool de Loaders con preload progresivo
```

### Pool de módulos con preload progresivo

En lugar del antiguo patrón A/B de 2 Loaders que destruía y recreaba componentes
en cada cambio de módulo, el content panel usa un **Repeater con un Loader por
módulo**:

1. **Apertura**: solo se carga el módulo activo (rápido, respuesta inmediata).
2. **Preload**: un timer escalonado (30ms entre módulos) activa los Loaders
   restantes en background, sin bloquear el UI thread.
3. **Cambio de módulo**: solo se alterna `opacity` (fade 200ms) entre el Loader
   que sale y el que entra. No se destruye ni recrea nada mientras la ventana
   está abierta.
4. **Cierre**: al ocultar la ventana, `preloadCount` vuelve a 0. Los Loaders se
   desactivan y el LazyLoader destruye todo el árbol, liberando memoria.

Esto elimina el stutter al cambiar entre módulos (especialmente notable en
managers pesados como WifiManager ~2700 líneas, SchemaForm ~3500 líneas).

### Sidebar con cache de filtrado

El modelo del sidebar filtra módulos por la query de búsqueda. La versión
anterior ejecutaba `getFilteredModules()` + `matchModule()` + `containsText()`
en cada re-evaluación de binding de QML, causando micro-stutter al scrollear.

Ahora los resultados se precomputan en `root._filterCache` una sola vez cuando
cambia `searchQuery` o `I18n.currentLanguage`, y el Repeater referencia la
cache directamente sin ejecutar JS por frame.

### Lógica del content Loader

Cada Loader del pool decide qué componente mostrar según el `module.view`:

| `module.view`       | Componente cargado    |
|---------------------|-----------------------|
| `"AboutDistro"`     | `AboutDistro {}`      |
| `"AboutDotfiles"`   | `AboutDotfiles {}`    |
| `"AboutThisPC"`     | `AboutThisPC {}`      |
| `"BluetoothManager"`| `BluetoothManager {}` |
| `"WifiManager"`     | `WifiManager {}`      |
| *(no definido)*     | `SchemaForm { moduleId: ... }` |
| *(módulo null)*     | Vista vacía ("Seleccioná un módulo") |

**Regla:** Si un módulo no tiene `view` explícito, se asume que tiene un
`singleton` con `schema` y se renderiza automáticamente con `SchemaForm`.

---

## SchemaForm.qml — Formulario auto-generado

`SchemaForm` toma un `moduleId`, busca su `schema` vía `ConfigRegistry`, e
itera cada entrada generando el control visual apropiado:

| Tipo schema | Widget generado | Detalle |
|-------------|-----------------|---------|
| `bool`      | Switch (toggle) | Fila con label + switch a la derecha |
| `int`/`real`| Slider          | Label + valor numérico + barra arrastrable |
| `int`/`real` con `widget:"input"` | TextInput numérico | Input con validación + clamp al rango |
| `enum`      | Pills clicables | Fila de botones pastilla, uno por opción |
| `string`    | TextInput       | Campo de texto libre |
| `list`      | TextInput       | Campo de texto que se split/join por separator |
| `file` / `directory` | `PathPickerField` | Input de ruta + botón portal XDG (`qs-helper file-picker`) + expansión `~` / `$XDG_*_DIR`; soporta `multiple: true` (`:` como separador, append automático si termina en `:`, `--multiple` en diálogo XDG) |

### Estructura de una entrada de schema

```javascript
{
  key:     "maxVisible",       // nombre de la property en el singleton
  type:    "int",              // bool | int | real | enum | string | list | file | directory
  min:     1,                  // (opcional, int/real) valor mínimo
  max:     20,                 // (opcional, int/real) valor máximo
  default: 5,                  // valor por defecto (usado por resetModule)
  label:   "Máximo simultáneas", // texto visible en la UI
  help:    "Texto de ayuda",   // (opcional) descripción debajo del control
  comment: "Línea para el .conf", // (opcional) comentario en el archivo
  header:  "Sección",         // (opcional) cabecera de sección en el .conf
  values:  ["a","b","c"],     // (solo enum) opciones válidas
  separator: ";",             // (solo list) separador entre elementos
  widget:  "input",           // (opcional, int/real) fuerza TextInput en vez de slider
  filter:  "*.glsl;*.frag",   // (opcional, file) filtro para el diálogo XDG
  multiple: true,             // (opcional, file/directory) permite múltiples rutas separadas por ':'
}
```

Al final del formulario hay un botón **"Restaurar defaults"** que llama a
`ConfigRegistry.resetModule()` para volver a los valores por defecto de
todas las entries.

---

## Cómo agregar un nuevo módulo configurable

### Caso A: Módulo con schema (formulario auto-generado)

1. **En el singleton de feature** (ej: `Singletons/MiFeature.qml`):

   ```qml
   pragma Singleton
   import QtQuick
   import Quickshell
   import Quickshell.Io

   Singleton {
       id: root

       // ① Declarar el schema
       readonly property var schema: [
           { key: "miKey", type: "bool", default: true,
             label: "Mi configuración", comment: "Descripción" },
           // ... más entries
       ]

       // ② Declarar las properties tunables
       property bool miKey: true

       // ③ Path del .conf
       readonly property string configPath:
           Quickshell.shellDir.toString().replace("file://", "") + "/config/mifeature.conf"

       property bool _loading: true

       // ④ Aplicar config leída del disco
       function applyConfig(raw) {
           if (!raw) return
           for (var i = 0; i < schema.length; i++) {
               var s = schema[i]
               if (!(s.key in raw)) continue
               root[s.key] = ConfigIO.convert(s, raw[s.key], root[s.key])
           }
       }

       // ⑤ Recopilar valores actuales
       function _collectValues() {
           var v = ({})
           for (var i = 0; i < schema.length; i++)
               v[schema[i].key] = root[schema[i].key]
           return v
       }

       // ⑥ Guardar al .conf
       function saveConfig() {
           if (_loading) return
           configFile.setText(ConfigIO.serializeIni(schema, _collectValues(),
               "Mi Feature — Configuración Persistente"))
       }

       // ⑦ Conectar cada property a saveConfig
       onMiKeyChanged: saveConfig()

       // ⑧ FileView para leer y vigilar el .conf
       FileView {
           id: configFile
           path: root.configPath
           preload: true
           watchChanges: true
           printErrors: false
           onLoaded: {
               root._loading = true
               root.applyConfig(ConfigIO.parseIni(text()))
               root._loading = false
           }
           onLoadFailed: {
               root._loading = false
               root.saveConfig()   // crea el archivo con defaults
           }
           onFileChanged: reload()
       }

       // ⑨ Safety timer
       Timer {
           interval: 1000; running: true; repeat: false
           onTriggered: {
               if (root._loading) { root._loading = false; root.saveConfig() }
           }
       }
   }
   ```

2. **En `qmldir` raíz** — registrar el singleton:
   ```
   singleton MiFeature  1.0 Singletons/MiFeature.qml
   ```

3. **En `ConfigRegistry.qml`** — agregar el módulo a una categoría:
   ```javascript
   {
       id: "micategoria",
       title: "Mi Categoría",
       icon: "mi-icono.svg",
       modules: [
           { id: "mifeature", title: "Mi Feature", singleton: MiFeature },
       ]
   }
   ```

4. **Listo.** `SchemaForm` genera la UI automáticamente.

### Caso B: Módulo con vista custom

Si necesitás una UI que no es un formulario (ej: WiFi, Bluetooth, About):

1. Crear `config/MiVistaCustom.qml` con la UI completa.

2. En `ConfigRegistry.qml`, usar `view` en vez de `singleton`:
   ```javascript
   { id: "mivista", title: "Mi Vista", view: "MiVistaCustom" }
   ```

3. En `ConfigApp.qml`, agregar el mapping al Loader:
   ```javascript
   if (module.view === "MiVistaCustom") return miVistaComp
   ```
   Y crear el componente:
   ```qml
   Component {
       id: miVistaComp
       MiVistaCustom {}
   }
   ```

---

## IPC: cómo abrir/controlar desde fuera

La Config App expone un `IpcHandler` con target `"configApp"`:

```bash
# Desde shell / keybind:
qs ipc call configApp toggle       # Alterna visible/oculto
qs ipc call configApp open         # Abre
qs ipc call configApp close        # Cierra
qs ipc call configApp select wifi  # Abre y navega al módulo "wifi"
qs ipc call configApp selectWifi "MiRed" true  # Abre WiFi con red preseleccionada
```

---

## Archivos .conf — Formato

Los archivos `.conf` usan un formato **INI simplificado**:

```ini
# ─────────────────────────────────────────────────────────────
# Título del módulo — Configuración Persistente
# ─────────────────────────────────────────────────────────────
# Editá los valores; Quickshell recarga en vivo.

# ── Sección ────────────────────────────────────────────────
# Descripción del campo
clave = valor

# Otra descripción
otraClave = otroValor
```

**Características:**
- Líneas vacías y líneas que empiezan con `#` se ignoran al parsear.
- El formato es `clave = valor` (espacios alrededor del `=` se trimean).
- Los archivos se **regeneran completos** cada vez que se guarda (no se hace
  patch parcial), usando el schema como plantilla de orden y comentarios.
- `FileView.watchChanges` permite **edición dual**: los cambios hechos con
  un editor de texto externo se recargan automáticamente en la UI.
- Los tipos se convierten al leer (`ConfigIO.convert`) y se formatean al
  escribir (`ConfigIO.formatValue`).

---

## Componentes reutilizables

### AboutCard

Card con logo circular, nombre, URL clicable y fila de botones de acción.

```qml
AboutCard {
    title: "Mi Proyecto"
    url: "https://ejemplo.com"
    logoSource: "file:///path/to/logo.svg"
    fallbackIcon: "lightbulb.svg"
    actions: [
        { icon: "folder.svg", label: "Docs", url: "https://docs.ejemplo.com" },
    ]
}
```

### SpecCard

Card para mostrar especificaciones en formato label/value:

```qml
SpecCard {
    title: "Procesador"
    icon: "bolt.svg"
    rows: [
        { label: "Modelo", value: "AMD Ryzen 7 5800X" },
        { label: "Núcleos", value: "8" },
    ]
}
```

---

## Notas importantes

- **Flag `_loading`**: Todos los singletons de feature usan `_loading` para
  evitar que `onXChanged → saveConfig()` se dispare durante `applyConfig()`.
  Sin esto, se crearía un loop infinito de escritura/recarga.

- **Safety timer**: Un `Timer` de 1 segundo protege contra `FileView` que
  nunca dispara `onLoaded` (ej: archivo corrupto). Fuerza `_loading = false`
  y escribe defaults.

- **Linger timer (ConfigApp)**: La ventana tiene un timer de 250ms que
  mantiene el `LazyLoader` activo después de cerrar, permitiendo la
  animación de cierre antes de destruir el árbol QML.

- **Colores**: Toda la estética usa `Theme.*` con manipulación HSV
  (`Qt.hsva()`). No hay colores hardcodeados. El patrón estándar es
  `Qt.hsva(Theme.X.hsvHue, Theme.X.hsvSaturation, Math.min(1, Theme.X.hsvValue + offset), alpha)`.

- **Iconos**: Todos los iconos se referencian como `Theme.iconsPath + "nombre.svg"`
  y se colorizan con `MultiEffect { colorization: 1.0; colorizationColor: ... }`.

---

## Auditoría de candidatos a configuración

> Análisis exhaustivo de todos los `.qml` del proyecto. Cada módulo fue leído
> en profundidad para identificar qué estado es actualmente efímero/hardcodeado
> y debería persistir en un `.conf` con integración en la Config App.

### Estado actual del ConfigRegistry

Los módulos ya integrados (no requieren trabajo):

| Módulo            | Singleton          | Archivo `.conf`      | Categoría      |
|-------------------|--------------------|----------------------|----------------|
| Overview          | `OverviewState`    | `overview.conf`      | Interfaz       |
| Notificaciones OSD| `NotifOsdConfig`   | `notifosd.conf`      | Interfaz       |
| General           | `GeneralConfig`    | `general.conf`       | Interfaz (Opacidad de paneles, `hideScrollbars`) |
| App Launcher      | `AppService`       | `applauncher.conf`   | Lanzador       |
| Reproductores     | `MediaPrefs`       | `mediapref.conf`     | Multimedia     |
| WiFi              | —                  | (vista custom)       | Conectividad   |
| Bluetooth         | —                  | (vista custom)       | Conectividad   |

---

### Candidatos prioritarios (alta ganancia, implementación directa)

---

#### 1. `RecordingApplet` → `RecordingConfig`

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

#### 2. `BatteryApplet` → `BatteryConfig`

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
- Al iniciar, si `BatteryConfig.defaultGovernor !== ""`, aplicar el perfil con `power-profiles-daemon`.
- Los umbrales de alerta se exponen como properties reactivas para que `BatteryApplet` las use.

**Nota de integración:** El cambio de perfil vía `power-profiles-daemon` (`powerprofilesctl`)
utiliza Polkit nativo sin requerir `sudo` ni elevación de privilegios.

---

#### 3. `CalendarApplet` → `CalendarConfig`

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
{
    id: "interfaz",
    // ...modules existentes (overview, notifosd)...
    // Agregar:
    { id: "calendar", title: "Calendario", singleton: CalendarConfig }
}
```

---

#### 4. `MediaPlayer` → ampliar `MediaPrefs`

El `MediaPlayer.qml` tiene varias opciones visuales hardcodeadas:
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

### Candidatos secundarios (mejora moderada)

---

#### 5. `NotificationApplet` → ampliar `NotifOsdConfig`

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

#### 6. `VolumeApplet` → `AudioConfig`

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
// Nueva categoría o añadir a "sistema":
{ id: "audio", title: "Audio", singleton: AudioConfig }
```

---

#### 7. `PrivacyApplet` → `PrivacyConfig`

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

#### 8. `LockSurface` → `LockscreenConfig`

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
// Nueva categoría "Seguridad" o añadir a "Interfaz":
{ id: "lockscreen", title: "Pantalla de bloqueo", singleton: LockscreenConfig }
```

---

### Módulos que NO necesitan configuración (y por qué)

| Módulo                  | Razón                                                                                                     |
|-------------------------|-----------------------------------------------------------------------------------------------------------|
| `SystemTrayApplet.qml`  | Puramente reactivo a las apps del sistema que exponen tray icons. Sin estado ni preferencias propias.    |
| `BluetoothApplet.qml`   | Ya tiene su vista custom completa en `BluetoothManager`. Lógica de pairing delegada a `bluetoothctl`.   |
| `WifiApplet.qml`        | Ya tiene su vista custom completa en `WifiManager`. Lógica de red delegada a `nmcli`.                   |
| `AppletManager.qml`     | Solo gestiona estado efímero de qué popup está abierto. No hay preferencias persistentes.               |
| `BatteryState.qml`      | Proveedor de datos puro (UPower/sysfs/sim). Configuración va en el nuevo `BatteryConfig`.               |
| `PrivacyState.qml`      | Proveedor de datos puro (polling). Configuración va en el nuevo `PrivacyConfig`.                        |
| `RecordingState.qml`    | Proveedor de estado de la grabación activa. Preferencias van en el nuevo `RecordingConfig`.             |
| `modules/game_overlay/` | Panel independiente con su propio módulo. Integración separada al ser un overlay de juego aislado.      |

---

### Mapa de integración final en ConfigRegistry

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
            { id: "overview",   title: "Overview",              singleton: OverviewState   },
            { id: "notifosd",   title: "Notificaciones",        singleton: NotifOsdConfig  },
            { id: "calendar",   title: "Calendario",            singleton: CalendarConfig  }, // ← NUEVO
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
            { id: "battery",   title: "Batería",    singleton: BatteryConfig  }, // ← NUEVO
            { id: "audio",     title: "Audio",      singleton: AudioConfig    }, // ← NUEVO
            { id: "recording", title: "Grabación",  singleton: RecordingConfig}, // ← NUEVO
            { id: "privacy",   title: "Privacidad", singleton: PrivacyConfig  }, // ← NUEVO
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

### Prioridad de implementación recomendada

| Prioridad | Módulo              | Esfuerzo | Impacto en UX                                          |
|-----------|---------------------|----------|--------------------------------------------------------|
| 🔴 Alta   | `RecordingConfig`   | Bajo     | Los toggles de grabación se pierden en cada sesión.   |
| 🔴 Alta   | `BatteryConfig`     | Bajo     | El governor preferido no se restaura al reiniciar.    |
| 🟡 Media  | `AudioConfig`       | Bajo     | Personalización del paso de scroll y overboost.       |
| 🟡 Media  | Ampliar `MediaPrefs`| Bajo     | Opciones visuales del media player hardcodeadas.      |
| 🟡 Media  | `CalendarConfig`    | Bajo     | Formato de hora y primer día de semana hardcodeados.  |
| 🟢 Baja   | `PrivacyConfig`     | Medio    | Intervalo de polling configurable (ahorro de CPU).    |
| 🟢 Baja   | `LockscreenConfig`  | Medio    | Estética del lockscreen (fuente, blur).               |
| 🟢 Baja   | Ampliar `NotifOsdConfig` | Bajo | Historial máximo y persistencia del DND.              |

