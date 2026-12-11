# custom-launcher — Documentación

Lanzador genérico tipo `rofi -dmenu` para Quickshell + Wayland (`wlr-layer-shell`), integrado como applet residente en `CripertoShell` para apertura instantánea (~2–7 ms) y con respaldo autónomo (`ShellRoot`) cuando el shell principal no está en ejecución.

**Archivos relacionados:**
- Residente embebido en [`shell.qml`](../../shell.qml): [`CustomLauncher.qml`](CustomLauncher.qml)
- Cascarón UI compartido con [`AppLauncher.qml`](AppLauncher.qml): [`LauncherCardShell.qml`](LauncherCardShell.qml)
- Subcomponentes UI: [`LauncherPreviewPopup.qml`](LauncherPreviewPopup.qml), [`LauncherAltBadge.qml`](LauncherAltBadge.qml), [`LauncherHighlight.qml`](LauncherHighlight.qml), [`LauncherResultsList.qml`](LauncherResultsList.qml), [`LauncherMatchUtils.js`](LauncherMatchUtils.js)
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
| *(sin flags)* | Abre el lanzador (o hace *cross-fade* si ya está abierto) y retorna de inmediato; si recibe datos por `stdin` entubado sin `CUSTOM_LIST_CMD`/`CUSTOM_EXEC_SEARCH_CMD` ni `CUSTOM_EXEC_CMD`, activa espera e impresión automática |
| `--dmenu` | Modo `dmenu`: lee `stdin` si es pipe/redirección (sobreescribiendo `CUSTOM_LIST_CMD`/`CUSTOM_EXEC_SEARCH_CMD`), bloquea hasta la selección/cierre, imprime el resultado en `stdout` y retorna código de salida |
| `--print` | Espera la selección (`--wait`) e imprime el resultado en `stdout` incluso si `CUSTOM_EXEC_CMD` está definido |
| `--wait` | Bloquea hasta que el usuario seleccione o cierre el lanzador (sin imprimir a `stdout` salvo que también se pase `--print` o `--dmenu`) |
| `--reload` | Recarga en vivo la lista del `CustomLauncher` activo (vía socket o IPC `customLauncher reloadList`), preservando la selección |
| `--close` | Cierra el lanzador activo (`customLauncher.close`) y limpia el lockfile si existiera |
| `--status` | Sale con código `0` e imprime `active` si está abierto, o sale con `1` si está cerrado |
| `--standalone` | Fuerza la ejecución aislada en proceso `qs -p` independiente |
| `--json '<obj>'` | Inyecta o sobreescribe claves `CUSTOM_*` directamente desde JSON |
| `-h`, `--help` | Muestra la ayuda CLI |

### Pipe automático (`stdin` → `stdout`) y códigos de salida

`qs-helper custom-launcher` funciona como reemplazo directo de `dmenu`/`fzf`/`rofi -dmenu` en pipelines:

- **Lectura automática de `stdin`:** si `stdin` no es una terminal (pipe o redirección) y no definiste `CUSTOM_LIST_CMD` ni `CUSTOM_EXEC_SEARCH_CMD`, `qs-helper` lee `stdin` automáticamente (límite `16 MiB`; entradas UTF-8 válidas sin `\0` de hasta `32 KiB` viajan inline y el resto mediante archivo temporal atómico en `$XDG_RUNTIME_DIR`). Con `--dmenu`, `stdin` siempre se lee y tiene prioridad sobre `CUSTOM_LIST_CMD`/`CUSTOM_EXEC_SEARCH_CMD`.
- **Salida automática a `stdout`:** si hubo `stdin` no vacío y no se definió `CUSTOM_EXEC_CMD` (o si se pasó `--dmenu` / `--print`), el cliente espera la interacción y escribe el `value` seleccionado (o los valores separados por `CUSTOM_OUTPUT_SEP` en multi-select) en `stdout`.
- **Códigos de salida:**
  - `0`: ítem seleccionado (o texto libre enviado con `Enter`).
  - `1`: cancelado (`Escape`, clic fuera, `--close` o error).
  - `10`..`18`: keybind alternativo `Ctrl+1`..`Ctrl+9` (`9 + N`, ej. `Ctrl+1` → `10`, `Ctrl+9` → `18`), imprimiendo igualmente la selección a `stdout` cuando `--dmenu` / `--print` (o pipe sin `CUSTOM_EXEC_CMD`) está activo.

### Control por IPC estándar

También podés invocarlo, recargarlo o consultarlo sin `qs-helper` mediante `qs -c CripertoShell ipc`:

