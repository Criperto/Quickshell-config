# custom-launcher — Documentación

Lanzador genérico tipo `rofi -dmenu` para Quickshell + Wayland (wlr-layer-shell).

Archivos:
- Residente embebido en `shell.qml`: [`CustomLauncher.qml`](CustomLauncher.qml)
- Cascarón UI compartido con [`AppLauncher.qml`](AppLauncher.qml): [`LauncherCardShell.qml`](LauncherCardShell.qml)
- Fallback standalone (`ShellRoot`): [`custom-launcher.qml`](custom-launcher.qml)
- Cliente rápido en Rust (`qs-helper` / wrapper `qs-custom-launcher`): [`custom_launcher.rs`](../../tools/qs-helper/src/custom_launcher.rs)

---

## Uso básico

En ejecución normal (con `CripertoShell` corriendo), `qs-helper custom-launcher` (o `qs-custom-launcher`) abre instantáneamente el lanzador residente vía socket UNIX (`$XDG_RUNTIME_DIR/qs-custom-launcher.sock`) sin arranque en frío; si el shell no está corriendo, hace fallback automático a `qs -p custom-launcher.qml`:

```sh
CUSTOM_LIST_CMD="..." CUSTOM_EXEC_CMD="..." qs-helper custom-launcher
```

Flags de `qs-helper custom-launcher`:
- `--close`: cierra el lanzador activo (`customLauncher.close`) y limpia lockfile si existiera
- `--status`: sale con `0` e imprime `active` si está abierto, `1` si no
- `--wait`: bloquea hasta que el lanzador se cierre
- `--standalone`: fuerza la ejecución en proceso `qs -p` independiente
- `--json '<obj>'`: inyecta/sobreescribe claves `CUSTOM_*` vía JSON

También disponible por IPC estándar: `qs -c CripertoShell ipc call customLauncher open '<json>'` / `close` / `isActive`.

- **`CUSTOM_LIST_CMD`** genera la lista (un ítem por línea)
- **`CUSTOM_EXEC_CMD`** recibe el ítem seleccionado por **stdin** (modos `s`/`i`/`d`) o como **`$N`** (modo `f`)

---

## Tabla de variables

### Básicas

| Variable | Default | Descripción |
|---|---|---|
| `CUSTOM_LIST_CMD` | — | Comando shell que produce la lista (una línea por ítem) |
| `CUSTOM_EXEC_CMD` | — | Comando que recibe el ítem seleccionado |
| `CUSTOM_PLACEHOLDER` | `"Selecciona una opción..."` | Texto del placeholder |
| `CUSTOM_ICON` | `""` | Nombre del SVG en `Theme.iconsPath` (ej. `clipboard.svg`) |
| `CUSTOM_FORMAT` | `s` | Formato de salida (ver abajo) |

#### Valores de `CUSTOM_FORMAT`

| Valor | Comportamiento |
|---|---|
| `s` | Texto del ítem por stdin (default) |
| `i` | Índice 0-based |
| `d` | Índice 1-based |
| `f` / `fN` | Texto del input como `$N` (sin lista, sin filtrado) |
| `q` | Como `s`, pero con comillas dobles escapadas |
| `e` | Como `s`, pero single-quoted shell-escape |

### Filas y filtrado

| Variable | Default | Descripción |
|---|---|---|
| `CUSTOM_LINES` | `8` | Filas visibles antes de scroll |
| `CUSTOM_INITIAL_QUERY` | `""` | Pre-filtro al abrir |
| `CUSTOM_DEBOUNCE_MS` | `0` | Debounce del filtro en ms |
| `CUSTOM_TOKENIZE` | `0` | `1` = dividir query por espacios (AND tokens) |
| `CUSTOM_MATCH` | `substring` | `substring` \| `prefix` \| `fuzzy` |
| `CUSTOM_AUTO_SELECT` | `0` | `1` = ejecutar si queda 1 solo ítem |
| `CUSTOM_NO_MATCH_EXEC` | `0` | `1` = Enter sin match envía el texto literal |
| `CUSTOM_EXEC_SEARCH_CMD` | `""` | Búsqueda dinámica: query como `$1`, stdout = lista |
| `CUSTOM_IGNORE_ACCENTS` | `1` | `1` = ignorar acentos/diacríticos y puntuación (default) |

