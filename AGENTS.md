# Quickshell Desktop Environment — Workspace Guidelines & Rules

Memoria técnica y directivas operativas para el entorno de escritorio en Quickshell (Wayland / Hyprland).
Para guías detalladas, arquitectura y tablas de parámetros completas, consultar [`docs/.instrucciones.md`](docs/.instrucciones.md).

---

## 1. Protocolo de Git y Control de Versiones (Estricto)

- **Prohibido `git add .` o `git add -A`:** Queda terminantemente prohibido hacer staging global indiscriminado. Puede haber otra IA o el usuario trabajando en paralelo en el mismo workspace sobre archivos no finalizados.
- **Staging explícito y quirúrgico:** Hacer `git add` **únicamente** de los archivos específicos modificados o creados en la tarea actual (ej. `git add CripertoShell/modules/bar/MiComponente.qml`).
- **Commit y Push automáticos al finalizar:** Tras completar y verificar cada cambio o corrección (ej. `qmllint` sin errores / validación en runtime), realizar automáticamente `git add` quirúrgico, `git commit` atómico y `git push` sin esperar a que el usuario lo pida explícitamente (salvo que esté en curso un protocolo de planificación o el usuario indique lo contrario).
- **Desbloqueo Temporal de Archivos en `.gitignore` para Testing/Edición:** Si la IA necesita interactuar (leer, editar o verificar) con archivos o carpetas ignoradas (como `test/` u otros definidos en `.gitignore`) y las herramientas del entorno bloquean el acceso por estar en el ignore: ante el pedido explícito del usuario de interactuar con ellos, remover temporalmente la línea correspondiente del `.gitignore`, realizar las operaciones requeridas y **restituir obligatoriamente la entrada al `.gitignore` antes de cualquier `git commit` o `git push`**.

---

## 2. Módulos e Imports (Estricto)

- **Import nominal obligatorio:** Usar exclusivamente `import CripertoShell 1.0` para acceder a singletons (`Theme`, `I18n`, `PrivacyState`, `NotificationStore`, `RecordingState`, `HyprlandConfig`, `GamemodeService`, etc.).
- **Prohibido imports relativos:** Queda terminantemente prohibido usar imports relativos (`import ".."` / `import "../.."`) para acceder a Singletons. Qt QML crea instancias duplicadas de cada Singleton por cada ruta de importación relativa distinta, duplicando subprocesos (`gdbus`, `pactl`, `inotifywait`), timers e IPCs.
- **Sin symlinks:** No crear enlaces simbólicos para `Theme.qml` o `I18n.qml` en subcarpetas.
- **Subcarpetas con `qmldir` propio:** Registran únicamente componentes locales; nunca duplican singletons del raíz.

---

## 3. Reglas de Oro para Desarrolladores

1. **Imports y Singletons:** Exclusivamente `import CripertoShell 1.0`. Cero imports relativos a singletons y cero symlinks. (`Theme.qml` reside en `Singletons/Theme.qml`).
2. **Tipografía y Escalado:** Todo texto debe definir `font.family` (`Theme.fontFamily`, `Theme.fontFamilyDisplay` o `Theme.fontFamilyRounded`) y utilizar preferentemente tokens semánticos de tamaño (`Theme.fontSizeBody`, `Theme.fontSizeSmall`, `Theme.fontSizeTitle`, etc.) para respetar el escalado global del shell.
3. **Blur Unificado:** Todo `MultiEffect` con blur debe usar:
   ```qml
   blurEnabled: HyprlandConfig.blurEnabled && !GamemodeService.gamemodeActive
   blurMax: HyprlandConfig.quickshellBlurMax
   ```