```sh
# Abrir o refrescar con cross-fade
qs -c CripertoShell ipc call customLauncher open '{"CUSTOM_FORMAT":"f","CUSTOM_PLACEHOLDER":"Comando...","CUSTOM_EXEC_CMD":"sh -c \"$1 &\""}'
qs -c CripertoShell ipc call customLauncher refresh '{"CUSTOM_LIST_CMD":"ls -1"}'

# Recargar lista en vivo preservando selección
qs -c CripertoShell ipc call customLauncher reloadList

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
| `CUSTOM_ICON` | `""` | Nombre del SVG en `Theme.iconsPath` (ej. `clipboard.svg`), nombre de ícono XDG, ruta absoluta o `file://` |
| `CUSTOM_FORMAT` | `s` | Formato de salida (ver tabla abajo) |
| `CUSTOM_CWD` | `$PWD` | Directorio de trabajo donde se ejecutan `LIST_CMD`, `EXEC_SEARCH_CMD`, `PREVIEW_CMD`, `VALIDATE_CMD`, `BACK_CMD` y `EXEC_CMD` |
| `CUSTOM_PRINT` | `0` | `1` = imprime la selección a `stdout` en invocaciones IPC / `--json` / standalone (`custom-launcher.qml`). En `qs-helper custom-launcher`, usá `--print` o `--dmenu` (la variable de entorno `CUSTOM_PRINT` se ignora por diseño para evitar imprimir por herencia) |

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
| `CUSTOM_LINES` | `8` | Filas visibles antes de scroll (en `CUSTOM_LAYOUT=grid`, si no se especifica explícitamente, el máximo por defecto es `4` filas de grilla) |
| `CUSTOM_INITIAL_QUERY` | `""` | Pre-filtro al abrir |
| `CUSTOM_DEBOUNCE_MS` | `0` | Debounce del filtro en ms |
| `CUSTOM_TOKENIZE` | `0` | `1` = dividir query por espacios (AND tokens) |
| `CUSTOM_MATCH` | `substring` | `substring` \| `prefix` \| `fuzzy` |
| `CUSTOM_AUTO_SELECT` | `0` | `1` = ejecutar automáticamente si queda 1 solo ítem seleccionable |
| `CUSTOM_NO_MATCH_EXEC` | `0` | `1` = Enter sin match envía el texto literal del input |
| `CUSTOM_EXEC_SEARCH_CMD` | `""` | Búsqueda dinámica: query como `$1`, stdout = lista |
| `CUSTOM_IGNORE_ACCENTS` | `1` | `1` = ignora acentos/diacríticos y puntuación (ej. `camara` matchea `Cámara`) |

### UI y comportamiento

| Variable | Default | Descripción |
|---|---|---|
| `CUSTOM_PASSWORD` | `0` | `1` = oculta texto con dots animados (estilo lockscreen) |
| `CUSTOM_MESG` | `""` | Mensaje secundario debajo del input |
| `CUSTOM_MARKUP` | `0` | `1` = `CUSTOM_MESG` y filas (`display`, `subtitle`) con HTML/RichText |
| `CUSTOM_CLOSE_ON_EXEC` | `1` | `1` = cierra al ejecutar; `0` = permanece abierto (ideal para submenús con *cross-fade*) |
| `CUSTOM_DISPLAY_SEP` | `\|\|\|` | Separador `display\|\|\|value` por línea |
| `CUSTOM_SEP` | `\n` | Separador entre ítems en `LIST_CMD` / `stdin` (acepta `\0` o `NUL`) |
| `CUSTOM_ICONS_IN_ROWS` | `0` | `1` = línea = `icon[::#color]\|\|\|display[\|\|\|value]` (ícono pequeño por fila) |
| `CUSTOM_ICONS_COLORIZE` | `auto` | Control de tintado en 3 estados: `auto` (`""` / `-1`, default) solo tintea SVGs relativos de `Theme.iconsPath` cuando la fila está seleccionada; `0`/`false`/`off` desactiva el tintado automático; `1`/`true`/`on` fuerza tintado en todos los íconos. Un `::<color>` / `iconColor` explícito siempre tiene prioridad |
| `CUSTOM_IMAGES_IN_ROWS` | `0` | `1` = línea = `imgPath[\|\|\|display[\|\|\|value]]` (thumbnails grandes con aspect ratio) |
| `CUSTOM_WIDTH` | `560` | Ancho de la píldora en px (mínimo `100`) |
| `CUSTOM_ANCHOR` | `center` | `top` \| `center` \| `bottom` |
| `CUSTOM_MARGIN_TOP` | `80` | Margen superior si `CUSTOM_ANCHOR=top` |
| `CUSTOM_MARGIN_BOTTOM` | `80` | Margen inferior si `CUSTOM_ANCHOR=bottom` |

### Vista previa (`Preview` flotante)

| Variable | Default | Descripción |
|---|---|---|
| `CUSTOM_PREVIEW_CMD` | `""` | Comando que genera la vista previa del ítem seleccionado. Recibe `value` por **stdin** y como **`$1`**, con `ROFI_RETV=0`, `ROFI_INFO` y `ROFI_DATA`. Salida truncada a `32 KiB`. Si el ítem ya define `preview` estático (JSON o `\0preview\x1f...`), este tiene prioridad y no se ejecuta `CUSTOM_PREVIEW_CMD` |
| `CUSTOM_PREVIEW_POS` | `right` | Posición del popup respecto a la píldora: `right` \| `left` \| `top` \| `bottom` |
| `CUSTOM_PREVIEW_WIDTH` | `320` | Ancho del popup de vista previa en px (`120`–`900`) |
| `CUSTOM_PREVIEW_HEIGHT` | `240` | Alto del popup de vista previa en px (`80`–`800`) |
| `CUSTOM_PREVIEW_DEBOUNCE_MS` | `120` | Retardo en ms al mover la selección antes de lanzar `CUSTOM_PREVIEW_CMD` (`0` = sin retardo) |
| `CUSTOM_PREVIEW_MODE` | `auto` | Renderizado del contenido: `auto` \| `text` \| `richtext` \| `image`. En `auto`, detecta prefijo `image:` o ruta/URL de una línea `.png`/`.jpg`/`.jpeg`/`.webp`/`.gif`/`.svg`, o prefijo `richtext:`; de lo contrario muestra texto plano monoespaciado |