### UI / Comportamiento

| Variable | Default | Descripción |
|---|---|---|
| `CUSTOM_PASSWORD` | `0` | `1` = oculta texto con dots animados |
| `CUSTOM_MESG` | `""` | Mensaje secundario debajo del input |
| `CUSTOM_MARKUP` | `0` | `1` = mesg y filas con HTML/RichText |
| `CUSTOM_DISPLAY_SEP` | `\|\|\|` | Separador `display\|\|\|value` por línea |
| `CUSTOM_SEP` | `\n` | Separador entre ítems en LIST_CMD (acepta `\0` o `NUL`) |
| `CUSTOM_ICONS_IN_ROWS` | `0` | `1` = línea = `icon\|\|\|display\|\|\|value` (ícono SVG pequeño) |
| `CUSTOM_IMAGES_IN_ROWS` | `0` | `1` = línea = `imgPath[\|\|\|display[\|\|\|value]]` (thumbs grandes con aspect ratio) |
| `CUSTOM_WIDTH` | `560` | Ancho de la píldora en px |
| `CUSTOM_ANCHOR` | `center` | `top` \| `center` \| `bottom` |
| `CUSTOM_MARGIN_TOP` | `80` | Margen superior si `anchor=top` |
| `CUSTOM_MARGIN_BOTTOM` | `80` | Margen inferior si `anchor=bottom` |

### Multi-select y keybinds

| Variable | Default | Descripción |
|---|---|---|
| `CUSTOM_MULTI_SELECT` | `0` | `1` = Tab marca, Enter envía todos |
| `CUSTOM_OUTPUT_SEP` | `\n` | Separador en salida multi-select |
| `CUSTOM_KEY_CUSTOM_1`..`9` | `""` | Comandos para `Ctrl+1`..`Ctrl+9` |

### Fase 5: filtrado de acentos y puntuación

| Variable | Default | Descripción |
|---|---|---|
| `CUSTOM_IGNORE_ACCENTS` | `1` | Define si se deben ignorar acentos/diacríticos y signos de puntuación comunes al filtrar. Valores: `1`, `true`, `yes`, `on` (activo) \| `0`, `false`, `no`, `off` (desactivo). **Ejemplo**: Si está activo y buscas `camara`, coincidirá con un elemento llamado `Cámara`. |

---

## Controles

| Tecla | Acción |
|---|---|
| Escribir | Filtrar / query |
| ↑ / ↓ / Scroll | Navegar resultados |
| `Ctrl+n` / `Ctrl+j` | Navegar abajo (estilo Vim/Readline) |
| `Ctrl+p` / `Ctrl+k` | Navegar arriba (estilo Vim/Readline) |
| `PageUp` / `PageDown` | Navegar subiendo/bajando una página completa |
| `Home` / `End` | Seleccionar el primer / último resultado de la lista |
| `Ctrl+w` | Borrar palabra anterior (estilo Readline) |
| `Ctrl+u` | Borrar línea de texto antes del cursor (estilo Readline) |
| `Ctrl+a` / `Ctrl+e` | Mover cursor al inicio / final del input (estilo Readline) |
| Enter / clic en send | Ejecutar |
| Tab | Marcar/desmarcar (multi-select) |
| Ctrl+1..9 | Ejecutar keybind alternativo |
| Escape / clic fuera | Cerrar |

---

## Ejemplos

### 1. Clipboard (cliphist) — config real `$clipboard`

```sh
CUSTOM_ICON="clipboard.svg" \
CUSTOM_LIST_CMD="cliphist list" \
CUSTOM_EXEC_CMD="cliphist decode | wl-copy" \
CUSTOM_PLACEHOLDER="Selecciona para copiar..." \
CUSTOM_LINES=12 \
CUSTOM_TOKENIZE=1 \
CUSTOM_KEY_CUSTOM_1="cliphist delete" \
CUSTOM_MESG="Enter: copiar  ·  Ctrl+1: borrar" \
qs -p ~/.config/quickshell/modules/launcher/custom-launcher.qml
```

