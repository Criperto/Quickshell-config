# custom-launcher — Documentación

Lanzador genérico tipo `rofi -dmenu` para Quickshell + Wayland (`wlr-layer-shell`), integrado como applet residente en `CripertoShell` para apertura instantánea (~2–7 ms) y con respaldo autónomo (`ShellRoot`) cuando el shell principal no está en ejecución.

**Archivos relacionados:**
- Residente embebido en [`shell.qml`](../../shell.qml): [`CustomLauncher.qml`](CustomLauncher.qml)
- Cascarón UI compartido con [`AppLauncher.qml`](AppLauncher.qml): [`LauncherCardShell.qml`](LauncherCardShell.qml)
- Fallback standalone (`ShellRoot`): [`custom-launcher.qml`](custom-launcher.qml)
- Cliente rápido en Rust (`qs-helper custom-launcher`): [`custom_launcher.rs`](../../tools/qs-helper/src/custom_launcher.rs)
- Wrapper CLI (`qs-custom-launcher`): [`qs-custom-launcher`](../../scripts/cli/qs-custom-launcher)

---

## Uso básico

En ejecución normal (con `CripertoShell` corriendo), invocá `qs-helper custom-launcher` (o el alias `qs-custom-launcher`). El binario en Rust serializa las variables `CUSTOM_*` + `$PWD` y las envía al socket UNIX `$XDG_RUNTIME_DIR/qs-custom-launcher.sock` (o vía IPC `customLauncher` si el socket aún no está armado). Si `CripertoShell` no está corriendo, hace fallback automático a `qs -p custom-launcher.qml`.

```sh
CUSTOM_LIST_CMD="printf 'Opción 1\nOpción 2\nOpción 3\n'" \
CUSTOM_EXEC_CMD='notify-send "Elegiste $(cat)"' \
qs-helper custom-launcher
```

- **`CUSTOM_LIST_CMD`** genera la lista (un ítem por línea en stdout).
- **`CUSTOM_EXEC_CMD`** recibe el ítem seleccionado por **stdin** (modos `s`/`i`/`d`/`q`/`e`) o como argumento posicional **`$N`** (modo `f`).

### Flags de `qs-helper custom-launcher` / `qs-custom-launcher`

| Flag | Comportamiento |
|---|---|
| *(sin flags)* | Abre el lanzador (o hace *cross-fade* si ya está abierto) y retorna de inmediato |
| `--wait` | Bloquea hasta que el usuario seleccione o cierre el lanzador |
| `--close` | Cierra el lanzador activo (`customLauncher.close`) y limpia lockfile si existiera |
| `--status` | Sale con código `0` e imprime `active` si está abierto, o sale con `1` si está cerrado |
| `--standalone` | Fuerza la ejecución aislada en proceso `qs -p` independiente |
| `--json '<obj>'` | Inyecta o sobreescribe claves `CUSTOM_*` directamente desde JSON |

### Control por IPC estándar

También podés invocarlo o consultarlo sin `qs-helper` mediante `qs -c CripertoShell ipc`:

```sh
# Abrir o refrescar con cross-fade
qs -c CripertoShell ipc call customLauncher open '{"CUSTOM_FORMAT":"f","CUSTOM_PLACEHOLDER":"Comando...","CUSTOM_EXEC_CMD":"sh -c \"$1 &\""}'

# Cerrar (con animación) o inmediato (sin animación)
qs -c CripertoShell ipc call customLauncher close
qs -c CripertoShell ipc call customLauncher closeImmediate

# Consultar estado ("true" / "false")
qs -c CripertoShell ipc call customLauncher isActive
```

---

## Tabla de variables (`CUSTOM_*`)

### Básicas

| Variable | Default | Descripción |
|---|---|---|
| `CUSTOM_LIST_CMD` | `""` | Comando shell que produce la lista (una línea por ítem) |
| `CUSTOM_EXEC_CMD` | `""` | Comando que recibe el ítem seleccionado |
| `CUSTOM_PLACEHOLDER` | `"Selecciona una opción..."` | Texto del placeholder |
| `CUSTOM_ICON` | `""` | Nombre del SVG en `Theme.iconsPath` (ej. `clipboard.svg`) |
| `CUSTOM_FORMAT` | `s` | Formato de salida (ver tabla abajo) |
| `CUSTOM_CWD` | `$PWD` | Directorio de trabajo donde se ejecutan `LIST_CMD`, `EXEC_SEARCH_CMD` y `EXEC_CMD` |

#### Valores de `CUSTOM_FORMAT`