### Layout en grilla (`Grid`)

| Variable | Default | Descripción |
|---|---|---|
| `CUSTOM_LAYOUT` | `list` | Modo de presentación: `list` (lista vertical) \| `grid` (grilla/galería con navegación `←`/`→`/`↑`/`↓`) |
| `CUSTOM_COLUMNS` | `3` | Columnas en modo `grid` (`2`–`8`) |
| `CUSTOM_CELL_HEIGHT` | `148` | Alto de cada celda en px en modo `grid` (`72`–`320`) |

### Filas JSON (`CUSTOM_JSON_ROWS`)

| Variable | Default | Descripción |
|---|---|---|
| `CUSTOM_JSON_ROWS` | `0` | `1` = cada línea que comience con `{` se parsea como objeto JSON (NDJSON/JSON Lines). Si una línea no empieza con `{` o falla el parseo, cae al parser estándar por `CUSTOM_DISPLAY_SEP`. También es compatible con sufijo `\0clave\x1fvalor...` |

#### Schema completo de fila JSON

| Campo | Tipo | Descripción |
|---|---|---|
| `display` | `string` | Texto principal mostrado (fallback automático a `name`, `title`, o `value`; también título del panel de preview) |
| `subtitle` | `string` | Texto secundario debajo de `display` (en lista eleva la fila a `54 px`; también se indexa en búsqueda y se muestra en preview) |
| `badge` | `string` | Etiqueta corta en píldora a la derecha (o arriba a la derecha en `grid`) |
| `badgeColor` | `string` | Color CSS/hex para tinte y texto del `badge` |
| `icon` | `string` | Nombre SVG de `Theme.iconsPath`, nombre XDG (`IconResolver`), ruta absoluta, `~/` o `file://` |
| `iconColor` | `string` | Color CSS/hex explícito para tintar el ícono |
| `imgPath` | `string` | Ruta o URL (`file://`, `image://`, `~/`, `/`, o relativa a `CUSTOM_CWD`) de miniatura/imagen |
| `isImage` | `boolean` | Fuerza celda/fila de thumbnail grande (`132 px` en lista). Se activa automáticamente cuando `imgPath` no está vacío |
| `preview` | `string` | Contenido estático de preview para la fila (texto, ruta/URL de imagen, `image:...` o `richtext:...`); tiene prioridad sobre `CUSTOM_PREVIEW_CMD` |
| `value` | `string` | Valor devuelto a `CUSTOM_EXEC_CMD` o `stdout` (si se omite, toma `display`) |
| `meta` | `string` | Palabras clave adicionales invisibles indexadas en búsqueda local |
| `info` | `string` | Dato opaco pasado en `ROFI_INFO` al ejecutar la fila, `Ctrl+1..9` o `CUSTOM_PREVIEW_CMD` |
| `active` | `boolean` | Marca la fila como activa (indicador lateral + acento `Theme.accent`) |
| `urgent` | `boolean` | Marca la fila como urgente (`Theme.danger`) |
| `nonselectable` | `boolean` | Fila no seleccionable (encabezado/separador; opacidad `0.55`, saltada por teclado/mouse) |

### Modo Script de Rofi (`CUSTOM_ROFI_SCRIPT`)

| Variable | Default | Descripción |
|---|---|---|
| `CUSTOM_ROFI_SCRIPT` | `0` | `1` = ejecuta `CUSTOM_EXEC_CMD` (y `CUSTOM_KEY_CUSTOM_N`; si `CUSTOM_KEY_CUSTOM_N` está vacío hace fallback a `CUSTOM_EXEC_CMD`) capturando su `stdout`: si imprime líneas, reemplaza la lista atómicamente in-place sin cerrar ni perder el foco y limpia el input; si `stdout` sale vacío, cierra el launcher |

Variables de entorno Rofi inyectadas automáticamente en `CUSTOM_EXEC_CMD`, `CUSTOM_KEY_CUSTOM_N`, `CUSTOM_PREVIEW_CMD`, `CUSTOM_BACK_CMD` y `CUSTOM_VALIDATE_CMD` (y `ROFI_DATA` también en `CUSTOM_LIST_CMD` y `CUSTOM_EXEC_SEARCH_CMD` cuando está definida):

- **`ROFI_RETV`**: código de acción: `0` (carga/preview/validación/back), `1` (ítem seleccionado de la lista), `2` (texto libre en `CUSTOM_FORMAT=f` o `CUSTOM_NO_MATCH_EXEC=1`), `10`..`18` (`Ctrl+1`..`Ctrl+9`).
- **`ROFI_INFO`**: contenido de `info` de la fila seleccionada (o del primer ítem en multi-select).
- **`ROFI_DATA`**: estado opaco persistente dentro de la sesión, actualizado por el script mediante el header `\0data\x1f<valor>`.