- `cliphist decode` y `cliphist delete` reciben la línea completa por stdin
- Tokenize: `"youtube com"` matchea aunque las palabras estén en otro orden
- Ctrl+1 borra la entrada del clipboard sin cerrar la sesión

### 2. Editar configs hypr — config real `$config`

```sh
CUSTOM_ICON="settings.svg" \
CUSTOM_LIST_CMD="find $HOME/.config/hypr/ -maxdepth 1 -type f | xargs -I{} basename {} .conf" \
CUSTOM_EXEC_CMD="xargs -I{} kitty nvim $HOME/.config/hypr/{}.conf" \
CUSTOM_PLACEHOLDER="Configuraciones:" \
CUSTOM_TOKENIZE=1 \
CUSTOM_MATCH=fuzzy \
qs -p ~/.config/quickshell/modules/launcher/custom-launcher.qml
```

- `fuzzy`: escribir `kbd` matchea `keybindings`

### 3. Ir a / cerrar ventana — config real `$listwindows`

```sh
CUSTOM_ICON="tab.svg" \
CUSTOM_LIST_CMD="$HOME/.config/hypr/scripts/list-windows.sh" \
CUSTOM_EXEC_CMD='hyprctl dispatch focuswindow address:$(cat)' \
CUSTOM_PLACEHOLDER="Ir a ventana..." \
CUSTOM_TOKENIZE=1 \
CUSTOM_KEY_CUSTOM_1='hyprctl dispatch closewindow address:$(cat)' \
CUSTOM_MESG="Enter: ir  ·  Ctrl+1: cerrar" \
qs -p ~/.config/quickshell/modules/launcher/custom-launcher.qml
```

`list-windows.sh` produce líneas `<title>|||<address>`. Con `CUSTOM_DISPLAY_SEP="|||"` (default), la UI muestra solo el título y `EXEC_CMD` recibe sólo el address vía `$(cat)`.

### 4. Ejecutar comandos — config real `$quickTerminal`

```sh
CUSTOM_FORMAT="f" \
CUSTOM_EXEC_CMD='fish -c "$1 &"' \
CUSTOM_PLACEHOLDER="Ejecutar..." \
CUSTOM_ICON="terminal.svg" \
qs -p ~/.config/quickshell/modules/launcher/custom-launcher.qml
```

- Modo `f`: sin lista, sin filtrado. El input pasa como `$1` a `EXEC_CMD`.

### 5. Login de password (ejemplo)

```sh
CUSTOM_FORMAT="f" \
CUSTOM_PASSWORD=1 \
CUSTOM_PLACEHOLDER="Contraseña sudo:" \
CUSTOM_ICON="lock.svg" \
CUSTOM_EXEC_CMD='echo "$1" | sudo -S whoami' \
qs -p ~/.config/quickshell/modules/launcher/custom-launcher.qml
```

- `CUSTOM_PASSWORD=1`: muestra dots animados (estilo lockscreen)

### 6. Buscar archivos en vivo (exec-search dinámico)

```sh
CUSTOM_EXEC_SEARCH_CMD='fd --type f . ~ 2>/dev/null | head -200 | grep -i -- "$1"' \
CUSTOM_EXEC_CMD='xdg-open "$(cat)"' \
CUSTOM_DEBOUNCE_MS=120 \
CUSTOM_PLACEHOLDER="Buscar archivo..." \
qs -p ~/.config/quickshell/modules/launcher/custom-launcher.qml
```

- Cada cambio de query relanza `fd ... | grep` con la query como `$1`
- Debounce de 120ms para no spammear procesos

### 7. Multi-select de archivos

```sh
CUSTOM_LIST_CMD="ls ~/Documents" \
CUSTOM_EXEC_CMD='xargs -I{} cp ~/Documents/{} ~/Backup/' \
CUSTOM_MULTI_SELECT=1 \
CUSTOM_OUTPUT_SEP="\n" \
CUSTOM_MESG="Tab: marcar  ·  Enter: copiar todos a Backup" \
qs -p ~/.config/quickshell/modules/launcher/custom-launcher.qml
```