| Valor | Comportamiento |
|---|---|
| `s` | Texto del ítem (`value`) por stdin (default) |
| `i` | Índice 0-based por stdin |
| `d` | Índice 1-based por stdin |
| `f` / `fN` | Texto del input como `$N` (default `$1`, sin lista ni filtrado) |
| `q` | Como `s`, con comillas dobles escapadas |
| `e` | Como `s`, con single-quote shell-escape |

### Filas y filtrado

| Variable | Default | Descripción |
|---|---|---|
| `CUSTOM_LINES` | `8` | Filas visibles antes de scroll |
| `CUSTOM_INITIAL_QUERY` | `""` | Pre-filtro al abrir |
| `CUSTOM_DEBOUNCE_MS` | `0` | Debounce del filtro en ms |
| `CUSTOM_TOKENIZE` | `0` | `1` = dividir query por espacios (AND tokens) |
| `CUSTOM_MATCH` | `substring` | `substring` \| `prefix` \| `fuzzy` |
| `CUSTOM_AUTO_SELECT` | `0` | `1` = ejecutar automáticamente si queda 1 solo ítem |
| `CUSTOM_NO_MATCH_EXEC` | `0` | `1` = Enter sin match envía el texto literal del input |
| `CUSTOM_EXEC_SEARCH_CMD` | `""` | Búsqueda dinámica: query como `$1`, stdout = lista |
| `CUSTOM_IGNORE_ACCENTS` | `1` | `1` = ignora acentos/diacríticos y puntuación (ej. `camara` matchea `Cámara`) |

### UI y comportamiento

| Variable | Default | Descripción |
|---|---|---|
| `CUSTOM_PASSWORD` | `0` | `1` = oculta texto con dots animados (estilo lockscreen) |
| `CUSTOM_MESG` | `""` | Mensaje secundario debajo del input |
| `CUSTOM_MARKUP` | `0` | `1` = mesg y filas con HTML/RichText |
| `CUSTOM_CLOSE_ON_EXEC` | `1` | `1` = cierra al ejecutar; `0` = permanece abierto (ideal para submenús con *cross-fade*) |
| `CUSTOM_DISPLAY_SEP` | `\|\|\|` | Separador `display\|\|\|value` por línea |
| `CUSTOM_SEP` | `\n` | Separador entre ítems en `LIST_CMD` (acepta `\0` o `NUL`) |
| `CUSTOM_ICONS_IN_ROWS` | `0` | `1` = línea = `icon[::#color]\|\|\|display\|\|\|value` (ícono SVG pequeño) |
| `CUSTOM_ICONS_COLORIZE` | `0` | Reservado para compatibilidad de scripts que indican filas con íconos coloreados |
| `CUSTOM_IMAGES_IN_ROWS` | `0` | `1` = línea = `imgPath[\|\|\|display[\|\|\|value]]` (thumbnails grandes con aspect ratio) |
| `CUSTOM_WIDTH` | `560` | Ancho de la píldora en px |
| `CUSTOM_ANCHOR` | `center` | `top` \| `center` \| `bottom` |
| `CUSTOM_MARGIN_TOP` | `80` | Margen superior si `CUSTOM_ANCHOR=top` |
| `CUSTOM_MARGIN_BOTTOM` | `80` | Margen inferior si `CUSTOM_ANCHOR=bottom` |

### Overrides puntuales de apariencia (opcionales)

Por defecto hereda la apariencia global configurada en `AppLauncherManager` / `AppService` (`applauncher.conf`). Podés sobreescribirla por invocación con:

- `CUSTOM_BG_OPACITY` (`0.0`–`1.0`)
- `CUSTOM_COMPACT_RADIUS`, `CUSTOM_EXPANDED_RADIUS`, `CUSTOM_HIGHLIGHT_RADIUS` (en px, o `-1` para `HyprlandConfig.rounding`)
- `CUSTOM_SHOW_SEPARATOR`, `CUSTOM_SHOW_HIGHLIGHT_INDICATOR`, `CUSTOM_ADAPTIVE_HIGHLIGHT_CONTRAST`, `CUSTOM_HIGH_CONTRAST_HIGHLIGHT` (`1`/`0`)

### Multi-select y keybinds

| Variable | Default | Descripción |
|---|---|---|
| `CUSTOM_MULTI_SELECT` | `0` | `1` = `Tab` marca/desmarca ítems, `Enter` envía todos |
| `CUSTOM_OUTPUT_SEP` | `\n` | Separador en salida multi-select |
| `CUSTOM_KEY_CUSTOM_1`..`9` | `""` | Comandos alternativos para `Ctrl+1`..`Ctrl+9` |