### Navegación atrás, refresco, polling, validación e historial

| Variable | Default | Descripción |
|---|---|---|
| `CUSTOM_BACK_CMD` | `""` | Comando ejecutado al pulsar el botón «Volver» (izquierda del input) o `Alt+←` (y `Backspace` sobre input vacío). Recibe stdin vacío y `ROFI_RETV=0`, `ROFI_INFO=""`, `ROFI_DATA` |
| `CUSTOM_BACK_ON_EMPTY_BACKSPACE` | `0` | `1` = `Backspace` con input vacío dispara `CUSTOM_BACK_CMD` al instante aunque se acabe de borrar el último carácter (`< 450 ms`); en `0` exige pausa de `450 ms` (o `Alt+←` / botón volver) para evitar retrocesos accidentales |
| `CUSTOM_REFRESH_ON_KEY` | `0` | `1` = tras ejecutar cualquier `Ctrl+1`..`Ctrl+9`, mantiene el launcher abierto y recarga `CUSTOM_LIST_CMD` tras `120 ms` preservando la selección (tiene prioridad sobre `CUSTOM_ROFI_SCRIPT`) |
| `CUSTOM_KEY_CUSTOM_1_REFRESH`..`9_REFRESH` | `0` | Igual que `CUSTOM_REFRESH_ON_KEY`, aplicado de forma granular solo a `Ctrl+N` (útil para acciones destructivas como borrar ítems sin cerrar) |
| `CUSTOM_POLL_MS` | `0` | Intervalo en ms (mínimo `500`, `0` = desactivado) para re-ejecutar `CUSTOM_LIST_CMD` en segundo plano y actualizar la lista atómicamente mientras el launcher está visible (no aplica con `CUSTOM_EXEC_SEARCH_CMD`) |
| `CUSTOM_VALIDATE_CMD` | `""` | Valida texto libre (`CUSTOM_FORMAT=f` o `CUSTOM_NO_MATCH_EXEC=1`) antes de ejecutar. Recibe el texto por `stdin` (`ROFI_RETV=0`). Exit `0` = válido; distinto de `0` = bloquea el envío, marca el input en error y muestra la primera línea de `stderr` (o `"Entrada no válida"`) en `CUSTOM_MESG` hasta la siguiente edición |
| `CUSTOM_HISTORY_FILE` | `""` | Ruta al archivo de historial (soporta `~/`) para `CUSTOM_FORMAT=f` con `CUSTOM_PASSWORD=0`. Guarda hasta `100` entradas únicas recientes y habilita navegación con `↑`/`↓` |

### Overrides puntuales de apariencia (opcionales)

Por defecto hereda la apariencia global configurada en `AppLauncherManager` / `AppService` (`applauncher.conf`). Podés sobreescribirla por invocación con:

- `CUSTOM_BG_OPACITY` (`0.0`–`1.0`)
- `CUSTOM_COMPACT_RADIUS`, `CUSTOM_EXPANDED_RADIUS`, `CUSTOM_HIGHLIGHT_RADIUS` (en px, o `-1` para `HyprlandConfig.rounding`)
- `CUSTOM_SHOW_SEPARATOR`, `CUSTOM_SHOW_HIGHLIGHT_INDICATOR`, `CUSTOM_ADAPTIVE_HIGHLIGHT_CONTRAST`, `CUSTOM_HIGH_CONTRAST_HIGHLIGHT` (`1`/`0`)

### Multi-select y keybinds

| Variable | Default | Descripción |
|---|---|---|
| `CUSTOM_MULTI_SELECT` | `0` | `1` = `Tab` marca/desmarca ítems, `Ctrl+Space` / `Alt+A` selecciona/desmarca todos, `Enter` envía todos |
| `CUSTOM_OUTPUT_SEP` | `\n` | Separador en salida multi-select |
| `CUSTOM_KEY_CUSTOM_1`..`9` | `""` | Comandos alternativos para `Ctrl+1`..`Ctrl+9` (en modo `--dmenu`/`--print`/`--wait` o `CUSTOM_ROFI_SCRIPT=1` podés usar `Ctrl+1..9` incluso sin definir `CUSTOM_KEY_CUSTOM_N`, retornando exit code `10..18` / `ROFI_RETV=10..18`) |

*(Los booleanos aceptan `1`, `true`, `yes`, `on` para activar y `0`, `false`, `no`, `off` para desactivar.)*

---

## Controles