- Tab marca/desmarca cada ítem (dot accent a la derecha)
- Enter envía la lista completa por stdin separada por `OUTPUT_SEP`

### 8. Display vs value (separador)

```sh
CUSTOM_LIST_CMD="printf 'Firefox|||firefox\nThunar|||thunar\n'" \
CUSTOM_EXEC_CMD='setsid -f $(cat)' \
qs -p ~/.config/quickshell/modules/launcher/custom-launcher.qml
```

- UI muestra `Firefox`, `Thunar`
- `EXEC_CMD` recibe `firefox` o `thunar` (lo que va después de `|||`)

### 9. Íconos por fila

```sh
CUSTOM_LIST_CMD="printf 'firefox.svg|||Firefox|||firefox\ndelete.svg::#ff6b6b|||Borrar|||delete\n'" \
CUSTOM_EXEC_CMD='setsid -f $(cat)' \
CUSTOM_ICONS_IN_ROWS=1 \
qs -p ~/.config/quickshell/modules/launcher/custom-launcher.qml
```

- Cada línea: `<icon>[::<color>]|||<display>|||<value>`
- Icon es nombre de SVG en `Theme.iconsPath` o ruta absoluta/`file://`
- Si no tiene `<color>`, al seleccionarse (`highlight`), tanto el icono como el texto se colorean con `Theme.accent`.
- Si define `<color>` (ej. `delete.svg::#ff6b6b`), el icono siempre usa ese color y al seleccionarse (`highlight`), el texto también toma ese color en lugar de `Theme.accent`.

### 9b. Imágenes por fila (thumbnails grandes)

```sh
CUSTOM_IMAGES_IN_ROWS=1 \
CUSTOM_LIST_CMD='find ~/Imágenes/wallpapers -maxdepth 3 -type f \( -iname "*.png" -o -iname "*.jpg" -o -iname "*.jpeg" -o -iname "*.webp" \) | sort' \
CUSTOM_EXEC_CMD='xdg-open "$(cat)"' \
CUSTOM_PLACEHOLDER="Wallpapers..." \
CUSTOM_TOKENIZE=1 \
qs -p ~/.config/quickshell/modules/launcher/custom-launcher.qml
```

- Cada línea: `<imgPath>` | `<imgPath>|||<display>` | `<imgPath>|||<display>|||<value>`
- Solo `<imgPath>` → display = basename del path, value = path
- Thumbnails 112px alto, ancho dinámico hasta 240px según aspect ratio
- Esquinas redondeadas (ClippingRectangle r=8)
- Filas tienen 132px de alto vs 44px del modo texto
- Diferencia con `CUSTOM_ICONS_IN_ROWS`: ese usa SVG pequeños (18px) de `Theme.iconsPath`; este renderiza imágenes arbitrarias por path absoluto

### 10. Auto-select + posición top

```sh
CUSTOM_LIST_CMD="seq 1 100" \
CUSTOM_EXEC_CMD='notify-send "Elegiste $(cat)"' \
CUSTOM_AUTO_SELECT=1 \
CUSTOM_ANCHOR=top \
CUSTOM_MARGIN_TOP=120 \
CUSTOM_WIDTH=480 \
qs -p ~/.config/quickshell/modules/launcher/custom-launcher.qml
```

- Si filtras hasta dejar 1 ítem, ejecuta solo
- Píldora aparece arriba con margen de 120px

### 11. NUL-separated list (archivos con espacios/saltos)

```sh
CUSTOM_LIST_CMD='find ~/Imágenes -type f -print0' \
CUSTOM_EXEC_CMD='xdg-open "$(cat)"' \
CUSTOM_SEP="\\0" \
qs -p ~/.config/quickshell/modules/launcher/custom-launcher.qml
```

### 12. Markup (texto con formato)

