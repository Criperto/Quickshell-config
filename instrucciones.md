# Quickshell Dotfiles

> **ES** — Shell de escritorio completo para Wayland/Hyprland construido con [Quickshell](https://quickshell.org) (QML).
> **EN** — Full desktop shell for Wayland/Hyprland built with [Quickshell](https://quickshell.org) (QML).

---

## Tabla de contenidos / Table of contents

1. [Qué es esto / What is this](#qué-es-esto--what-is-this)
2. [Arquitectura general / Architecture overview](#arquitectura-general--architecture-overview)
3. [Cómo se ejecuta / How to run](#cómo-se-ejecuta--how-to-run)
4. [Estructura de carpetas / Folder structure](#estructura-de-carpetas--folder-structure)
5. [Sistema de módulos e imports / Module & import system](#sistema-de-módulos-e-imports--module--import-system)
6. [Reglas de oro para desarrolladores / Golden rules for developers](#reglas-de-oro-para-desarrolladores--golden-rules-for-developers)
7. [Guía de Animaciones (Spring vs Number) / Animation Guide](#guía-de-animaciones-spring-vs-number--animation-guide)
8. [Temas, fuentes y blur / Theme, fonts and blur](#temas-fuentes-y-blur--theme-fonts-and-blur)
9. [Internacionalización (i18n) / Internationalization](#internacionalización-i18n--internationalization)
10. [Config App / Config App](#config-app--config-app)
11. [Widgets standalone / Standalone widgets](#widgets-standalone--standalone-widgets)
12. [IPC y scripts útiles / IPC & useful scripts](#ipc-y-scripts-útiles--ipc--useful-scripts)
13. [Testing y debugging / Testing & debugging](#testing-y-debugging--testing--debugging)
14. [Notas para IA / Notes for AI](#notas-para-ia--notes-for-ai)

---

## Qué es esto / What is this

**ES**: Este repositorio contiene la configuración completa de un entorno de escritorio personalizado basado en Quickshell. Incluye barra superior, dock estilo macOS, applets (volumen, WiFi, Bluetooth, batería, calendario, notificaciones, etc.), overview de workspaces, OSDs, lockscreen, menú de logout, lanzadores, selector de emojis/wallpapers, overlay para juegos y una aplicación de configuración centralizada.

**EN**: This repository contains a full customized desktop environment based on Quickshell. It includes a top/bottom bar, macOS-style dock, applets (volume, WiFi, Bluetooth, battery, calendar, notifications, etc.), workspace overview, OSDs, lockscreen, logout menu, launchers, emoji/wallpaper pickers, a gaming overlay, and a centralized settings app.

---

## Arquitectura general / Architecture overview

**ES**: El proyecto sigue una arquitectura modular y reactiva:

- **`shell.qml`** es el punto de entrada principal. Orquesta la barra, applets, OSDs, dock, lock context, polkit, fondo, etc.
- **`modules/bar/`** agrupa la arquitectura modular de la barra de estado (`MainPanel.qml`, `BarOverlapController.qml`, `PrivacyDotWindow.qml`, etc.).
- **Singletons** (`Singletons/` y `config/Singletons/`) guardan el estado global: notificaciones, audio, batería, overview, tema, configuraciones persistidas, etc.
- **Applets** (`Applets/`) son popups anclados a íconos de la barra.
- **Servicios** (`Services/`) son componentes reutilizables (popups base, iconos, blur, monitores en background).
- **Scripts** (`scripts/`) contiene utilidades ejecutables aisladas (ej. `parse_xdg_desktop.py`, `qs-reload`).
- **Launcher** (`modules/launcher/`) agrupa el lanzador embebido, el dock y `custom-launcher.qml`.
- **Config App** (`config/`) es el panel de control con vistas dedicadas y formularios auto-generados.
- **Standalone** (`emoji_picker/`, `wallpaper_selector/`, `shortcuts_viewer/`, `wlogout/`, `lockscreen/`, `anime/`, `modules/game_overlay/`) son sub-aplicaciones independientes lanzadas bajo demanda con `qs -p`.

**EN**: The project follows a modular, reactive architecture:

- **`shell.qml`** is the main entry point. It orchestrates the bar, applets, OSDs, dock, lock context, polkit, background, etc.
- **`modules/bar/`** contains the modular status bar architecture (`MainPanel.qml`, `BarOverlapController.qml`, `PrivacyDotWindow.qml`, etc.).
- **Singletons** (`Singletons/` and `config/Singletons/`) hold global state: notifications, audio, battery, overview, theme, persisted settings, etc.
- **Applets** (`Applets/`) are popups anchored to bar icons.
- **Services** (`Services/`) are reusable components (popup base, icons, blur, background monitors).
- **Scripts** (`scripts/`) contains isolated executable scripts (e.g., `parse_xdg_desktop.py`, `qs-reload`).
- **Launcher** (`modules/launcher/`) contains the embedded launcher, dock, and `custom-launcher.qml`.
- **Config App** (`config/`) is the settings panel with dedicated views and auto-generated forms.
- **Standalone** (`emoji_picker/`, `wallpaper_selector/`, `shortcuts_viewer/`, `wlogout/`, `lockscreen/`, `anime/`, `modules/game_overlay/`) are independent sub-applications started on-demand with `qs -p`.

---

## Cómo se ejecuta / How to run

**ES**:

```bash
# Shell principal
qs

# O con logs detallados
qs -vv

# Recargar
qs-reload

# Recarga completa
qs-reload --hard
```

**EN**:

```bash
# Main shell
qs

# Or verbose
qs -vv

# Reload
qs-reload

# Hard reload
qs-reload --hard
```

---

## Estructura de carpetas / Folder structure

| Carpeta / Folder | Propósito / Purpose |
|---|---|
| `shell.qml` | Punto de entrada principal / Main entry point |
| `MainPanel.qml` | Barra de estado principal / Main status bar |
| `modules/bar/` | Componentes modulares de la barra (`BarOverlapController`, `PrivacyDotWindow`) / Modular bar components |
| `Background.qml` | Fondo de escritorio (parallax + swww) / Desktop wallpaper layer |
| `Theme.qml` | Paleta de colores y fuentes (lee pywal con debounce de 150ms) / Color palette & fonts |
| `qmldir` | Registro del módulo QML `quickshell 1.0` / QML module registry |
| `Singletons/` | Estado global / Global state |
| `Applets/` | Popups de la barra / Bar popups |
| `modules/osd/` | Indicadores transitorios / Transient indicators |
| `Services/` | Componentes reutilizables / Reusable components |
| `scripts/` | Scripts binarios y auxiliares (`parse_xdg_desktop.py`, `qs-reload`) / Auxiliary scripts |
| `Overview/` | Overview de workspaces / Workspace overview |
| `modules/launcher/` | Lanzador embebido, dock y custom-launcher / Embedded launcher, dock, custom-launcher |
| `config/` | Config App y managers / Config App and managers |
| `lockscreen/` | Pantalla de bloqueo / Lockscreen |
| `wlogout/` | Menú de cierre/sesión / Logout/session menu |
| `emoji_picker/`, `wallpaper_selector/`, `shortcuts_viewer/` | Utilidades standalone / Standalone utilities |
| `anime/` | Buscador de imágenes booru / Booru image searcher |
| `modules/game_overlay/` | Overlay para juegos / Gaming overlay |
| `modules/polkit/` | Agente Polkit y sudo askpass / Polkit agent and sudo askpass |
| `scripts/` | Helpers de shell/Python / Shell/Python helpers |
| `languages/` | Traducciones JSON / JSON translations |
| `icons/`, `assets/`, `theme_presets/` | Recursos gráficos / Graphic resources |

---

## Sistema de módulos e imports / Module & import system

**ES**: Para evitar symlinks y `import ".."`, el proyecto usa un **módulo nominal QML** llamado `quickshell`:

1. `QML_IMPORT_PATH` debe apuntar a `~/.config` (configurado en `~/.config/hypr/env.lua`).
2. El archivo `qmldir` raíz registra todos los singletons y componentes globales.
3. Desde cualquier `.qml` se accede así:

```qml
import "."
import quickshell 1.0
import QtQuick
import Quickshell

Text {
    text: I18n.t("common.actions.apply")
    color: Theme.text
    font.family: Theme.fontFamily
}
```

**Reglas clave**:
- Usar `import quickshell 1.0` para acceder a singletons registrados (`Theme`, `I18n`, `HyprlandConfig`, `GamemodeService`, etc.).
- No usar `import ".."` ni symlinks para `Theme.qml` o `I18n.qml`.
- Las subcarpetas con `qmldir` propio (`Overview/`, `anime/`, `modules/game_overlay/`, `lockscreen/`, `wlogout/`) registran solo componentes locales; nunca duplican singletons del raíz.

**EN**: To avoid symlinks and `import ".."`, the project uses a **named QML module** called `quickshell`:

1. `QML_IMPORT_PATH` must point to `~/.config` (set in `~/.config/hypr/env.lua`).
2. The root `qmldir` registers all global singletons and components.
3. From any `.qml` file access them like this:

```qml
import "."
import quickshell 1.0
import QtQuick
import Quickshell

Text {
    text: I18n.t("common.actions.apply")
    color: Theme.text
    font.family: Theme.fontFamily
}
```

**Key rules**:
- Use `import quickshell 1.0` to access registered singletons (`Theme`, `I18n`, `HyprlandConfig`, `GamemodeService`, etc.).
- Do not use `import ".."` or symlinks for `Theme.qml` or `I18n.qml`.
- Subfolders with their own `qmldir` (`Overview/`, `anime/`, `modules/game_overlay/`, `lockscreen/`, `wlogout/`) only register local components; never duplicate root singletons.

---

## Reglas de oro para desarrolladores / Golden rules for developers

**ES**:

1. **No symlinks**: no enlaces simbólicos para `Theme.qml`/`I18n.qml` en subcarpetas.
2. **No imports padre / relativos**: Queda estrictamente prohibido usar imports relativos (`import ".."` / `import "../.."` / `import "../../.."`) para acceder a Singletons. Qt QML crea instancias duplicadas de cada Singleton por cada ruta de importación relativa distinta, lo que duplica subprocesos (`gdbus`, `pactl`, `inotifywait`), timers e IPCs.
3. **Import nominal**: Usar **únicamente** `import quickshell 1.0` para acceder a Singletons (`Theme`, `I18n`, `PrivacyState`, `NotificationStore`, `RecordingState`, `HyprlandConfig`, `GamemodeService`, etc.).
4. **Fuentes y tamaños explícitos**: todo texto debe tener `font.family` asignada (`Theme.fontFamily`, `Theme.fontFamilyDisplay` o `Theme.fontFamilyRounded`) y utilizar preferentemente los tokens semánticos de tamaño de `Theme` (`Theme.fontSizeBody`, `Theme.fontSizeSmall`, `Theme.fontSizeTitle`, etc.) en lugar de pixeles hardcodeados para respetar el escalado global del shell.
5. **Blur unificado**: todo `MultiEffect` de blur usa:
   ```qml
   blurEnabled: HyprlandConfig.blurEnabled && !GamemodeService.gamemodeActive
   blurMax: HyprlandConfig.quickshellBlurMax
   ```
6. **Rutas portables**: no hardcodear `/home/tomas/`. Usar `Quickshell.shellDir` o rutas relativas.
7. **Animaciones seguras y fluidas**:
   - **Spring vs Number**: Usar `SpringAnimation` para geometrías dinámicas e interactivas (`x`, `y`, `width`, `height`, `radius` en listas, launchers y popups). Usar `NumberAnimation` para opacidades (`opacity`), temporizaciones determinísticas fijas y desplazamientos continuos (Marquee). **NUNCA** usar `SpringAnimation` sobre `opacity` (evita overshoot fuera de [0, 1]).
   - **Animators prohibidos**: No usar `RotationAnimator`/`OpacityAnimator`/`ScaleAnimator` en bucle; causan 100% CPU en Wayland/layer-shell.
   - **Gatear con Gamemode**: Todo `Behavior` o animación debe estar condicionado a `Theme.animationsEnabled && !GamemodeService.gamemodeActive`.
8. **Canvas sobre Repeater**: para patrones repetitivos cambiantes, usar un solo `Canvas` con `setLineDash()` en lugar de cientos de `Rectangle`.
9. **Campos de texto consistentes**: cursor y selección con acento; menú contextual custom con undo/redo/cut/copy/paste/delete/select-all.
10. **Models con strings**: usar `labelKey`/`titleKey`/`subKey` en vez de strings directos, y resolver con `I18n.t()` en el delegate.
11. **SVG icons con sourceSize**: todo `Image` con fuente `.svg` debe declarar `sourceSize: Qt.size(width, height)` (o `sourceSize.width: width; sourceSize.height: height`) para forzar a Qt a rasterizar el vector a la resolución de display, no al tamaño nativo del archivo.
12. **Gestión de Procesos y Prevención de Huérfanos**:
    - **Añadir `Component.onDestruction`**: todo `Process` persistente (`running: true`) o daemon/watcher en tiempo real (`inotifywait`, `pactl subscribe`, `gdbus monitor`, `nmcli monitor`, bucles `while`) DEBE detener explícitamente el proceso (`proc.running = false`) al destruirse el objeto para evitar que quede huérfano en reloads (`qs-reload`).
    - **NUNCA usar tuberías Shell (`| grep`)**: las tuberías dentro de `command: ["sh", "-c", "cmd1 | grep"]` dejan subprocesos colgados en el PID 1 cuando `sh` recibe `SIGTERM`. Lanzar el comando base directamente (ej. `["pactl", "subscribe"]`) y filtrar los eventos en JavaScript dentro de `SplitParser`.
    - **Usar `exec` en subshells**: al invocar `sh -c` o `bash -c`, incluir `exec` (e.g. `exec inotifywait ...`) para que el ejecutable objetivo reemplace el PID de la shell.
13. **Soporte Multi-Monitor Nativo**:
    - **Ventanas por monitor (`Variants`)**: todo componente que deba existir de forma independiente en cada pantalla (como `MainPanel`, `Background`, `Dock`, `WLogout`, overlays completos) DEBE usar `Variants` con `model: Quickshell.screens` (o iterar sobre las pantallas disponibles) y asignar `screen: modelData`.
    - **Ventanas dinámicas / flotantes únicas (`resolveFocusedScreen`)**: si el componente es una única ventana/popup que acompaña al usuario (como `SidePanel`, popups flotantes, launchers o menús contextuales), DEBE resolver la pantalla con foco activo dinámicamente mediante `Hyprland.focusedMonitor` (con fallback seguro a `Quickshell.screens[0]`):
      ```qml
      function resolveFocusedScreen(): ShellScreen {
          if (Hyprland.focusedMonitor && Hyprland.focusedMonitor.name && Quickshell.screens) {
              var found = Quickshell.screens.find(s => s.name === Hyprland.focusedMonitor.name);
              if (found) return found;
          }
          return (Quickshell.screens && Quickshell.screens.length > 0) ? Quickshell.screens[0] : null;
      }
      ```
    - **Acceso defensivo a pantallas**: nunca asumir que `Quickshell.screens[0]` existe sin verificar (`Quickshell.screens && Quickshell.screens.length > 0 ? Quickshell.screens[0] : null`) para evitar crashes durante desconexiones o cambios de modo de pantalla en Wayland.
    - **Geometría y dimensiones relativas**: dimensionar y posicionar elementos siempre respecto a la geometría del `screen` asociado (`screen.width`, `screen.height`), nunca asumiendo una resolución fija o monitor único.
14. **Exclusión Explícita en `PanelWindow` (`exclusionMode`)**:
    - En versiones modernas de Quickshell (`quickshell-git`), `ExclusionMode.Auto` reserva margen de espacio de trabajo incluso con un solo borde anclado.
    - Todo panel flotante, popup, sensor de hover, menú contextual, backdrop, overlay u OSD DEBE declarar explícitamente `exclusionMode: ExclusionMode.Ignore` (o `ExclusionMode.None`) para evitar que empuje o reduzca el área de ventanas maximizadas en el compositor.
15. **Acciones 'Fire-and-Forget' con `Quickshell.execDetached`**:
    - Queda prohibido instanciar componentes `Process { running: false }` cuyo único propósito sea disparar comandos al hacer clic (ej. lanzar aplicaciones, scripts o `qs ipc call ...`). Usar directamente `Quickshell.execDetached(["comando", "arg1", ...])`.
    ```qml
    // Recomendado:
    MouseArea {
        onClicked: Quickshell.execDetached(["qs", "ipc", "call", "panel", "sidepanel"])
    }
    ```
    - Para procesos que requieran reconfiguración dinámica de argumentos y ejecución repetitiva, usar el método nativo `proc.exec(["nuevo", "comando"])` en lugar de manipular propiedades complejas.
16. **Modernización de Servicios de Red y Seguridad de Procesos (`nmcli`)**:
    - Al interactuar con `nmcli` u otras utilidades de red en subprocesos, evitar intermediarios de shell `["sh", "-c", "..."]` a menos que sea estrictamente necesario. Pasar argumentos como arreglos `["env", "LC_ALL=C", "nmcli", ...]` para evitar problemas de escape y garantizar una terminación limpia.
    - Todo monitor de eventos en tiempo real (ej. `nmcli monitor`) DEBE utilizar un timer debounce (200-300ms) para agrupar ráfagas de eventos antes de disparar consultas de estado, previniendo tormentas de subprocesos.
17. **Optimización de Audio y Pipewire (`Quickshell.Services.Pipewire`)**:
    - Para la monitorización y control de volumen por app o general, priorizar siempre los servicios nativos `Pipewire.defaultAudioSink`/`defaultAudioSource` y `PwNodeLinkTracker` en lugar de herramientas CLI externas (`pamixer`, `pactl`).
    - Para visualizadores de picos de audio o VU meters, usar el tipo nativo `PwNodePeakMonitor` condicionado estrictamente por la visibilidad del componente (`enabled: root.visible`) para no consumir CPU en segundo plano.
    - Al cambiar dispositivos de entrada o salida, ejecutar las llamadas con `Quickshell.execDetached(["pactl", "set-default-sink"|"set-default-source", name])` sin instanciar objetos `Process` persistentes.
18. **Rendimiento Reactivo en Workspaces y Fullscreen (Cero Subprocesos)**:
    - Queda estrictamente prohibido disparar subprocesos (`hyprctl activeworkspace -j`, `hyprctl clients -j`) ante cambios de workspace o focus de ventanas para chequear fullscreen u overlap. Usar las propiedades nativas de Quickshell `HyprlandWorkspace.hasFullscreen`, `Hyprland.focusedWorkspace` y `monitor.activeWorkspace`.
    - En widgets de barra con listas repetidas (`Repeater`), evitar búsquedas lineales `Array.find()` por cada delegado. Precalcular un mapa/diccionario `O(1)` memoizado en el elemento contenedor (ej. `occupiedMap`) y usar `Rectangle` estándar en lugar de `ClippingRectangle` para cápsulas simples.
    - Los keybinds de Hyprland que ejecutan `qs ipc call ...` (como detecciones de teclas modificadoras) deben registrarse únicamente si la opción dependiente está explícitamente activada por el usuario.
19. **Integración Wayland, Bloqueo de Sesión y Screencopy (`Quickshell.Wayland`)**:
    - Usar los tipos nativos de `Quickshell.Wayland` (`WlSessionLock`, `WlSessionLockSurface`, `WlrLayershell`, `IdleMonitor`) para la gestión de bloqueo de pantalla y sensores de inactividad en lugar de dependencias externas no coordinadas.
    - Todo componente que renderice vistas previas en tiempo real con `ScreencopyView` DEBE condicionar `live: false` y `captureSource: null` cuando la vista o popup esté cerrado u oculto, y verificar la validez de la superficie Wayland asociada antes de renderizar para evitar use-after-free o congelamientos.

**EN**:

1. **No symlinks**: no symlinks for `Theme.qml`/`I18n.qml` in subfolders.
2. **No parent / relative imports**: Do not use relative imports (`import ".."`, `import "../.."`, `import "../../.."`) for accessing Singletons. Qt QML creates duplicate instances of each Singleton for every distinct relative import path, leading to duplicate background processes (`gdbus`, `pactl`, `inotifywait`), timers, and IPC calls.
3. **Named import**: Always use `import quickshell 1.0` to access Singletons (`Theme`, `I18n`, `PrivacyState`, `NotificationStore`, `RecordingState`, `HyprlandConfig`, `GamemodeService`, etc.).
4. **Explicit fonts and sizes**: every text element must set `font.family` (`Theme.fontFamily`, `Theme.fontFamilyDisplay`, or `Theme.fontFamilyRounded`) and preferably use semantic size tokens from `Theme` (`Theme.fontSizeBody`, `Theme.fontSizeSmall`, `Theme.fontSizeTitle`, etc.) instead of hardcoded pixels to support global shell scaling.
5. **Unified blur**: every `MultiEffect` blur uses:
   ```qml
   blurEnabled: HyprlandConfig.blurEnabled && !GamemodeService.gamemodeActive
   blurMax: HyprlandConfig.quickshellBlurMax
   ```
6. **Portable paths**: do not hardcode `/home/tomas/`. Use `Quickshell.shellDir` or relative paths.
7. **Safe & Fluid animations**:
   - **Spring vs Number**: Use `SpringAnimation` for dynamic and interactive geometries (`x`, `y`, `width`, `height`, `radius` in lists, launchers, and popups). Use `NumberAnimation` for opacity (`opacity`), fixed deterministic timings, and continuous scrolling loops (Marquee). **NEVER** use `SpringAnimation` on `opacity` (prevents overshoot outside [0, 1]).
   - **Prohibited Animators**: Do not use `RotationAnimator`/`OpacityAnimator`/`ScaleAnimator` in loops; they cause 100% CPU on Wayland/layer-shell.
   - **Gate with Gamemode**: Every `Behavior` or animation must be gated with `Theme.animationsEnabled && !GamemodeService.gamemodeActive`.
8. **Canvas over Repeater**: for changing repeated patterns, use a single `Canvas` with `setLineDash()` instead of hundreds of `Rectangle`s.
9. **Consistent text fields**: cursor and selection with accent color; custom context menu with undo/redo/cut/copy/paste/delete/select-all.
10. **Models with strings**: use `labelKey`/`titleKey`/`subKey` instead of raw strings, and resolve with `I18n.t()` in the delegate.
11. **SVG icons with sourceSize**: every `Image` with an `.svg` source must declare `sourceSize: Qt.size(width, height)` (or `sourceSize.width: width; sourceSize.height: height`) to force Qt to rasterize the vector at display resolution, not at the file's native size.
12. **Process Lifecycle & Orphan Prevention**:
    - **Add `Component.onDestruction`**: every persistent `Process` (`running: true`) or real-time daemon/watcher (`inotifywait`, `pactl subscribe`, `gdbus monitor`, `nmcli monitor`, `while` loops) MUST explicitly stop the process (`proc.running = false`) in `Component.onDestruction` to prevent orphan processes on shell reloads (`qs-reload`).
    - **NEVER use Shell Pipes (`| grep`)**: pipelines inside `command: ["sh", "-c", "cmd1 | grep"]` leave sub-processes attached to PID 1 when `sh` gets `SIGTERM`. Launch the base command directly (e.g. `["pactl", "subscribe"]`) and filter events in JS inside `SplitParser`.
    - **Use `exec` in subshells**: when using `sh -c` or `bash -c`, include `exec` (e.g. `exec inotifywait ...`) so the target executable replaces the shell's PID.
13. **Native Multi-Monitor Support**:
    - **Per-monitor windows (`Variants`)**: any component that should exist independently on each display (such as `MainPanel`, `Background`, `Dock`, `WLogout`, full overlays) MUST use `Variants` with `model: Quickshell.screens` (or iterate over available screens) and assign `screen: modelData`.
    - **Dynamic / floating single windows (`resolveFocusedScreen`)**: if the component is a single window/popup that tracks the user (such as `SidePanel`, floating popups, launchers, or context menus), it MUST resolve the actively focused screen dynamically via `Hyprland.focusedMonitor` (with a safe fallback to `Quickshell.screens[0]`):
      ```qml
      function resolveFocusedScreen(): ShellScreen {
          if (Hyprland.focusedMonitor && Hyprland.focusedMonitor.name && Quickshell.screens) {
              var found = Quickshell.screens.find(s => s.name === Hyprland.focusedMonitor.name);
              if (found) return found;
          }
          return (Quickshell.screens && Quickshell.screens.length > 0) ? Quickshell.screens[0] : null;
      }
      ```
    - **Defensive screen access**: never assume `Quickshell.screens[0]` exists without checking (`Quickshell.screens && Quickshell.screens.length > 0 ? Quickshell.screens[0] : null`) to avoid crashes during hotplugs or display mode changes in Wayland.
    - **Geometry & relative sizing**: always size and position elements relative to the associated `screen` geometry (`screen.width`, `screen.height`), never assuming a fixed resolution or single-monitor setup.
14. **Explicit `PanelWindow` Exclusion (`exclusionMode`)**:
    - In modern Quickshell (`quickshell-git`), `ExclusionMode.Auto` reserves workspace margin even when anchored to a single edge.
    - All floating panels, popups, hover sensors, context menus, backdrops, overlays, and OSDs MUST explicitly declare `exclusionMode: ExclusionMode.Ignore` (or `ExclusionMode.None`) to prevent unintended window workspace shrinkage.
15. **Fire-and-Forget Actions with `Quickshell.execDetached`**:
    - Avoid creating static `Process { running: false }` objects solely to fire commands on button clicks (e.g. app launching, scripts, or `qs ipc call ...`). Use `Quickshell.execDetached(["command", "arg1", ...])` directly.
    ```qml
    // Recommended:
    MouseArea {
        onClicked: Quickshell.execDetached(["qs", "ipc", "call", "panel", "sidepanel"])
    }
    ```
    - For processes requiring dynamic reconfiguration and repeated execution, use the native `proc.exec(["new", "command"])` method rather than manipulating complex properties.
16. **Network Modernization & Safe `nmcli` Process Management**:
    - When invoking `nmcli` or network CLI tools, pass clean argv arrays (`["env", "LC_ALL=C", "nmcli", ...]`) instead of shell command strings `sh -c` to eliminate unnecessary subshells and avoid argument escaping bugs.
    - All real-time monitors (e.g. `nmcli monitor`) MUST debounce incoming burst events (200-300ms) before querying network status to prevent process storms.
17. **Audio & Pipewire Optimization (`Quickshell.Services.Pipewire`)**:
    - For general or per-app audio monitoring and volume control, always prefer native `Pipewire.defaultAudioSink`/`defaultAudioSource` and `PwNodeLinkTracker` over external CLI pollers (`pamixer`, `pactl`).
    - For audio visualizers and VU meters, use native `PwNodePeakMonitor` gated strictly by component visibility (`enabled: root.visible`) to prevent idle CPU usage.
    - For switching audio input/output devices, trigger commands with `Quickshell.execDetached(["pactl", "set-default-sink"|"set-default-source", name])` rather than keeping persistent `Process` instances.
18. **Reactive Workspace & Fullscreen Performance (Zero Subprocesses)**:
    - Never spawn external query subprocesses (`hyprctl activeworkspace -j`, `hyprctl clients -j`) on workspace or focus changes. Use Quickshell's native reactive properties `HyprlandWorkspace.hasFullscreen`, `Hyprland.focusedWorkspace`, and `monitor.activeWorkspace`.
    - In bar widgets with repeated items (`Repeater`), avoid linear searches `Array.find()` inside every delegate. Memoize an `O(1)` dictionary lookup map on the container root (e.g. `occupiedMap`) and use plain `Rectangle` over `ClippingRectangle` for simple capsules.
    - Hyprland keybinds calling `qs ipc call ...` (such as modifier key detection) must only be registered when the dependent feature is explicitly enabled by the user.
19. **Wayland Integration, Session Lock & Screencopy (`Quickshell.Wayland`)**:
    - Use native `Quickshell.Wayland` types (`WlSessionLock`, `WlSessionLockSurface`, `WlrLayershell`, `IdleMonitor`) for screen locking and idle timeouts instead of uncoordinated external scripts.
    - Components rendering live window previews via `ScreencopyView` MUST set `live: false` and `captureSource: null` whenever hidden, and verify underlying Wayland surface validity before rendering to avoid use-after-free and stuttering.

---

## Guía de Animaciones (Spring vs Number) / Animation Guide

**ES**:

### 1. Cuándo usar `SpringAnimation` vs `NumberAnimation` vs `ColorAnimation`

| Tipo de Animación | Propiedades Objetivo | Casos de Uso Recomendados | Motivo Técnico |
| :--- | :--- | :--- | :--- |
| **`SpringAnimation`** | `x`, `y`, `width`, `height`, `radius` | **Geometrías dinámicas e interactivas**: cursor/highlight en `ListView` (`hlRect`), expansión elástica de tarjetas/launchers (`card.height`), sub-botones desplegables (`actionBtn.width`), popups flotantes que acompañan al cursor o ventana. | **Física continua**: No depende de una duración fija en ms. Mantiene velocidad e inercia; si el valor objetivo cambia a mitad de camino (ej. escribir rápido en un buscador o scrollear), el objeto se redirige suavemente sin tirones ni reseteos. |
| **`NumberAnimation`** | `opacity`, `scale` (one-shot), `offset` lineal | **Opacidades y tiempos determinísticos**: fade in / fade out de ventanas o popups, transiciones fijas (100–160ms), desplazamiento cíclico continuo (Marquees con `SequentialAnimation`). | **Precisión de rango**: Evita que valores de `opacity` superen `1.0` o caigan bajo `0.0` por rebote (overshoot), previniendo glitches visuales y warnings de QML. |
| **`ColorAnimation`** | `color`, `border.color` | Transiciones de color en hover, selección o cambio de tema. | Interpola canales de color (RGBA/HSVA) suavemente. |

### 2. Parámetros recomendados para `SpringAnimation` en Quickshell

Para mantener la interfaz rápida y responsiva sin efecto "gelatina" excesivo:

- **Cursores de navegación y listas rápidas (`hlRect.y`, `hlRect.height`, `hlRect.width`)**:
  ```qml
  Behavior on y {
      enabled: Theme.animationsEnabled && !resultsList._modelResetting
      SpringAnimation {
          spring: 4.5       // Rigidez alta para respuesta inmediata
          damping: 0.35     // Amortiguación óptima para frenar con overshoot sutil
          mass: 0.65        // Masa liviana
          epsilon: 0.25     // Umbral de resolución subpixel
      }
  }
  ```
- **Expansión de tarjetas y contenedores (`card.height`, `card.radius`)**:
  ```qml
  Behavior on height {
      enabled: Theme.animationsEnabled
      SpringAnimation {
          spring: 3.8
          damping: 0.32
          mass: 0.75
          epsilon: 0.5
      }
  }
  ```
- **Botones desplegables e interactivos (`actionBtn.width`, `thumbBox.width`)**:
  ```qml
  Behavior on width {
      enabled: Theme.animationsEnabled
      SpringAnimation {
          spring: 4.0
          damping: 0.34
          mass: 0.7
          epsilon: 0.25
      }
  }
  ```

### 3. Reglas estrictas de animación

1. **NUNCA usar `SpringAnimation` sobre `opacity`**: El rebote elástico (overshoot) genera valores transitorios mayores a `1.0` o menores a `0.0`, provocando parpadeos y advertencias en el motor QML. Usar siempre `NumberAnimation` con `Easing.OutCubic` o `Easing.Linear`.
2. **NUNCA usar animadores del render-thread para bucles**: `RotationAnimator`, `OpacityAnimator`, `ScaleAnimator` bypassan el throttling/VSync en Wayland/layer-shell y causan 100% de uso de CPU y coil whine. Usar `NumberAnimation` en main thread.
3. **Gatear siempre con Gamemode y Configuración**:
   `enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive`

---

**EN**:

### 1. When to use `SpringAnimation` vs `NumberAnimation` vs `ColorAnimation`

| Animation Type | Target Properties | Recommended Use Cases | Technical Rationale |
| :--- | :--- | :--- | :--- |
| **`SpringAnimation`** | `x`, `y`, `width`, `height`, `radius` | **Dynamic and interactive geometries**: `ListView` highlight cursor (`hlRect`), elastic expansion of cards/launchers (`card.height`), expandable action buttons (`actionBtn.width`), floating popups tracking window position. | **Continuous Physics**: Does not rely on a fixed millisecond duration. Preserves velocity and momentum; if the target changes mid-flight (e.g. typing quickly in a search bar or scrolling), the object redirects smoothly without abrupt jumps. |
| **`NumberAnimation`** | `opacity`, `scale` (one-shot), linear `offset` | **Opacity and deterministic timings**: fade in / fade out of windows or popups, fixed duration transitions (100–160ms), continuous cyclic scrolling (Marquee with `SequentialAnimation`). | **Range Precision**: Prevents `opacity` values from exceeding `1.0` or dropping below `0.0` due to physical overshoot, avoiding visual glitches and QML warnings. |
| **`ColorAnimation`** | `color`, `border.color` | Smooth color transitions on hover, selection, or theme changes. | Smoothly interpolates RGBA/HSVA color channels. |

### 2. Recommended `SpringAnimation` parameters for Quickshell

To keep the UI snappy and responsive without unwanted jelly wobble:

- **Navigation highlights and fast lists (`hlRect.y`, `hlRect.height`, `hlRect.width`)**:
  ```qml
  Behavior on y {
      enabled: Theme.animationsEnabled && !resultsList._modelResetting
      SpringAnimation {
          spring: 4.5       // High stiffness for instant response
          damping: 0.35     // Optimal damping for subtle overshoot settling
          mass: 0.65        // Lightweight mass
          epsilon: 0.25     // Subpixel finish threshold
      }
  }
  ```
- **Card and container morphing (`card.height`, `card.radius`)**:
  ```qml
  Behavior on height {
      enabled: Theme.animationsEnabled
      SpringAnimation {
          spring: 3.8
          damping: 0.32
          mass: 0.75
          epsilon: 0.5
      }
  }
  ```

### 3. Strict Animation Rules

1. **NEVER use `SpringAnimation` on `opacity`**: Physical overshoot creates transient values `> 1.0` or `< 0.0`, causing visual flashes and QML runtime warnings. Always use `NumberAnimation` with `Easing.OutCubic` or `Easing.Linear`.
2. **NEVER use render-thread animators for loops**: `RotationAnimator`, `OpacityAnimator`, `ScaleAnimator` bypass VSync throttling in Wayland/layer-shell, driving CPU to 100% and causing coil whine. Use standard `NumberAnimation` in the main thread.
3. **Always gate with Gamemode and Theme Settings**:
   `enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive`

---

## Temas, fuentes y blur / Theme, fonts and blur

**ES**:

- **`Theme.qml`** lee `~/.cache/wal/colors.json` (pywal) y expone la paleta semántica: `accent`, `success`, `warning`, `danger`, `muted`, `text`, `surface`, `background`, `foreground`.
- Las fuentes vienen de `FontConfig` y se acceden vía `Theme.fontFamily`, `Theme.fontFamilyDisplay`, `Theme.fontFamilyRounded`. El tamaño global de texto se escala mediante `Theme.fontSizeScale` y los tokens semánticos de tamaño (`Theme.fontSizeBody`, `Theme.fontSizeSmall`, `Theme.fontSizeTitle`, etc.).
- Iconos se resuelven con `IconResolver` y se referencian como `Theme.iconsPath + "nombre.svg"`.
- El blur se controla globalmente desde `HyprlandConfig` y se desactiva automáticamente en modo juego vía `GamemodeService`.

**EN**:

- **`Theme.qml`** reads `~/.cache/wal/colors.json` (pywal) and exposes the semantic palette: `accent`, `success`, `warning`, `danger`, `muted`, `text`, `surface`, `background`, `foreground`.
- Fonts come from `FontConfig` and are accessed via `Theme.fontFamily`, `Theme.fontFamilyDisplay`, `Theme.fontFamilyRounded`. Global text size scales via `Theme.fontSizeScale` and semantic size tokens (`Theme.fontSizeBody`, `Theme.fontSizeSmall`, `Theme.fontSizeTitle`, etc.).
- Icons are resolved through `IconResolver` and referenced as `Theme.iconsPath + "name.svg"`.
- Blur is controlled globally via `HyprlandConfig` and auto-disabled in game mode via `GamemodeService`.

---

## Internacionalización (i18n) / Internationalization

**ES**:

- Las traducciones viven en `languages/<lang>/<categoría>.json`.
- Idiomas soportados: `es`, `en`, `pt`, `de`, `fr`, `ja`, `it`, `zh`, `ru`.
- El fallback es: idioma activo → `en` → clave cruda.
- Se accede desde QML con `I18n.t("categoría.grupo.clave")` y arrays con `I18n.tArr("common.calendar.days_long")`.
- Para models usar `labelKey`/`titleKey`/`subKey` y resolver en el delegate.
- Para agregar un idioma nuevo: copiar `_template/`, traducir solo los valores, agregar entrada a `languages/meta.json`, recargar.

**EN**:

- Translations live in `languages/<lang>/<category>.json`.
- Supported languages: `es`, `en`, `pt`, `de`, `fr`, `ja`, `it`, `zh`, `ru`.
- Fallback chain: active language → `en` → raw key.
- Access from QML with `I18n.t("category.group.key")` and arrays with `I18n.tArr("common.calendar.days_long")`.
- For models use `labelKey`/`titleKey`/`subKey` and resolve in the delegate.
- To add a new language: copy `_template/`, translate values only, add entry to `languages/meta.json`, reload.

---

## Config App / Config App

**ES**: La Config App (`config/ConfigApp.qml`) es un panel de control flotante con diseño de fondo unificado (canvas único con 0.90 de opacidad, sin subfondos opacos 1.0 en el sidebar ni panel de contenido). Expone propiedades configurables de cada singleton de feature y las persiste en archivos `.conf` planos (formato INI) bajo `config/`.

**Flujo de datos**:

```
.conf en disco → FileView → singleton.applyConfig() → UI modifica → saveConfig() → .conf
```

**Arquitectura de rendimiento**:

- **Pool de módulos con preload progresivo**: al abrir la ventana, solo se carga el módulo activo. Un timer escalonado (30ms entre módulos) precarga el resto en background, manteniéndolos en memoria mediante un pool de `Loader`s con `Repeater`. Al cambiar de módulo solo se alterna visibilidad (fade), sin destruir/recrear componentes. Al cerrar la ventana, el LazyLoader destruye todo el pool, liberando memoria.
- **Sidebar con cache de filtrado**: el modelo del sidebar se precomputa una sola vez cuando cambia la query de búsqueda o el idioma, eliminando la evaluación JS por-frame que causaba micro-stutter al scrollear.

**Cómo agregar un módulo configurable**:

1. Crear singleton en `Singletons/` o `config/Singletons/` con `readonly property var schema` y propiedades tuneables.
2. Agregar `ConfigBinder { target: root; configName: "nombre" }` al singleton.
3. Registrar el módulo en `ConfigRegistry.categories`.
4. `SchemaForm` genera la UI automáticamente; si necesitas una vista custom, usar `"view": "MiVista"`.

**Módulos SchemaForm** (UI auto-generada): General (Opacidad de paneles, Desactivar scrollbars —oculta y libera su espacio invisible en listas—, Indicadores táctiles/visuales de scroll con blur, scroll animado suave y soporte para teclas RePag/AvPag), Barra, Notificaciones OSD, Overview, Dock, Anime, Hyprland.
**Managers actuales** (vistas custom): WiFi, Bluetooth, Audio, Fecha/Hora, Pantallas, Energía, Idioma, Iconos, Fuentes, Tema, Wallpaper, Usuarios, Atajos, Grabación, Acerca de.

**EN**: The Config App (`config/ConfigApp.qml`) is a floating control panel. It exposes configurable properties of each feature singleton and persists them in plain `.conf` files (INI format) under `config/`.

**Data flow**:

```
.conf on disk → FileView → singleton.applyConfig() → UI changes → saveConfig() → .conf
```

**Performance architecture**:

- **Module pool with progressive preload**: when the window opens, only the active module loads. A staggered timer (30ms between modules) preloads the rest in the background, keeping them in memory via a `Loader` pool with `Repeater`. Switching modules only toggles visibility (fade), without destroying/recreating components. When the window closes, the LazyLoader destroys the entire pool, freeing memory.
- **Sidebar with filter cache**: the sidebar model is precomputed once when the search query or language changes, eliminating per-frame JS evaluation that caused micro-stutter during scrolling.

**How to add a configurable module**:

1. Create a singleton in `Singletons/` or `config/Singletons/` with `readonly property var schema` and tunable properties.
2. Add `ConfigBinder { target: root; configName: "name" }` to the singleton.
3. Register the module in `ConfigRegistry.categories`.
4. `SchemaForm` auto-generates the UI; if you need a custom view, use `"view": "MyView"`.

**SchemaForm modules** (auto-generated UI): General (Panel opacity, Hide scrollbars —hides and releases invisible scrollbar space in lists—, Touch/visual scroll indicators with blur, smooth animated scroll, and PageUp/PageDown key support), Bar, Notifications OSD, Overview, Dock, Anime, Hyprland.
**Current managers** (custom views): WiFi, Bluetooth, Audio, Date/Time, Displays, Energy, Language, Icons, Fonts, Theme, Wallpaper, Users, Shortcuts, Recording, About.

---

## Widgets standalone / Standalone widgets

**ES**: Algunos componentes se ejecutan como procesos independientes con `qs -p <ruta>.qml`. Ejemplos: `emoji-picker.qml`, `wallpaper-picker.qml`, `custom-launcher.qml`, `wlogout/shell.qml`, `lockscreen/shell.qml`, `anime/shell.qml`, `modules/game_overlay/shell.qml`.

**Patrón recomendado**:

- Usar `ShellRoot` como raíz.
- Implementar lockfile PID-aware para comportamiento toggle (verificar instancia previa, matarla o tomar foco, limpiar al cerrar).
- Importar `import quickshell 1.0` para `Theme` e `I18n`.
- Ejecutar en test:
  ```bash
  QML_IMPORT_PATH=~/.config qs -vv -p ~/.config/quickshell/mi_modulo/mi-widget.qml
  ```

**EN**: Some components run as independent processes with `qs -p <path>.qml`. Examples: `emoji-picker.qml`, `wallpaper-picker.qml`, `custom-launcher.qml`, `wlogout/shell.qml`, `lockscreen/shell.qml`, `anime/shell.qml`, `modules/game_overlay/shell.qml`.

**Recommended pattern**:

- Use `ShellRoot` as root.
- Implement PID-aware lockfile for toggle behavior (check previous instance, kill/focus it, clean up on close).
- Import `import quickshell 1.0` for `Theme` and `I18n`.
- Run in test mode:
  ```bash
  QML_IMPORT_PATH=~/.config qs -vv -p ~/.config/quickshell/my_module/my-widget.qml
  ```

---

## IPC y scripts útiles / IPC & useful scripts

**ES**: El shell expone varios handlers `IpcHandler` para control externo:

```bash
qs ipc call shell reload              # recarga suave
qs ipc call shell hardReload          # recarga completa
qs ipc call shell toggleDnd           # toggle No Molestar
qs ipc call shell clearAllNotifications
qs ipc call shell selectConfigModule <id>
qs ipc call shell toggleBlueLightFilter

qs ipc call panel volume|wifi|bluetooth|battery|calendar|privacy|mediaplayer|recording|notifications|launcher|clipboard|wlogout|tray

qs ipc call mixer open
qs ipc call configApp toggle|open|close|select <moduleId>
```

**Scripts útiles en `scripts/`**:

- `qs-reload` — recarga con logs coloreados.
- `i18n.sh` — helper `qs_t "clave"` para traducir desde bash.
- `apply-icon-theme.sh`, `apply-system-font.sh`, `apply-cursor-theme.sh` — aplican temas a GTK/Qt.
- `file-explorer.sh`, `general-menu.sh` — wrappers sobre `custom-launcher.qml`.
- `find-existing-icons.py`, `resolve-icons.sh` — resolución de iconos.

**EN**: The shell exposes several `IpcHandler` targets for external control:

```bash
qs ipc call shell reload              # soft reload
qs ipc call shell hardReload          # hard reload
qs ipc call shell toggleDnd           # toggle Do Not Disturb
qs ipc call shell clearAllNotifications
qs ipc call shell selectConfigModule <id>
qs ipc call shell toggleBlueLightFilter

qs ipc call panel volume|wifi|bluetooth|battery|calendar|privacy|mediaplayer|recording|notifications|launcher|clipboard|wlogout|tray

qs ipc call mixer open
qs ipc call configApp toggle|open|close|select <moduleId>
```

**Useful scripts in `scripts/`**:

- `qs-reload` — reload with colored logs.
- `i18n.sh` — helper `qs_t "key"` for translating from bash.
- `apply-icon-theme.sh`, `apply-system-font.sh`, `apply-cursor-theme.sh` — apply themes to GTK/Qt.
- `file-explorer.sh`, `general-menu.sh` — wrappers around `custom-launcher.qml`.
- `find-existing-icons.py`, `resolve-icons.sh` — icon resolution.

---

## Testing y debugging / Testing & debugging

**ES**:

```bash
# Verificar módulo standalone
QML_IMPORT_PATH=~/.config qs -vv -p ~/.config/quickshell/mi_modulo/mi-widget.qml

# Recargar shell
qs ipc call shell reload

# Ver logs recientes
cat ~/.local/state/quickshell/quickshell.log

# Validar JSON de traducciones
for f in languages/*/*.json; do jq . "$f" > /dev/null || echo "ROTO: $f"; done
```

Si ves `ReferenceError: Theme is not defined` o `I18n is not defined`, revisá que el archivo tenga `import quickshell 1.0`.

**EN**:

```bash
# Test a standalone module
QML_IMPORT_PATH=~/.config qs -vv -p ~/.config/quickshell/my_module/my-widget.qml

# Reload shell
qs ipc call shell reload

# View recent logs
cat ~/.local/state/quickshell/quickshell.log

# Validate translation JSON
for f in languages/*/*.json; do jq . "$f" > /dev/null || echo "BROKEN: $f"; done
```

If you see `ReferenceError: Theme is not defined` or `I18n is not defined`, check that the file has `import quickshell 1.0`.

---

## Notas para IA / Notes for AI

**ES**: Si vas a modificar este proyecto, tené presente:

- **Nunca generes symlinks** para compartir `Theme.qml`/`I18n.qml`; usá `import quickshell 1.0`.
- **No modifiques los `.conf` a mano** salvo para pruebas; se regeneran desde los singletons.
- **Respetá `_loading` y `ConfigBinder`** al agregar propiedades configurables.
- **Agregá strings a `languages/es/` y `languages/en/`** (y `_template/`); no toques los demás idiomas durante desarrollo activo.
- **Verificá `languages/check_translations.py`** al finalizar traducciones.
- **Consultá el código actual** antes de asumir que un MD antiguo refleja el estado real del proyecto; los `.qml` evolucionan más rápido que la documentación.
- **Usá `git status` antes de borrar archivos**; el usuario mantiene backups en Git.
- **Analizá antes de crear algo nuevo**:
  - Si te piden "una nueva opción en `config/`", fijate si el módulo ya tiene un singleton con `schema` (usá `SchemaForm` y listo) o si necesita una UI única (creá un `.qml` tipo `MiManager.qml` y referencialo con `"view": "MiManager"` en `ConfigRegistry`).
  - Reutilizá managers, servicios, cards (`AboutCard`, `SpecCard`) y componentes existentes antes de inventar uno nuevo.
- **Compatibilidad con gamemode desde el nacimiento**: todo `Behavior`, animación, blur, sombra u otro efecto visual debe gatearse con `!GamemodeService.gamemodeActive` para que el modo juego desactive automáticamente el trabajo extra de GPU/CPU.
- **Preferí procesos nativos o `.sh` sobre Python**: los scripts shell/propios son más livianos; Python se reserva solo cuando es realmente necesario (por ejemplo, procesamiento de imágenes o lógica compleja que no tenga sentido en bash).
- **Usá tokens de tamaño de fuente**: al crear o editar componentes QML, asigná `font.pixelSize: Theme.fontSizeBody` / `Theme.fontSize*` para respetar el escalado dinámico de texto configurado en `FontConfig`.
- **Protocolo al solicitar "Planificar"**: Cuando el usuario pida "Planificar" (o cualquier solicitud de planificación previa):
  - Elaborar un plan técnico detallado de los cambios propuestos **sin modificar ningún archivo de producción** hasta contar con la aprobación explícita del usuario.
  - La IA tiene **total libertad para ejecutar comandos de terminal y pruebas con archivos temporales** (en `/tmp` o scratch) para validar sintaxis, comportamiento o reproducir condiciones antes de tocar el código real.
  - **Búsqueda activa en la web y documentación**: Es **obligatorio** buscar información en internet y consultar la documentación oficial relevante (especialmente la documentación de Quickshell, Hyprland, Qt/QML y Wayland) para verificar APIs, propiedades, sintaxis y mejores prácticas antes de formular el plan.
- **Mentalidad Multi-Monitor en nuevos componentes**: Al diseñar, crear o refactorizar cualquier archivo `.qml`, contemplar siempre el comportamiento multi-monitor desde el inicio. Decidir explícitamente si el componente se instanciará por pantalla (`Variants` / `model: Quickshell.screens`), si resolverá el monitor con foco activo (`Hyprland.focusedMonitor`), o si pertenecerá solo a la pantalla primaria (`Quickshell.screens[0]`), evitando tener que readaptar código a posteriori.

**EN**: If you are going to modify this project, keep in mind:

- **Never generate symlinks** to share `Theme.qml`/`I18n.qml`; use `import quickshell 1.0`.
- **Do not edit `.conf` files by hand** except for testing; they are regenerated from singletons.
- **Respect `_loading` and `ConfigBinder`** when adding configurable properties.
- **Add strings to `languages/es/` and `languages/en/`** (and `_template/`); do not touch other languages during active development.
- **Run `languages/check_translations.py`** when finishing translations.
- **Check the current code** before assuming an old MD reflects the real project state; `.qml` files evolve faster than docs.
- **Use `git status` before deleting files**; the user keeps backups in Git.
- **Analyze before creating something new**:
  - If asked for "a new option in `config/`", check whether the module already has a singleton with a `schema` (use `SchemaForm`) or if it needs a unique UI (create a `.qml` like `MyManager.qml` and reference it with `"view": "MyManager"` in `ConfigRegistry`).
  - Reuse existing managers, services, cards (`AboutCard`, `SpecCard`), and components before inventing a new one.
- **Gamemode compatibility from birth**: every `Behavior`, animation, blur, shadow, or visual effect must be gated with `!GamemodeService.gamemodeActive` so game mode automatically disables extra GPU/CPU work.
- **Prefer native processes or `.sh` over Python**: shell/custom processes are lighter; reserve Python only when truly necessary (e.g., image processing or complex logic that does not make sense in bash).
- **Use font size tokens**: when creating or editing QML components, use `font.pixelSize: Theme.fontSizeBody` / `Theme.fontSize*` to respect the dynamic text scaling configured in `FontConfig`.
- **Protocol when asked to "Plan" ("Planificar")**: When the user asks to "Plan" (or requests prior planning):
  - Produce a detailed technical plan of the proposed changes **without modifying any production files** until explicit user approval is received.
  - The AI has **full freedom to run terminal commands and tests using temporary files** (in `/tmp` or scratch) to validate syntax, behavior, or reproduce conditions before touching actual project code.
  - **Active web search & documentation lookup**: It is **mandatory** to search the web and consult relevant official documentation (especially Quickshell docs, Hyprland docs, Qt/QML, and Wayland) to verify APIs, properties, syntax, and best practices before formulating the plan.
- **Multi-Monitor Mindset in new components**: When designing, creating, or refactoring any `.qml` file, always account for multi-monitor behavior from the ground up. Explicitly decide whether the component should be instantiated per display (`Variants` / `model: Quickshell.screens`), dynamically track the focused monitor (`Hyprland.focusedMonitor`), or reside only on the primary screen (`Quickshell.screens[0]`), preventing costly retroactive refactoring.

---

> **ES**: Esta guía reemplaza a `DEVELOPER_GUIDE.md` y `STANDALONE_QML_GUIDE.md`. Para detalles específicos de subsistemas, consultá los otros `.md` del repositorio (`languages/TRANSLATORS_GUIDE.md`, `modules/launcher/custom-launcher.md`, `modules/game_overlay/README.md`, `Designs/I18N_HOWTO.md`, `config/CONFIG_APPS.md`, `config/CONFIG_ARCHITECTURE.md`).
>
> **EN**: This guide replaces `DEVELOPER_GUIDE.md` and `STANDALONE_QML_GUIDE.md`. For subsystem-specific details, see the other `.md` files in the repo (`languages/TRANSLATORS_GUIDE.md`, `modules/launcher/custom-launcher.md`, `modules/game_overlay/README.md`, `Designs/I18N_HOWTO.md`, `config/CONFIG_APPS.md`, `config/CONFIG_ARCHITECTURE.md`).