| Tecla | Acción |
|---|---|
| Escribir | Filtrar / query |
| `↑` / `↓` / Scroll | Navegar resultados (o historial en `CUSTOM_FORMAT=f` con `CUSTOM_HISTORY_FILE`) |
| `←` / `→` | Navegar columnas en `CUSTOM_LAYOUT=grid` |
| `Ctrl+n` / `Ctrl+j` | Navegar abajo (estilo Vim/Readline) |
| `Ctrl+p` / `Ctrl+k` | Navegar arriba (estilo Vim/Readline) |
| `PageUp` / `PageDown` | Navegar subiendo/bajando una página (`CUSTOM_LINES` ítems o filas de grilla) |
| `Home` / `End` | Seleccionar el primer / último resultado seleccionable |
| `Alt+1`..`9`, `0` | Ejecutar directamente el ítem visible en la posición 1..10 (`enable_alt_number_shortcuts`; badges visuales animados con `SpringAnimation` opcionales vía `show_alt_number_badges`, off por defecto) |
| `Alt+←` / `Backspace` (vacío) | Ejecutar `CUSTOM_BACK_CMD` (si está definido) |
| `Ctrl+w` | Borrar palabra anterior (estilo Readline) |
| `Ctrl+u` | Borrar línea de texto antes del cursor (estilo Readline) |
| `Ctrl+a` / `Ctrl+e` | Mover cursor al inicio / final del input (estilo Readline) |
| `Enter` / clic en ítem o send | Ejecutar |
| `Tab` | Marcar/desmarcar (`CUSTOM_MULTI_SELECT=1`) |
| `Ctrl+Space` / `Alt+A` | Marcar/desmarcar todos los visibles (`CUSTOM_MULTI_SELECT=1`) |
| `Ctrl+1`..`9` | Ejecutar keybind alternativo (`CUSTOM_KEY_CUSTOM_N` o exit code `10..18` / `ROFI_RETV=10..18`) |
| `Escape` / clic fuera | Cerrar |

---

## Protocolo dinámico en stdout (Rofi Script Mode)

### 1. Headers globales (líneas completas que comienzan con `\0`)

Si una línea de la salida estándar (`stdout`) de `CUSTOM_LIST_CMD`, `stdin` o de la respuesta de un script en `CUSTOM_ROFI_SCRIPT=1` comienza con `\0` (`\u0000`), no se muestra como fila sino como directiva en vivo con el formato `\0<opcion>\x1f<valor>`:

| Opción | Acción realizada |
|---|---|
| `prompt` | Cambia el placeholder actual (`CUSTOM_PLACEHOLDER`) |
| `message` | Cambia el mensaje secundario debajo del input (`CUSTOM_MESG`) |
| `icon` | Cambia el ícono superior izquierdo (`CUSTOM_ICON`) |
| `display-sep` / `delim` | Cambia el separador de visualización (`CUSTOM_DISPLAY_SEP`) y reparsea las filas |
| `markup-rows` | Activa (`true`/`1`) o desactiva (`false`/`0`) RichText (`CUSTOM_MARKUP`) |
| `no-custom` | Activa (`true`/`1`) o desactiva (`false`/`0`) ejecución literal (`CUSTOM_NO_MATCH_EXEC`) |
| `auto-select` | Activa (`true`/`1`) o desactiva (`false`/`0`) auto-selección (`CUSTOM_AUTO_SELECT`) |
| `active` | Índices `0`-based o rangos (ej. `0,2,4-6`) marcados como filas activas (`active=true`) |
| `urgent` | Índices `0`-based o rangos (ej. `1,3-5`) marcados como filas urgentes (`urgent=true`) |
| `keep-selection` | `true`/`1` intenta mantener el foco sobre el mismo `value`/índice tras recargar en script mode |
| `selected-row` / `new-selection` | Índice `0`-based de la fila que debe quedar preseleccionada al terminar de cargar |
| `data` | Actualiza `ROFI_DATA` persistente para las siguientes invocaciones del script |
| `layout` | Cambia la vista en vivo (`list` \| `grid`) |
| `columns` | Cambia la cantidad de columnas en modo `grid` (`2`–`8`) |
| `preview-cmd` | Cambia `CUSTOM_PREVIEW_CMD` en vivo |
| `back-cmd` | Cambia `CUSTOM_BACK_CMD` en vivo |

### 2. Metadatos por fila (`<fila>\0<clave>\x1f<valor>...`)

Una fila normal puede incluir un sufijo después de `\0` con pares `<clave>\x1f<valor>` separados por `\x1f` (`\u001f`), combinable con `CUSTOM_DISPLAY_SEP`, `CUSTOM_ICONS_IN_ROWS`, `CUSTOM_IMAGES_IN_ROWS` o `CUSTOM_JSON_ROWS`:

```text
<texto_base>\0icon\x1ffolder.svg\x1fsubtitle\x1fRuta local\x1fbadge\x1fDIR\x1finfo\x1f/home/user
```

| Clave | Descripción |
|---|---|
| `icon` | `<icon>[::<#color>]` — sobreescribe el ícono de la fila (y opcionalmente su color) |
| `info` | Valor opaco pasado en `ROFI_INFO` al ejecutar la fila o pedir su vista previa |
| `meta` | Texto adicional indexado en la búsqueda local (invisible en la fila) |
| `nonselectable` | `true`/`1` deshabilita selección y ejecución de esta fila |
| `active` | `true`/`1` marca la fila como activa |
| `urgent` | `true`/`1` marca la fila como urgente |
| `preview` | Contenido estático de preview para la fila (texto, ruta de imagen, `image:...` o `richtext:...`) |
| `subtitle` | Texto secundario debajo de `display` |
| `badge` | Etiqueta corta en píldora |
| `badge-color` | Color CSS/hex de la píldora `badge` |

---

## Ejemplos prácticos