4. **Rutas Portables:** Prohibido hardcodear `/home/user/`. Usar `Quickshell.shellDir` o rutas relativas.
5. **Animaciones Fluidas y Seguras:**
   - **Spring vs Number:** Usar `SpringAnimation` para geometrías dinámicas e interactivas (`x`, `y`, `width`, `height`, `radius` en cápsulas, launchers, popups). En Qt Quick `SpringAnimation`, usar parámetros estables con `mass: 1.0` (`spring: 10.0`, `damping: 0.65`, `mass: 1.00`, `epsilon: 0.25-0.50`, o `epsilon: 0.005` en `scale`). **NUNCA** combinar `mass <= 0.5` con `damping >= 0.80` (diverge exponencialmente en el integrador Euler de Qt Quick).
   - Usar `NumberAnimation` determinístico para `opacity`, tiempos fijos y Marquees continuos. **NUNCA** usar `SpringAnimation` sobre `opacity` (evita overshoot fuera de `[0, 1]`).
   - **Prohibidos animadores de render-thread:** Nunca usar `RotationAnimator`, `OpacityAnimator` ni `ScaleAnimator` en bucles; causan 100% de uso de CPU y coil whine en Wayland/layer-shell.
   - **Gatear con Gamemode:** Todo `Behavior` o animación debe estar condicionado a `Theme.animationsEnabled && !GamemodeService.gamemodeActive`.
   - **ListView Highlights:** Usar siempre `highlightFollowsCurrentItem: true` con `highlightMoveDuration: 80` (o 90ms). Nunca usar `highlightFollowsCurrentItem: false` con bindings manuales a `currentItem.y`.
6. **Canvas vs Repeater:** Para patrones repetitivos cambiantes, usar un solo `Canvas` con `setLineDash()` en lugar de cientos de `Rectangle`.
7. **Campos de Texto Consistentes (`CustomTextCursor`):** Prohibido definir `cursorDelegate: Rectangle` o selección inline. Usar el componente unificado `CustomTextCursor {}` (disponible vía `import CripertoShell 1.0` o `ui/CustomTextCursor.qml`).
8. **Textos y Modelos i18n:** Usar `labelKey`/`titleKey`/`subKey` en modelos y resolver con `I18n.t()` en delegados.
9. **Iconos SVG Vectoriales:** Todo `Image` con fuente `.svg` debe declarar `sourceSize: Qt.size(width, height)` para rasterizar a la resolución del display.
10. **Ciclo de Vida de Procesos y Prevención de Huérfanos:**
    - Todo `Process` persistente (`running: true`) o daemon (`inotifywait`, `pactl subscribe`, `gdbus monitor`, `nmcli monitor`) DEBE cancelarse (`proc.running = false`) en `Component.onDestruction` para no quedar huérfano en `qs-reload`.
    - Prohibido usar tuberías de shell (`| grep`) en subprocesos; dejan procesos huérfanos al recibir `SIGTERM`. Filtrar eventos en JavaScript dentro de `SplitParser`.
    - Usar `exec` en subshells (`exec inotifywait ...`) para que el comando reemplace el PID de la shell.
11. **Soporte Multi-Monitor Nativo:**
    - Componentes por pantalla (`MainPanel`, `Background`, `Dock`, `WLogout`, overlays) deben usar `Variants` con `model: Quickshell.screens` y `screen: modelData`.
    - Popups o ventanas flotantes únicas (`SidePanel`, menús, launchers) deben resolver la pantalla con foco activo dinámicamente con `Hyprland.focusedMonitor` (con fallback seguro a `Quickshell.screens[0]`).
    - Acceso defensivo: validar siempre `Quickshell.screens && Quickshell.screens.length > 0` antes de dereferenciar.
    - Dimensionar respecto a `screen.width`/`screen.height`, nunca asumiendo resoluciones fijas o monitor único.