*(Los booleanos aceptan `1`, `true`, `yes`, `on` para activar y `0`, `false`, `no`, `off` para desactivar.)*

---

## Controles

| Tecla | Acción |
|---|---|
| Escribir | Filtrar / query |
| `↑` / `↓` / Scroll | Navegar resultados |
| `Ctrl+n` / `Ctrl+j` | Navegar abajo (estilo Vim/Readline) |
| `Ctrl+p` / `Ctrl+k` | Navegar arriba (estilo Vim/Readline) |
| `PageUp` / `PageDown` | Navegar subiendo/bajando una página (`CUSTOM_LINES` ítems) |
| `Home` / `End` | Seleccionar el primer / último resultado de la lista |
| `Ctrl+w` | Borrar palabra anterior (estilo Readline) |
| `Ctrl+u` | Borrar línea de texto antes del cursor (estilo Readline) |
| `Ctrl+a` / `Ctrl+e` | Mover cursor al inicio / final del input (estilo Readline) |
| `Enter` / clic en send | Ejecutar |
| `Tab` | Marcar/desmarcar (`CUSTOM_MULTI_SELECT=1`) |
| `Ctrl+1`..`9` | Ejecutar keybind alternativo (`CUSTOM_KEY_CUSTOM_N`) |
| `Escape` / clic fuera | Cerrar |

---

## Ejemplos

### 1. Clipboard (`cliphist`)

*(Nota: el historial de clipboard también está integrado de forma nativa en `AppLauncher` con `qs -c CripertoShell ipc call panel clipboard` o escribiendo `:` en el lanzador.)*

```sh
CUSTOM_ICON="clipboard.svg" \
CUSTOM_LIST_CMD="cliphist list" \
CUSTOM_EXEC_CMD="cliphist decode | wl-copy" \
CUSTOM_PLACEHOLDER="Selecciona para copiar..." \
CUSTOM_LINES=12 \
CUSTOM_TOKENIZE=1 \
CUSTOM_KEY_CUSTOM_1="cliphist delete" \
CUSTOM_MESG="Enter: copiar  ·  Ctrl+1: borrar" \
qs-helper custom-launcher
```

### 2. Selector rápido para editar configs

```sh
CUSTOM_ICON="settings.svg" \
CUSTOM_LIST_CMD="find \"$HOME/.config/hypr\" -maxdepth 1 -type f -printf '%f\n'" \
CUSTOM_EXEC_CMD="xargs -I{} kitty nvim \"$HOME/.config/hypr/{}\"" \
CUSTOM_PLACEHOLDER="Configuraciones:" \
CUSTOM_TOKENIZE=1 \
CUSTOM_MATCH=fuzzy \
qs-helper custom-launcher
```

- `fuzzy`: escribir `kbd` matchea `keybindings`

### 3. Ir a / cerrar ventana en Hyprland

```sh
CUSTOM_ICON="tab.svg" \
CUSTOM_LIST_CMD='hyprctl clients -j | jq -r ".[] | \"\(.title) (\(.class))|||\(.address)\""' \
CUSTOM_EXEC_CMD='hyprctl dispatch focuswindow address:$(cat)' \
CUSTOM_PLACEHOLDER="Ir a ventana..." \
CUSTOM_TOKENIZE=1 \
CUSTOM_KEY_CUSTOM_1='hyprctl dispatch closewindow address:$(cat)' \
CUSTOM_MESG="Enter: ir  ·  Ctrl+1: cerrar" \
qs-helper custom-launcher
```

### 4. Ejecutar comandos (`$quickTerminal` en Hyprland)

```sh
CUSTOM_FORMAT="f" \
CUSTOM_EXEC_CMD='sh -c "$1 &"' \
CUSTOM_PLACEHOLDER="Ejecutar..." \
CUSTOM_ICON="terminal.svg" \
qs-helper custom-launcher
```

- Modo `f`: sin lista, sin filtrado. El texto escrito pasa como `$1` a `CUSTOM_EXEC_CMD`.

### 5. Prompt de password (con `--wait` o acción directa)

```sh
CUSTOM_FORMAT="f" \
CUSTOM_PASSWORD=1 \
CUSTOM_PLACEHOLDER="Contraseña sudo:" \
CUSTOM_ICON="lock.svg" \
CUSTOM_EXEC_CMD='echo "$1" | sudo -S whoami' \
qs-helper custom-launcher --wait
```

- `CUSTOM_PASSWORD=1`: oculta el input y renderiza dots animados.

### 6. Buscar archivos en vivo (`exec-search` dinámico)