### 1. Modo pipe estilo `fzf` / `dmenu` (`--dmenu` + exit codes `0`/`1`/`10..18`)

```sh
branch="$(
  git branch --format='%(refname:short)' |
    CUSTOM_ICON="git-branch.svg" \
    CUSTOM_PLACEHOLDER="Cambiar de rama (Ctrl+1: borrar)..." \
    qs-helper custom-launcher --dmenu
)"
rc=$?
case "$rc" in
  0)  [ -n "$branch" ] && git checkout "$branch" ;;
  10) [ -n "$branch" ] && git branch -d "$branch" ;; # Ctrl+1 -> código 10
  *)  exit 0 ;; # Esc / cancelado -> código 1
esac
```

- Al recibir `stdin` entubado con `--dmenu`, imprime la selección en `stdout` y distingue `Enter` (`0`), cancelación (`1`) y `Ctrl+1..9` (`10..18`) sin necesidad de `CUSTOM_EXEC_CMD`.
- Si omitís `CUSTOM_EXEC_CMD` en un pipe normal (`printf 'a\nb\n' | qs-helper custom-launcher`), también espera e imprime la selección automáticamente.

### 2. Selector de wallpapers en grilla (`CUSTOM_LAYOUT=grid`)

```sh
wall="$(
  find ~/Imágenes/wallpapers -maxdepth 3 -type f \
    \( -iname '*.png' -o -iname '*.jpg' -o -iname '*.jpeg' -o -iname '*.webp' \) |
    sort |
    CUSTOM_LAYOUT=grid \
    CUSTOM_COLUMNS=4 \
    CUSTOM_CELL_HEIGHT=168 \
    CUSTOM_LINES=3 \
    CUSTOM_WIDTH=760 \
    CUSTOM_IMAGES_IN_ROWS=1 \
    CUSTOM_PREVIEW_CMD='printf "image:%s" "$1"' \
    CUSTOM_PREVIEW_POS=right \
    CUSTOM_PREVIEW_WIDTH=360 \
    CUSTOM_PREVIEW_HEIGHT=240 \
    CUSTOM_PLACEHOLDER="Elegir wallpaper..." \
    CUSTOM_TOKENIZE=1 \
    qs-helper custom-launcher --dmenu
)"
[ -n "$wall" ] && swww img "$wall"
```

- `CUSTOM_LAYOUT=grid` distribuye los thumbnails en 4 columnas con navegación 2D (`←`/`→`/`↑`/`↓`) y popup de vista previa lateral a mayor tamaño.

### 3. Explorador de archivos / Git con vista previa en vivo (`CUSTOM_JSON_ROWS` + `CUSTOM_PREVIEW_CMD`)

```sh
CUSTOM_ICON="code.svg" \
CUSTOM_PLACEHOLDER="Archivos modificados en Git..." \
CUSTOM_WIDTH=560 \
CUSTOM_LINES=10 \
CUSTOM_JSON_ROWS=1 \
CUSTOM_TOKENIZE=1 \
CUSTOM_LIST_CMD='git status --porcelain=v1 | jq -R -c "
  {
    display: .[3:],
    value: .[3:],
    subtitle: (if .[0:2] == \"??\" then \"Sin seguimiento\" else \"Modificado\" end),
    badge: (.[0:2] | gsub(\" \"; \"\")),
    badgeColor: (if test(\"^[?D]\") then \"#f38ba8\" else \"#a6e3a1\" end),
    urgent: test(\"^ ?D\"),
    icon: \"file.svg\"
  }"' \
CUSTOM_PREVIEW_CMD='diff_out=$(git diff -- "$1" 2>/dev/null); [ -n "$diff_out" ] && printf "%s\n" "$diff_out" | head -n 60 || head -n 60 -- "$1"' \
CUSTOM_PREVIEW_POS=right \
CUSTOM_PREVIEW_WIDTH=440 \
CUSTOM_PREVIEW_HEIGHT=320 \
CUSTOM_PREVIEW_DEBOUNCE_MS=80 \
CUSTOM_KEY_CUSTOM_1='git restore -- "$(cat)"' \
CUSTOM_KEY_CUSTOM_1_REFRESH=1 \
CUSTOM_EXEC_CMD='setsid -f kitty nvim "$(cat)"' \
qs-helper custom-launcher
```

- Combina `CUSTOM_JSON_ROWS=1` (subtítulos y badges de estado con color), `CUSTOM_PREVIEW_CMD` mostrando el `git diff` en tiempo real al mover la selección y recarga instantánea (`CUSTOM_KEY_CUSTOM_1_REFRESH=1`) al descartar cambios con `Ctrl+1`.

### 4. Prompt con validación y archivo de historial (`CUSTOM_FORMAT=f`)

```sh
CUSTOM_FORMAT="f" \
CUSTOM_ICON="terminal.svg" \
CUSTOM_PLACEHOLDER="Ejecutar comando (Enter valida sintaxis)..." \
CUSTOM_HISTORY_FILE="$HOME/.cache/qs-cmd-history" \
CUSTOM_VALIDATE_CMD='cmd=$(cat); [ -n "$cmd" ] || { echo "El comando no puede estar vacío" >&2; exit 1; }' \
CUSTOM_EXEC_CMD='sh -c "$1 &"' \
qs-helper custom-launcher
```