12. **Exclusión Explícita en `PanelWindow` (`exclusionMode`):** Todo panel flotante, popup, sensor de hover, menú contextual, backdrop u OSD debe declarar `exclusionMode: ExclusionMode.Ignore` para evitar que reduzca el área de ventanas en el compositor.
13. **Acciones 'Fire-and-Forget' con `Quickshell.execDetached`:** Prohibido instanciar `Process { running: false }` solo para clics. Usar directamente `Quickshell.execDetached(["comando", "arg1", ...])`. Para procesos reconfigurables, usar `proc.exec([...])`.
14. **Subprocesos de Red (`nmcli`):** Pasar argumentos como arreglos `["env", "LC_ALL=C", "nmcli", ...]`. Usar debounce (200-300ms) en monitores de eventos en tiempo real para prevenir tormentas de subprocesos.
15. **Optimización Pipewire:** Usar `Pipewire.defaultAudioSink`/`defaultAudioSource` y `PwNodeLinkTracker` nativos. Para VU meters, usar `PwNodePeakMonitor` condicionado por visibilidad (`enabled: root.visible`). Disparar cambios de sink con `Quickshell.execDetached`.
16. **Rendimiento Reactivo en Workspaces (Cero Subprocesos):** Prohibido llamar subprocesos (`hyprctl activeworkspace -j`). Usar propiedades nativas `HyprlandWorkspace.hasFullscreen`, `Hyprland.focusedWorkspace` y `monitor.activeWorkspace`. Memoizar mapas `O(1)` en delegados de repeaters.
17. **Integración Wayland:** Usar `Quickshell.Wayland` (`WlSessionLock`, `WlSessionLockSurface`, `WlrLayershell`, `IdleMonitor`). En `ScreencopyView`, fijar `live: false` y `captureSource: null` cuando esté cerrado/oculto.
18. **Nitidez de Iconos en `ClippingRectangle` (`renderScale` y `mipmap`):** Para iconos escalados por GPU (zoom dock/overview), asignar `property real renderScale: 2.0+`, dimensionar el contenedor base a `baseSize * renderScale`, compensar con `scale: 1.0 / renderScale`, y asignar `sourceSize: Qt.size(256, 256)` con `mipmap: true` en la imagen.
19. **Prohibición de Python en Runtime (Preferencia por Rust y JS/QML Nativo):**
    - Queda prohibido el uso de Python para scripts de runtime en Quickshell (evita la penalización de cold-start de 40-60ms y consumo extra de RAM).
    - Para tareas ligeras o parseo de texto directo, usar **JavaScript / QML nativo**.
    - Para tareas pesadas de I/O, D-Bus o parseo de archivos (desktop entries, cursores, icon-index, portal file-picker, atajos, `version`), usar el binario compilado de Rust **`bin/qs-helper`** (fuente en `tools/qs-helper/`, compilado en `CARGO_TARGET_DIR` `~/.cache/cripertoshell/cargo-target`).
    - **Enlaces simbólicos forzados (`ln -sf`):** Todo binario o artefacto generado fuera del árbol directo de CripertoShell (`~/.cache/cripertoshell/cargo-target/release/qs-helper`) debe enlazarse a `CripertoShell/bin/` y `~/.local/bin/` exclusivamente mediante `ln -sf` (usar `scripts/setup/build-helper.sh`), nunca copiarse.
    - **Única excepción para Python:** Modelos de Machine Learning pesados en segundo plano como `scripts/rembg/rembg_runner.py` (aislado en su venv `$XDG_DATA_HOME/quickshell/rembg_venv`) y scripts de CI/auditoría como `CripertoShell/languages/check_translations.py`. Cualquier `.py` residual debe iniciar obligatoriamente con `#!/usr/bin/env -S python3 -B` y `sys.dont_write_bytecode = True`.