```sh
CUSTOM_EXEC_SEARCH_CMD='fd --type f . ~ 2>/dev/null | head -200 | grep -i -- "$1"' \
CUSTOM_EXEC_CMD='xdg-open "$(cat)"' \
CUSTOM_DEBOUNCE_MS=120 \
CUSTOM_PLACEHOLDER="Buscar archivo..." \
qs-helper custom-launcher
```

- Cada cambio de query relanza el comando pasando la query como `$1` tras `120 ms` de debounce.

### 7. Multi-select de archivos (usando `$PWD` heredado)

```sh
cd ~/Documents && \
CUSTOM_LIST_CMD="ls -1" \
CUSTOM_EXEC_CMD='xargs -I{} cp "{}" ~/Backup/' \
CUSTOM_MULTI_SELECT=1 \
CUSTOM_OUTPUT_SEP="\n" \
CUSTOM_MESG="Tab: marcar  ·  Enter: copiar todos a Backup" \
qs-helper custom-launcher
```

- `Tab` marca/desmarca cada ítem (indicador circular a la derecha).
- `Enter` envía la lista seleccionada por stdin separada por `CUSTOM_OUTPUT_SEP`.

### 8. Display vs value (separador)

```sh
CUSTOM_LIST_CMD="printf 'Firefox|||firefox\nThunar|||thunar\n'" \
CUSTOM_EXEC_CMD='setsid -f $(cat)' \
qs-helper custom-launcher
```

- La UI muestra `Firefox` y `Thunar`; `CUSTOM_EXEC_CMD` recibe `firefox` o `thunar`.

### 9. Íconos por fila

```sh
CUSTOM_LIST_CMD="printf 'firefox.svg|||Firefox|||firefox\ndelete.svg::#ff6b6b|||Borrar|||delete\n'" \
CUSTOM_EXEC_CMD='setsid -f $(cat)' \
CUSTOM_ICONS_IN_ROWS=1 \
qs-helper custom-launcher
```

- Formato de cada línea: `<icon>[::<color>]|||<display>|||<value>`.
- `icon` puede ser un SVG en `Theme.iconsPath`, una ruta absoluta o `file://`.
- Si define `::<color>` (ej. `delete.svg::#ff6b6b`), el ícono usa ese color y el texto seleccionado también lo adopta (con contraste adaptativo si está activo).

### 9b. Imágenes por fila (thumbnails grandes)

```sh
CUSTOM_IMAGES_IN_ROWS=1 \
CUSTOM_LIST_CMD='find ~/Imágenes/wallpapers -maxdepth 3 -type f \( -iname "*.png" -o -iname "*.jpg" -o -iname "*.jpeg" -o -iname "*.webp" \) | sort' \
CUSTOM_EXEC_CMD='xdg-open "$(cat)"' \
CUSTOM_PLACEHOLDER="Wallpapers..." \
CUSTOM_TOKENIZE=1 \
qs-helper custom-launcher
```

- Cada línea admite `<imgPath>`, `<imgPath>|||<display>` o `<imgPath>|||<display>|||<value>`.
- Thumbnails de `112 px` de alto y hasta `240 px` de ancho según aspect ratio (filas de `132 px` de alto).

### 10. Auto-select + posición superior

```sh
CUSTOM_LIST_CMD="seq 1 100" \
CUSTOM_EXEC_CMD='notify-send "Elegiste $(cat)"' \
CUSTOM_AUTO_SELECT=1 \
CUSTOM_ANCHOR=top \
CUSTOM_MARGIN_TOP=120 \
CUSTOM_WIDTH=480 \
qs-helper custom-launcher
```

### 11. Lista separada por NUL (archivos con espacios o saltos)

```sh
CUSTOM_LIST_CMD='find ~/Imágenes -type f -print0' \
CUSTOM_EXEC_CMD='xdg-open "$(cat)"' \
CUSTOM_SEP="\\0" \
qs-helper custom-launcher
```

### 12. Markup (`RichText`)

```sh
CUSTOM_LIST_CMD="printf '<b>Importante</b>: Reiniciar\n<i>Opcional</i>: Cerrar sesión\n'" \
CUSTOM_EXEC_CMD='cat' \
CUSTOM_MARKUP=1 \
CUSTOM_MESG="<span color='#f00'>Cuidado:</span> acciones del sistema" \
qs-helper custom-launcher
```

### 13. Menús encadenados con *cross-fade* (`CUSTOM_CLOSE_ON_EXEC=0`)

Si creás un script con submenús, poné `CUSTOM_CLOSE_ON_EXEC=0`, volvé a llamar a `qs-helper custom-launcher` desde `CUSTOM_EXEC_CMD` para hacer *cross-fade* hacia el siguiente menú, y llamá a `qs-helper custom-launcher --close` cuando el usuario elija una acción final.