```sh
CUSTOM_LIST_CMD="printf '<b>Importante</b>: Reiniciar\n<i>Opcional</i>: Cerrar sesión\n'" \
CUSTOM_EXEC_CMD='cat' \
CUSTOM_MARKUP=1 \
CUSTOM_MESG="<span color='#f00'>Cuidado:</span> acciones del sistema" \
qs -p ~/.config/quickshell/modules/launcher/custom-launcher.qml
```

- HTML subset (no Pango): `<b>`, `<i>`, `<span color="...">`, etc.

---

## Wrapper script — `$quickFileManager`

[`file-explorer.sh`](../../scripts/runtime/file-explorer.sh) genera dinámicamente `LIST_CMD` y `EXEC_CMD`, exporta `CUSTOM_*` y hace `exec qs -p ...`. Permite navegación recursiva (entrar a carpetas, volver con `..`).

---

## Notas técnicas

- **Compatibilidad shell**: las env vars se leen con `/bin/sh -c`. Los comandos del usuario se inyectan vía `eval "$VAR"` para preservar pipes, `&&`, etc.
- **Modo `f`**: no usa lista. El texto del input pasa como `$N`. Útil para ejecutar comandos arbitrarios (`fish -c "$1"`, `sudo -S whoami` con password, etc.)
- **`CUSTOM_DISPLAY_SEP`**: cuando una línea contiene el separador, la UI muestra el lado izquierdo y `EXEC_CMD` recibe el lado derecho. Si la línea no tiene separador, ambos son iguales.
- **`CUSTOM_EXEC_SEARCH_CMD`**: incompatible con `CUSTOM_LIST_CMD` — si se define, ignora el list y ejecuta el search en cada query.
- **Ordenamiento y relevancia (Ranking)**: todos los métodos de búsqueda local ordenan los resultados por relevancia en base a la cercanía de coincidencia (coincidencia exacta > prefijo > subcadena > fuzzy match con bono por contigüidad y límites de palabras, penalizando dispersión).
- **Locks**: `/dev/shm/qs-custom-launcher.lock`. Abrir custom-launcher mata cualquier instancia previa (custom o app-launcher).

---

## Protocolo dinámico en stdout (Rofi Script Mode)

Si una línea de la salida estándar (`stdout`) de `CUSTOM_LIST_CMD` comienza con el carácter nulo `\0` (o `\u0000`), el lanzador no la mostrará como una fila de la lista. En su lugar, la interpretará como un comando de configuración dinámico en vivo.

Las opciones se separan usando el carácter separador de unidad `\x1f` (`\u001f`):
`\0<opcion>\x1f<valor>`

### Opciones dinámicas soportadas:

| Opción | Acción realizada |
|---|---|
| `prompt` | Cambia el placeholder actual (`CUSTOM_PLACEHOLDER`) |
| `message` | Cambia el mensaje secundario debajo del input (`CUSTOM_MESG`) |
| `icon` | Cambia el icono superior izquierdo (`CUSTOM_ICON`) |
| `display-sep` / `delim` | Cambia el separador de visualización (`CUSTOM_DISPLAY_SEP`) |
| `markup-rows` | Activa (`true`/`1`) o desactiva (`false`/`0`) soporte de RichText (`CUSTOM_MARKUP`) |
| `no-custom` | Activa (`true`/`1`) o desactiva (`false`/`0`) el modo de ejecución literal (`CUSTOM_NO_MATCH_EXEC`) |
| `auto-select` | Activa (`true`/`1`) o desactiva (`false`/`0`) la auto-selección (`CUSTOM_AUTO_SELECT`) |

---

## app-launcher (relacionado)

Archivo: [`app-launcher.qml`](app-launcher.qml)

No usa env vars `CUSTOM_*`. Es el launcher de aplicaciones del sistema (`.desktop`). Sí soporta:

- Tokenize por defecto (hardcoded)
- Calculadora integrada (qalc)
- Cache regenerable (`Delete`)
- Detección de emulador de terminal

Bind sugerido: `bind = $mod, SPACE, exec, qs -p ~/.config/quickshell/modules/launcher/app-launcher.qml`