- `↑` / `↓` recorren el historial persistido en `CUSTOM_HISTORY_FILE`; si `CUSTOM_VALIDATE_CMD` falla, el mensaje de `stderr` aparece en rojo en `CUSTOM_MESG` sin cerrar el lanzador.

### 5. Submenús encadenados en modo Rofi Script (`CUSTOM_ROFI_SCRIPT=1`)

```sh
cat <<'EOF' > /tmp/rofi-demo.sh
#!/bin/sh
show_root() {
  printf '\0prompt\x1fMenú Rofi Script\n'
  printf '\0data\x1fnivel=raiz\n'
  printf '\0back-cmd\x1f\n'
  printf 'Estado del sistema\0info\x1fsys\x1ficon\x1fsettings.svg\n'
  printf 'Salir\0info\x1fexit\x1ficon\x1fpower.svg\n'
}

if [ -z "${ROFI_RETV:-}" ] || [ "${ROFI_RETV:-}" = "0" ]; then
  show_root
  exit 0
fi

case "${ROFI_INFO:-}" in
  sys)
    printf '\0prompt\x1fSistema (%s)\n' "${ROFI_DATA:-}"
    printf '\0back-cmd\x1fCUSTOM_ROFI_SCRIPT=1 CUSTOM_LIST_CMD="/tmp/rofi-demo.sh" CUSTOM_EXEC_CMD="/tmp/rofi-demo.sh" qs-helper custom-launcher\n'
    printf 'Kernel: %s\0nonselectable\x1ftrue\n' "$(uname -r)"
    printf 'Volver\0info\x1fback\x1ficon\x1fchevron-left.svg\n'
    ;;
  back)
    show_root
    ;;
  exit)
    exit 0
    ;;
esac
EOF
chmod +x /tmp/rofi-demo.sh
CUSTOM_ROFI_SCRIPT=1 CUSTOM_LIST_CMD="/tmp/rofi-demo.sh" CUSTOM_EXEC_CMD="/tmp/rofi-demo.sh" qs-helper custom-launcher
```

### 6. Otros patrones útiles (referencia rápida)

- **Búsqueda dinámica en vivo (`CUSTOM_EXEC_SEARCH_CMD`):** pasa la query como `$1` tras `CUSTOM_DEBOUNCE_MS`:
  ```sh
  CUSTOM_EXEC_SEARCH_CMD='fd --type f . ~ 2>/dev/null | head -200 | grep -i -- "$1"' \
  CUSTOM_EXEC_CMD='xdg-open "$(cat)"' \
  CUSTOM_DEBOUNCE_MS=120 \
  qs-helper custom-launcher
  ```
- **Password (`CUSTOM_PASSWORD=1`):** oculta la entrada con dots animados en `CUSTOM_FORMAT=f`:
  ```sh
  CUSTOM_FORMAT=f CUSTOM_PASSWORD=1 CUSTOM_PLACEHOLDER="Contraseña sudo:" \
  CUSTOM_EXEC_CMD='echo "$1" | sudo -S whoami' qs-helper custom-launcher --wait
  ```
- **Multi-select + `NUL` (`CUSTOM_SEP="\\0"`):** seguro para nombres de archivo con espacios o saltos de línea:
  ```sh
  CUSTOM_LIST_CMD='find ~/Imágenes -type f -print0' CUSTOM_SEP="\\0" \
  CUSTOM_MULTI_SELECT=1 CUSTOM_EXEC_CMD='xargs -I{} xdg-open "{}"' \
  qs-helper custom-launcher
  ```
- **Menús encadenados con *cross-fade* (`CUSTOM_CLOSE_ON_EXEC=0`):** volvé a invocar `qs-helper custom-launcher` dentro de `CUSTOM_EXEC_CMD` para hacer *cross-fade* al submenú, y ejecutá `qs-helper custom-launcher --close` en la acción terminal.

---

## Wrappers incluidos en CripertoShell

- [`general-menu.sh`](../../scripts/runtime/general-menu.sh): menú general dinámico con submenús (`CUSTOM_JSON_ROWS`, previews de paquetes, `CUSTOM_BACK_CMD` desde el botón `<` del header o `Alt+←` sin filas `Volver` redundantes) y delegación de archivos a `qs -c CripertoShell ipc call panel files`. Usa `qs-helper custom-launcher` con *cross-fade* y `--close` al lanzar acciones finales.
- La exploración rápida de archivos ahora es nativa en [`AppLauncher.qml`](AppLauncher.qml) (prefijos `~` / `/` o `qs -c CripertoShell ipc call panel files`, también asignado a `Super+Shift+E` en Hyprland).

---

## Notas técnicas

