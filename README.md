# Quickshell-config — CripertoShell

[🇦🇷 Español (Argentina)](#español-argentina) | [🇺🇸 English](#english)

---

## Español (Argentina)

Este repositorio guarda la configuración del shell de escritorio **CripertoShell** construido sobre **Quickshell (QML + Wayland)**.

> [!IMPORTANT]
> Este repo **no está pensado para instalarse por separado**. Si querés instalar todo el entorno completo (paquetes de Arch Linux, Hyprland, CripertoShell, temas GTK/Qt, Matugen y configuraciones de sistema), andá al repositorio principal del instalador:
>
> **https://github.com/Criperto/CripertoShell**

### Qué incluye este repositorio

- **`CripertoShell/`**: El shell completo y modular en QML (`shell.qml`, `modules/bar/MainPanel.qml`, `Singletons/Theme.qml`, `Singletons/`, `Services/`).
  - **Módulos:** `bar` (barra + dock), `launcher`, `overview`, `sidepanel`, `settings` (Centro de Control), `lockscreen`, `osd`, `polkit` (`asksudo` + diálogo Polkit), `game_overlay`, `wlogout`, `welcome`, `background`, `slurp`, `sharepicker` y `shortcuts_viewer`.
  - **`tools/qs-helper/`**: Suite CLI nativa compilada en **Rust** para parseo rápido de `.desktop`, portal XDG, iconos, cursores, atajos de Hyprland, ortografía Hunspell, Bluetooth y generación de paletas con Matugen.
  - **`languages/`**: Traducciones en 14 variantes/idiomas (`es_ar`, `es_es`, `en`, `en_ca`, `pt`, `fr`, `de`, `ja`, `ko`, `zh`, `ru`, `hi`, `vi`, `th`).
  - **`scripts/` & `presets/`**: Scripts organizados por rol (`cli/`, `runtime/`, `settings/`, `theme/`, `rembg/`, `setup/`, `migrations/`, `lib/`, `dev/`) y presets visuales.

### Guía del Lanzador (`AppLauncher` y `CustomLauncher`)

#### Modos y funciones de `AppLauncher`

| Modo / Prefijo | Cómo abrir / activar | Qué hace |
|---|---|---|
| **Aplicaciones** | `qs -c CripertoShell ipc call panel launcher` | Búsqueda por tokens sobre `.desktop` (con Frecency opcional, apps recientes al abrir vacío, indicador lateral y foco a ventana abierta con *Focus or Launch* opcional). |
| **Calculadora (`qalc`)** | Expresión directa o `=` (configurable) | Resuelve expresiones y conversiones; `=` solo muestra el historial reciente. |
| **Bangs (`!`)** | `!` o `!prefijo texto` | Sugiere bangs al escribir `!` y abre URLs (`{query}`) o comandos locales configurados desde Ajustes. |
| **Portapapeles (`:`)** | `:` o `qs -c CripertoShell ipc call panel clipboard` | Historial `cliphist` con pines persistentes, swatches de color CSS (`#hex`, `rgb`, `hsl`), preview de imágenes/texto largo y pegado directo opcional (`wtype`). |
| **Emojis (`;`)** | `;` o `qs -c CripertoShell ipc call panel emoji` | Búsqueda traducida, categorías y selector de tono de piel (`←` / `→`). |
| **Ventanas (`@` / `w:`)** | `@` / `w:` o `qs -c CripertoShell ipc call panel windows` | Buscador de ventanas abiertas con título real, app y badge de workspace/monitor. |
| **Archivos (`~` / `/`)** | Escribir `~` o `/` | Autocompletado de rutas y búsqueda recursiva (`fd` o fallback `find`). |

#### Atajos de teclado del Lanzador

| Contexto | Atajo | Acción |
|---|---|---|
| **General (todos los modos)** | `↑` / `↓` / `Ctrl+N` / `Ctrl+J` / `Ctrl+P` / `Ctrl+K` | Navegar resultados (o historial en `CUSTOM_FORMAT=f` con historial). |
| | `PageUp` / `PageDown` / `Home` / `End` | Saltar página o ir al inicio/fin de la lista. |
| | `Ctrl+W` / `Ctrl+U` / `Ctrl+A` / `Ctrl+E` | Edición rápida Readline (borrar palabra, borrar línea, inicio/fin de texto). |
| | `Alt` + `1`..`9`, `0` | Lanzar directo el ítem visible 1..10 (indicadores numéricos opcionales en Ajustes). |
| | `Escape` / clic fuera | Cerrar el lanzador. |
| **Apps** | `Espacio` (input vacío) | Listar todas las aplicaciones ordenadas alfabéticamente. |
| | `Enter` | Lanzar app (o enfocar ventana existente si *Focus or Launch* está activo). |
| | `Shift+Enter` / `Shift+Click` | Forzar nueva instancia (ignora *Focus or Launch*). |
| | `←` / `→` / rueda horizontal | Navegar acciones de `.desktop` y acciones rápidas (si están activas en Ajustes). |
| **Calculadora** | `Enter` / `Shift+Enter` | Copiar resultado / copiar `expresión = resultado`. |
| **Bangs** | `Tab` / `Enter` (prefijo parcial) | Autocompletar `!prefijo `. |
| **Portapapeles** | `Enter` / `Shift+Enter` | Copiar (o pegar directo con `wtype` si *Direct paste* está activo / con `Shift+Enter`). |
| | `Tab` / `Ctrl+P` | Fijar o desfijar ítem de texto (sobrevive a `Ctrl+2`). |
| | `Ctrl+1` / `Ctrl+2` | Eliminar ítem seleccionado / vaciar historial de `cliphist` (conserva pines). |
| **Emojis** | `Tab` / `Shift+Tab` | Cambiar de categoría (`Recientes`, `Emoticonos`, etc.). |
| | `←` / `→` | Elegir tono de piel cuando el emoji lo soporta. |
| **Ventanas (`@` / `w:`)** | `Enter` / `Ctrl+1` / `Ctrl+2` | Enfocar ventana / cerrar ventana / traer al workspace actual. |
| **Archivos (`~` / `/`)** | `Enter` / `Shift+Enter` | Abrir archivo (`xdg-open`) o entrar en carpeta / abrir carpeta en gestor del sistema (hover en imágenes muestra preview). |
| | `Tab` / `Backspace` / `Shift+Tab` (`Alt+←`) / `Ctrl+1` | Autocompletar carpeta / borrar carpeta completa / subir nivel / copiar ruta completa. |
| **`CustomLauncher` / Scripts** | `←` / `→` (en `CUSTOM_LAYOUT=grid`) | Mover selección entre columnas de la grilla. |
| | `Alt+←` / botón volver / `Backspace` vacío | Ejecutar `CUSTOM_BACK_CMD` (volver en `qs-menu`). |
| | `Tab` / `Ctrl+Space` / `Alt+A` | Marcar ítem / marcar o desmarcar todos (`CUSTOM_MULTI_SELECT=1`). |
| | `Ctrl+1`..`9` | Acciones personalizadas (`CUSTOM_KEY_CUSTOM_N`). |

#### Scripts, IPC y `CustomLauncher` (`dmenu`)

- **Configuración visual y ajustes**: `qs -c CripertoShell ipc call configApp select applauncher`.
- **Modos directos por IPC**: `qs -c CripertoShell ipc call panel <launcher|clipboard|emoji|windows|files>` (`Super+Shift+E` abre `panel files` en `~/`).
- **Menú del sistema**: `qs-menu` ([`general-menu.sh`](CripertoShell/scripts/runtime/general-menu.sh)), con previews laterales y navegación atrás.
- **Modo pipe estilo `rofi -dmenu`**: `printf 'Uno\nDos\nTres\n' | qs-helper custom-launcher --dmenu` (devuelve selección por `stdout` con exit code `0` en `Enter`, `1` en `Esc` y `10..18` en `Ctrl+1..9`).
- **Referencia completa de `CUSTOM_*`, JSON rows y protocolo Rofi**: [`CripertoShell/modules/launcher/custom-launcher.md`](CripertoShell/modules/launcher/custom-launcher.md).

### Roadmap / To-Do

Funcionalidades y mejoras planificadas para próximas versiones de **CripertoShell**:

- [ ] **Widgets e iconos de escritorio:** soporte para iconos y widgets interactivos en el escritorio, con un editor visual para organizarlos en pantalla y un creador de widgets desde cero basado en la arquitectura del editor del lockscreen.
- [ ] **Gestor de sesión o tema SDDM:** implementación de una pantalla de inicio de sesión nativa en Quickshell o de un tema dedicado para SDDM, eligiendo la opción más adecuada según la evaluación de sus capacidades técnicas.
- [ ] **Personalización modular de barra y dock:** mini editores dedicados para ajustar la barra superior y el dock al detalle, además de un modo unificado que fusione ambos componentes en una sola barra de tareas.

### Licencia

Distribuido bajo licencia [`LICENSE`](LICENSE) (GNU GPL v3.0).

---

## English

This repository hosts the **CripertoShell** desktop shell built on **Quickshell (QML + Wayland)**.

> [!IMPORTANT]
> This repo is **not meant to be installed standalone**. To install the full desktop environment (Arch Linux dependencies, Hyprland, CripertoShell, GTK/Qt themes, Matugen templates, and system dotfiles), please head to the main installer repository:
>
> **https://github.com/Criperto/CripertoShell**

### What's inside

- **`CripertoShell/`**: Modular QML desktop shell (`shell.qml`, `modules/bar/MainPanel.qml`, `Singletons/Theme.qml`, `Singletons/`, `Services/`).
  - **Modules:** `bar` (top bar + dock), `launcher`, `overview`, `sidepanel`, `settings` (Settings Control Center), `lockscreen`, `osd`, `polkit` (`asksudo` + Polkit prompt), `game_overlay`, `wlogout`, `welcome`, `background`, `slurp`, `sharepicker`, and `shortcuts_viewer`.
  - **`tools/qs-helper/`**: Native **Rust** CLI helper for `.desktop` scanning, XDG portal file picker, icons, cursors, Hyprland shortcuts, Hunspell spellcheck, Bluetooth, and Matugen color theming.
  - **`languages/`**: Localization across 14 locales (`es_ar`, `es_es`, `en`, `en_ca`, `pt`, `fr`, `de`, `ja`, `ko`, `zh`, `ru`, `hi`, `vi`, `th`).
  - **`scripts/` & `presets/`**: Integration scripts organized by role (`cli/`, `runtime/`, `settings/`, `theme/`, `rembg/`, `setup/`, `migrations/`, `lib/`, `dev/`) and default presets.

### Launcher Guide (`AppLauncher` & `CustomLauncher`)

#### `AppLauncher` Modes & Features

| Mode / Prefix | How to open / trigger | Description |
|---|---|---|
| **Applications** | `qs -c CripertoShell ipc call panel launcher` | Token search over `.desktop` entries (optional Frecency ranking, recent apps on empty query, running indicator + focus via *Focus or Launch*). |
| **Calculator (`qalc`)** | Direct expression or `=` (configurable) | Evaluates math & conversions; typing `=` alone displays recent calculation history. |
| **Bangs (`!`)** | `!` or `!prefix query` | Live autocomplete suggestions when typing `!`; supports web URLs (`{query}`) and local shell commands configured in Settings. |
| **Clipboard (`:`)** | `:` or `qs -c CripertoShell ipc call panel clipboard` | `cliphist` history with persistent pins, CSS color swatches (`#hex`, `rgb`, `hsl`), image/long-text preview popup, and optional direct paste (`wtype`). |
| **Emojis (`;`)** | `;` or `qs -c CripertoShell ipc call panel emoji` | Localized search, category tabs, and skin-tone picker (`←` / `→`). |
| **Windows (`@` / `w:`)** | `@` / `w:` or `qs -c CripertoShell ipc call panel windows` | Live Hyprland window switcher showing window title, app caption, and workspace/monitor badges. |
| **Files (`~` / `/`)** | Start query with `~` or `/` | Path completion and debounced recursive search (`fd` or `find` fallback). |

#### Launcher Keyboard Shortcuts

| Context | Shortcut | Action |
|---|---|---|
| **General (all modes)** | `↑` / `↓` / `Ctrl+N` / `Ctrl+J` / `Ctrl+P` / `Ctrl+K` | Navigate results (or command history in `CUSTOM_FORMAT=f` with history file). |
| | `PageUp` / `PageDown` / `Home` / `End` | Page up/down or jump to first/last item. |
| | `Ctrl+W` / `Ctrl+U` / `Ctrl+A` / `Ctrl+E` | Readline input editing (delete word, delete before cursor, start/end of line). |
| | `Alt` + `1`..`9`, `0` | Launch visible item 1..10 directly (optional slot badges can be enabled in Settings). |
| | `Escape` / click outside | Close launcher. |
| **Apps** | `Space` (empty query) | List all applications alphabetically. |
| | `Enter` | Launch app (or focus existing window if *Focus or Launch* is enabled). |
| | `Shift+Enter` / `Shift+Click` | Force launch a new instance (bypasses *Focus or Launch*). |
| | `←` / `→` / horizontal wheel | Cycle `.desktop` actions and optional app quick actions. |
| **Calculator** | `Enter` / `Shift+Enter` | Copy result / copy `expression = result`. |
| **Bangs** | `Tab` / `Enter` (partial match) | Autocomplete `!prefix `. |
| **Clipboard** | `Enter` / `Shift+Enter` | Copy (or paste directly via `wtype` when *Direct paste* is enabled / with `Shift+Enter`). |
| | `Tab` / `Ctrl+P` | Pin or unpin text entry (persists across `Ctrl+2` wipe). |
| | `Ctrl+1` / `Ctrl+2` | Delete selected item / wipe `cliphist` history (keeps pinned items). |
| **Emojis** | `Tab` / `Shift+Tab` | Switch emoji category. |
| | `←` / `→` | Select skin-tone variant when supported. |
| **Windows (`@` / `w:`)** | `Enter` / `Ctrl+1` / `Ctrl+2` | Focus window / close window / move window to active workspace. |
| **Files (`~` / `/`)** | `Enter` / `Shift+Enter` | Open file (`xdg-open`) or enter folder / open folder in system file manager (hovering images shows preview). |
| | `Tab` / `Backspace` / `Shift+Tab` (`Alt+←`) / `Ctrl+1` | Autocomplete folder / delete full folder segment / navigate up / copy full path. |
| **`CustomLauncher` / Scripts** | `←` / `→` (with `CUSTOM_LAYOUT=grid`) | Move across grid columns. |
| | `Alt+←` / back button / empty `Backspace` | Run `CUSTOM_BACK_CMD` (go back in `qs-menu`). |
| | `Tab` / `Ctrl+Space` / `Alt+A` | Toggle item / toggle all visible items (`CUSTOM_MULTI_SELECT=1`). |
| | `Ctrl+1`..`9` | Custom script keybinds (`CUSTOM_KEY_CUSTOM_N`). |

#### Scripts, IPC & `CustomLauncher` (`dmenu`)

- **Settings UI**: `qs -c CripertoShell ipc call configApp select applauncher`.
- **Direct IPC modes**: `qs -c CripertoShell ipc call panel <launcher|clipboard|emoji|windows|files>` (`Super+Shift+E` opens `panel files` at `~/`).
- **System menu**: `qs-menu` ([`general-menu.sh`](CripertoShell/scripts/runtime/general-menu.sh)), with live side previews and back navigation.
- **`rofi -dmenu`-style pipe mode**: `printf 'One\nTwo\nThree\n' | qs-helper custom-launcher --dmenu` (prints selection to `stdout`, exiting `0` on `Enter`, `1` on `Esc`, `10..18` on `Ctrl+1..9`).
- **Full `CUSTOM_*`, JSON rows & Rofi protocol docs**: [`CripertoShell/modules/launcher/custom-launcher.md`](CripertoShell/modules/launcher/custom-launcher.md).

### Roadmap / To-Do

Planned features and improvements for upcoming **CripertoShell** releases:

- [ ] **Desktop widgets and icons:** support for interactive desktop icons and widgets, featuring a visual layout editor to arrange them on screen and a widget creator from scratch built on the lockscreen editor architecture.
- [ ] **Session manager or SDDM theme:** native Quickshell login manager or a dedicated SDDM theme, choosing the best fit after evaluating technical capabilities and compatibility.
- [ ] **Modular bar and dock customization:** dedicated mini-editors to fine-tune the top bar and dock, along with a unified mode that merges both components into a single taskbar.

### License

Licensed under [`LICENSE`](LICENSE) (GNU GPL v3.0).