20. **Scroll Unificado (`CustomScrollBar`):** Prohibido `ScrollBar` inline. Usar exclusivamente `CustomScrollBar` (`import CripertoShell 1.0`), respetando `Theme.hideScrollbars` y restando `vbar.reservedSpace` del ancho del contenido en layouts.
21. **Manejo Defensivo de Eventos Pointer/Wheel:** No usar `Qt.KeyboardModifierMask` indiscriminado. En `onWheel`, si las condiciones no coinciden, asignar explícitamente `event.accepted = false` en ramas `else` para permitir que el scroll burbujee.
22. **Presupuesto de Texturas en `Image`:** Portadas MPRIS o fondos dinámicos deben definir `sourceSize` acotado al display y `cache: false` para evitar saturación de memoria en `QQuickPixmapCache`.
23. **Prohibido `sleep` en bucles de `Process`:** Usar eventos bloqueantes del kernel (`inotifywait`, `gdbus`, `pactl`) o descriptores bash `read -t <seg> -u $fd`.
24. **No duplicar monitores de bus:** Reutilizar singletons (`PrivacyState`) antes de abrir nuevos `gdbus monitor` o `pactl subscribe`.
25. **Filtros `--include` en `inotifywait`:** Obligatorio filtro regex estricto al vigilar directorios amplios (`~/.config`).
26. **Superficies Layer-Shell en Reposo:** Desmapear (`LazyLoader.active: false`) popups u OSDs cuando su modelo esté vacío o inactivo tras un timer de linger corto (~300-400ms).
27. **Gating Estricto de `layer.enabled`:** Distinguir capas de **blur/sombra decorativa** (`layer.enabled: visible && !GamemodeService.gamemodeActive`) de **tintado funcional de SVGs** (`layer.enabled: visible` únicamente, para que los iconos sigan siendo visibles en Gamemode).
28. **Precisión de Reloj (`SystemClock`):** Si solo muestra `"hh:mm"`, usar `precision: SystemClock.Minutes`.
29. **Arquitectura CripertoShell y Persistencia Desacoplada:** El shell reside íntegramente en `~/.config/quickshell/CripertoShell/`, se ejecuta con `quickshell -c CripertoShell -d` (IPC: `qs -c CripertoShell ipc call ...`) y requiere `QML_IMPORT_PATH="$HOME/.config/quickshell:$HOME/.config"` (en `~/.config/hypr/defaults/env.lua`). Todos los archivos `.conf` persistentes (`*.conf`, `game_overlay.conf`) y presets de usuario (`presets/theme/`, `presets/lockscreens/`) se guardan fuera del código en `$XDG_CONFIG_HOME/cripertoshell/`, y los venvs pesados en `$XDG_DATA_HOME/quickshell/`. Las carpetas `test/`, `docs/` y `Designs/` permanecen en la raíz del repositorio fuera de `CripertoShell/`.
30. **Presupuesto de RAM, Texturas y FBOs Compartidos:** Todo `Image` dinámico, wallpaper o miniatura DEBE definir `sourceSize` acotado y `cache: false`; `AppIcon`/`DockIconVisual` usan `64x64` (`mipmap: false`) cuando `renderScale <= 1.0`; nunca retener buffers enormes en `StdioCollector.text`; compartir un único FBO a nivel de pantalla para efectos multi-widget de blur/glass.
31. **Ciclo de Vida `LazyLoader` e Higiene de Arranque:** Todo `PanelWindow` offscreen o modal (`ContextMenu`, diálogos, `SidePanel`, `MediaPlayer`, sensores de hover) DEBE envolver su ventana en `LazyLoader` con desmontaje tras linger corto; tablas de búsqueda pesadas (`EmojiData`) y pestañas secundarias usan `Loader`; nunca instanciar de forma eager `ConfigRegistry` ni singletons pesados durante el arranque del shell.
32. **Cero CPU en Reposo y Gating por Visibilidad de Ventana:** Cero bucles de polling de alta frecuencia o timers de reconciliación incondicionales cuando está en reposo; nunca colocar `Timer`s globales de polling dentro de `Variants` por pantalla; gatear animaciones, picos de audio y timers con `visible && (Window.window ? Window.window.visible : false)`.
33. **Búsquedas Precomputadas y con Debounce:** Precomputar cadenas normalizadas de búsqueda una sola vez (al cargar o cambiar de idioma) y aplicar debounce (`40–150ms`) en todos los inputs de búsqueda interactiva.
34. **Procesos Defensivos y Reintentos Acotados:** Manejar siempre `Process.onExited` (`exitCode !== 0`) sin sobrescribir estado válido cacheado; acotar los bucles de recuperación o reintento con límite de intentos o backoff.
35. **Detección Segura de Dependencias (`command -v` / `DependencyService`):** Prohibido usar `which` en scripts o comandos QML (usar `command -v` o `DependencyService`); gatear las funciones CLI opcionales mediante `DependencyService`.
36. **Separación Lista para Actualizaciones (`Update-Ready`):** Nunca escribir configuraciones mutables, presets ni assets descargados dentro de `CripertoShell/`; persistir todo estado del usuario bajo `$XDG_CONFIG_HOME/cripertoshell/` o `$XDG_DATA_HOME/cripertoshell/`.
37. **Coordinación Obligatoria de Overlays (`OverlayManager`):** Todo nuevo `PanelWindow`, modal o popup en `WlrLayer.Overlay` debe integrarse con el singleton `OverlayManager` (`import CripertoShell 1.0`, `Singletons/OverlayManager.qml`). Prohibido usar lockfiles/`inotifywait` para exclusión mutua entre componentes embebidos (reservado solo a fallbacks standalone como `custom-launcher.qml`).
    - **Interactivos (`tierInteractive = 40`):** Registrar con `OverlayManager.register(id, closeFn, OverlayManager.tierInteractive)` en `Component.onCompleted` y llamar `unregister(id)` en `Component.onDestruction`. Antes de abrir (y antes de disparar side-effects), exigir `if (!OverlayManager.requestOpen(id)) return;`; llamar `OverlayManager.release(id)` al cerrar manualmente o de forma inmediata. `closeFn(immediate)` debe soportar cierre instantáneo cuando `immediate === true` (cancelando timers de apertura/linger y restaurando estado externo como `DesktopHideService`).
    - **Bloqueadores de sistema y seguridad (`tierSystem = 80` / `tierSecurity = 100`):** Usar `acquireBlocker(id, tier, keepActiveId, preserveAll)` y `releaseBlocker(id)` (liberación obligatoria también en `Component.onDestruction`). Usar `keepActiveId` para handovers en host compartido (ej. `overview` → `sharepicker`), `preserveAll: true` solo cuando el bloqueador deba preservar los overlays y efímeros abiertos (ej. `qs-slurp` para capturas), y `enterAuthQueue`/`activeAuthId` + gating `!OverlayManager.isLocked` en diálogos de autenticación (`polkit`, `sudoask`) para no solaparse ni cancelar procesos del sistema.
    - **Efímeros (`tierEphemeral = 10`):** Popups de hover o menús contextuales deben suscribirse a `OverlayManager.ephemeralsCloseRequested` para cerrarse automáticamente al abrir otro overlay o bloqueador.
    - **Pares compatibles:** Si dos overlays interactivos no se solapan y deben coexistir (como `"launcher"` ↔ `"sidepanel"`), declararlos en `_compatiblePairs` dentro de `OverlayManager.qml`; nunca saltarse el coordinador.
    - **Fuera de exclusión mutua:** OSDs pasivos (`NotificationOsd`, `UnifiedOsd`, `PrivacyDotWindow`) y ventanas `FloatingWindow` gestionadas por Hyprland (`ConfigApp`, `shortcuts-viewer`).