---

## Wrappers incluidos en CripertoShell

- [`general-menu.sh`](../../scripts/runtime/general-menu.sh): menú general dinámico con submenús (paquetes, notificaciones, energía, configuración de Quickshell/Hyprland, control de recarga). Usa `qs-helper custom-launcher` con *cross-fade* y `--close` al lanzar acciones finales.
- [`file-explorer.sh`](../../scripts/runtime/file-explorer.sh): explorador de archivos rápido con navegación recursiva entre carpetas (`..`, subdirectorios, apertura con `xdg-open`).

---

## Notas técnicas

- **Residente vs Standalone:** En modo residente (`CustomLauncher.qml` dentro de `shell.qml`), solo se serializan hacia el shell las variables cuyo nombre empieza por `CUSTOM_` (más `CUSTOM_CWD`). Si un script externo exporta variables arbitrarias *sin* prefijo `CUSTOM_` y requiere heredarlas, ejecutalo con `qs-helper custom-launcher --standalone`.
- **No bloqueante por defecto:** `qs-helper custom-launcher` entrega el payload al shell y sale en pocos milisegundos. Si un script necesita esperar a que el usuario termine o cancele, pasá `--wait`.
- **Exclusión mutua:** En modo residente, abrir `CustomLauncher` oculta inmediatamente `AppLauncher` en memoria y viceversa. En modo `--standalone`, usa el lockfile `$XDG_RUNTIME_DIR/qs-custom-launcher.lock` (`inotifywait`).
- **Compatibilidad shell:** Los comandos de usuario (`CUSTOM_LIST_CMD`, `CUSTOM_EXEC_SEARCH_CMD`, `CUSTOM_EXEC_CMD`) se evalúan mediante `/bin/sh -c` preservando pipes, redirecciones y `&&`.
- **`CUSTOM_EXEC_SEARCH_CMD`:** Tiene prioridad sobre `CUSTOM_LIST_CMD` — si se define, ignora la lista estática y re-ejecuta el comando en cada cambio de query.
- **Ordenamiento por relevancia:** La búsqueda local ordena por cercanía de coincidencia (prefijo > subcadena > fuzzy match con bono por contigüidad y límites de palabra).

---

## Protocolo dinámico en stdout (Rofi Script Mode)

Si una línea de la salida estándar (`stdout`) de `CUSTOM_LIST_CMD` comienza con el carácter nulo `\0` (`\u0000`), no se mostrará como fila: se interpretará como comando de configuración dinámico en vivo usando el separador `\x1f` (`\u001f`):

`\0<opcion>\x1f<valor>`

| Opción | Acción realizada |
|---|---|
| `prompt` | Cambia el placeholder actual (`CUSTOM_PLACEHOLDER`) |
| `message` | Cambia el mensaje secundario debajo del input (`CUSTOM_MESG`) |
| `icon` | Cambia el icono superior izquierdo (`CUSTOM_ICON`) |
| `display-sep` / `delim` | Cambia el separador de visualización (`CUSTOM_DISPLAY_SEP`) |
| `markup-rows` | Activa (`true`/`1`) o desactiva (`false`/`0`) RichText (`CUSTOM_MARKUP`) |
| `no-custom` | Activa (`true`/`1`) o desactiva (`false`/`0`) ejecución literal (`CUSTOM_NO_MATCH_EXEC`) |
| `auto-select` | Activa (`true`/`1`) o desactiva (`false`/`0`) auto-selección (`CUSTOM_AUTO_SELECT`) |

---

## AppLauncher (relacionado)

Archivo: [`AppLauncher.qml`](AppLauncher.qml) (comparte [`LauncherCardShell.qml`](LauncherCardShell.qml) con `CustomLauncher`).

No usa variables `CUSTOM_*`. Es el lanzador residente principal de CripertoShell, con modos integrados:
- **Aplicaciones:** búsqueda por tokens sobre `.desktop`, acciones secundarias (`←`/`→`), calculadora (`qalc`) y bangs (`!`).
- **Portapapeles (`:`):** historial `cliphist` precargado con vista previa de imágenes, borrado (`Ctrl+1`) y wipe (`Ctrl+2`).
- **Emojis (`;`):** categorías, búsqueda traducida, tonos de piel y recientes.

Triggers IPC en [`shell.qml`](../../shell.qml):

```sh
qs -c CripertoShell ipc call panel launcher
qs -c CripertoShell ipc call panel clipboard
qs -c CripertoShell ipc call panel emoji
```