- **Residente vs Standalone:** En modo residente (`CustomLauncher.qml` dentro de `shell.qml`), solo se serializan hacia el shell las variables cuyo nombre empieza por `CUSTOM_` (más `CUSTOM_CWD`). Si un script externo exporta variables arbitrarias *sin* prefijo `CUSTOM_` y requiere heredarlas, ejecutalo con `qs-helper custom-launcher --standalone`.
- **No bloqueante por defecto:** `qs-helper custom-launcher` entrega el payload al shell y sale en pocos milisegundos. Si un script necesita esperar a que el usuario termine o cancele, pasá `--wait`, `--print` o `--dmenu`.
- **Exclusión mutua:** En modo residente, abrir `CustomLauncher` oculta inmediatamente `AppLauncher` en memoria y viceversa, reutilizando el cascarón compartido [`LauncherCardShell.qml`](LauncherCardShell.qml). En modo `--standalone`, usa el lockfile `$XDG_RUNTIME_DIR/qs-custom-launcher.lock` (`inotifywait`).
- **Compatibilidad shell:** Los comandos de usuario (`CUSTOM_LIST_CMD`, `CUSTOM_EXEC_SEARCH_CMD`, `CUSTOM_EXEC_CMD`, `CUSTOM_PREVIEW_CMD`, `CUSTOM_VALIDATE_CMD`, `CUSTOM_BACK_CMD`) se evalúan mediante `/bin/sh -c` preservando pipes, redirecciones y `&&`.
- **`CUSTOM_EXEC_SEARCH_CMD`:** Tiene prioridad sobre `CUSTOM_LIST_CMD` — si se define, ignora la lista estática y re-ejecuta el comando en cada cambio de query.
- **Ordenamiento por relevancia:** La búsqueda local ordena por cercanía de coincidencia (prefijo > subcadena > fuzzy match con bono por contigüidad y límites de palabra) indexando `display`, `subtitle` y `meta`.

---

## AppLauncher (relacionado)

Archivo: [`AppLauncher.qml`](AppLauncher.qml) (comparte [`LauncherCardShell.qml`](LauncherCardShell.qml), [`LauncherPreviewPopup.qml`](LauncherPreviewPopup.qml) y [`LauncherAltBadge.qml`](LauncherAltBadge.qml) con `CustomLauncher`).

No usa variables `CUSTOM_*`. Es el lanzador residente principal de CripertoShell, configurable desde Ajustes (`AppService` / `AppLauncherManager.qml`), con modos integrados:
- **Aplicaciones:** búsqueda por tokens sobre `.desktop` con resaltado opcional, **Frecency** y lista de recientes al abrir vacío (o listado alfabético completo con espacio `" "`), **Focus or Launch** opcional (indicador izquierdo sin desalinear iconos; `Enter` enfoca ventana existente y `Shift+Enter` abre nueva instancia), acciones `.desktop` y acciones rápidas opcionales (`←`/`→`, off por defecto), **calculadora (`qalc`)** (`auto` o solo `=`, posición arriba/abajo e historial reciente con `=`) y **bangs (`!`)** de URL o comando local con autocompletado (`Tab`/`Enter`).
- **Portapapeles (`:`):** historial `cliphist` precargado con pines persistentes (`Tab` / `Ctrl+P`, sobreviven a `Ctrl+2`), swatches de color CSS, preview flotante de imágenes, texto largo y color, borrado (`Ctrl+1`), vaciado (`Ctrl+2`) y pegado directo opcional con `wtype` (`clipboard_direct_paste` o `Shift+Enter`).
- **Emojis (`;`):** categorías (`Tab`/`Shift+Tab`), búsqueda traducida, recientes y selector de tono de piel (`←`/`→` o rueda horizontal).
- **Ventanas (`@` / `w:`):** buscador y conmutador en vivo de ventanas activas en Hyprland sincronizado con `OverviewState.clientsByAddr` (filtra ventanas ya cerradas, no mapeadas o sin workspace válido), mostrando título, app y workspace/monitor (`Enter` enfocar, `Ctrl+1` cerrar, `Ctrl+2` traer al workspace actual).
- **Archivos (`~` / `/`):** explorador/buscador nativo desde `~` o `/` con filas compactas sin subtítulo repetitivo al navegar carpetas (`_itemH = 48 px`), vista de dos líneas con ruta padre al buscar recursivamente tras un espacio (`fd`/`find`), navegación directa in-place con `Enter`, apertura en gestor del sistema con `Shift+Enter`, autocompletado (`Tab`), borrado por segmento de carpeta con `Backspace` (ej. `~/Descargas/localsend/` → `~/Descargas/`), subida de nivel (`Shift+Tab` / `Alt+←`), copia de ruta (`Ctrl+1`) y preview flotante al hacer hover sobre imágenes compatibles (`.png`, `.jpg`, `.svg`, `.webp`, `.gif`, `.avif`, `.jxl`, etc.).
- **Comportamiento UI compartido:** desplazamiento automático del placeholder en submodos detrás del prefijo y cursor (`:` / `;` / `@` / `w:`), estado vacío estable sin parpadeo ni rebotes de altura al escribir, y atajos numéricos `Alt+1..9, 0` (con badges opcionales animados por `SpringAnimation`, off por defecto).

Triggers IPC en [`shell.qml`](../../shell.qml) / [`ShellIpcRouter.qml`](../../ShellIpcRouter.qml):

```sh
qs -c CripertoShell ipc call panel launcher
qs -c CripertoShell ipc call panel clipboard
qs -c CripertoShell ipc call panel emoji
qs -c CripertoShell ipc call panel windows
qs -c CripertoShell ipc call panel files
```