---

## 4. Protocolos Operativos para IA

- **Protocolo de Planificación:** Al solicitar planificar, elaborar un plan técnico detallado **sin tocar archivos de producción** hasta contar con aprobación explícita. Se permite total libertad para pruebas exploratorias en `/tmp` o scratch. Consultar documentación oficial y web activa antes de definir APIs.
- **Mentalidad Multi-Monitor:** Diseñar todo nuevo componente contemplando multi-monitor desde el inicio (`Variants` vs monitor con foco).
- **Gamemode desde el Nacimiento:** Todo efecto visual, blur, animación o sombra debe gatearse con `!GamemodeService.gamemodeActive`.
- **Traducciones Masivas Atómicas:** Para actualizar claves en los 14 idiomas (`CripertoShell/languages/*/*.json`: `de`, `en`, `en_ca`, `es_ar`, `es_es`, `fr`, `hi`, `ja`, `ko`, `pt`, `ru`, `th`, `vi`, `zh`), **nunca editar archivo por archivo**. Usar un único script inline `python3 -B -c "..."` vía Bash y validar con `python3 -B CripertoShell/languages/check_translations.py`.
- **Config App y Persistencia:** No editar `.conf` a mano (se regeneran en `$XDG_CONFIG_HOME/cripertoshell/`). Reutilizar `SchemaForm` con singletons antes de crear vistas manuales. Al cambiar un valor por defecto, actualizar de forma sincronizada el `default` en `schema`, el valor inicial de la `property` en el singleton, cualquier reset manual en managers custom (ej. `modules/settings/AppLauncherManager.qml`) y fallbacks en procesos `ShellRoot` independientes (ej. `modules/launcher/custom-launcher.qml`).
